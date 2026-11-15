/// Tipos de contenido que guarda la app.
enum MediaType { image, video, gif }

/// Un elemento de la galería.
/// Guarda siempre la ruta RELATIVA (media/abc123.jpg), nunca la absoluta.
class MediaItem {
  final String id; // de momento, el nombre del archivo
  final String relativePath;
  final MediaType type;
  final DateTime date;
  final List<String> tags; // vacío hasta el paso 4

  const MediaItem({
    required this.id,
    required this.relativePath,
    required this.type,
    required this.date,
    this.tags = const [],
  });
}

/// Deduce el tipo a partir de la extensión del archivo.
MediaType mediaTypeFromPath(String path) {
  final lower = path.toLowerCase();
  if (lower.endsWith('.gif')) return MediaType.gif;
  const videoExtensions = ['.mp4', '.mov', '.mkv', '.webm', '.3gp', '.avi', '.m4v'];
  if (videoExtensions.any(lower.endsWith)) return MediaType.video;
  return MediaType.image;
}
