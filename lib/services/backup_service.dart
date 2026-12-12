import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../models/media_item.dart';
import '../models/tag_rule.dart';
import 'media_storage.dart';

/// Exporta e importa copias de seguridad en ZIP.
///
/// El ZIP se escribe entrada por entrada (ZipFileEncoder con streamed: true),
/// así que no se cargan todos los archivos en memoria. Si se da contraseña,
/// `archive` cifra las entradas con AES-256 derivando la clave del password.
class BackupService {
  BackupService(this._storage);

  final MediaStorage _storage;

  // v4 añade las reglas automáticas; v5 añade los cómics y sus páginas.
  static const formatVersion = 5;
  static const minSupportedFormat = 1; // se aceptan copias v1 a v5
  static const manifestName = 'manifest.json';
  static const backupFolder = 'backups';

  static final _hashPattern = RegExp(r'^[a-f0-9]{64}$');
  static final _thumbPattern = RegExp(
    r'^media/thumbs/[a-f0-9]{64}\.(png|jpg)$',
  );

  /// Crea el ZIP y devuelve el archivo generado.
  Future<File> export({
    String? password,
    void Function(int done, int total)? onProgress,
  }) async {
    final dir = Directory(p.join(_storage.documentsPath, backupFolder));
    await dir.create(recursive: true);

    final encrypted = password != null && password.isNotEmpty;
    final suffix = encrypted ? '_cifrada' : '';
    final zipFile = File(p.join(dir.path, 'copia_${_stamp()}$suffix.zip'));

    // Se exporta todo lo que sigue en disco: galería y papelera (los archivos
    // en papelera conservan su deletedAt y vuelven a ella al restaurar).
    // Las páginas de cómics están ocultas de la galería, así que se piden
    // explícitamente para que la copia no pierda archivos.
    final items = <MediaItem>[
      ...await _storage.loadAll(includeComicPages: true),
      ...await _storage.loadTrashed(),
    ];
    final rules = await _storage.loadRules();
    final comics = <Map<String, Object?>>[];
    for (final comic in await _storage.loadComics()) {
      final pages = await _storage.loadComicPages(comic.id);
      comics.add({
        'uid': comic.uid,
        'title': comic.title,
        'createdAt': comic.createdAt.millisecondsSinceEpoch,
        'updatedAt': comic.updatedAt.millisecondsSinceEpoch,
        'pages': [for (final page in pages) page.hash],
      });
    }
    final manifest = <String, Object?>{
      'format': formatVersion,
      'createdAt': DateTime.now().millisecondsSinceEpoch,
      'encrypted': encrypted,
      'media': [
        for (final item in items)
          <String, Object?>{
            'hash': item.hash,
            'relativePath': item.relativePath,
            'type': item.type.name,
            'date': item.date.millisecondsSinceEpoch,
            'size': item.size,
            'thumbnailPath': item.thumbnailPath,
            'deletedAt': item.deletedAt?.millisecondsSinceEpoch,
            'tags': [
              for (final tag in item.tags)
                TagEntry(tag, item.tagKinds[tag] ?? TagKind.normal).toJson(),
            ],
          },
      ],
      'rules': [for (final rule in rules) rule.toJson()],
      'comics': comics,
    };

    final encoder = ZipFileEncoder(password: encrypted ? password : null);
    encoder.create(zipFile.path, level: ZipFileEncoder.gzip);

    final total = items.length * 2 + 1;
    var done = 0;
    try {
      encoder.addArchiveFile(
        ArchiveFile.string(manifestName, jsonEncode(manifest)),
      );
      onProgress?.call(++done, total);

      for (final item in items) {
        final source = _storage.resolve(item.relativePath);
        if (await source.exists()) {
          await encoder.addFile(source, item.relativePath);
        }
        onProgress?.call(++done, total);
      }
      for (final item in items) {
        final thumbPath = item.thumbnailPath;
        if (thumbPath != null) {
          final source = _storage.resolve(thumbPath);
          if (await source.exists()) {
            await encoder.addFile(source, thumbPath);
          }
        }
        onProgress?.call(++done, total);
      }
    } finally {
      await encoder.close();
    }

    if (!await zipFile.exists() || await zipFile.length() == 0) {
      throw const BackupException('No se pudo crear el archivo de copia.');
    }
    return zipFile;
  }

