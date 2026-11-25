import 'package:material_ui/material_ui.dart';

import '../models/media_item.dart';
import '../services/media_storage.dart';

/// Papelera interna: los archivos siguen en la carpeta privada, solo están
/// marcados en la BD, así que restaurarlos es inmediato y sin copias.
class TrashScreen extends StatefulWidget {
  const TrashScreen({super.key, required this.storage});

  final MediaStorage storage;

  @override
  State<TrashScreen> createState() => _TrashScreenState();
}

class _TrashScreenState extends State<TrashScreen> {
  List<MediaItem> _items = [];
  final Set<String> _selected = <String>{};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final items = await widget.storage.loadTrashed();
    if (!mounted) return;
    setState(() {
      _items = items;
      _selected.clear();
      _loading = false;
    });
  }

  void _message(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<bool> _confirm(String title, String text, String action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _restore(List<String> ids) async {
    if (ids.isEmpty) return;
    await widget.storage.setTrashed(ids, trashed: false);
    if (!mounted) return;
    _message('${ids.length} archivos restaurados');
    await _reload();
  }

  Future<void> _deleteForever(List<String> ids) async {
    if (ids.isEmpty) return;
    final all = ids.length == _items.length;
    final text = all
        ? 'Se borrarán definitivamente los ${ids.length} archivos de la '
              'papelera y sus miniaturas. Esta acción no se puede deshacer.'
        : 'Se borrarán definitivamente ${ids.length} archivos y sus '
              'miniaturas. Esta acción no se puede deshacer.';
    if (!await _confirm('¿Eliminar definitivamente?', text, 'Eliminar')) {
      return;
    }
    await widget.storage.deletePermanently(ids);
    if (!mounted) return;
    _message('${ids.length} archivos eliminados');
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _selected.isEmpty ? 'Papelera' : '${_selected.length} seleccionados',
        ),
        actions: [
          if (_items.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.select_all),
              tooltip: 'Seleccionar todo',
              onPressed: () =>
                  setState(() => _selected.addAll(_items.map((i) => i.id))),
            ),
          if (_selected.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.restore),
              tooltip: 'Restaurar',
              onPressed: () => _restore(_selected.toList()),
            ),
          if (_selected.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_forever),
              tooltip: 'Eliminar definitivamente',
              onPressed: () => _deleteForever(_selected.toList()),
            ),
          if (_selected.isEmpty && _items.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep_outlined),
              tooltip: 'Vaciar papelera',
              onPressed: () => _deleteForever(_items.map((i) => i.id).toList()),
            ),
        ],
      ),
      bottomNavigationBar: _selected.isEmpty
          ? null
          : SafeArea(
              top: false,
              child: Row(
                children: [
                  Expanded(
                    child: TextButton.icon(
                      onPressed: () => _restore(_selected.toList()),
                      icon: const Icon(Icons.restore),
                      label: const Text('Restaurar'),
                    ),
                  ),
                  Expanded(
                    child: TextButton.icon(
                      onPressed: () => _deleteForever(_selected.toList()),
                      icon: const Icon(Icons.delete_forever),
                      label: const Text('Eliminar'),
                    ),
                  ),
                ],
              ),
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'La papelera está vacía.\n'
                  'Selecciona archivos en la galería y elige «Papelera».',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : GridView.builder(
              padding: const EdgeInsets.all(4),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 4,
                crossAxisSpacing: 4,
              ),
              itemCount: _items.length,
              itemBuilder: (context, index) {
                final item = _items[index];
                final previewPath = item.thumbnailPath ?? item.relativePath;
                final selected = _selected.contains(item.id);
                return GestureDetector(
                  onTap: () => setState(() {
                    if (selected) {
                      _selected.remove(item.id);
                    } else {
                      _selected.add(item.id);
                    }
                  }),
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
                      Container(
                        color: selected
                            ? Colors.indigo.withValues(alpha: 0.45)
                            : Colors.transparent,
                        child: selected
                            ? const Center(
                                child: Icon(
                                  Icons.check_circle,
                                  color: Colors.white,
                                ),
                              )
                            : null,
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
