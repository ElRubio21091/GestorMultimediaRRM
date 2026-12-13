import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:photo_manager/photo_manager.dart';

import '../models/comic.dart';
import '../models/media_item.dart';
import '../models/tag_rule.dart';
import 'database.dart';
import 'thumbnail_service.dart';

/// Resultado de importar un archivo.
class ImportResult {
  final String assetId; // id del original en la galería del sistema
  final bool success;
  final bool duplicate; // true si ya lo teníamos guardado
  final String? error;

  /// Hash con el que se guardó en `media`. Permite añadir la imagen a un
  /// cómic justo después de importarla. Es null si la importación falló.
  final String? hash;

  const ImportResult._(
    this.assetId,
    this.success,
    this.duplicate,
    this.error,
    this.hash,
  );

  factory ImportResult.ok(
    String assetId, {
    required bool duplicate,
    required String hash,
  }) => ImportResult._(assetId, true, duplicate, null, hash);

  factory ImportResult.failure(String assetId, String error) =>
      ImportResult._(assetId, false, false, error, null);
}

/// Gestiona la carpeta privada de la app y su base de datos.
/// Todo vive en `<documentos de la app>/media/`, invisible para la galería.
class MediaStorage {
  MediaStorage._(this._docsDir, this._db);

  final Directory _docsDir;
  final MediaDatabase _db;
  static const mediaFolder = 'media';

  static Future<MediaStorage> open() async {
    final docs = await getApplicationDocumentsDirectory();
    final mediaDir = Directory(p.join(docs.path, mediaFolder));
    await mediaDir.create(recursive: true);
    await Directory(p.join(mediaDir.path, ThumbnailService.thumbsFolder))
        .create(recursive: true);

    final db = await MediaDatabase.open();
    final storage = MediaStorage._(docs, db);

    // El escaneo completo (hash de TODOS los archivos, vídeos incluidos) solo
    // se hace una vez, para migrar instalaciones antiguas. Hacerlo en cada
    // arranque retrasa mucho la apertura cuando hay bastantes archivos.
    await storage._syncOnceOnFirstRun();
    return storage;
  }

  /// Registra los archivos existentes solo en una instalación antigua con
  /// archivos en disco pero BD vacía. Si la BD ya tiene datos, marcamos y
  /// listo: así la primera apertura tras actualizar tampoco se retrasa.
  /// El marcador vive fuera de `media/`, así que nunca se escanea.
  Future<void> _syncOnceOnFirstRun() async {
    final marker = File(p.join(_docsDir.path, '.library_synced'));
    if (await marker.exists()) return;
    if (!await _db.hasAnyMedia()) await syncFilesystem();
    await marker.writeAsString('v5\n');
  }

  /// Carpeta privada de la app (la usan también las copias de seguridad).
  String get documentsPath => _docsDir.path;

  /// Convierte una ruta relativa guardada en la BD en el archivo real.
  File resolve(String relativePath) =>
      File(p.join(_docsDir.path, relativePath));

  /// Registra un archivo restaurado de una copia, con sus etiquetas.
  Future<void> restoreMedia({
    required String hash,
    required String relativePath,
    required MediaType type,
    required DateTime date,
    required int size,
    String? thumbnailPath,
    List<TagEntry> tags = const <TagEntry>[],
    DateTime? deletedAt,
  }) async {
    await _db.upsertMedia(
      hash: hash,
      relativePath: relativePath,
      type: type,
      date: date,
      size: size,
      thumbnailPath: thumbnailPath,
      deletedAt: deletedAt,
      setDeletedAt: true,
    );
    for (final tag in tags) {
      await _db.addTagToMedia(hash, tag.name, tag.kind);
    }
  }

  /// Registra en la BD los archivos que ya estaban en la carpeta privada.
  /// Devuelve cuántos se han registrado (o actualizado).
  Future<int> syncFilesystem() async {
    final dir = Directory(p.join(_docsDir.path, mediaFolder));
    var registered = 0;

    await for (final entity in dir.list()) {
      if (entity is! File) continue;
      var name = p.basename(entity.path);
      if (name.endsWith('.part')) continue; // copia a medias

      final hash = await _hashFile(entity);
      final extension = p.extension(name);
      var file = entity;

      // Por cómo importamos, el nombre ya debería ser <hash><ext>. Si no lo
      // es (versiones anteriores o copias manipuladas), lo corregimos.
      final expectedName = '$hash$extension';
      if (name != expectedName) {
        final expected = File(p.join(dir.path, expectedName));
        if (await expected.exists()) {
          await entity.delete(); // mismo contenido, nos quedamos con el bueno
          continue;
        }
        await entity.rename(expected.path);
        file = expected;
        name = expectedName;
      }

      final type = mediaTypeFromPath(name);
      final thumbnailPath = await ThumbnailService.ensureFor(
        source: file,
        hash: hash,
        type: type,
        mediaDir: dir,
      );

      await _db.upsertMedia(
        hash: hash,
        relativePath: '$mediaFolder/$name',
        type: type,
        date: await file.lastModified(),
        size: await file.length(),
        thumbnailPath: thumbnailPath,
      );
      registered++;
    }

    debugPrint('Base de datos: $registered archivos registrados');
    return registered;
  }

