import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/media_item.dart';
import '../models/tag_rule.dart';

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
  // v2 añade tags.kind; v3 añade media.deleted_at; v4 añade tag_rules.
  static const dbVersion = 4;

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
        if (oldVersion < 4) {
          await _createTagRulesTable(db);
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
    await _createTagRulesTable(db);
  }

  /// Reglas «al añadir X, añadir también Y y Z». Se guarda el origen ya
  /// normalizado y los extras como JSON de TagEntry.
  static Future<void> _createTagRulesTable(Database db) => db.execute('''
    CREATE TABLE IF NOT EXISTS tag_rules (
      source_tag TEXT PRIMARY KEY,
      extras_json TEXT NOT NULL DEFAULT '[]'
    )
  ''');

  /// Solo para decidir si hace falta el escaneo único de migración.
  Future<bool> hasAnyMedia() async {
    final rows = await _db.query('media', columns: ['id'], limit: 1);
    return rows.isNotEmpty;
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
        // Crecible: la galería añade aquí la página siguiente con addAll().
        .toList();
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
      final tagId = await _ensureTagId(txn, name, kind);
      if (tagId == null) return;
      await txn.insert('media_tags', {
        'media_id': mediaId,
        'tag_id': tagId,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    });
  }

  /// Añade varias etiquetas ya elegidas (cada una con su tipo) a varios
  /// archivos en una sola transacción. Cada etiqueta dispara su regla una vez;
  /// los extras no vuelven a disparar reglas. `untagged` ya NO se quita aquí:
  /// es la marca de «Pendientes» y se retira solo con [clearUntagged].
  Future<void> addTagsToMediaBatch(
    Iterable<String> mediaIds,
    Iterable<TagEntry> entries,
  ) async {
    final ids = mediaIds.toList();
    if (ids.isEmpty || entries.isEmpty) return;

    final ruleRows = await _db.query(
      'tag_rules',
      columns: ['source_tag', 'extras_json'],
    );
    final rules = <String, TagRule>{
      for (final row in ruleRows)
        row['source_tag'] as String: TagRule(
          row['source_tag'] as String,
          _decodeExtras(row['extras_json'] as String?),
        ),
    };
    final expanded = expandTagsWithRules(entries, rules);
    if (expanded.isEmpty) return;

    await _db.transaction((txn) async {
      final tagIds = <int>[];
      for (final tag in expanded) {
        final id = await _ensureTagId(txn, tag.name, tag.kind);
        if (id != null) tagIds.add(id);
      }
      if (tagIds.isEmpty) return;

      for (final mediaId in ids) {
        for (final tagId in tagIds) {
          await txn.insert('media_tags', {
            'media_id': mediaId,
            'tag_id': tagId,
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
      }
    });
  }

  /// Quita la marca «Pendientes» solo a los archivos seleccionados que ya
  /// tienen al menos una etiqueta real. Devuelve cuántos cambiaron.
  /// Los que siguen sin etiquetas se dejan para no perderlos de la lista.
  Future<int> clearUntagged(Iterable<String> mediaIds) async {
    final ids = mediaIds.toList();
    if (ids.isEmpty) return 0;

    final rows = await _db.query(
      'tags',
      columns: ['id'],
      where: 'name = ?',
      whereArgs: [untaggedTag],
      limit: 1,
    );
    if (rows.isEmpty) return 0;
    final untaggedId = rows.first['id'] as int;

    var changed = 0;
    await _db.transaction((txn) async {
      for (final mediaId in ids) {
        final realTag = await txn.query(
          'media_tags',
          columns: ['tag_id'],
          where: 'media_id = ? AND tag_id != ?',
          whereArgs: [mediaId, untaggedId],
          limit: 1,
        );
        if (realTag.isEmpty) continue;
        changed += await txn.delete(
          'media_tags',
          where: 'media_id = ? AND tag_id = ?',
          whereArgs: [mediaId, untaggedId],
        );
      }
    });
    return changed;
  }

  /// Crea una etiqueta suelta desde el gestor, sin asociarla a ningún archivo.
  Future<void> createTag(String rawTag, TagKind kind) async {
    await _db.transaction((txn) => _ensureTagId(txn, rawTag, kind));
  }

  /// Devuelve el id de la etiqueta, creándola o promoviéndola si hace falta.
  /// Nunca degrada una etiqueta ya clasificada.
  Future<int?> _ensureTagId(
    DatabaseExecutor txn,
    String rawTag,
    TagKind kind,
  ) async {
    final name = _normalizeTag(rawTag);
    if (name.isEmpty) return null;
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
    return rows.isEmpty ? null : rows.first['id'] as int;
  }

  /// Cambia el tipo de una etiqueta existente (normal/franquicia/personaje)
  /// y mantiene coherentes las copias que aparecen en las reglas.
  Future<void> setTagKind(String rawTag, TagKind kind) async {
    final name = _normalizeTag(rawTag);
    if (name.isEmpty) return;
    await _db.transaction((txn) async {
      await txn.update(
        'tags',
        {'kind': kind.name},
        where: 'name = ?',
        whereArgs: [name],
      );
      final rows = await txn.query(
        'tag_rules',
        columns: ['source_tag', 'extras_json'],
      );
      for (final row in rows) {
        final extras = _decodeExtras(row['extras_json'] as String?);
        var changed = false;
        final updated = <TagEntry>[];
        for (final extra in extras) {
          if (extra.name == name && extra.kind != kind) {
            updated.add(TagEntry(extra.name, kind));
            changed = true;
          } else {
            updated.add(extra);
          }
        }
        if (!changed) continue;
        await txn.update(
          'tag_rules',
          {'extras_json': _encodeExtras(updated)},
          where: 'source_tag = ?',
          whereArgs: [row['source_tag']],
        );
      }
    });
  }

  /// Catálogo completo para Ajustes → Etiquetas, con búsqueda y por bloques.
  Future<List<TagCatalogEntry>> loadTagCatalog({
    String query = '',
    int limit = 100,
    int offset = 0,
  }) async {
    final q = query.trim().toLowerCase();
    final where = q.isEmpty ? '' : 'WHERE t.name LIKE ?';
    final args = <Object?>[if (q.isNotEmpty) '%$q%', limit, offset];
    final rows = await _db.rawQuery('''
      SELECT t.name AS name, t.kind AS kind,
        (SELECT COUNT(*) FROM media_tags mt WHERE mt.tag_id = t.id) AS use_count
      FROM tags t
      $where
      ORDER BY t.name COLLATE NOCASE
      LIMIT ? OFFSET ?
    ''', args);
    return rows
        .map(
          (row) => TagCatalogEntry(
            row['name'] as String,
            _kindFromDb(row['kind'] as String?),
            (row['use_count'] as int?) ?? 0,
          ),
        )
        // Crecible: el gestor añade más resultados con addAll().
        .toList();
  }

  /// Todas las reglas guardadas.
  Future<List<TagRule>> loadRules() async {
    final rows = await _db.query(
      'tag_rules',
      columns: ['source_tag', 'extras_json'],
      orderBy: 'source_tag COLLATE NOCASE',
    );
    return rows
        .map(
          (row) => TagRule(
            row['source_tag'] as String,
            _decodeExtras(row['extras_json'] as String?),
          ),
        )
        .toList(growable: false);
  }

  /// Regla de una etiqueta concreta (o null si no tiene).
  Future<TagRule?> ruleFor(String rawTag) async {
    final name = _normalizeTag(rawTag);
    if (name.isEmpty) return null;
    final rows = await _db.query(
      'tag_rules',
      columns: ['extras_json'],
      where: 'source_tag = ?',
      whereArgs: [name],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return TagRule(name, _decodeExtras(rows.first['extras_json'] as String?));
  }

  /// Guarda (o sustituye) la regla de una etiqueta. Si se queda sin extras,
  /// se elimina la regla. Los extras también entran en el catálogo para que
  /// se pueda ver y cambiar su tipo antes de usarla.
  Future<void> saveTagRule(String rawSource, List<TagEntry> extras) async {
    final source = _normalizeTag(rawSource);
    if (source.isEmpty) return;
    final unique = <String, TagEntry>{};
    for (final extra in extras) {
      final name = _normalizeTag(extra.name);
      if (name.isEmpty || name == source) continue;
      unique[name] = TagEntry(name, extra.kind);
    }
    await _db.transaction((txn) async {
      await _ensureTagId(txn, source, TagKind.normal);
      final clean = <TagEntry>[];
      for (final extra in unique.values) {
        final name = _normalizeTag(extra.name);
        if (await _ensureTagId(txn, name, extra.kind) == null) continue;
        // Si ya existía con otro tipo, gana el tipo real del catálogo: evita
        // que la regla diga «normal» mientras la etiqueta es franquicia.
        final rows = await txn.query(
          'tags',
          columns: ['kind'],
          where: 'name = ?',
          whereArgs: [name],
          limit: 1,
        );
        clean.add(TagEntry(name, _kindFromDb(rows.first['kind'] as String?)));
      }
      if (clean.isEmpty) {
        await txn.delete(
          'tag_rules',
          where: 'source_tag = ?',
          whereArgs: [source],
        );
        return;
      }
      await txn.insert('tag_rules', {
        'source_tag': source,
        'extras_json': _encodeExtras(clean),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<void> removeTagRule(String rawTag) => _db.delete(
    'tag_rules',
    where: 'source_tag = ?',
    whereArgs: [_normalizeTag(rawTag)],
  );

  /// Borra la etiqueta del catálogo y de todas las imágenes (CASCADE),
  /// y limpia cualquier regla donde apareciera como origen o como extra.
  Future<void> deleteTagGlobally(String rawTag) async {
    final name = _normalizeTag(rawTag);
    if (name.isEmpty) return;
    await _db.transaction((txn) async {
      await txn.delete('tags', where: 'name = ?', whereArgs: [name]);
      await txn.delete('tag_rules', where: 'source_tag = ?', whereArgs: [name]);
      final rows = await txn.query(
        'tag_rules',
        columns: ['source_tag', 'extras_json'],
      );
      for (final row in rows) {
        final extras = _decodeExtras(row['extras_json'] as String?);
        final remaining = extras.where((e) => e.name != name).toList();
        if (remaining.length == extras.length) continue;
        if (remaining.isEmpty) {
          await txn.delete(
            'tag_rules',
            where: 'source_tag = ?',
            whereArgs: [row['source_tag']],
          );
        } else {
          await txn.update(
            'tag_rules',
            {'extras_json': _encodeExtras(remaining)},
            where: 'source_tag = ?',
            whereArgs: [row['source_tag']],
          );
        }
      }
    });
  }

  List<TagEntry> _decodeExtras(String? raw) {
    if (raw == null || raw.isEmpty) return const <TagEntry>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const <TagEntry>[];
      return decoded
          .map(TagEntry.fromJson)
          .where((entry) => entry.name.isNotEmpty)
          .toList();
    } catch (_) {
      return const <TagEntry>[];
    }
  }

  String _encodeExtras(List<TagEntry> extras) =>
      jsonEncode([for (final extra in extras) extra.toJson()]);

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

  TagKind _kindFromDb(String? name) {
    for (final kind in TagKind.values) {
      if (kind.name == name) return kind;
    }
    return TagKind.normal;
  }

  String _normalizeTag(String raw) => raw.trim().toLowerCase();
}
