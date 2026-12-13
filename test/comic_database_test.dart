import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:gestor_multimedia_rrm/models/media_item.dart';
import 'package:gestor_multimedia_rrm/services/database.dart';

/// Inserta una imagen mínima para poder relacionarla con un cómic.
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

  test('añadir páginas no repite y respeta el orden', () async {
    await _addImage(db, 'a');
    await _addImage(db, 'b');
    await _addImage(db, 'c');
    final comicId = await db.createComic('Prueba');

    expect(await db.addPagesToComic(comicId, ['a', 'b', 'a']), 2);
    expect(await db.addPagesToComic(comicId, ['c']), 1);

    final pages = await db.loadComicPages(comicId);
    expect(pages.map((page) => page.id), ['a', 'b', 'c']);
  });

  test('la etiqueta comic solo se quita al salir del último cómic', () async {
    await _addImage(db, 'a');
    final first = await db.createComic('Primero');
    final second = await db.createComic('Segundo');
    await db.addPagesToComic(first, ['a']);
    await db.addPagesToComic(second, ['a']);

    expect(await db.loadMediaTags('a'), contains(comicTag));

    await db.removePageFromComic(first, 'a');
    expect(await db.loadMediaTags('a'), contains(comicTag));

    await db.removePageFromComic(second, 'a');
    expect(await db.loadMediaTags('a'), isNot(contains(comicTag)));
  });

  test('quitar una página la devuelve a la galería', () async {
    await _addImage(db, 'a');
    final comicId = await db.createComic('Prueba');
    await db.addPagesToComic(comicId, ['a']);

    expect((await db.loadAll()).map((item) => item.id), isNot(contains('a')));

    await db.removePageFromComic(comicId, 'a');
    expect((await db.loadAll()).map((item) => item.id), contains('a'));
  });

  test('borrar el cómic devuelve sus imágenes sin borrarlas', () async {
    await _addImage(db, 'a');
    await _addImage(db, 'b');
    final comicId = await db.createComic('Prueba');
    await db.addPagesToComic(comicId, ['a', 'b']);

    await db.deleteComic(comicId);

    final visible = (await db.loadAll()).map((item) => item.id).toList();
    expect(visible, containsAll(['a', 'b']));
    expect(await db.loadComics(), isEmpty);
    expect(await db.loadMediaTags('a'), isNot(contains(comicTag)));
    expect(await db.loadMediaTags('b'), isNot(contains(comicTag)));
  });

  test('la galería oculta las páginas salvo para cómics y copias', () async {
    await _addImage(db, 'suelta');
    await _addImage(db, 'pagina');
    final comicId = await db.createComic('Prueba');
    await db.addPagesToComic(comicId, ['pagina']);

    final normal = (await db.loadAll()).map((item) => item.id).toList();
    expect(normal, ['suelta']);

    final conPaginas = (await db.loadAll(includeComicPages: true))
        .map((item) => item.id)
        .toList();
    expect(conPaginas, containsAll(['suelta', 'pagina']));
  });

  test('restaurar el mismo uid no duplica el cómic', () async {
    await _addImage(db, 'a');
    final created = await db.createComic('Original');
    await db.addPagesToComic(created, ['a']);

    final restored = await db.restoreComic(
      uid: 'uid-fijo',
      title: 'Restaurado',
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
      mediaIds: ['a'],
    );
    final repeated = await db.restoreComic(
      uid: 'uid-fijo',
      title: 'Restaurado otra vez',
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
      mediaIds: ['a'],
    );

    expect(restored, 1);
    expect(repeated, 0);
    // El original y una sola copia restaurada.
    expect(await db.loadComics(), hasLength(2));
  });
}
