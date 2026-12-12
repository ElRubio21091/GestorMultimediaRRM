import 'dart:math';

/// Un cómic es una colección ordenada de imágenes que ya existen en `media`.
/// No guarda archivos propios: solo el título y el orden de sus páginas.
class Comic {
  const Comic({
    required this.id,
    required this.uid,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    this.pageCount = 0,
    this.coverPath,
  });

  final int id;

  /// Identidad estable para las copias de seguridad. Evita duplicar el mismo
  /// cómic al restaurar un ZIP más de una vez.
  final String uid;

  final String title;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Páginas visibles (las que no están en la papelera).
  final int pageCount;

  /// Ruta relativa de la portada: miniatura o archivo de la primera página.
  final String? coverPath;
}

/// Genera un identificador único sin depender de paquetes externos.
/// Combina microsegundos y un número aleatorio seguro.
String newComicUid() {
  final micros = DateTime.now().microsecondsSinceEpoch;
  final random = Random.secure()
      .nextInt(1 << 32)
      .toRadixString(16)
      .padLeft(8, '0');
  return '$micros-$random';
}
