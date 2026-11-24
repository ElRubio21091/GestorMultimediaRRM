import 'package:material_ui/material_ui.dart';

/// Portada de la app: la imagen `aura.jpg` que puso el usuario en la raíz.
///
/// Se usa en la pantalla de bloqueo y en la cabecera de la galería, además
/// del icono y el splash de Android. Un único sitio para cambiarla después.
class AppCover extends StatelessWidget {
  const AppCover.banner({
    super.key,
    this.height = 132,
    this.title = 'Mi galería',
    this.subtitle,
  }) : _circular = false,
       size = null;

  const AppCover.circle({super.key, this.size = 120})
    : _circular = true,
      height = null,
      title = null,
      subtitle = null;

  final bool _circular;
  final double? height;
  final double? size;
  final String? title;
  final String? subtitle;

  static const asset = 'aura.jpg';

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      asset,
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) => Container(
        color: Colors.indigo.shade900,
        child: const Icon(Icons.image, color: Colors.white54),
      ),
    );

    if (_circular) {
      return ClipOval(
        child: SizedBox(width: size, height: size, child: image),
      );
    }

    return SizedBox(
      width: double.infinity,
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          image,
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Colors.black87],
              ),
            ),
          ),
          Positioned(
            left: 16,
            bottom: 12,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title ?? '',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    shadows: [Shadow(blurRadius: 6, color: Colors.black)],
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
