package com.example.gestor_multimedia_rrm

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    // Registramos nuestro canal antes de que Dart lo llame.
    VideoThumbChannel.register(flutterEngine)
  }
}
