import 'package:material_ui/material_ui.dart';
import 'package:photo_manager/photo_manager.dart';

import '../models/media_item.dart';
import '../services/media_storage.dart';
import 'picker_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.storage});

  final MediaStorage storage;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<MediaItem> _allItems = [];
  bool _loading = true;

  // Filtro actual: null = mostrar todo.
  MediaType? _typeFilter;

  List<MediaItem> get _visibleItems {
    if (_typeFilter == null) return _allItems;
    return _allItems.where((item) => item.type == _typeFilter).toList();
  }

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final items = await widget.storage.loadAll();
    if (!mounted) return;
    setState(() {
      _allItems = items;
      _loading = false;
    });
  }

  // ---------- Importación ----------

  Future<void> _startImport() async {
    // 1. El usuario elige archivos en nuestra pantalla de selección.
    final selected = await Navigator.of(context).push<List<AssetEntity>>(
      MaterialPageRoute(builder: (_) => const PickerScreen()),
    );
    if (selected == null || selected.isEmpty || !mounted) return;

    // 2. Se copian uno a uno, mostrando el progreso.
    final progress = ValueNotifier<int>(0);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: ValueListenableBuilder<int>(
            valueListenable: progress,
            builder: (context, done, _) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                LinearProgressIndicator(value: done / selected.length),
                const SizedBox(height: 16),
                Text('Importando $done de ${selected.length}'),
              ],
            ),
          ),
        ),
      ),
    );

    final results = <ImportResult>[];
    for (final asset in selected) {
      results.add(await widget.storage.importAsset(asset));
      progress.value = results.length;
    }
    progress.dispose();

    if (!mounted) return;
    Navigator.of(context).pop(); // cierra el diálogo de progreso
    await _reload();
    if (!mounted) return;

    // 3. Resumen.
    final ok = results.where((r) => r.success).toList();
    final duplicates = ok.where((r) => r.duplicate).length;
    final failed = results.length - ok.length;
    _showMessage(
      '${ok.length - duplicates} importados'
      '${duplicates > 0 ? ', $duplicates ya existían' : ''}'
      '${failed > 0 ? ', $failed con error' : ''}',
    );

    // 4. Solo se ofrece borrar lo que se ha copiado Y verificado.
    if (ok.isNotEmpty) await _offerDeleteOriginals(ok);
  }

  Future<void> _offerDeleteOriginals(List<ImportResult> ok) async {
    final delete = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Borrar los originales?'),
        content: Text(
          '${ok.length} archivos están copiados y verificados en la app. '
          'Si los borras de la galería, Android te pedirá confirmación. '
          'En Android 11 o superior van a la papelera de la galería.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Conservar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Borrar originales'),
          ),
        ],
      ),
    );
    if (delete != true) return;

    final deletedIds = await PhotoManager.editor.deleteWithIds(
      ok.map((r) => r.assetId).toList(),
    );
    if (!mounted) return;
    _showMessage(
      deletedIds.isEmpty
          ? 'No se borró ningún original'
          : '${deletedIds.length} originales enviados a la papelera',
    );
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  // ---------- Interfaz ----------

  @override
  Widget build(BuildContext context) {
    final items = _visibleItems;

    return Scaffold(
      appBar: AppBar(title: const Text('Mi galería')),
      floatingActionButton: FloatingActionButton(
        onPressed: _startImport,
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          _buildFilterBar(),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : items.isEmpty
                    ? const Center(
                        child: Text(
                          'Todavía no hay nada.\nPulsa + para importar.',
                          textAlign: TextAlign.center,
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
                        itemCount: items.length,
                        itemBuilder: (context, index) => _buildTile(items[index]),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterBar() {
    Widget chip(String label, MediaType? type) {
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(label),
          selected: _typeFilter == type,
          onSelected: (_) => setState(() => _typeFilter = type),
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          chip('Todo', null),
          chip('Imágenes', MediaType.image),
          chip('Videos', MediaType.video),
          chip('GIFs', MediaType.gif),
        ],
      ),
    );
  }

  Widget _buildTile(MediaItem item) {
    final file = widget.storage.resolve(item.relativePath);

    return GestureDetector(
      onTap: () => _showMessage(item.relativePath),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (item.type == MediaType.video)
            // Los videos no tienen miniatura hasta el paso 6.
            Container(
              color: Colors.grey.shade900,
              child: const Center(
                child: Icon(Icons.movie, color: Colors.white38, size: 32),
              ),
            )
          else
            Image.file(
              file,
              fit: BoxFit.cover,
              cacheWidth: 300, // decodifica pequeño para ahorrar memoria
              errorBuilder: (context, error, stackTrace) => Container(
                color: Colors.grey.shade800,
                child: const Center(child: Icon(Icons.broken_image)),
              ),
            ),
          if (item.type != MediaType.image)
            Positioned(
              right: 4,
              bottom: 4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Icon(
                  item.type == MediaType.video ? Icons.play_arrow : Icons.gif,
                  color: Colors.white,
                  size: 18,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
