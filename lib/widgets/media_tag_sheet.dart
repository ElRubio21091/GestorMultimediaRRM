import 'package:material_ui/material_ui.dart';

import '../models/media_item.dart';
import '../services/media_storage.dart';
import 'rule_editor.dart';
import 'sheet_body.dart';
import 'tag_input.dart';

/// Abre la hoja de etiquetas de una imagen. Se usa desde el editor de cómics,
/// donde las páginas están ocultas de la galería y no se pueden etiquetar allí.
Future<void> showMediaTagSheet(
  BuildContext context, {
  required MediaStorage storage,
  required MediaItem item,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => MediaTagSheet(storage: storage, item: item),
  );
}

class MediaTagSheet extends StatefulWidget {
  const MediaTagSheet({super.key, required this.storage, required this.item});

  final MediaStorage storage;
  final MediaItem item;

  @override
  State<MediaTagSheet> createState() => _MediaTagSheetState();
}

class _MediaTagSheetState extends State<MediaTagSheet> {
  late final List<String> _tags;
  Map<String, TagKind> _kinds = <String, TagKind>{};
  List<String> _allTags = <String>[];
  TagKind _newKind = TagKind.normal;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tags = widget.item.tags.toList();
    _loadCatalog();
  }

  Future<void> _loadCatalog() async {
    final tags = await widget.storage.loadAllTags();
    final kinds = await widget.storage.loadTagKinds();
    if (!mounted) return;
    setState(() {
      _allTags = tags.where((tag) => !isReservedTag(tag)).toList();
      _kinds = kinds;
      _loading = false;
    });
  }

  /// Refresca solo las etiquetas de la página: las reglas automáticas pueden
  /// haber añadido franquicia o personaje además de la etiqueta escrita.
  Future<void> _reloadTags() async {
    final tags = await widget.storage.loadMediaTags(widget.item.id);
    if (!mounted) return;
    setState(() {
      _tags
        ..clear()
        ..addAll(tags);
    });
  }

  void _message(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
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

  String _labelFor(String tag) {
    if (tag == untaggedTag) return 'Pendiente';
    if (tag == comicTag) return 'Cómic';
    if (tag == multipleTag) return 'Varios personajes (multiple)';
    final kind = _kinds[tag] ?? TagKind.normal;
    return '${kind.label}: $tag';
  }

  Future<void> _changeKind(String tag) async {
    final current = _kinds[tag] ?? TagKind.normal;
    final chosen = await showDialog<TagKind>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: Text('Tipo de «$tag»'),
        children: [
          for (final kind in TagKind.values)
            if (kind != TagKind.comic)
              SimpleDialogOption(
                onPressed: () => Navigator.of(dialogContext).pop(kind),
                child: Row(
                  children: [
                    Icon(_iconFor(kind)),
                    const SizedBox(width: 12),
                    Text(kind.label),
                    if (kind == current) const Icon(Icons.check),
                  ],
                ),
              ),
        ],
      ),
    );
    if (chosen == null || chosen == current || !mounted) return;
    await widget.storage.setTagKind(tag, chosen);
    await _loadCatalog();
  }

  Future<void> _addTag(String tag) async {
    if (isReservedTag(tag) || tag == untaggedTag) {
      _message('Esa etiqueta es interna de la app.');
      return;
    }
    if (_tags.contains(tag)) return;
    final isNew = !_allTags.contains(tag);
    await widget.storage.addTagToMediaWithRules(widget.item.id, tag, _newKind);
    if (!mounted) return;
    await _reloadTags();
    await _loadCatalog();
    if (!isNew || !mounted) return;
    // Recién creada desde este panel: ofrecemos configurar su regla, igual
    // que hace la ficha de etiquetas de la galería.
    await _openRulePrompt(context, tag);
  }

  /// Al crear una etiqueta nueva, abre su regla en ese momento. Se puede
  /// dejar sin regla y seguir etiquetando la página.
  Future<void> _openRulePrompt(BuildContext parentContext, String tag) async {
    final rule = await widget.storage.ruleFor(tag);
    if (!mounted || !parentContext.mounted) return;

    await showModalBottomSheet<void>(
      context: parentContext,
      isScrollControlled: true,
      builder: (ruleContext) {
        return scrollableSheet(
          ruleContext,
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Regla para «$tag»',
                      style: Theme.of(ruleContext).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.check),
                    tooltip: 'Listo',
                    onPressed: () => Navigator.of(ruleContext).pop(),
                  ),
                ],
              ),
              RuleEditor(
                storage: widget.storage,
                source: tag,
                suggestions: _allTags,
                initial: rule,
                onSaved: _loadCatalog,
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _removeTag(String tag) async {
    if (isReservedTag(tag) || tag == untaggedTag) return;
    await widget.storage.removeTagFromMedia(widget.item.id, tag);
    if (!mounted) return;
    await _reloadTags();
  }

  Future<void> _markReviewed() async {
    final changed = await widget.storage.clearUntagged([widget.item.id]);
    if (!mounted) return;
    if (changed == 0) {
      _message('Añade al menos una etiqueta antes de marcarla como revisada.');
      return;
    }
    await _reloadTags();
    _message('Página marcada como revisada');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasPending = _tags.contains(untaggedTag);
    return scrollableSheet(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 160,
              child: Image.file(
                widget.storage.resolve(
                  widget.item.thumbnailPath ?? widget.item.relativePath,
                ),
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => Container(
                  color: Colors.grey.shade800,
                  child: const Center(child: Icon(Icons.broken_image)),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Etiquetas de la página',
                  style: theme.textTheme.titleMedium,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.check),
                tooltip: 'Listo',
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else ...[
            Text(
              'Tipo de la siguiente etiqueta',
              style: theme.textTheme.labelLarge,
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              children: [
                for (final kind in TagKind.values)
                  if (kind != TagKind.comic)
                    ChoiceChip(
                      label: Text(kind.label),
                      avatar: Icon(_iconFor(kind), size: 16),
                      selected: _newKind == kind,
                      onSelected: (_) => setState(() => _newKind = kind),
                    ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 2,
              children: [
                for (final tag in _tags)
                  Chip(
                    label: GestureDetector(
                      onTap: isReservedTag(tag) || tag == untaggedTag
                          ? null
                          : () => _changeKind(tag),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            tag == untaggedTag
                                ? Icons.schedule_outlined
                                : tag == multipleTag
                                ? Icons.groups_outlined
                                : _iconFor(_kinds[tag] ?? TagKind.normal),
                            size: 16,
                          ),
                          const SizedBox(width: 4),
                          Text(_labelFor(tag)),
                        ],
                      ),
                    ),
                    backgroundColor:
                        (tag == untaggedTag
                                ? Colors.amber
                                : _colorFor(_kinds[tag] ?? TagKind.normal))
                            .withValues(alpha: 0.35),
                    onDeleted: isReservedTag(tag) || tag == untaggedTag
                        ? null
                        : () => _removeTag(tag),
                  ),
                if (_tags.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'Sin etiquetas',
                      style: TextStyle(color: Colors.grey),
                    ),
                  ),
              ],
            ),
            if (hasPending) ...[
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _markReviewed,
                  icon: const Icon(Icons.task_alt),
                  label: const Text('Marcar como revisada'),
                ),
              ),
            ],
            const SizedBox(height: 10),
            TagInput(
              suggestions: _allTags
                  .where(
                    (tag) =>
                        !isReservedTag(tag) &&
                        tag != untaggedTag &&
                        !_tags.contains(tag),
                  )
                  .toList(),
              onPick: _addTag,
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Listo'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
