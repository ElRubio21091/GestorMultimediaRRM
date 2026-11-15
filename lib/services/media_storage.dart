import 'dart:io';
import 'package:flutter/foundation.dart';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:photo_manager/photo_manager.dart';

import '../models/media_item.dart';

/// Resultado de importar un archivo.
class ImportResult {
  final String assetId; // id del original en la galería del sistema
  final bool success;
  final bool duplicate; // true si ya lo teníamos guardado
  final String? error;

  const ImportResult._(this.assetId, this.success, this.duplicate, this.error);

  factory ImportResult.ok(String assetId, {required bool duplicate}) =>
      ImportResult._(assetId, true, duplicate, null);

  factory ImportResult.failure(String assetId, String error) =>
      ImportResult._(assetId, false, false, error);
}

/// Gestiona la carpeta privada de la app.
/// Todo vive en <documentos de la app>/media/, invisible para la galería.
class MediaStorage {
  MediaStorage._(this._docsDir);

  final Directory _docsDir;
  static const mediaFolder = 'media';

  static Future<MediaStorage> open() async {
    final docs = await getApplicationDocumentsDirectory();
    await Directory(p.join(docs.path, mediaFolder)).create(recursive: true);
    return MediaStorage._(docs);
  }

  /// Convierte una ruta relativa guardada en el archivo real.
  File resolve(String relativePath) => File(p.join(_docsDir.path, relativePath));

  /// Lee la carpeta y devuelve los elementos, el más reciente primero.
  /// (En el paso 3 esto lo sustituirá la base de datos.)
  Future<List<MediaItem>> loadAll() async {
    final dir = Directory(p.join(_docsDir.path, mediaFolder));
    final items = <MediaItem>[];

    await for (final entity in dir.list()) {
      if (entity is! File) continue;
      final name = p.basename(entity.path);
      if (name.endsWith('.part')) continue; // copia a medias
      items.add(MediaItem(
        id: name,
        relativePath: '$mediaFolder/$name',
        type: mediaTypeFromPath(name),
        date: await entity.lastModified(),
      ));
    }

    items.sort((a, b) => b.date.compareTo(a.date));
    return items;
  }

  /// Copia un archivo de la galería a la carpeta privada y VERIFICA la copia.
  /// El nombre final es el hash del contenido, así los duplicados se detectan solos.
  Future<ImportResult> importAsset(AssetEntity asset) async {
    File? partFile;
    try {
      final source = await asset.originFile;
      if (source == null) {
        return ImportResult.failure(asset.id, 'No se pudo leer el original');
      }

      final sourceHash = await _hashFile(source);
      final extension = await _extensionFor(asset, source);
      final relativePath = '$mediaFolder/$sourceHash$extension';
      final dest = resolve(relativePath);

      final alreadyThere = await dest.exists();
      if (!alreadyThere) {
        partFile = File('${dest.path}.part');
        await source.copy(partFile.path);
        await partFile.rename(dest.path);
        partFile = null;
      }

      // Conservamos la fecha original (también en duplicados, así se corrige).
      await dest.setLastModified(asset.createDateTime);
      debugPrint('Fecha original ${asset.createDateTime} -> guardada ${await dest.lastModified()}');

      // Verificación: el contenido guardado debe ser idéntico al original.
      final destHash = await _hashFile(dest);
      if (destHash != sourceHash) {
        await dest.delete();
        return ImportResult.failure(asset.id, 'La copia no coincide con el original');
      }

      return ImportResult.ok(asset.id, duplicate: alreadyThere);
    } catch (e) {
      try {
        if (partFile != null && await partFile.exists()) await partFile.delete();
      } catch (_) {}
      return ImportResult.failure(asset.id, '$e');
    }
  }

  /// SHA-256 leyendo el archivo por trozos (no lo carga entero en memoria).
  Future<String> _hashFile(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }

  Future<String> _extensionFor(AssetEntity asset, File source) async {
    var ext = p.extension(await asset.titleAsync).toLowerCase();
    if (ext.isEmpty) ext = p.extension(source.path).toLowerCase();
    if (ext.isEmpty) ext = asset.type == AssetType.video ? '.mp4' : '.jpg';
    return ext;
  }
}
