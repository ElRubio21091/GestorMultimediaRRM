import 'package:material_ui/material_ui.dart';

import '../models/media_item.dart';
import '../models/tag_rule.dart';
import '../services/media_storage.dart';
import 'tag_input.dart';

/// Editor de la regla automática de una etiqueta: al añadir [source] a mano,
/// se añaden también las etiquetas extra elegidas.
///
/// Se usa desde el gestor de etiquetas y desde el panel donde se crea una
/// etiqueta nueva, para no duplicar la interfaz en dos sitios.
class RuleEditor extends StatefulWidget {
  const RuleEditor({
    super.key,
    required this.storage,
    required this.source,
    required this.suggestions,
    this.initial,
    required this.onSaved,
  });

  final MediaStorage storage;
  final String source;
  final List<String> suggestions;
  final TagRule? initial;

  /// Se llama después de guardar o quitar la regla, para recargar el catálogo.
  final Future<void> Function() onSaved;

  @override
  State<RuleEditor> createState() => _RuleEditorState();
}

class _RuleEditorState extends State<RuleEditor> {
  late List<TagEntry> _extras;
  late TagKind _extraKind;

  @override
  void initState() {
    super.initState();
    _extras = (widget.initial?.extras ?? <TagEntry>[])
        .where((extra) => !isReservedTag(extra.name))
        .toList();
    _extraKind = TagKind.normal;
  }

  IconData _iconFor(TagKind kind) => switch (kind) {
    TagKind.franchise => Icons.movie_outlined,
    TagKind.character => Icons.person_outline,
    TagKind.comic => Icons.auto_stories_outlined,
    TagKind.normal => Icons.label_outline,
  };

  Color _colorFor(TagKind kind) => switch (kind) {
    TagKind.franchise => Colors.deepPurple,
    TagKind.character => Colors.green,
    TagKind.comic => Colors.orange,
    TagKind.normal => Theme.of(context).colorScheme.outline,
  };

  Future<void> _save() async {
    await widget.storage.saveTagRule(widget.source, _extras);
    await widget.onSaved();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(_extras.isEmpty ? 'Regla eliminada' : 'Regla guardada'),
        ),
      );
  }

  Future<void> _remove() async {
    await widget.storage.removeTagRule(widget.source);
    setState(() => _extras.clear());
    await widget.onSaved();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Regla quitada')));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 24),
        Text(
          'Al añadir «${widget.source}», añadir también',
          style: theme.textTheme.labelLarge,
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 2,
          children: [
            for (final extra in _extras)
              Chip(
                label: Text('${extra.kind.label}: ${extra.name}'),
                avatar: Icon(
                  _iconFor(extra.kind),
                  size: 16,
                  color: _colorFor(extra.kind),
                ),
                onDeleted: () => setState(() => _extras.remove(extra)),
              ),
            if (_extras.isEmpty)
              const Text(
                'Sin regla: esta etiqueta no añade nada automáticamente.',
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Tipo de las nuevas etiquetas extra',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          children: [
            for (final value in TagKind.values)
              if (value != TagKind.comic)
                ChoiceChip(
                  label: Text(value.label),
                  selected: _extraKind == value,
                  onSelected: (_) => setState(() => _extraKind = value),
                ),
          ],
        ),
        const SizedBox(height: 8),
        TagInput(
          createVerb: 'Añadir a la regla',
          suggestions: widget.suggestions
              .where(
                (name) =>
                    name != widget.source &&
                    !isReservedTag(name) &&
                    !_extras.any((e) => e.name == name),
              )
              .toList(),
          onPick: (name) async {
            if (isReservedTag(name)) {
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  const SnackBar(
                    content: Text('Esa etiqueta la gestiona la app sola.'),
                  ),
                );
              return;
            }
            setState(() => _extras.add(TagEntry(name, _extraKind)));
          },
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.save_outlined),
                label: const Text('Guardar regla'),
              ),
            ),
            if (widget.initial != null)
              TextButton(onPressed: _remove, child: const Text('Quitar regla')),
          ],
        ),
      ],
    );
  }
}