  /// Restaura una copia. Los archivos se fusionan con los existentes por hash.
  Future<BackupImportResult> import({
    required File zip,
    String? password,
    void Function(int done, int total)? onProgress,
  }) async {
    final input = InputFileStream(zip.path);
    final archive = ZipDecoder().decodeStream(
      input,
      password: (password == null || password.isEmpty) ? null : password,
    );

    try {
      final manifestEntry = archive.files.firstWhere(
        (file) => file.name == manifestName,
        orElse: () => throw const BackupException(
          'Ese ZIP no es una copia de esta app (falta manifest.json).',
        ),
      );
      final decoded = jsonDecode(utf8.decode(manifestEntry.readBytes()!));
      if (decoded is! Map<String, dynamic>) {
        throw const BackupException('El manifest de la copia no es válido.');
      }
      final version = decoded['format'] as int?;
      if (version == null ||
          version < minSupportedFormat ||
          version > formatVersion) {
        throw BackupException(
          'Formato de copia $version no soportado '
          '(se aceptan $minSupportedFormat-$formatVersion).',
        );
      }

      final entries = decoded['media'] as List<dynamic>? ?? <dynamic>[];
      var restored = 0;
      var duplicates = 0;
      final errors = <String>[];

      for (var i = 0; i < entries.length; i++) {
        try {
          final raw = entries[i];
          if (raw is! Map<String, dynamic>) continue;

          final hash = raw['hash'] as String?;
          final relativePath = raw['relativePath'] as String?;
          if (hash == null ||
              !_hashPattern.hasMatch(hash) ||
              relativePath == null ||
              !_isSafeMediaPath(relativePath, hash)) {
            errors.add('Entrada con ruta no válida: $relativePath');
            continue;
          }

          final entry = archive.files.firstWhere(
            (file) => file.name == relativePath,
            orElse: () =>
                throw BackupException('Falta $relativePath en la copia.'),
          );
          final dest = _storage.resolve(relativePath);
          final alreadyThere = await dest.exists();
          final partFile = _storage.resolve('$relativePath.part');

          await _writeEntry(entry, partFile);
          final actualHash = await _hashFile(partFile);
          if (actualHash != hash) {
            await partFile.delete();
            errors.add('$relativePath no coincide con su hash.');
            continue;
          }

          if (alreadyThere) {
            await partFile.delete();
            duplicates++;
          } else {
            await partFile.rename(dest.path);
            restored++;
          }

          final thumbPath = raw['thumbnailPath'] as String?;
          String? validThumbPath;
          if (thumbPath != null && _thumbPattern.hasMatch(thumbPath)) {
            final matching = archive.files
                .where((file) => file.name == thumbPath)
                .toList();
            if (matching.isNotEmpty) {
              final thumbEntry = matching.first;
              await _writeEntry(thumbEntry, _storage.resolve(thumbPath));
              validThumbPath = thumbPath;
            }
          }

          final dateMs = raw['date'] as int?;
          // v1 guardaba solo nombres (String); v2 guarda {name, kind}.
          final tags = (raw['tags'] as List<dynamic>? ?? <dynamic>[])
              .map(TagEntry.fromJson)
              .where((tag) => tag.name.isNotEmpty)
              .toList(growable: false);

          await _storage.restoreMedia(
            hash: hash,
            relativePath: relativePath,
            type: _typeFromName(raw['type'] as String?),
            date: dateMs == null
                ? DateTime.now()
                : DateTime.fromMillisecondsSinceEpoch(dateMs),
            size: raw['size'] as int? ?? await dest.length(),
            thumbnailPath: validThumbPath,
            tags: tags,
            deletedAt: raw['deletedAt'] == null
                ? null
                : DateTime.fromMillisecondsSinceEpoch(raw['deletedAt'] as int),
          );
        } catch (e) {
          errors.add('$e');
        }
        onProgress?.call(i + 1, entries.length);
      }

      // v4: las reglas se restauran tal cual; no se aplican a los archivos ya
      // importados, solo servirán para altas manuales posteriores.
      final rulesRaw = decoded['rules'] as List<dynamic>? ?? <dynamic>[];
      for (final raw in rulesRaw) {
        final rule = TagRule.fromJson(raw);
        if (rule == null) continue;
        try {
          await _storage.saveTagRule(rule.source, rule.extras);
        } catch (e) {
          errors.add('Regla ${rule.source}: $e');
        }
      }

      // v5: los cómics se restauran después de las imágenes. Si su uid ya
      // existía, no se duplica; las páginas que falten se omiten.
      var comicsRestored = 0;
      final comicsRaw = decoded['comics'] as List<dynamic>? ?? <dynamic>[];
      for (final raw in comicsRaw) {
        if (raw is! Map<String, dynamic>) continue;
        try {
          final uid = raw['uid'] as String?;
          if (uid == null || uid.isEmpty) continue;
          final pageHashes = (raw['pages'] as List<dynamic>? ?? <dynamic>[])
              .whereType<String>()
              .where(_hashPattern.hasMatch)
              .toList(growable: false);
          final createdAtMs = raw['createdAt'] as int?;
          final updatedAtMs = raw['updatedAt'] as int?;
          final added = await _storage.restoreComic(
            uid: uid,
            title: raw['title'] as String? ?? 'Cómic',
            createdAt: createdAtMs == null
                ? DateTime.now()
                : DateTime.fromMillisecondsSinceEpoch(createdAtMs),
            updatedAt: updatedAtMs == null
                ? DateTime.now()
                : DateTime.fromMillisecondsSinceEpoch(updatedAtMs),
            mediaIds: pageHashes,
          );
          if (added > 0 || await _storage.comicUidExists(uid)) {
            comicsRestored++;
          }
        } catch (e) {
          errors.add('Cómic: $e');
        }
      }

      return BackupImportResult(
        restored: restored,
        duplicates: duplicates,
        comics: comicsRestored,
        errors: errors,
      );
    } finally {
      await input.close();
    }
  }

