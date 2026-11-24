package com.example.gestor_multimedia_rrm

import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

/**
 * Puente nativo mínimo para obtener un fotograma de un vídeo local.
 *
 * Usamos la API del sistema (MediaMetadataRetriever) en lugar de un plugin
 * externo: no añade dependencias Gradle y funciona con cualquier versión
 * reciente de Android/AGP.
 */
class VideoThumbChannel {
  companion object {
    private const val CHANNEL = "gestor_multimedia/video_thumb"
    private const val METHOD_FRAME = "frame"
    private const val DEFAULT_MAX_SIZE = 320
    private const val JPEG_QUALITY = 80

    fun register(engine: FlutterEngine) {
      MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
        .setMethodCallHandler { call, result -> handle(call, result) }
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
      if (call.method != METHOD_FRAME) {
        result.notImplemented()
        return
      }

      val path = call.argument<String>("path")
      if (path == null) {
        result.error("NO_PATH", "Falta la ruta del vídeo", null)
        return
      }
      val maxSize = call.argument<Int>("maxSize") ?: DEFAULT_MAX_SIZE

      val retriever = MediaMetadataRetriever()
      try {
        retriever.setDataSource(path)

        // Pedimos el primer fotograma clave. Algunos códecs solo devuelven
        // el fotograma con OPTION_CLOSEST, por eso hay un segundo intento.
        val bitmap = retriever.getFrameAtTime(
          0L,
          MediaMetadataRetriever.OPTION_CLOSEST_SYNC,
        ) ?: retriever.getFrameAtTime(0L, MediaMetadataRetriever.OPTION_CLOSEST)

        if (bitmap == null) {
          result.success(null)
          return
        }

        try {
          val scale = minOf(
            maxSize.toFloat() / bitmap.width,
            maxSize.toFloat() / bitmap.height,
            1f,
          )
          val width = maxOf(1, (bitmap.width * scale).toInt())
          val height = maxOf(1, (bitmap.height * scale).toInt())

          val scaled =
            if (width == bitmap.width && height == bitmap.height) {
              bitmap
            } else {
              Bitmap.createScaledBitmap(bitmap, width, height, true)
            }

          try {
            val output = ByteArrayOutputStream()
            scaled.compress(Bitmap.CompressFormat.JPEG, JPEG_QUALITY, output)
            // ByteArray se convierte solo en Uint8List del lado Dart.
            result.success(output.toByteArray())
          } finally {
            if (scaled !== bitmap) scaled.recycle()
          }
        } finally {
          bitmap.recycle()
        }
      } catch (e: Exception) {
        result.error("THUMB_ERROR", e.message, null)
      } finally {
        retriever.release()
      }
    }
  }
}
