import 'package:material_ui/material_ui.dart';

import '../models/comic.dart';
import '../models/media_item.dart';
import '../services/media_storage.dart';
import '../widgets/media_tag_sheet.dart';
import 'comic_reader_screen.dart';
import 'library_picker_screen.dart';

/// Editor de un cómic: añadir páginas ya guardadas, ordenarlas, quitarlas y
/// editar sus etiquetas.
class ComicEditorScreen extends StatefulWidget {
  const ComicEditorScreen({
    super.key,
    required this.storage,
    required this.comicId,
  });

  final MediaStorage storage;
  final int comicId;

  @override
  State<ComicEditorScreen> createState() => _ComicEditorScreenState();
}

class _ComicEditorScreenState extends State<ComicEditorScreen> {
  Comic? _comic;
  List<MediaItem> _pages = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final comic = await widget.storage.loadComic(widget.comicId);
    final pages = await widget.storage.loadComicPages(widget.comicId);
    if (!mounted) return;
    setState(() {
      _comic = comic;
      _pages = pages;
      _loading = false;
    });
  }

  void _message(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _addPages() async {
    final selected = await Navigator.of(context).push<List<String>>(
      MaterialPageRoute(
        builder: (_) => LibraryPickerScreen(
          storage: widget.storage,
          existingPageIds: _pages.map((page) => page.id).toSet(),
        ),
      ),
    );
    if (selected == null || selected.isEmpty || !mounted) return;

    final added = await widget.storage.addPagesToComic(
      widget.comicId,
      selected,
    );
    if (!mounted) return;
    _message(
      added == 0
          ? 'No se añadió ninguna página'
          : added == 1
          ? '1 página añadida'
          : '$added páginas añadidas',
    );
    await _reload();
  }

  Future<void> _removePage(MediaItem page) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Quitar la página?'),
        content: Text(
          page.deletedAt == null
              ? 'La imagen saldrá del cómic y volverá a la galería.'
              : 'La imagen saldrá del cómic y seguirá en la papelera.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Quitar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    await widget.storage.removePageFromComic(widget.comicId, page.id);
    if (!mounted) return;
    _message(
      page.deletedAt == null
          ? 'Página quitada. La imagen vuelve a la galería.'
          : 'Página quitada. La imagen sigue en la papelera.',
    );
    await _reload();
  }

  Future<void> _editTags(MediaItem page) async {
    await showMediaTagSheet(context, storage: widget.storage, item: page);
    if (!mounted) return;
    await _reload();
  }

  void _onReorder(int oldIndex, int newIndex) {
    setState(() {
      // `onReorderItem` ya ajusta el índice cuando se mueve hacia abajo.
      final page = _pages.removeAt(oldIndex);
      _pages.insert(newIndex, page);
    });
    _saveOrder();
  }

  Future<void> _readComic() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            ComicReaderScreen(storage: widget.storage, comicId: widget.comicId),
      ),
    );
  }

  Future<void> _saveOrder() async {
    final ids = [for (final page in _pages) page.id];
    try {
      await widget.storage.reorderComicPages(widget.comicId, ids);
    } catch (e) {
      if (!mounted) return;
      _message('No se pudo guardar el orden. Se recarga la lista.');
      await _reload();
    }
  }

  Widget _statusBadge(String text, MaterialColor color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(text, style: TextStyle(fontSize: 10, color: color.shade200)),
    );
  }

  Widget _pageTile(MediaItem page, int index) {
    final theme = Theme.of(context);
    final pending = page.tags.contains(untaggedTag);
    final inTrash = page.deletedAt != null;
    final visibleTags = page.tags
        .where((tag) => tag != untaggedTag && !isReservedTag(tag))
        .toList();
    return Card(
      key: ValueKey(page.id),
      margin: const EdgeInsets.fromLTRB(12, 5, 12, 5),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          children: [
            SizedBox(
              width: 26,
              child: Text(
                '${index + 1}',
                textAlign: TextAlign.center,
                style: theme.textTheme.labelLarge,
              ),
            ),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                width: 56,
                height: 76,
                child: Image.file(
                  widget.storage.resolve(
                    page.thumbnailPath ?? page.relativePath,
                  ),
                  fit: BoxFit.cover,
                  cacheWidth: 200,
                  errorBuilder: (context, error, stackTrace) => Container(
                    color: Colors.grey.shade800,
                    child: const Center(child: Icon(Icons.broken_image)),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    page.relativePath.split('/').last,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 4,
                    runSpacing: 2,
                    children: [
                      if (pending) _statusBadge('Pendiente', Colors.amber),
                      if (inTrash) _statusBadge('En papelera', Colors.red),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    visibleTags.isEmpty
                        ? 'Sin etiquetas'
                        : visibleTags.join(', '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.outline,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.label_outline, size: 20),
              tooltip: 'Etiquetas',
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints.tightFor(width: 34, height: 34),
              onPressed: () => _editTags(page),
            ),
            IconButton(
              icon: const Icon(Icons.remove_circle_outline, size: 20),
              tooltip: 'Quitar del cómic',
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints.tightFor(width: 34, height: 34),
              onPressed: () => _removePage(page),
            ),
            ReorderableDragStartListener(
              index: index,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 2),
                child: Icon(Icons.drag_handle, size: 22),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _comic?.title ?? 'Cómic',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (!_loading && _pages.any((page) => page.deletedAt == null))
            IconButton(
              icon: const Icon(Icons.play_circle_outline),
              tooltip: 'Leer cómic',
              onPressed: _readComic,
            ),
          if (!_loading && _comic != null)
            IconButton(
              icon: const Icon(Icons.add_photo_alternate_outlined),
              tooltip: 'Añadir imágenes',
              onPressed: _addPages,
            ),
        ],
      ),
      floatingActionButton: _loading || _comic == null
          ? null
          : FloatingActionButton.extended(
              onPressed: _addPages,
              icon: const Icon(Icons.add),
              label: const Text('Añadir imágenes'),
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _comic == null
          ? const Center(child: Text('Este cómic ya no existe.'))
          : _pages.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.auto_stories_outlined,
                      size: 64,
                      color: Theme.of(context).colorScheme.outline,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Este cómic no tiene páginas',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Añade imágenes ya subidas y ordénalas como quieras.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _addPages,
                      icon: const Icon(Icons.add),
                      label: const Text('Añadir imágenes'),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _pages.length == 1
                              ? '1 página'
                              : '${_pages.length} páginas',
                        ),
                      ),
                      const Text(
                        'Arrastra el asa para ordenar',
                        style: TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ReorderableListView.builder(
                    padding: const EdgeInsets.only(top: 2, bottom: 96),
                    buildDefaultDragHandles: false,
                    itemCount: _pages.length,
                    onReorderItem: _onReorder,
                    itemBuilder: (context, index) =>
                        _pageTile(_pages[index], index),
                  ),
                ),
              ],
            ),
    );
  }
}
