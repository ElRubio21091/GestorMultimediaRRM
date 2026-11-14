import 'package:material_ui/material_ui.dart';

import '../models/media_item.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // Todos los elementos (de prueba por ahora).
  final List<MediaItem> _allItems = generateTestData();

  // Filtro actual: null = mostrar todo.
  MediaType? _typeFilter;

  // Lista ya filtrada según el chip seleccionado.
  List<MediaItem> get _visibleItems {
    if (_typeFilter == null) return _allItems;
    return _allItems.where((item) => item.type == _typeFilter).toList();
  }

  @override
  Widget build(BuildContext context) {
    final items = _visibleItems;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mi galería'),
      ),
      body: Column(
        children: [
          _buildFilterBar(),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.all(4),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3, // 3 columnas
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

  /// Fila de chips para filtrar por tipo.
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

  /// Una casilla de la cuadrícula.
  Widget _buildTile(MediaItem item) {
    return GestureDetector(
      onTap: () {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Elemento ${item.id} · ${item.tags.join(', ')}'),
            duration: const Duration(seconds: 1),
          ),
        );
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Fondo de color (simula la miniatura)
          Container(color: item.color),
          // Icono de tipo, esquina inferior derecha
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