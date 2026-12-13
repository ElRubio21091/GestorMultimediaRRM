/// Etiqueta inicial que se pone a todo archivo recién importado.
const untaggedTag = 'untagged';

/// Etiqueta reservada que marca las imágenes que pertenecen a algún cómic.
/// No se añade ni se quita a mano: la gestiona el propio cómic.
const comicTag = 'comic';

/// Etiqueta reservada que marca las imágenes con dos o más personajes.
/// La app la añade y la quita sola; no se toca a mano.
const multipleTag = 'multiple';

/// Etiquetas internas que la app gestiona y que el usuario no puede
/// añadir, quitar ni reclasificar.
bool isReservedTag(String tag) => tag == comicTag || tag == multipleTag;

/// Tipos de contenido que guarda la app.
enum MediaType { image, video, gif }

/// Filtros rápidos de fecha para la galería.
enum DateFilter { all, today, last7, last30, thisYear }

/// Clase de una etiqueta. Ninguna es obligatoria: una foto de un perro
/// puede tener solo etiquetas normales (o ninguna).
enum TagKind { normal, franchise, character, comic }

extension TagKindLabel on TagKind {
  String get label => switch (this) {
    TagKind.normal => 'Normal',
    TagKind.franchise => 'Franquicia',
    TagKind.character => 'Personaje',
    TagKind.comic => 'Cómic',
  };
}

/// Etiqueta con su tipo, usada al restaurar copias de seguridad.
class TagEntry {
  const TagEntry(this.name, [this.kind = TagKind.normal]);

  final String name;
  final TagKind kind;

  Map<String, Object?> toJson() => {'name': name, 'kind': kind.name};

  static TagEntry fromJson(Object? raw) {
    if (raw is String) return TagEntry(raw);
    if (raw is Map<String, dynamic>) {
      final name = raw['name']?.toString().trim().toLowerCase() ?? '';
      var kind = TagKind.normal;
      for (final value in TagKind.values) {
        if (value.name == raw['kind']) kind = value;
      }
      return TagEntry(name, kind);
    }
    return const TagEntry('');
  }
}

/// Un elemento de la galería.
/// Guarda siempre la ruta RELATIVA (media/abc123.jpg), nunca la absoluta.
class MediaItem {
  final String id; // hash SHA-256 del contenido
  final String relativePath;
  final MediaType type;
  final DateTime date;
  final List<String> tags; // etiquetas Normal/Franquicia/Personaje
  final Map<String, TagKind> tagKinds; // tipo de cada etiqueta
  final String hash;
  final int size; // bytes
  final String? thumbnailPath; // ruta relativa dentro de media/thumbs/
  final DateTime?
  deletedAt; // null = visible; si tiene fecha está en la papelera

  const MediaItem({
    required this.id,
    required this.relativePath,
    required this.type,
    required this.date,
    this.tags = const [],
    this.tagKinds = const {},
    String? hash,
    this.size = 0,
    this.thumbnailPath,
    this.deletedAt,
  }) : hash = hash ?? id;
}

/// Deduce el tipo a partir de la extensión del archivo.
MediaType mediaTypeFromPath(String path) {
  final lower = path.toLowerCase();
  if (lower.endsWith('.gif')) return MediaType.gif;
  const videoExtensions = [
    '.mp4',
    '.mov',
    '.mkv',
    '.webm',
    '.3gp',
    '.avi',
    '.m4v',
  ];
  if (videoExtensions.any(lower.endsWith)) return MediaType.video;
  return MediaType.image;
}
