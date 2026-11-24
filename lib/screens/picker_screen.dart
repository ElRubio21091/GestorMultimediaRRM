import 'package:material_ui/material_ui.dart';
import 'package:photo_manager/photo_manager.dart';

/// Pantalla para elegir archivos de la galería del sistema.
/// Al pulsar "Importar" devuelve la lista de AssetEntity elegidos.
class PickerScreen extends StatefulWidget {
  const PickerScreen({super.key});

  @override
  State<PickerScreen> createState() => _PickerScreenState();
}

class _PickerScreenState extends State<PickerScreen> {
  static const _pageSize = 90;

  final _scroll = ScrollController();
  final List<AssetEntity> _assets = [];
  final Map<String, AssetEntity> _selected =
      {}; // id -> asset (mantiene el orden)

  AssetPathEntity? _album;
  int _page = 0;
  bool _loading = true;
  bool _hasMore = true;
  bool _denied = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 800) {
        _loadMore();
      }
    });
    _init();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final permission = await PhotoManager.requestPermissionExtend();
    if (!mounted) return;
    if (!permission.hasAccess) {
      setState(() {
        _denied = true;
        _loading = false;
      });
      return;
    }

    // Un único álbum con TODO (imágenes y videos).
    final albums = await PhotoManager.getAssetPathList(
      onlyAll: true,
      type: RequestType.common,
      filterOption: FilterOptionGroup(
        orders: [OrderOption(type: OrderOptionType.createDate, asc: false)],
      ),
    );
    if (!mounted) return;

    setState(() {
      _album = albums.isEmpty ? null : albums.first;
      _hasMore = _album != null;
      _loading = false;
    });
    await _loadMore();
  }

  Future<void> _loadMore() async {
    final album = _album;
    if (album == null || _loading || !_hasMore) return;

    setState(() => _loading = true);
    final batch = await album.getAssetListPaged(page: _page, size: _pageSize);
    if (!mounted) return;

    setState(() {
      _assets.addAll(batch);
      _page++;
      _hasMore = batch.length == _pageSize;
      _loading = false;
    });
  }

  void _toggle(AssetEntity asset) {
    setState(() {
      if (_selected.containsKey(asset.id)) {
        _selected.remove(asset.id);
      } else {
        _selected[asset.id] = asset;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _selected.isEmpty
              ? 'Elegir archivos'
              : '${_selected.length} seleccionados',
        ),
        actions: [
          TextButton(
            onPressed: _selected.isEmpty
                ? null
                : () => Navigator.of(context).pop(_selected.values.toList()),
            child: const Text('Importar'),
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_denied) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Sin permiso para ver la galería.\nActívalo en los ajustes de la app.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: PhotoManager.openSetting,
                child: const Text('Abrir ajustes'),
              ),
            ],
          ),
        ),
      );
    }

    if (_assets.isEmpty) {
      return Center(
        child: _loading
            ? const CircularProgressIndicator()
            : const Text('No hay imágenes ni videos'),
      );
    }

    return GridView.builder(
      controller: _scroll,
      padding: const EdgeInsets.all(2),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: 2,
        crossAxisSpacing: 2,
      ),
      itemCount: _assets.length,
      itemBuilder: (context, index) {
        final asset = _assets[index];
        return _AssetTile(
          key: ValueKey(asset.id),
          asset: asset,
          selected: _selected.containsKey(asset.id),
          onTap: () => _toggle(asset),
        );
      },
    );
  }
}

/// Una miniatura de la galería del sistema.
class _AssetTile extends StatefulWidget {
  const _AssetTile({
    super.key,
    required this.asset,
    required this.selected,
    required this.onTap,
  });

  final AssetEntity asset;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_AssetTile> createState() => _AssetTileState();
}

class _AssetTileState extends State<_AssetTile> {
  // Se pide una sola vez (si estuviera en build, se repetiría en cada redibujado).
  late final _thumb = widget.asset.thumbnailDataWithSize(
    const ThumbnailSize(250, 250),
  );

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          FutureBuilder(
            future: _thumb,
            builder: (context, snapshot) {
              final data = snapshot.data;
              if (data == null) return Container(color: Colors.grey.shade800);
              return Image.memory(
                data,
                fit: BoxFit.cover,
                gaplessPlayback: true,
              );
            },
          ),
          if (widget.asset.type == AssetType.video)
            const Positioned(
              left: 4,
              bottom: 4,
              child: Icon(Icons.videocam, size: 18, color: Colors.white),
            ),
          if (widget.selected) ...[
            Container(color: Colors.black45),
            Positioned(
              top: 4,
              right: 4,
              child: Icon(
                Icons.check_circle,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
