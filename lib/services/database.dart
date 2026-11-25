import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/media_item.dart';

/// Qué conjunto de archivos se consulta: galería o papelera.
enum MediaTrashFilter { active, trashed }

/// Base de datos local de la app.
///
/// Tablas:
///  - media: un archivo importado (id = hash SHA-256 del contenido).
///  - tags: etiquetas creadas por el usuario, con tipo (normal/franquicia/personaje).
///  - media_tags: relación N:M entre media y tags.
class MediaDatabase {
  MediaDatabase._(this._db);

  final Database _db;

  static const dbName = 'gestor_multimedia.db';
  // v2 añade tags.kind; v3 añade media.deleted_at para la papelera.
  static const dbVersion = 3;

  static Future<MediaDatabase> open() async {
    final dbPath = p.join(await getDatabasesPath(), dbName);
    final db = await openDatabase(
      dbPath,
      version: dbVersion,
      onConfigure: (db) async {
        // Por defecto SQLite no aplica las claves foráneas.
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: _onCreate,
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute(
            "ALTER TABLE tags ADD COLUMN kind TEXT NOT NULL DEFAULT 'normal'",
          );
        }
        if (oldVersion < 3) {
          await db.execute('ALTER TABLE media ADD COLUMN deleted_at INTEGER');
          await db.execute(
            'CREATE INDEX media_trash_idx ON media(deleted_at, date DESC)',
          );
        }
      },
    );
    return MediaDatabase._(db);
  }

  static Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE media (
        id TEXT PRIMARY KEY,
        relative_path TEXT NOT NULL UNIQUE,
        type TEXT NOT NULL,
        date INTEGER NOT NULL,
        hash TEXT NOT NULL,
        size INTEGER NOT NULL,
        thumbnail_path TEXT,
        deleted_at INTEGER
      )
    ''');
    await db.execute('CREATE INDEX media_date_idx ON media(date DESC)');
    await db.execute(
      'CREATE INDEX media_trash_idx ON media(deleted_at, date DESC)',
    );

    await db.execute('''
      CREATE TABLE tags (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE,
        kind TEXT NOT NULL DEFAULT 'normal'
      )
    ''');

    await db.execute('''
      CREATE TABLE media_tags (
        media_id TEXT NOT NULL,
        tag_id INTEGER NOT NULL,
        PRIMARY KEY (media_id, tag_id),
        FOREIGN KEY (media_id) REFERENCES media(id) ON DELETE CASCADE,
        FOREIGN KEY (tag_id) REFERENCES tags(id) ON DELETE CASCADE
      )
    ''');
  }

  /// Devuelve los elementos que cumplen todos los filtros, ordenados por fecha.
  ///
  /// Incluir = la imagen debe tener TODAS las etiquetas indicadas.
  /// Excluir = la imagen no debe tener NINGUNA de las indicadas.
  Future<List<MediaItem>> loadAll({
    MediaType? type,
    DateTime? since,
    Set<String> includeTags = const <String>{},
    Set<String> excludeTags = const <String>{},
    MediaTrashFilter trash = MediaTrashFilter.active,
    int? limit,
    DateTime? beforeDate,
    String? beforeId,
  }) async {
    final conditions = <String>[];
    final args = <Object?>[];

    conditions.add(
      trash == MediaTrashFilter.active
          ? 'deleted_at IS NULL'
          : 'deleted_at IS NOT NULL',
    );
    if (type != null) {
      conditions.add('type = ?');
      args.add(type.name);
    }
    if (since != null) {
      conditions.add('date >= ?');
      args.add(since.millisecondsSinceEpoch);
    }
    if (beforeDate != null) {
      // Keyset (date, id): estable incluso si se borra o añade contenido.
      if (beforeId != null) {
        conditions.add('(date < ? OR (date = ? AND id < ?))');
        args
          ..add(beforeDate.millisecondsSinceEpoch)
          ..add(beforeDate.millisecondsSinceEpoch)
          ..add(beforeId);
      } else {
        conditions.add('date < ?');
        args.add(beforeDate.millisecondsSinceEpoch);
      }
    }

    const containsTag =
        'EXISTS ('
        'SELECT 1 FROM media_tags mt '
        'JOIN tags t ON t.id = mt.tag_id '
        'WHERE mt.media_id = media.id AND t.name = ?)';
    for (final tag in includeTags) {
      conditions.add(containsTag);
      args.add(tag);
    }
    for (final tag in excludeTags) {
      conditions.add('NOT $containsTag');
      args.add(tag);
    }

    final rows = await _db.query(
      'media',
      where: conditions.join(' AND '),
      whereArgs: args,
      orderBy: 'date DESC, id DESC',
      limit: limit,
    );

    final ids = rows.map((row) => row['id'] as String).toSet();
    final tagsByMedia = await _loadTagsByMedia(ids);
    final kindsByTag = await _loadTagKinds();

    return rows
        .map(
          (row) => _toMediaItem(
            row,
            tagsByMedia[row['id'] as String] ?? const <String>[],
            kindsByTag,
          ),
        )
        .toList(growable: false);
  }

  /// Página de la papelera (mismo orden y filtros que la galería).
  Future<List<MediaItem>> loadTrashed({int? limit}) =>
      loadAll(trash: MediaTrashFilter.trashed, limit: limit);

  /// Mueve a la papelera (o la devuelve) sin tocar los archivos en disco.
  Future<void> setTrashed(List<String> ids, {required bool trashed}) async {
    if (ids.isEmpty) return;
    final value = trashed ? DateTime.now().millisecondsSinceEpoch : null;
    for (final chunk in _chunks(ids)) {
      final marks = List.filled(chunk.length, '?').join(', ');
      await _db.update(
        'media',
        {'deleted_at': value},
        where: 'id IN ($marks)',
        whereArgs: chunk,
      );
    }
  }

  /// Borra definitivamente filas y etiquetas; los archivos se borran después
  /// desde MediaStorage (la BD no sabe resolver rutas).
  Future<void> removePermanently(List<String> ids) async {
    if (ids.isEmpty) return;
    for (final chunk in _chunks(ids)) {
      final marks = List.filled(chunk.length, '?').join(', ');
      await _db.delete('media', where: 'id IN ($marks)', whereArgs: chunk);
    }
  }

  static Iterable<List<String>> _chunks(List<String> ids) sync* {
    const size = 400; // por debajo del límite de variables de SQLite
    for (var i = 0; i < ids.length; i += size) {
      final end = i + size < ids.length ? i + size : ids.length;
      yield ids.sublist(i, end);
    }
  }

  /// Etiquetas existentes, opcionalmente de un tipo concreto.
  Future<List<String>> loadAllTags({TagKind? kind}) async {
    final rows = await _db.query(
      'tags',
      columns: ['name'],
      where: kind == null ? null : 'kind = ?',
      whereArgs: kind == null ? null : [kind.name],
      orderBy: 'name COLLATE NOCASE',
    );
    return rows.map((row) => row['name'] as String).toList(growable: false);
  }

  /// Mapa nombre -> tipo, para colorear los chips y saber qué es cada uno.
  Future<Map<String, TagKind>> loadTagKinds() => _loadTagKinds();

  /// Añade una etiqueta (la crea si no existe) y la asocia al archivo.
  ///
  /// Si la etiqueta ya existía como normal y ahora se marca como franquicia
  /// o personaje, se promueve. Nunca se degrada una etiqueta ya clasificada.
  Future<void> addTagToMedia(
    String mediaId,
    String rawTag, [
    TagKind kind = TagKind.normal,
  ]) async {
    final name = _normalizeTag(rawTag);
    if (name.isEmpty) return;

    await _db.transaction((txn) async {
      await txn.insert('tags', {
        'name': name,
        'kind': kind.name,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      if (kind != TagKind.normal) {
        await txn.update(
          'tags',
          {'kind': kind.name},
          where: "name = ? AND kind = 'normal'",
          whereArgs: [name],
        );
      }
      final rows = await txn.query(
        'tags',
        columns: ['id'],
        where: 'name = ?',
        whereArgs: [name],
        limit: 1,
      );
      if (rows.isEmpty) return;
      await txn.insert('media_tags', {
        'media_id': mediaId,
        'tag_id': rows.first['id'] as int,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    });
  }

  /// Cambia el tipo de una etiqueta existente (normal/franquicia/personaje).
  Future<void> setTagKind(String rawTag, TagKind kind) async {
    await _db.update(
      'tags',
      {'kind': kind.name},
      where: 'name = ?',
      whereArgs: [_normalizeTag(rawTag)],
    );
  }

  /// Personajes que aparecen en imágenes que también tienen esa franquicia.
  /// Permite elegir uno al azar sin obligar a que todas las imágenes tengan
  /// franquicia o personaje.
  Future<List<String>> charactersForFranchise(String rawFranchise) async {
    final franchise = _normalizeTag(rawFranchise);
    if (franchise.isEmpty) return const <String>[];
    final rows = await _db.rawQuery(
      '''
      SELECT DISTINCT character_tag.name AS name
      FROM tags AS franchise_tag
      JOIN media_tags AS mf ON mf.tag_id = franchise_tag.id
      JOIN media_tags AS mc ON mc.media_id = mf.media_id
      JOIN tags AS character_tag ON character_tag.id = mc.tag_id
      WHERE franchise_tag.name = ?
        AND franchise_tag.kind = 'franchise'
        AND character_tag.kind = 'character'
      ORDER BY character_tag.name COLLATE NOCASE
    ''',
      [franchise],
    );
    return rows.map((row) => row['name'] as String).toList(growable: false);
  }

  /// Quita la asociación, pero conserva la etiqueta en la tabla tags.
  Future<void> removeTagFromMedia(String mediaId, String rawTag) async {
    final name = _normalizeTag(rawTag);
    final rows = await _db.query(
      'tags',
      columns: ['id'],
      where: 'name = ?',
      whereArgs: [name],
      limit: 1,
    );
    if (rows.isEmpty) return;
    await _db.delete(
      'media_tags',
      where: 'media_id = ? AND tag_id = ?',
      whereArgs: [mediaId, rows.first['id']],
    );
  }

  /// Inserta o actualiza un elemento.
  ///
  /// Usamos UPDATE en vez de REPLACE: REPLACE borraría la fila y, con ella,
  /// las etiquetas ya asociadas al reimportar un duplicado.
  Future<void> upsertMedia({
    required String hash,
    required String relativePath,
    required MediaType type,
    required DateTime date,
    required int size,
    String? thumbnailPath,
    DateTime? deletedAt,
    bool setDeletedAt = false,
  }) async {
    final row = <String, Object?>{
      'id': hash,
      'relative_path': relativePath,
      'type': type.name,
      'date': date.millisecondsSinceEpoch,
      'hash': hash,
      'size': size,
    };
    // No sobrescribimos una miniatura ya guardada si ahora no se pudo generar.
    if (thumbnailPath != null) {
      row['thumbnail_path'] = thumbnailPath;
    }
    // Solo lo escribe quien restaura una copia o mueve a la papelera; una
    // reimportación normal no debe sacar un archivo de la papelera.
    if (setDeletedAt) {
      row['deleted_at'] = deletedAt?.millisecondsSinceEpoch;
    }

    final existing = await _db.query(
      'media',
      columns: ['id'],
      where: 'id = ?',
      whereArgs: [hash],
      limit: 1,
    );

    if (existing.isEmpty) {
      await _db.insert('media', row);
    } else {
      await _db.update('media', row, where: 'id = ?', whereArgs: [hash]);
    }
  }

  Future<void> close() => _db.close();

  Future<Map<String, List<String>>> _loadTagsByMedia(Set<String> ids) async {
    final result = <String, List<String>>{};
    // Se consulta por bloques para no superar el límite de variables de SQLite
    // cuando se exporta toda la biblioteca o se vacía la papelera.
    for (final chunk in _chunks(ids.toList())) {
      final marks = List.filled(chunk.length, '?').join(', ');
      final rows = await _db.rawQuery('''
        SELECT mt.media_id AS media_id, t.name AS tag_name
        FROM media_tags mt
        JOIN tags t ON t.id = mt.tag_id
        WHERE mt.media_id IN ($marks)
        ORDER BY t.name COLLATE NOCASE
      ''', chunk);
      for (final row in rows) {
        final id = row['media_id'] as String;
        result.putIfAbsent(id, () => <String>[]).add(row['tag_name'] as String);
      }
    }
    return result;
  }

  Future<Map<String, TagKind>> _loadTagKinds() async {
    final rows = await _db.query('tags', columns: ['name', 'kind']);
    final result = <String, TagKind>{};
    for (final row in rows) {
      final name = row['name'] as String;
      var kind = TagKind.normal;
      for (final value in TagKind.values) {
        if (value.name == row['kind']) kind = value;
      }
      result[name] = kind;
    }
    return result;
  }

  MediaItem _toMediaItem(
    Map<String, Object?> row,
    List<String> tagsForRow,
    Map<String, TagKind> kindsByTag,
  ) {
    return MediaItem(
      id: row['id'] as String,
      relativePath: row['relative_path'] as String,
      type: _typeFromDb(row['type'] as String),
      date: DateTime.fromMillisecondsSinceEpoch(row['date'] as int),
      hash: row['hash'] as String,
      size: row['size'] as int,
      tags: tagsForRow,
      tagKinds: {
        for (final tag in tagsForRow) tag: kindsByTag[tag] ?? TagKind.normal,
      },
      thumbnailPath: row['thumbnail_path'] as String?,
      deletedAt: row['deleted_at'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(row['deleted_at'] as int),
    );
  }

  MediaType _typeFromDb(String name) {
    for (final type in MediaType.values) {
      if (type.name == name) return type;
    }
    return MediaType.image;
  }

  String _normalizeTag(String raw) => raw.trim().toLowerCase();
}