  Future<void> _writeEntry(ArchiveFile entry, File dest) async {
    await dest.parent.create(recursive: true);
    final output = OutputFileStream(dest.path);
    try {
      entry.writeContent(output);
    } finally {
      await output.close();
    }
  }

  Future<String> _hashFile(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }

  /// Solo aceptamos `media/<hash><extension>`; nunca rutas del manifest
  /// escritas a mano, para evitar path traversal al restaurar.
  bool _isSafeMediaPath(String path, String hash) {
    if (!path.startsWith('media/')) return false;
    final parts = path.split('/');
    if (parts.length != 2) return false;
    final name = parts[1];
    return name.startsWith(hash) &&
        p.extension(name).isNotEmpty &&
        !name.contains(Platform.pathSeparator) &&
        !name.contains('..');
  }

  MediaType _typeFromName(String? name) {
    for (final type in MediaType.values) {
      if (type.name == name) return type;
    }
    return MediaType.image;
  }

  String _stamp() {
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${now.year}${two(now.month)}${two(now.day)}_'
        '${two(now.hour)}${two(now.minute)}${two(now.second)}';
  }
}

class BackupException implements Exception {
  const BackupException(this.message);

  final String message;

  @override
  String toString() => message;
}

class BackupImportResult {
  const BackupImportResult({
    required this.restored,
    required this.duplicates,
    required this.comics,
    required this.errors,
  });

  final int restored;
  final int duplicates;

  /// Cómics presentes en la copia (nuevos o que ya existían).
  final int comics;
  final List<String> errors;
}
