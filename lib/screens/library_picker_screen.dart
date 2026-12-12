import 'package:material_ui/material_ui.dart';

import '../models/media_item.dart';
import '../services/media_storage.dart';

/// Selector de imágenes ya guardadas en la app para añadirlas a un cómic.
///
/// Solo muestra imágenes y GIF (los vídeos no pueden ser páginas). Incluye
/// páginas que ya pertenecen a otros cómics, marcadas como «En otro cómic»,
/// y excluye las que ya están en el cómic actual.
class LibraryPickerScreen extends StatefulWidget {
  const LibraryPickerScreen({
    super.key,
    required this.storage,
    required this.existingPageIds,
  });

  final MediaStorage storage;
  final Set<String> existingPageIds;

  @override
  State<LibraryPickerScreen> createState() => _LibraryPickerScreenState();
}

class _LibraryPickerScreenState extends State<LibraryPickerScreen> {
  List<MediaItem> _items = [];
  final Set<String> _selected = <String>{};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await widget.storage.loadAll(
      types: {MediaType.image, MediaType.gif},
      includeComicPages: true,
    );
    if (!mounted) return;
    setState(() {
      _items = items
          .where((item) => !widget.existingPageIds.contains(item.id))
          .toList();
      _loading = false;
    });
  }

  void _toggle(MediaItem item) {
    setState(() {
      if (!_selected.remove(item.id)) _selected.add(item.id);
    });
  }

  void _confirm() {
    if (_selected.isEmpty) return;
    Navigator.of(context).pop(_selected.toList());
  }

  Widget _tile(MediaItem item) {
    final selected = _selected.contains(item.id);
    final inAnotherComic = item.tags.contains(comicTag);
    final previewPath = item.thumbnailPath ?? item.relativePath;
    return GestureDetector(
      onTap: () => _toggle(item),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.file(
            widget.storage.resolve(previewPath),
            fit: BoxFit.cover,
            cacheWidth: 300,
            errorBuilder: (context, error, stackTrace) => Container(
              color: Colors.grey.shade800,
              child: const Center(child: Icon(Icons.broken_image)),
            ),
          ),
          if (item.type == MediaType.gif)
            const Positioned(left: 4, top: 4, child: _Badge(text: 'GIF')),
          if (inAnotherComic)
            const Positioned(
              left: 4,
              right: 4,
              bottom: 4,
              child: _Badge(text: 'En otro cómic'),
            ),
          if (selected) ...[
            Container(color: Colors.black45),
            Center(
              child: Icon(
                Icons.check_circle,
                size: 34,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _selected.isEmpty
              ? 'Añadir imágenes'
              : '${_selected.length} seleccionadas',
        ),
        actions: [
          TextButton(
            onPressed: _selected.isEmpty ? null : _confirm,
            child: const Text('Añadir'),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 10, 16, 8),
                  child: Text(
                    'Solo imágenes y GIF. Las que ya están en este cómic '
                    'no aparecen; las de otros cómics sí se pueden reutilizar.',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ),
                Expanded(
                  child: _items.isEmpty
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Text(
                              'No hay imágenes disponibles.\n'
                              'Importa archivos en la galería principal.',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        )
                      : GridView.builder(
                          padding: const EdgeInsets.all(4),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 3,
                                mainAxisSpacing: 4,
                                crossAxisSpacing: 4,
                              ),
                          itemCount: _items.length,
                          itemBuilder: (context, index) => _tile(_items[index]),
                        ),
                ),
              ],
            ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: const TextStyle(fontSize: 10, color: Colors.white),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}
