import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/comic.dart';
import '../models/media_item.dart';
import '../models/tag_rule.dart';

/// Qué conjunto de archivos se consulta: galería o papelera.
enum MediaTrashFilter { active, trashed }

/// Base de datos local de la app.
///
/// Tablas:
///  - media: un archivo importado (id = hash SHA-256 del contenido).
///  - tags: etiquetas creadas por el usuario, con tipo
///    (normal/franquicia/personaje/cómic).
///  - media_tags: relación N:M entre media y tags.
class MediaDatabase {
  MediaDatabase._(this._db);

  final Database _db;

  static const dbName = 'gestor_multimedia.db';
  // v2 añade tags.kind; v3 añade media.deleted_at; v4 añade tag_rules;
  // v5 añade comics y comic_pages.
  static const dbVersion = 5;

  /// Consulta común para listar cómics con su portada y páginas visibles.
  static const _comicSelect = '''
    SELECT c.id, c.uid, c.title, c.created_at, c.updated_at,
      (SELECT COUNT(*)
         FROM comic_pages cp
         JOIN media m ON m.id = cp.media_id
        WHERE cp.comic_id = c.id AND m.deleted_at IS NULL) AS page_count,
      (SELECT COALESCE(m.thumbnail_path, m.relative_path)
         FROM comic_pages cp
         JOIN media m ON m.id = cp.media_id
        WHERE cp.comic_id = c.id AND m.deleted_at IS NULL
        ORDER BY cp.position ASC LIMIT 1) AS cover_path
    FROM comics c
  ''';

