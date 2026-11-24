import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../models/media_item.dart';

/// Genera miniaturas pequeñas dentro de la carpeta privada de la app.
///
/// Nada se escribe en la caché pública ni en la galería del sistema.
class ThumbnailService {
  static const mediaFolder = 'media';
  static const thumbsFolder = 'thumbs';
  static const maxSize = 320;

  // Canal creado en MainActivity.kt (usa MediaMetadataRetriever del sistema).
  static const _videoChannel = MethodChannel('gestor_multimedia/video_thumb');

  /// Devuelve la ruta relativa de la miniatura, o null si no se pudo generar.
  static Future<String?> ensureFor({
    required File source,
    required String hash,
    required MediaType type,
    required Directory mediaDir,
  }) async {
    final thumbsDir = Directory(p.join(mediaDir.path, thumbsFolder));
    await thumbsDir.create(recursive: true);

    final isVideo = type == MediaType.video;
    final extension = isVideo ? '.jpg' : '.png';
    final thumbFile = File(p.join(thumbsDir.path, '$hash$extension'));
    final relativePath = '$mediaFolder/$thumbsFolder/$hash$extension';

    // Si ya existe y no está vacía, no la regeneramos.
    if (await thumbFile.exists() && await thumbFile.length() > 0) {
      return relativePath;
    }

    Uint8List? bytes;
    try {
      bytes = isVideo ? await _videoBytes(source) : await _imageBytes(source);
    } catch (_) {
      return null;
    }
    if (bytes == null || bytes.isEmpty) return null;

    await thumbFile.writeAsBytes(bytes, flush: true);
    return relativePath;
  }

  /// Primer fotograma de un vídeo, vía nuestro canal nativo.
  static Future<Uint8List?> _videoBytes(File source) {
    return _videoChannel.invokeMethod<Uint8List>('frame', {
      'path': source.path,
      'maxSize': maxSize,
    });
  }

  /// Para imágenes y GIF usamos el primer fotograma, redimensionado.
  static Future<Uint8List?> _imageBytes(File source) async {
    final codec = await ui.instantiateImageCodec(
      await source.readAsBytes(),
      targetWidth: maxSize,
      targetHeight: maxSize,
    );
    final frame = await codec.getNextFrame();
    final byteData = await frame.image.toByteData(
      format: ui.ImageByteFormat.png,
    );
    frame.image.dispose();
    codec.dispose();

    if (byteData == null) return null;
    return byteData.buffer.asUint8List(
      byteData.offsetInBytes,
      byteData.lengthInBytes,
    );
  }
}