  /// Los elementos se leen de la BD aplicando los filtros indicados.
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
  }) => _db.loadAll(
    type: type,
    types: types,
    since: since,
    includeTags: includeTags,
    excludeTags: excludeTags,
    trash: trash,
    includeComicPages: includeComicPages,
    limit: limit,
    beforeDate: beforeDate,
    beforeId: beforeId,
  );

  /// Elementos de la papelera, para la pantalla de restauración.
  Future<List<MediaItem>> loadTrashed() => _db.loadTrashed();

  /// Mueve a la papelera o lo devuelve; no toca los archivos en disco.
  Future<void> setTrashed(List<String> ids, {required bool trashed}) =>
      _db.setTrashed(ids, trashed: trashed);

  /// Borra definitivamente: primero la BD y luego archivo + miniatura.
  Future<void> deletePermanently(List<String> ids) async {
    if (ids.isEmpty) return;
    final all = await _db.loadAll(
      trash: MediaTrashFilter.trashed,
      includeComicPages: true,
      limit: null,
    );
    final wanted = ids.toSet();
    final victims = all.where((item) => wanted.contains(item.id)).toList();
    await _db.removePermanently(ids);
    for (final item in victims) {
      for (final relative in [
        item.relativePath,
        if (item.thumbnailPath != null) item.thumbnailPath!,
      ]) {
        if (!relative.startsWith('media/') || relative.contains('..')) {
          continue;
        }
        try {
          final file = resolve(relative);
          if (await file.exists()) await file.delete();
        } catch (_) {}
      }
    }
  }

  Future<List<String>> loadAllTags({TagKind? kind}) =>
      _db.loadAllTags(kind: kind);

  Future<Map<String, TagKind>> loadTagKinds() => _db.loadTagKinds();

  Future<List<String>> loadMediaTags(String mediaId) =>
      _db.loadMediaTags(mediaId);

  /// Cuenta cuántos seleccionados llevan cada etiqueta (para quitarlas en lote).
  Future<Map<String, int>> tagCountsForMedia(Iterable<String> mediaIds) =>
      _db.tagCountsForMedia(mediaIds);

  Future<List<String>> charactersForFranchise(String franchise) =>
      _db.charactersForFranchise(franchise);

  Future<void> addTagToMedia(
    String mediaId,
    String tag, [
    TagKind kind = TagKind.normal,
  ]) => _db.addTagToMedia(mediaId, tag, kind);

  Future<void> setTagKind(String tag, TagKind kind) =>
      _db.setTagKind(tag, kind);

  Future<void> removeTagFromMedia(String mediaId, String tag) =>
      _db.removeTagFromMedia(mediaId, tag);

  /// Quita una etiqueta de todos los seleccionados y devuelve cuántos cambian.
  Future<int> removeTagFromMediaBatch(Iterable<String> mediaIds, String tag) =>
      _db.removeTagFromMediaBatch(mediaIds, tag);

  // ---------- Gestor de etiquetas y reglas automáticas ----------

  Future<List<TagCatalogEntry>> loadTagCatalog({
    String query = '',
    int limit = 100,
    int offset = 0,
  }) => _db.loadTagCatalog(query: query, limit: limit, offset: offset);

  Future<void> createTag(String tag, TagKind kind) => _db.createTag(tag, kind);

  Future<List<TagRule>> loadRules() => _db.loadRules();

  Future<TagRule?> ruleFor(String tag) => _db.ruleFor(tag);

  Future<void> saveTagRule(String source, List<TagEntry> extras) =>
      _db.saveTagRule(source, extras);

  Future<void> removeTagRule(String source) => _db.removeTagRule(source);

  /// Aplica la regla de una etiqueta a las imágenes que ya la llevan.
  Future<int> applyRuleToExisting(String source) =>
      _db.applyRuleToExisting(source);

  /// Quita «Pendientes» a los seleccionados que ya tienen etiquetas reales.
  Future<int> clearUntagged(Iterable<String> mediaIds) =>
      _db.clearUntagged(mediaIds);

  Future<void> deleteTagGlobally(String tag) => _db.deleteTagGlobally(tag);

  // ---------- Cómics ----------

  Future<List<Comic>> loadComics() => _db.loadComics();

  Future<Comic?> loadComic(int comicId) => _db.loadComic(comicId);

  Future<int> createComic(
    String title, {
    String? uid,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => _db.createComic(
    title,
    uid: uid,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );

  Future<void> renameComic(int comicId, String title) =>
      _db.renameComic(comicId, title);

  Future<List<MediaItem>> loadComicPages(
    int comicId, {
    bool includeTrashed = true,
  }) => _db.loadComicPages(comicId, includeTrashed: includeTrashed);

  Future<int> addPagesToComic(int comicId, Iterable<String> mediaIds) =>
      _db.addPagesToComic(comicId, mediaIds);

  Future<void> removePageFromComic(int comicId, String mediaId) =>
      _db.removePageFromComic(comicId, mediaId);

  Future<void> reorderComicPages(int comicId, List<String> orderedMediaIds) =>
      _db.reorderComicPages(comicId, orderedMediaIds);

  Future<void> deleteComic(int comicId) => _db.deleteComic(comicId);

  Future<List<int>> comicIdsForMedia(String mediaId) =>
      _db.comicIdsForMedia(mediaId);

  Future<bool> comicUidExists(String uid) => _db.comicUidExists(uid);

  Future<bool> mediaExists(String mediaId) => _db.mediaExists(mediaId);

  Future<int> restoreComic({
    required String uid,
    required String title,
    required DateTime createdAt,
    required DateTime updatedAt,
    required List<String> mediaIds,
  }) => _db.restoreComic(
    uid: uid,
    title: title,
    createdAt: createdAt,
    updatedAt: updatedAt,
    mediaIds: mediaIds,
  );

  /// Alta manual: aplica la regla de la etiqueta una sola vez. Las copias
  /// importadas usan [restoreMedia] y no pasan por aquí.
  Future<void> addTagToMediaWithRules(
    String mediaId,
    String tag, [
    TagKind kind = TagKind.normal,
  ]) => addTagsToMediaBatch([mediaId], [TagEntry(tag, kind)]);

  /// Varias etiquetas con su propio tipo para varios archivos de una vez.
  /// Es el camino que usa el etiquetado múltiple.
  Future<void> addTagsToMediaBatch(
    Iterable<String> mediaIds,
    Iterable<TagEntry> entries,
  ) => _db.addTagsToMediaBatch(mediaIds, entries);

  Future<void> close() => _db.close();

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

      // Verificación: el contenido guardado debe ser idéntico al original.
      final destHash = await _hashFile(dest);
      if (destHash != sourceHash) {
        await dest.delete();
        return ImportResult.failure(
          asset.id,
          'La copia no coincide con el original',
        );
      }

      final type = mediaTypeFromPath(relativePath);
      final thumbnailPath = await ThumbnailService.ensureFor(
        source: dest,
        hash: sourceHash,
        type: type,
        mediaDir: Directory(p.join(_docsDir.path, mediaFolder)),
      );

      // La BD es la fuente de verdad a partir de ahora. Si ya existía, solo
      // actualizamos fecha/tamaño; las etiquetas se conservan.
      await _db.upsertMedia(
        hash: sourceHash,
        relativePath: relativePath,
        type: type,
        date: asset.createDateTime,
        size: await dest.length(),
        thumbnailPath: thumbnailPath,
      );

      // Solo los archivos nuevos empiezan marcados como untagged. Si el tag
      // no existiera, addTagToMedia lo crea como normal sin borrar su tipo.
      if (!alreadyThere) {
        await _db.addTagToMedia(sourceHash, untaggedTag, TagKind.normal);
      }

      return ImportResult.ok(
        asset.id,
        duplicate: alreadyThere,
        hash: sourceHash,
      );
    } catch (e) {
      try {
        if (partFile != null && await partFile.exists()) {
          await partFile.delete();
        }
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
    // El MIME del sistema manda: en algunos móviles el título del GIF no trae
    // extensión y antes caía en '.jpg', por lo que salía en «Imágenes».
    final mimeExt = _extensionFromMime(await asset.mimeTypeAsync);
    if (mimeExt != null) return mimeExt;

    var ext = p.extension(await asset.titleAsync).toLowerCase();
    if (ext.isEmpty) ext = p.extension(source.path).toLowerCase();
    if (ext.isEmpty) {
      // Último recurso: la firma del archivo, que no depende de metadatos.
      final head = await source.openRead(0, 6).first;
      if (String.fromCharCodes(head).startsWith('GIF8')) return '.gif';
      ext = asset.type == AssetType.video ? '.mp4' : '.jpg';
    }
    return ext;
  }

  /// Traduce los MIME habituales de la galería a extensión. Si el sistema no
  /// da MIME, seguimos con el título, la ruta o la cabecera del archivo.
  String? _extensionFromMime(String? mime) {
    if (mime == null || mime.isEmpty) return null;
    final value = mime.toLowerCase();
    if (value.contains('gif')) return '.gif';
    if (value.contains('jpeg') || value.contains('jpg')) return '.jpg';
    if (value.contains('png')) return '.png';
    if (value.contains('webp')) return '.webp';
    if (value.contains('heic') || value.contains('heif')) return '.heic';
    if (value.contains('quicktime')) return '.mov';
    if (value.contains('mp4')) return '.mp4';
    if (value.contains('webm')) return '.webm';
    if (value.contains('3gpp') || value.contains('3gp')) return '.3gp';
    if (value.contains('mpeg')) return '.mpg';
    if (value.contains('x-matroska')) return '.mkv';
    return null;
  }
}
