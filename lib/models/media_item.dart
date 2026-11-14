import 'package:material_ui/material_ui.dart';

/// Tipos de contenido que guardará la app.
enum MediaType { image, video, gif }

/// Un elemento de la galería.
/// De momento es solo para datos de prueba: más adelante en lugar de
/// `color` tendrá la ruta relativa del archivo y de la miniatura.
class MediaItem {
  final int id;
  final MediaType type;
  final DateTime date;
  final List<String> tags;
  final Color color; // SOLO para pruebas (simula la miniatura)

  const MediaItem({
    required this.id,
    required this.type,
    required this.date,
    required this.tags,
    required this.color,
  });
}

/// Genera [count] elementos falsos para poder ver la cuadrícula.
List<MediaItem> generateTestData({int count = 60}) {
  const sampleTags = ['paisaje', 'meme', 'arte', 'comida', 'amigos', 'otro'];

  return List.generate(count, (i) {
    // Reparto: 3 de cada 5 imágenes, 1 video, 1 gif
    final type = switch (i % 5) {
      3 => MediaType.video,
      4 => MediaType.gif,
      _ => MediaType.image,
    };

    return MediaItem(
      id: i,
      type: type,
      date: DateTime.now().subtract(Duration(days: i)),
      tags: [sampleTags[i % sampleTags.length], sampleTags[(i + 2) % sampleTags.length]],
      color: HSVColor.fromAHSV(1, (i * 37) % 360, 0.5, 0.8).toColor(),
    );
  });
}