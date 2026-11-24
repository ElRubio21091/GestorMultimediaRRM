import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/media_item.dart';

/// Base de datos local de la app.
///
/// Tablas:
///  - media: un archivo importado (id = hash SHA-256 del contenido).
///  - tags: etiquetas creadas por el usuario.
///  - media_tags: relación N:M entre media y tags.
class MediaDatabase {
  MediaDatabase._(this._db);

  final Database _db;

  static const dbName = 'gestor_multimedia.db';
  static const dbVersion = 1;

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
        // Aquí irán las migraciones cuando subamos dbVersion.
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
        thumbnail_path TEXT
      )
    ''');
    await db.execute('CREATE INDEX media_date_idx ON media(date DESC)');

    await db.execute('''
      CREATE TABLE tags (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE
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
  }) async {
    final conditions = <String>[];
    final args = <Object?>[];

    if (type != null) {
      conditions.add('type = ?');
      args.add(type.name);
    }
    if (since != null) {
      conditions.add('date >= ?');
      args.add(since.millisecondsSinceEpoch);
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
      where: conditions.isEmpty ? null : conditions.join(' AND '),
      whereArgs: conditions.isEmpty ? null : args,
      orderBy: 'date DESC',
    );

    final tagsByMedia = await _loadTagsByMedia();

    return rows
        .map(
          (row) => _toMediaItem(
            row,
            tagsByMedia[row['id'] as String] ?? const <String>[],
          ),
        )
        .toList(growable: false);
  }

  /// Todas las etiquetas existentes, para los desplegables de autocompletado.
  Future<List<String>> loadAllTags() async {
    final rows = await _db.query(
      'tags',
      columns: ['name'],
      orderBy: 'name COLLATE NOCASE',
    );
    return rows.map((row) => row['name'] as String).toList(growable: false);
  }

  /// Añade una etiqueta (la crea si no existe) y la asocia al archivo.
  Future<void> addTagToMedia(String mediaId, String rawTag) async {
    final name = _normalizeTag(rawTag);
    if (name.isEmpty) return;

    await _db.transaction((txn) async {
      await txn.insert('tags', {
        'name': name,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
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

  Future<Map<String, List<String>>> _loadTagsByMedia() async {
    final rows = await _db.rawQuery('''
      SELECT mt.media_id AS media_id, t.name AS tag_name
      FROM media_tags mt
      JOIN tags t ON t.id = mt.tag_id
      ORDER BY t.name COLLATE NOCASE
    ''');
    final result = <String, List<String>>{};
    for (final row in rows) {
      final id = row['media_id'] as String;
      result.putIfAbsent(id, () => <String>[]).add(row['tag_name'] as String);
    }
    return result;
  }

  MediaItem _toMediaItem(Map<String, Object?> row, List<String> tags) {
    return MediaItem(
      id: row['id'] as String,
      relativePath: row['relative_path'] as String,
      type: _typeFromDb(row['type'] as String),
      date: DateTime.fromMillisecondsSinceEpoch(row['date'] as int),
      hash: row['hash'] as String,
      size: row['size'] as int,
      tags: tags,
      thumbnailPath: row['thumbnail_path'] as String?,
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
