import 'package:material_ui/material_ui.dart';

/// Campo con sugerencias: escribes y aparecen etiquetas existentes.
/// Si no existe, ofrece crearla con el texto escrito.
///
/// Las coincidencias se cortan para que un catálogo enorme no construya
/// cientos de chips; el buscador del gestor de etiquetas es la forma de
/// encontrar una concreta entre muchas.
class TagInput extends StatefulWidget {
  const TagInput({
    super.key,
    required this.suggestions,
    required this.onPick,
    this.createVerb = 'Crear',
  });

  final List<String> suggestions;
  final Future<void> Function(String) onPick;
  final String createVerb;

  @override
  State<TagInput> createState() => _TagInputState();
}

class _TagInputState extends State<TagInput> {
  static const _maxMatches = 30;

  final _controller = TextEditingController();
  String _typed = '';

  String get _query => _typed.trim().toLowerCase();

  List<String> get _matches {
    final q = _query;
    if (q.isEmpty) return widget.suggestions.take(_maxMatches).toList();
    return widget.suggestions
        .where((tag) => tag.toLowerCase().contains(q))
        .take(_maxMatches)
        .toList();
  }

  bool get _canCreate =>
      _query.isNotEmpty && !widget.suggestions.contains(_query);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pick(String tag) async {
    final normalized = tag.trim().toLowerCase();
    if (normalized.isEmpty) return;
    await widget.onPick(normalized);
    _controller.clear();
    if (!mounted) return;
    setState(() => _typed = '');
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _controller,
          onChanged: (value) => setState(() => _typed = value),
          onSubmitted: _pick,
          decoration: const InputDecoration(
            hintText: 'Escribe o elige una etiqueta',
            prefixIcon: Icon(Icons.label_outline),
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          children: [
            if (_canCreate)
              ActionChip(
                avatar: const Icon(Icons.add, size: 16),
                label: Text('${widget.createVerb} «$_query»'),
                onPressed: () => _pick(_query),
              ),
            for (final tag in _matches.take(8))
              ActionChip(label: Text(tag), onPressed: () => _pick(tag)),
          ],
        ),
      ],
    );
  }
}
