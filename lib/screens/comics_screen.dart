import 'package:material_ui/material_ui.dart';

import '../models/comic.dart';
import '../services/media_storage.dart';
import '../widgets/comic_title_dialog.dart';
import 'comic_editor_screen.dart';
import 'comic_reader_screen.dart';

/// Lista de cómics: crear, renombrar y borrar.
///
/// Al tocar uno se abre el editor, donde se añaden, ordenan y etiquetan sus
/// páginas.
class ComicsScreen extends StatefulWidget {
  const ComicsScreen({super.key, required this.storage});

  final MediaStorage storage;

  @override
  State<ComicsScreen> createState() => _ComicsScreenState();
}

enum _ComicAction { rename, delete }

class _ComicsScreenState extends State<ComicsScreen> {
  List<Comic> _comics = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final comics = await widget.storage.loadComics();
    if (!mounted) return;
    setState(() {
      _comics = comics;
      _loading = false;
    });
  }

  void _message(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  String _pageLabel(int count) {
    if (count == 0) return 'Sin páginas';
    return count == 1 ? '1 página' : '$count páginas';
  }

  Future<void> _createComic() async {
    final title = await askComicTitle(
      context,
      title: 'Nuevo cómic',
      action: 'Crear',
    );
    if (title == null || !mounted) return;
    await widget.storage.createComic(title);
    if (!mounted) return;
    _message('Cómic «$title» creado');
    await _reload();
  }

  Future<void> _renameComic(Comic comic) async {
    final title = await askComicTitle(
      context,
      title: 'Renombrar cómic',
      action: 'Guardar',
      initial: comic.title,
    );
    if (title == null || title == comic.title || !mounted) return;
    await widget.storage.renameComic(comic.id, title);
    if (!mounted) return;
    _message('Cómic renombrado');
    await _reload();
  }

  Future<void> _deleteComic(Comic comic) async {
    final count = comic.pageCount;
    final detail = count == 0
        ? 'El cómic «${comic.title}» se borrará. No tiene páginas.'
        : 'El cómic «${comic.title}» se borrará y sus $count '
              '${count == 1 ? 'imagen volverá' : 'imágenes volverán'} a la '
              'galería.';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Borrar el cómic?'),
        content: Text(detail),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await widget.storage.deleteComic(comic.id);
    if (!mounted) return;
    _message('Cómic borrado');
    await _reload();
  }

  Future<void> _openComic(Comic comic) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            ComicEditorScreen(storage: widget.storage, comicId: comic.id),
      ),
    );
    if (!mounted) return;
    // Al volver, la portada y el número de páginas pueden haber cambiado.
    await _reload();
  }

  Future<void> _readComic(Comic comic) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            ComicReaderScreen(storage: widget.storage, comicId: comic.id),
      ),
    );
  }

  Widget _cover(Comic comic) {
    final coverPath = comic.coverPath;
    if (coverPath == null) {
      return Container(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Icon(
          Icons.auto_stories_outlined,
          color: Theme.of(context).colorScheme.outline,
          size: 32,
        ),
      );
    }
    return Image.file(
      widget.storage.resolve(coverPath),
      fit: BoxFit.cover,
      cacheWidth: 200,
      errorBuilder: (context, error, stackTrace) => Container(
        color: Colors.grey.shade800,
        child: const Center(child: Icon(Icons.broken_image)),
      ),
    );
  }

  Widget _comicTile(Comic comic) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openComic(comic),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(width: 64, height: 88, child: _cover(comic)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      comic.title,
                      style: theme.textTheme.titleMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _pageLabel(comic.pageCount),
                      style: theme.textTheme.bodySmall,
                    ),
                    if (comic.pageCount == 0) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Añade imágenes desde el editor.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.outline,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (comic.pageCount > 0)
                IconButton(
                  icon: const Icon(Icons.play_circle_outline),
                  tooltip: 'Leer cómic',
                  onPressed: () => _readComic(comic),
                ),
              PopupMenuButton<_ComicAction>(
                tooltip: 'Opciones',
                onSelected: (action) {
                  switch (action) {
                    case _ComicAction.rename:
                      _renameComic(comic);
                      break;
                    case _ComicAction.delete:
                      _deleteComic(comic);
                      break;
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: _ComicAction.rename,
                    child: Row(
                      children: [
                        Icon(Icons.edit_outlined),
                        SizedBox(width: 12),
                        Text('Renombrar'),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: _ComicAction.delete,
                    child: Row(
                      children: [
                        Icon(Icons.delete_outline),
                        SizedBox(width: 12),
                        Text('Borrar'),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cómics')),
      floatingActionButton: _loading
          ? null
          : FloatingActionButton.extended(
              onPressed: _createComic,
              icon: const Icon(Icons.add),
              label: const Text('Nuevo cómic'),
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _comics.isEmpty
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
                      'Todavía no hay cómics',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Crea uno y después añade las imágenes que quieras '
                      'en el orden que prefieras.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _createComic,
                      icon: const Icon(Icons.add),
                      label: const Text('Crear cómic'),
                    ),
                  ],
                ),
              ),
            )
          : ListView.builder(
              // Espacio para que el botón flotante no tape el último cómic.
              padding: const EdgeInsets.only(top: 6, bottom: 96),
              itemCount: _comics.length,
              itemBuilder: (context, index) => _comicTile(_comics[index]),
            ),
    );
  }
}