  /// [path] permite abrir una base concreta en las pruebas (por ejemplo
  /// `inMemoryDatabasePath`). En la app siempre se usa la ruta por defecto.
  static Future<MediaDatabase> open({String? path}) async {
    final dbPath = path ?? p.join(await getDatabasesPath(), dbName);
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
        if (oldVersion < 5) {
          await _createComicTables(db);
        }
      },
    );
    final mediaDb = MediaDatabase._(db);
    // Reparación rápida de la etiqueta automática «multiple»: dos consultas
    // sobre los índices, también al actualizar desde una versión anterior.
    await db.transaction((txn) => mediaDb._refreshMultipleTag(txn));
    return mediaDb;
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
    await _createComicTables(db);
  }

  /// Cómics y sus páginas ordenadas. La relación apunta a `media`; no se
  /// duplican archivos. El índice sirve para leer y reordenar por posición.
  static Future<void> _createComicTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS comics (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        uid TEXT NOT NULL UNIQUE,
        title TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS comic_pages (
        comic_id INTEGER NOT NULL,
        media_id TEXT NOT NULL,
        position INTEGER NOT NULL,
        PRIMARY KEY (comic_id, media_id),
        FOREIGN KEY (comic_id) REFERENCES comics(id) ON DELETE CASCADE,
        FOREIGN KEY (media_id) REFERENCES media(id) ON DELETE CASCADE
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS comic_pages_order_idx '
      'ON comic_pages(comic_id, position)',
    );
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
  /// Por defecto las páginas de cómics se ocultan de la galería; se pueden
  /// incluir para el selector del cómic y para exportar la copia de seguridad.
  Future<List<MediaItem>> loadAll({
    MediaType? type,
    Set<MediaType>? types,
    DateTime? since,
    Set<String> includeTags = const <String>{},
    Set<String> excludeTags = const <String>{},
    MediaTrashFilter trash = MediaTrashFilter.active,
    bool includeComicPages = false,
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
    if (!includeComicPages) {
      conditions.add(
        'NOT EXISTS ('
        'SELECT 1 FROM comic_pages cp WHERE cp.media_id = media.id)',
      );
    }
    if (type != null) {
      conditions.add('type = ?');
      args.add(type.name);
    }
    if (types != null && types.isNotEmpty) {
      final marks = List.filled(types.length, '?').join(', ');
      conditions.add('type IN ($marks)');
      args.addAll(types.map((value) => value.name));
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
  /// Incluye las páginas de cómics: si no, no se podrían restaurar ni borrar.
  Future<List<MediaItem>> loadTrashed({int? limit}) => loadAll(
    trash: MediaTrashFilter.trashed,
    includeComicPages: true,
    limit: limit,
  );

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

  /// Etiquetas reales de un archivo, ordenadas. Se usa tras aplicar reglas
  /// automáticas para refrescar la hoja de etiquetas sin recargar todo.
  Future<List<String>> loadMediaTags(String mediaId) async {
    final map = await _loadTagsByMedia({mediaId});
    return map[mediaId] ?? const <String>[];
  }

  /// Cuenta cuántos de los archivos indicados llevan cada etiqueta. Sirve para
  /// la hoja de etiquetado de la selección múltiple: muestra lo que se puede
  /// quitar de todos de una vez.
  Future<Map<String, int>> tagCountsForMedia(Iterable<String> mediaIds) async {
    final ids = mediaIds.toList();
    if (ids.isEmpty) return <String, int>{};

    final counts = <String, int>{};
    for (final chunk in _chunks(ids)) {
      final marks = List.filled(chunk.length, '?').join(', ');
      final rows = await _db.rawQuery('''
        SELECT t.name AS tag_name, COUNT(*) AS total
        FROM media_tags mt
        JOIN tags t ON t.id = mt.tag_id
        WHERE mt.media_id IN ($marks)
        GROUP BY t.name COLLATE NOCASE
      ''', chunk);
      for (final row in rows) {
        final name = row['tag_name'] as String;
        counts[name] = (counts[name] ?? 0) + (row['total'] as int);
      }
    }
    counts.remove(comicTag);
    counts.remove(multipleTag);
    return counts;
  }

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
    if (name.isEmpty || isReservedTag(name)) return;

    await _db.transaction((txn) async {
      final tagId = await _ensureTagId(txn, name, kind);
      if (tagId == null) return;
      await txn.insert('media_tags', {
        'media_id': mediaId,
        'tag_id': tagId,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      // Añadir o quitar etiquetas de personaje cambia si la imagen lleva
      // «multiple». Se recalcula solo esta imagen: es una consulta indexada.
      await _refreshMultipleTag(txn, mediaIds: [mediaId]);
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
    final expanded = expandTagsWithRules(
      entries,
      rules,
    ).where((tag) => !isReservedTag(tag.name)).toList();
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
      await _refreshMultipleTag(txn, mediaIds: ids);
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

  /// Mantiene la etiqueta reservada «multiple»: la pone en las imágenes con
  /// dos o más etiquetas de tipo personaje y la quita del resto. Si se pasan
  /// [mediaIds] solo revisa esas imágenes; si no, recorre toda la base.
  Future<void> _refreshMultipleTag(
    DatabaseExecutor txn, {
    Iterable<String>? mediaIds,
  }) async {
    final tagId = await _ensureTagId(txn, multipleTag, TagKind.normal);
    if (tagId == null) return;
    // Por si una versión anterior la hubiera clasificado como personaje.
    await txn.update(
      'tags',
      {'kind': TagKind.normal.name},
      where: 'name = ?',
      whereArgs: [multipleTag],
    );

    final ids = mediaIds?.toList(growable: false);
    if (ids == null) {
      await txn.rawInsert(
        '''
        INSERT OR IGNORE INTO media_tags (media_id, tag_id)
        SELECT mt.media_id, ?
        FROM media_tags mt
        JOIN tags t ON t.id = mt.tag_id
        WHERE t.kind = 'character' AND t.name != ?
        GROUP BY mt.media_id
        HAVING COUNT(DISTINCT t.id) >= 2
      ''',
        [tagId, multipleTag],
      );
      await txn.rawDelete(
        '''
        DELETE FROM media_tags
        WHERE tag_id = ?
          AND media_id NOT IN (
            SELECT mt.media_id
            FROM media_tags mt
            JOIN tags t ON t.id = mt.tag_id
            WHERE t.kind = 'character' AND t.name != ?
            GROUP BY mt.media_id
            HAVING COUNT(DISTINCT t.id) >= 2
          )
      ''',
        [tagId, multipleTag],
      );
      return;
    }

    for (final chunk in _chunks(ids)) {
      final marks = List.filled(chunk.length, '?').join(', ');
      await txn.rawInsert(
        '''
        INSERT OR IGNORE INTO media_tags (media_id, tag_id)
        SELECT mt.media_id, ?
        FROM media_tags mt
        JOIN tags t ON t.id = mt.tag_id
        WHERE mt.media_id IN ($marks)
          AND t.kind = 'character' AND t.name != ?
        GROUP BY mt.media_id
        HAVING COUNT(DISTINCT t.id) >= 2
      ''',
        [tagId, ...chunk, multipleTag],
      );
      await txn.rawDelete(
        '''
        DELETE FROM media_tags
        WHERE tag_id = ?
          AND media_id IN ($marks)
          AND media_id NOT IN (
            SELECT mt.media_id
            FROM media_tags mt
            JOIN tags t ON t.id = mt.tag_id
            WHERE mt.media_id IN ($marks)
              AND t.kind = 'character' AND t.name != ?
            GROUP BY mt.media_id
            HAVING COUNT(DISTINCT t.id) >= 2
          )
      ''',
        [tagId, ...chunk, ...chunk, multipleTag],
      );
    }
  }

  /// Crea una etiqueta suelta desde el gestor, sin asociarla a ningún archivo.
  Future<void> createTag(String rawTag, TagKind kind) async {
    final name = _normalizeTag(rawTag);
    if (name.isEmpty || isReservedTag(name)) return;
    await _db.transaction((txn) => _ensureTagId(txn, name, kind));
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
    final effectiveKind = name == comicTag
        ? TagKind.comic
        : (name == multipleTag ? TagKind.normal : kind);
    await txn.insert('tags', {
      'name': name,
      'kind': effectiveKind.name,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    if (name == comicTag) {
      // La etiqueta reservada siempre conserva su tipo, aunque alguien la
      // hubiera cambiado antes de existir esta función.
      await txn.update(
        'tags',
        {'kind': TagKind.comic.name},
        where: 'name = ?',
        whereArgs: [name],
      );
    } else if (name == multipleTag) {
      // «multiple» es normal, no un personaje: así no se cuenta a sí misma.
      await txn.update(
        'tags',
        {'kind': TagKind.normal.name},
        where: 'name = ?',
        whereArgs: [name],
      );
    } else if (kind != TagKind.normal) {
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
    if (name.isEmpty || isReservedTag(name)) return;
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
      // Cambiar una etiqueta a (o desde) personaje puede cambiar «multiple»
      // en todas las imágenes que la llevan.
      await _refreshMultipleTag(txn);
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
    if (source.isEmpty || isReservedTag(source)) return;
    final unique = <String, TagEntry>{};
    for (final extra in extras) {
      final name = _normalizeTag(extra.name);
      if (name.isEmpty || name == source || isReservedTag(name)) continue;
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

  /// Aplica la regla de [rawSource] a las imágenes que ya llevan esa etiqueta.
  /// Solo añade los extras que falten (INSERT OR IGNORE) y devuelve cuántas
  /// asociaciones nuevas se crearon. Incluye papelera y páginas de cómic.
  Future<int> applyRuleToExisting(String rawSource) async {
    final source = _normalizeTag(rawSource);
    if (source.isEmpty || isReservedTag(source)) return 0;

    final rows = await _db.query(
      'tag_rules',
      columns: ['extras_json'],
      where: 'source_tag = ?',
      whereArgs: [source],
      limit: 1,
    );
    if (rows.isEmpty) return 0;
    final extras = _decodeExtras(rows.first['extras_json'] as String?)
        .where((extra) => extra.name != source && !isReservedTag(extra.name))
        .toList(growable: false);
    if (extras.isEmpty) return 0;

    var added = 0;
    await _db.transaction((txn) async {
      final sourceRows = await txn.query(
        'tags',
        columns: ['id'],
        where: 'name = ?',
        whereArgs: [source],
        limit: 1,
      );
      if (sourceRows.isEmpty) return;
      final sourceId = sourceRows.first['id'] as int;

      for (final extra in extras) {
        final tagId = await _ensureTagId(txn, extra.name, extra.kind);
        if (tagId == null) continue;
        await txn.rawInsert(
          '''
          INSERT OR IGNORE INTO media_tags (media_id, tag_id)
          SELECT mt.media_id, ?
          FROM media_tags mt
          WHERE mt.tag_id = ?
        ''',
          [tagId, sourceId],
        );
        final changedRows = await txn.rawQuery('SELECT changes() AS total');
        added += (changedRows.first['total'] as int?) ?? 0;
      }

      // Los extras pueden incluir personajes: recalcula «multiple» una vez.
      await _refreshMultipleTag(txn);
    });
    return added;
  }

  /// Borra la etiqueta del catálogo y de todas las imágenes (CASCADE),
  /// y limpia cualquier regla donde apareciera como origen o como extra.
  Future<void> deleteTagGlobally(String rawTag) async {
    final name = _normalizeTag(rawTag);
    if (name.isEmpty || isReservedTag(name)) return;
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
      // Si era un personaje, las imágenes afectadas pueden dejar de llevar
      // «multiple».
      await _refreshMultipleTag(txn);
    });
  }

  // ---------- Cómics ----------

  /// Lista de cómics, del más reciente al más antiguo. La portada es la
  /// primera página visible; si no hay páginas visibles, queda en null.
  Future<List<Comic>> loadComics() async {
    final rows = await _db.rawQuery(
      '$_comicSelect ORDER BY c.updated_at DESC, c.id DESC',
    );
    return rows.map(_toComic).toList(growable: false);
  }

  /// Un cómic concreto, o null si ya no existe.
  Future<Comic?> loadComic(int comicId) async {
    final rows = await _db.rawQuery('$_comicSelect WHERE c.id = ? LIMIT 1', [
      comicId,
    ]);
    return rows.isEmpty ? null : _toComic(rows.first);
  }

  /// Crea un cómic vacío y devuelve su id. El uid se puede fijar al restaurar
  /// una copia; en altas normales se genera solo.
  Future<int> createComic(
    String title, {
    String? uid,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) async {
    final now = DateTime.now();
    final cleanTitle = title.trim().isEmpty ? 'Cómic' : title.trim();
    return _db.insert('comics', {
      'uid': uid ?? newComicUid(),
      'title': cleanTitle,
      'created_at': (createdAt ?? now).millisecondsSinceEpoch,
      'updated_at': (updatedAt ?? now).millisecondsSinceEpoch,
    });
  }

  Future<void> renameComic(int comicId, String title) async {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) return;
    await _db.update(
      'comics',
      {
        'title': cleanTitle,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [comicId],
    );
  }

  /// Páginas ordenadas del cómic. Por defecto incluye también las que están
  /// en la papelera para no perder su posición; el lector puede filtrarlas.
  Future<List<MediaItem>> loadComicPages(
    int comicId, {
    bool includeTrashed = true,
  }) async {
    final conditions = <String>['cp.comic_id = ?'];
    final args = <Object?>[comicId];
    if (!includeTrashed) {
      conditions.add('media.deleted_at IS NULL');
    }
    final rows = await _db.rawQuery('''
      SELECT media.*
      FROM comic_pages cp
      JOIN media ON media.id = cp.media_id
      WHERE ${conditions.join(' AND ')}
      ORDER BY cp.position ASC, cp.media_id ASC
    ''', args);

    final ids = rows.map((row) => row['id'] as String).toSet();
    final tagsByMedia = await _loadTagsByMedia(ids);
    final kindsByTag = await _loadTagKinds();
    return rows
        .map(
          (row) => _toMediaItem(
            row,
            tagsByMedia[row['id']] ?? const <String>[],
            kindsByTag,
          ),
        )
        .toList();
  }

  /// Añade imágenes al final del cómic, sin repetir las que ya están.
  /// Devuelve cuántas se han añadido de verdad.
  Future<int> addPagesToComic(int comicId, Iterable<String> mediaIds) async {
    final ids = mediaIds.toList();
    if (ids.isEmpty) return 0;

    var added = 0;
    await _db.transaction((txn) async {
      final maxRows = await txn.rawQuery(
        'SELECT COALESCE(MAX(position), -1) AS max_pos '
        'FROM comic_pages WHERE comic_id = ?',
        [comicId],
      );
      var position = ((maxRows.first['max_pos'] as int?) ?? -1) + 1;

      for (final mediaId in ids) {
        final existing = await txn.query(
          'comic_pages',
          columns: ['media_id'],
          where: 'comic_id = ? AND media_id = ?',
          whereArgs: [comicId, mediaId],
          limit: 1,
        );
        if (existing.isNotEmpty) continue;

        final mediaRows = await txn.query(
          'media',
          columns: ['id'],
          where: 'id = ?',
          whereArgs: [mediaId],
          limit: 1,
        );
        if (mediaRows.isEmpty) continue;

        await txn.insert('comic_pages', {
          'comic_id': comicId,
          'media_id': mediaId,
          'position': position,
        });
        await _attachComicTag(txn, mediaId);
        position++;
        added++;
      }

      if (added > 0) await _touchComic(txn, comicId);
    });
    return added;
  }

  /// Quita una página del cómic, renumera las restantes y retira la etiqueta
  /// reservada si esa imagen ya no pertenece a ningún otro cómic.
  Future<void> removePageFromComic(int comicId, String mediaId) async {
    await _db.transaction((txn) async {
      final removed = await txn.delete(
        'comic_pages',
        where: 'comic_id = ? AND media_id = ?',
        whereArgs: [comicId, mediaId],
      );
      if (removed == 0) return;

      await _removeComicTagIfOrphan(txn, mediaId);

      final rows = await txn.query(
        'comic_pages',
        columns: ['media_id'],
        where: 'comic_id = ?',
        whereArgs: [comicId],
        orderBy: 'position ASC, media_id ASC',
      );
      for (var i = 0; i < rows.length; i++) {
        await txn.update(
          'comic_pages',
          {'position': i},
          where: 'comic_id = ? AND media_id = ?',
          whereArgs: [comicId, rows[i]['media_id']],
        );
      }
      await _touchComic(txn, comicId);
    });
  }

  /// Guarda un orden nuevo. La lista debe contener exactamente las mismas
  /// páginas que el cómic; si no, se rechaza para no corromper el orden.
  Future<void> reorderComicPages(
    int comicId,
    List<String> orderedMediaIds,
  ) async {
    await _db.transaction((txn) async {
      final rows = await txn.query(
        'comic_pages',
        columns: ['media_id'],
        where: 'comic_id = ?',
        whereArgs: [comicId],
        orderBy: 'position ASC, media_id ASC',
      );
      final current = rows.map((row) => row['media_id'] as String).toSet();
      final wanted = orderedMediaIds.toSet();
      if (current.length != wanted.length ||
          orderedMediaIds.length != wanted.length ||
          !current.containsAll(wanted)) {
        throw ArgumentError(
          'El nuevo orden no coincide con las páginas del cómic.',
        );
      }

      for (var i = 0; i < orderedMediaIds.length; i++) {
        await txn.update(
          'comic_pages',
          {'position': i},
          where: 'comic_id = ? AND media_id = ?',
          whereArgs: [comicId, orderedMediaIds[i]],
        );
      }
      await _touchComic(txn, comicId);
    });
  }

  /// Borra el cómic y sus relaciones. Las imágenes NO se borran: vuelven a la
  /// galería y pierden la etiqueta reservada si no están en otro cómic.
  Future<void> deleteComic(int comicId) async {
    await _db.transaction((txn) async {
      final rows = await txn.query(
        'comic_pages',
        columns: ['media_id'],
        where: 'comic_id = ?',
        whereArgs: [comicId],
      );
      final mediaIds = rows.map((row) => row['media_id'] as String).toSet();

      // ON DELETE CASCADE elimina comic_pages al borrar el cómic.
      await txn.delete('comics', where: 'id = ?', whereArgs: [comicId]);
      for (final mediaId in mediaIds) {
        await _removeComicTagIfOrphan(txn, mediaId);
      }
    });
  }

  /// Cómics a los que pertenece una imagen. Sirve para marcarla como
  /// «En otro cómic» en el selector y para decidir si se quita la etiqueta.
  Future<List<int>> comicIdsForMedia(String mediaId) async {
    final rows = await _db.query(
      'comic_pages',
      columns: ['comic_id'],
      where: 'media_id = ?',
      whereArgs: [mediaId],
      orderBy: 'comic_id ASC',
    );
    return rows.map((row) => row['comic_id'] as int).toList(growable: false);
  }

  Future<bool> comicUidExists(String uid) async {
    final rows = await _db.query(
      'comics',
      columns: ['id'],
      where: 'uid = ?',
      whereArgs: [uid],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<bool> mediaExists(String mediaId) async {
    final rows = await _db.query(
      'media',
      columns: ['id'],
      where: 'id = ?',
      whereArgs: [mediaId],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  /// Restaura un cómic de una copia de seguridad. Si el uid ya existe, no se
  /// duplica. Las páginas que falten se omiten y se devuelve cuántas entraron.
  Future<int> restoreComic({
    required String uid,
    required String title,
    required DateTime createdAt,
    required DateTime updatedAt,
    required List<String> mediaIds,
  }) async {
    if (await comicUidExists(uid)) return 0;
    final cleanTitle = title.trim().isEmpty ? 'Cómic' : title.trim();
    var added = 0;

    await _db.transaction((txn) async {
      final comicId = await txn.insert('comics', {
        'uid': uid,
        'title': cleanTitle,
        'created_at': createdAt.millisecondsSinceEpoch,
        'updated_at': updatedAt.millisecondsSinceEpoch,
      });

      var position = 0;
      for (final mediaId in mediaIds) {
        final mediaRows = await txn.query(
          'media',
          columns: ['id'],
          where: 'id = ?',
          whereArgs: [mediaId],
          limit: 1,
        );
        if (mediaRows.isEmpty) continue;

        final existing = await txn.query(
          'comic_pages',
          columns: ['media_id'],
          where: 'comic_id = ? AND media_id = ?',
          whereArgs: [comicId, mediaId],
          limit: 1,
        );
        if (existing.isNotEmpty) continue;

        await txn.insert('comic_pages', {
          'comic_id': comicId,
          'media_id': mediaId,
          'position': position,
        });
        await _attachComicTag(txn, mediaId);
        position++;
        added++;
      }
    });
    return added;
  }

  Future<void> _touchComic(DatabaseExecutor txn, int comicId) => txn.update(
    'comics',
    {'updated_at': DateTime.now().millisecondsSinceEpoch},
    where: 'id = ?',
    whereArgs: [comicId],
  );

  /// Crea/actualiza la etiqueta reservada y la asocia a la imagen.
  Future<void> _attachComicTag(DatabaseExecutor txn, String mediaId) async {
    final tagId = await _ensureTagId(txn, comicTag, TagKind.comic);
    if (tagId == null) return;
    await txn.insert('media_tags', {
      'media_id': mediaId,
      'tag_id': tagId,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  /// Quita `comic` de la imagen solo si ya no pertenece a ningún cómic.
  Future<void> _removeComicTagIfOrphan(
    DatabaseExecutor txn,
    String mediaId,
  ) async {
    final others = await txn.query(
      'comic_pages',
      columns: ['comic_id'],
      where: 'media_id = ?',
      whereArgs: [mediaId],
      limit: 1,
    );
    if (others.isNotEmpty) return;

    final rows = await txn.query(
      'tags',
      columns: ['id'],
      where: 'name = ?',
      whereArgs: [comicTag],
      limit: 1,
    );
    if (rows.isEmpty) return;
    await txn.delete(
      'media_tags',
      where: 'media_id = ? AND tag_id = ?',
      whereArgs: [mediaId, rows.first['id'] as int],
    );
  }

  Comic _toComic(Map<String, Object?> row) {
    return Comic(
      id: row['id'] as int,
      uid: row['uid'] as String,
      title: row['title'] as String,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at'] as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updated_at'] as int),
      pageCount: (row['page_count'] as int?) ?? 0,
      coverPath: row['cover_path'] as String?,
    );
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
        AND NOT EXISTS (
          SELECT 1 FROM comic_pages cp WHERE cp.media_id = mf.media_id
        )
      ORDER BY character_tag.name COLLATE NOCASE
    ''',
      [franchise],
    );
    return rows.map((row) => row['name'] as String).toList(growable: false);
  }

  /// Quita la asociación, pero conserva la etiqueta en la tabla tags.
  Future<void> removeTagFromMedia(String mediaId, String rawTag) async {
    final name = _normalizeTag(rawTag);
    if (name.isEmpty || isReservedTag(name)) return;
    final rows = await _db.query(
      'tags',
      columns: ['id'],
      where: 'name = ?',
      whereArgs: [name],
      limit: 1,
    );
    if (rows.isEmpty) return;
    final tagId = rows.first['id'] as int;
    await _db.transaction((txn) async {
      await txn.delete(
        'media_tags',
        where: 'media_id = ? AND tag_id = ?',
        whereArgs: [mediaId, tagId],
      );
      await _refreshMultipleTag(txn, mediaIds: [mediaId]);
    });
  }

  /// Quita una etiqueta de varios archivos a la vez. Devuelve cuántas
  /// asociaciones se borraron. Las etiquetas reservadas no se pueden tocar.
  Future<int> removeTagFromMediaBatch(
    Iterable<String> mediaIds,
    String rawTag,
  ) async {
    final name = _normalizeTag(rawTag);
    if (name.isEmpty || isReservedTag(name)) return 0;
    final ids = mediaIds.toList();
    if (ids.isEmpty) return 0;

    final rows = await _db.query(
      'tags',
      columns: ['id'],
      where: 'name = ?',
      whereArgs: [name],
      limit: 1,
    );
    if (rows.isEmpty) return 0;
    final tagId = rows.first['id'] as int;

    return _db.transaction((txn) async {
      var removed = 0;
      for (final chunk in _chunks(ids)) {
        final marks = List.filled(chunk.length, '?').join(', ');
        removed += await txn.delete(
          'media_tags',
          where: 'tag_id = ? AND media_id IN ($marks)',
          whereArgs: [tagId, ...chunk],
        );
      }
      await _refreshMultipleTag(txn, mediaIds: ids);
      return removed;
    });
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
