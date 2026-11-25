import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../models/media_item.dart';
import '../services/media_storage.dart';

/// Visor a pantalla completa. Permite deslizar entre archivos y ver vídeos.
class ViewerScreen extends StatefulWidget {
  const ViewerScreen({
    super.key,
    required this.storage,
    required this.items,
    required this.initialIndex,
    this.onNearEnd,
  });

  final MediaStorage storage;
  final List<MediaItem> items;
  final int initialIndex;

  /// Se llama al acercarse al último elemento cargado para pedir más páginas.
  final Future<void> Function()? onNearEnd;

  @override
  State<ViewerScreen> createState() => _ViewerScreenState();
}

class _ViewerScreenState extends State<ViewerScreen> {
  late final PageController _pageController;
  late int _index;
  VideoPlayerController? _videoController;
  String? _videoError;
  bool _controlsVisible = true;

  // Etiquetas quitadas durante esta sesión del visor. No se guarda en el
  // MediaItem compartido con la galería para no alterar la lista mientras se
  // está paginando; solo se ocultan aquí y ya están borradas de la BD.
  final Set<String> _removedTagKeys = <String>{};

  String _tagKey(MediaItem item, String tag) => '${item.id}\x1f$tag';

  MediaItem get current => widget.items[_index];

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex;
    _pageController = PageController(initialPage: _index);
    _prepareVideo();
  }

  @override
  void dispose() {
    _videoController?.dispose();
    _pageController.dispose();
    super.dispose();
  }

  /// Prepara el vídeo del archivo actual y libera el anterior.
  void _prepareVideo() {
    _videoController?.dispose();
    _videoController = null;
    _videoError = null;

    if (current.type != MediaType.video) return;

    final controller = VideoPlayerController.file(
      widget.storage.resolve(current.relativePath),
    );
    _videoController = controller;
    controller
        .initialize()
        .then((_) {
          if (!mounted) return;
          setState(() {});
          controller.setLooping(true);
          controller.play();
        })
        .catchError((Object error) {
          if (!mounted) return;
          setState(
            () => _videoError = 'No se pudo reproducir el vídeo.\n$error',
          );
        });
  }

  void _onPageChanged(int index) {
    setState(() {
      _index = index;
      _controlsVisible = true;
    });
    _prepareVideo();
    if (widget.onNearEnd != null && index >= widget.items.length - 3) {
      widget.onNearEnd!();
    }
  }

  void _toggleControls() {
    setState(() => _controlsVisible = !_controlsVisible);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          PageView.builder(
            controller: _pageController,
            itemCount: widget.items.length,
            onPageChanged: _onPageChanged,
            itemBuilder: (context, index) => _buildPage(widget.items[index]),
          ),
          AnimatedOpacity(
            opacity: _controlsVisible ? 1 : 0,
            duration: const Duration(milliseconds: 150),
            child: IgnorePointer(
              ignoring: !_controlsVisible,
              child: Column(
                children: [_buildTopBar(), const Spacer(), _buildBottomBar()],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPage(MediaItem media) {
    if (media.type == MediaType.video) {
      if (_videoError != null) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              _videoError!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70),
            ),
          ),
        );
      }
      final controller = _videoController;
      if (controller == null ||
          !controller.value.isInitialized ||
          media.id != current.id) {
        return const Center(child: CircularProgressIndicator());
      }
      return GestureDetector(
        onTap: _toggleControls,
        child: Center(
          child: AspectRatio(
            aspectRatio: controller.value.aspectRatio,
            child: VideoPlayer(controller),
          ),
        ),
      );
    }

    // Imágenes y GIF. Image.file reproduce los GIF animados.
    return GestureDetector(
      onTap: _toggleControls,
      child: InteractiveViewer(
        minScale: 0.5,
        maxScale: 6,
        child: Center(
          child: Image.file(
            widget.storage.resolve(media.relativePath),
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) => const Center(
              child: Icon(Icons.broken_image, color: Colors.white54, size: 64),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return SafeArea(
      bottom: false,
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.black87, Colors.transparent],
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.close, color: Colors.white),
              onPressed: () => Navigator.of(context).pop(),
              tooltip: 'Cerrar',
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                current.relativePath.split('/').last,
                style: const TextStyle(color: Colors.white),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Text(
              '${_index + 1}/${widget.items.length}',
              style: const TextStyle(color: Colors.white70),
            ),
            const SizedBox(width: 12),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomBar() {
    final controller = _videoController;
    return SafeArea(
      top: false,
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [Colors.black87, Colors.transparent],
          ),
        ),
        padding: const EdgeInsets.fromLTRB(12, 24, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (current.type == MediaType.video &&
                controller != null &&
                controller.value.isInitialized)
              ValueListenableBuilder<VideoPlayerValue>(
                valueListenable: controller,
                builder: (context, value, _) {
                  final durationMs = value.duration.inMilliseconds;
                  final max = durationMs > 0 ? durationMs.toDouble() : 1.0;
                  final position = value.position.inMilliseconds
                      .toDouble()
                      .clamp(0.0, max)
                      .toDouble();

                  return Row(
                    children: [
                      IconButton(
                        icon: Icon(
                          value.isPlaying ? Icons.pause : Icons.play_arrow,
                          color: Colors.white,
                        ),
                        onPressed: () {
                          if (value.isPlaying) {
                            controller.pause();
                          } else {
                            controller.play();
                          }
                        },
                      ),
                      Expanded(
                        child: Slider(
                          value: position,
                          max: max,
                          onChanged: durationMs == 0
                              ? null
                              : (v) => controller.seekTo(
                                  Duration(milliseconds: v.toInt()),
                                ),
                        ),
                      ),
                      Text(
                        _formatDuration(value.position),
                        style: const TextStyle(color: Colors.white),
                      ),
                      const Text(
                        ' / ',
                        style: TextStyle(color: Colors.white70),
                      ),
                      Text(
                        _formatDuration(value.duration),
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ],
                  );
                },
              )
            else if (current.type != MediaType.video)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'Desliza para cambiar · Pellizca para ampliar',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
            if (current.tags.any(
              (t) => !_removedTagKeys.contains(_tagKey(current, t)),
            )) ...[
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                children: [
                  for (final tag in current.tags)
                    if (!_removedTagKeys.contains(_tagKey(current, tag)))
                      Chip(
                        label: Text(
                          '${(current.tagKinds[tag] ?? TagKind.normal).label}: $tag',
                        ),
                        visualDensity: VisualDensity.compact,
                        side: BorderSide.none,
                        backgroundColor: _kindColor(
                          current.tagKinds[tag] ?? TagKind.normal,
                        ),
                        labelStyle: const TextStyle(color: Colors.white),
                        onDeleted: () async {
                          final item = current;
                          final key = _tagKey(item, tag);
                          await widget.storage.removeTagFromMedia(item.id, tag);
                          if (!mounted) return;
                          setState(() => _removedTagKeys.add(key));
                        },
                      ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Color _kindColor(TagKind kind) => switch (kind) {
    TagKind.franchise => Colors.deepPurple.shade700,
    TagKind.character => Colors.teal.shade700,
    TagKind.normal => Colors.blueGrey.shade700,
  };

  String _formatDuration(Duration value) {
    final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }
}
