import 'package:material_ui/material_ui.dart';

import '../models/comic.dart';
import '../models/media_item.dart';
import '../services/media_storage.dart';

/// Lector a pantalla completa de un cómic: una página por pantalla, deslizar
/// para avanzar y pellizcar para ampliar. Los GIF se animan solos.
class ComicReaderScreen extends StatefulWidget {
  const ComicReaderScreen({
    super.key,
    required this.storage,
    required this.comicId,
  });

  final MediaStorage storage;
  final int comicId;

  @override
  State<ComicReaderScreen> createState() => _ComicReaderScreenState();
}

class _ComicReaderScreenState extends State<ComicReaderScreen> {
  late final PageController _pageController;
  Comic? _comic;
  List<MediaItem> _pages = [];
  int _index = 0;
  bool _loading = true;
  bool _controlsVisible = true;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _load();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final comic = await widget.storage.loadComic(widget.comicId);
    // La papelera no se lee: solo páginas visibles.
    final pages = await widget.storage.loadComicPages(
      widget.comicId,
      includeTrashed: false,
    );
    if (!mounted) return;
    setState(() {
      _comic = comic;
      _pages = pages;
      _loading = false;
    });
  }

  void _toggleControls() {
    setState(() => _controlsVisible = !_controlsVisible);
  }

  void _onPageChanged(int index) {
    setState(() {
      _index = index;
      _controlsVisible = true;
    });
    _precacheNearby(index);
  }

  /// Deja lista la página siguiente y la anterior para que el cambio se vea
  /// sin parpadeo, sobre todo con imágenes grandes.
  void _precacheNearby(int index) {
    for (final i in [index + 1, index - 1]) {
      if (i < 0 || i >= _pages.length) continue;
      precacheImage(
        FileImage(widget.storage.resolve(_pages[i].relativePath)),
        context,
      ).catchError((Object _) {});
    }
  }

  Widget _buildPage(MediaItem page) {
    return GestureDetector(
      onTap: _toggleControls,
      child: InteractiveViewer(
        minScale: 0.8,
        maxScale: 6,
        child: Center(
          child: Image.file(
            widget.storage.resolve(page.relativePath),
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
                _comic?.title ?? 'Cómic',
                style: const TextStyle(color: Colors.white),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Text(
              '${_index + 1}/${_pages.length}',
              style: const TextStyle(color: Colors.white70),
            ),
            const SizedBox(width: 12),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomBar() {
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
        child: const Text(
          'Desliza para pasar página · Pellizca para ampliar',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white70, fontSize: 12),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _pages.isEmpty
          ? SafeArea(
              child: Stack(
                children: [
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.auto_stories_outlined,
                            color: Colors.white54,
                            size: 64,
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Este cómic no tiene páginas para leer.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white70),
                          ),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: () => Navigator.of(context).pop(),
                            child: const Text('Volver'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 4,
                    top: 4,
                    child: IconButton(
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: () => Navigator.of(context).pop(),
                      tooltip: 'Cerrar',
                    ),
                  ),
                ],
              ),
            )
          : Stack(
              fit: StackFit.expand,
              children: [
                PageView.builder(
                  controller: _pageController,
                  itemCount: _pages.length,
                  onPageChanged: _onPageChanged,
                  itemBuilder: (context, index) => _buildPage(_pages[index]),
                ),
                AnimatedOpacity(
                  opacity: _controlsVisible ? 1 : 0,
                  duration: const Duration(milliseconds: 150),
                  child: IgnorePointer(
                    ignoring: !_controlsVisible,
                    child: Column(
                      children: [
                        _buildTopBar(),
                        const Spacer(),
                        _buildBottomBar(),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
