import 'package:flutter_test/flutter_test.dart';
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

  test('cuenta etiquetas de varios archivos y las quita en lote', () async {
    await _addImage(db, 'a');
    await _addImage(db, 'b');
    await _addImage(db, 'c');
    await db.addTagsToMediaBatch(
      ['a', 'b', 'c'],
      [TagEntry('pokemon', TagKind.franchise)],
    );
    await db.addTagsToMediaBatch(
      ['a', 'b'],
      [TagEntry('ash', TagKind.character)],
    );

    final counts = await db.tagCountsForMedia(['a', 'b', 'c']);
    expect(counts['pokemon'], 3);
    expect(counts['ash'], 2);

    expect(await db.removeTagFromMediaBatch(['a', 'b', 'c'], 'Pokemon'), 3);
    expect(await db.loadMediaTags('c'), isNot(contains('pokemon')));
    expect(
      await db.tagCountsForMedia(['a', 'b', 'c']),
      isNot(contains('pokemon')),
    );

    // Quitar una etiqueta que no existe no falla y devuelve 0.
    expect(await db.removeTagFromMediaBatch(['a'], 'Nada'), 0);
  });

  test('quitar en lote no toca la etiqueta reservada', () async {
    await _addImage(db, 'a');
    final comicId = await db.createComic('Prueba');
    await db.addPagesToComic(comicId, ['a']);

    expect(await db.removeTagFromMediaBatch(['a'], comicTag), 0);
    expect(await db.loadMediaTags('a'), contains(comicTag));
  });
}
