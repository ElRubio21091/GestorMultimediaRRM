import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:gestor_multimedia_rrm/models/media_item.dart';
import 'package:gestor_multimedia_rrm/services/database.dart';

Future<void> _addImage(MediaDatabase db, String id) {
  return db.upsertMedia(
    hash: id,
    relativePath: '$id.img',
    type: MediaType.image,
    date: DateTime(2026, 1, 1),
    size: 10,
  );
}

Future<void> _addCharacters(
  MediaDatabase db,
  String mediaId,
  List<String> names,
) async {
  for (final name in names) {
    await db.addTagToMedia(mediaId, name, TagKind.character);
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late MediaDatabase db;

  setUp(() async {
    db = await MediaDatabase.open(path: inMemoryDatabasePath);
  });

  tearDown(() => db.close());

  test('multiple aparece con 2 personajes y se va al bajar a 1', () async {
    await _addImage(db, 'a');

    await db.addTagToMedia('a', 'ash', TagKind.character);
    expect(await db.loadMediaTags('a'), isNot(contains(multipleTag)));

    await db.addTagToMedia('a', 'misty', TagKind.character);
    expect(await db.loadMediaTags('a'), contains(multipleTag));

    await db.addTagToMedia('a', 'brock', TagKind.character);
    expect(await db.loadMediaTags('a'), contains(multipleTag));

    await db.removeTagFromMedia('a', 'brock');
    expect(await db.loadMediaTags('a'), contains(multipleTag));

    await db.removeTagFromMedia('a', 'misty');
    expect(await db.loadMediaTags('a'), isNot(contains(multipleTag)));
  });

  test('multiple es reservada y no se puede tocar a mano', () async {
    await _addImage(db, 'a');
    await _addCharacters(db, 'a', ['ash', 'misty']);
    expect(await db.loadMediaTags('a'), contains(multipleTag));

    // Intentos manuales: no hacen nada.
    await db.addTagToMedia('a', multipleTag, TagKind.normal);
    await db.removeTagFromMedia('a', multipleTag);
    expect(await db.removeTagFromMediaBatch(['a'], multipleTag), 0);
    await db.deleteTagGlobally(multipleTag);

    expect(await db.loadMediaTags('a'), contains(multipleTag));
    expect(await db.loadAllTags(), contains(multipleTag));
  });

  test('cambiar el tipo a personaje recalcula multiple', () async {
    await _addImage(db, 'a');
    await db.addTagToMedia('a', 'ash', TagKind.normal);
    await db.addTagToMedia('a', 'misty', TagKind.normal);
    expect(await db.loadMediaTags('a'), isNot(contains(multipleTag)));

    await db.setTagKind('ash', TagKind.character);
    expect(await db.loadMediaTags('a'), isNot(contains(multipleTag)));

    await db.setTagKind('misty', TagKind.character);
    expect(await db.loadMediaTags('a'), contains(multipleTag));

    await db.setTagKind('misty', TagKind.normal);
    expect(await db.loadMediaTags('a'), isNot(contains(multipleTag)));
  });

  test(
    'aplicar una regla rellena solo lo que falta en imágenes ya existentes',
    () async {
      await _addImage(db, 'a');
      await _addImage(db, 'b');
      await _addImage(db, 'c');
      await db.addTagToMedia('a', 'pokemon', TagKind.franchise);
      await db.addTagToMedia('b', 'pokemon', TagKind.franchise);
      await db.addTagToMedia('a', 'ash', TagKind.character);

      await db.saveTagRule('pokemon', const [
        TagEntry('ash', TagKind.character),
        TagEntry('misty', TagKind.character),
      ]);

      // a ya tenía «ash»; se añaden ash y misty a b, y misty a a.
      expect(await db.applyRuleToExisting('pokemon'), 3);

      expect(await db.loadMediaTags('a'), containsAll(['ash', 'misty']));
      expect(await db.loadMediaTags('b'), containsAll(['ash', 'misty']));
      expect(await db.loadMediaTags('c'), isNot(contains('ash')));
      expect(await db.loadMediaTags('a'), contains(multipleTag));
      expect(await db.loadMediaTags('b'), contains(multipleTag));

      // Es idempotente.
      expect(await db.applyRuleToExisting('pokemon'), 0);
    },
  );

  test('una regla con un solo personaje no añade multiple', () async {
    await _addImage(db, 'a');
    await db.addTagToMedia('a', 'fire', TagKind.franchise);
    await db.saveTagRule('fire', const [
      TagEntry('charmander', TagKind.character),
    ]);

    expect(await db.applyRuleToExisting('fire'), 1);
    expect(await db.loadMediaTags('a'), contains('charmander'));
    expect(await db.loadMediaTags('a'), isNot(contains(multipleTag)));
  });

  test('al reabrir la base se reparan las imágenes existentes', () async {
    final dir = await Directory.systemTemp.createTemp('multiple_repair_');
    final path = p.join(dir.path, 'prueba.db');
    MediaDatabase? opened;
    try {
      opened = await MediaDatabase.open(path: path);
      await _addImage(opened, 'a');
      await _addCharacters(opened, 'a', ['ash', 'misty']);
      expect(await opened.loadMediaTags('a'), contains(multipleTag));
      await opened.close();
      opened = null;

      // Simula una base antigua: quita la asociación automática directamente.
      final raw = await databaseFactory.openDatabase(path);
      final tagRows = await raw.query(
        'tags',
        columns: ['id'],
        where: 'name = ?',
        whereArgs: [multipleTag],
        limit: 1,
      );
      await raw.delete(
        'media_tags',
        where: 'tag_id = ?',
        whereArgs: [tagRows.first['id']],
      );
      await raw.close();

      opened = await MediaDatabase.open(path: path);
      expect(await opened.loadMediaTags('a'), contains(multipleTag));
    } finally {
      await opened?.close();
      await dir.delete(recursive: true);
    }
  });
}
