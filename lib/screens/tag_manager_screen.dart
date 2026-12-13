import 'package:material_ui/material_ui.dart';

import '../models/media_item.dart';
import '../models/tag_rule.dart';
import '../services/media_storage.dart';
import '../widgets/rule_editor.dart';
import '../widgets/sheet_body.dart';

/// Ajustes → Etiquetas: buscar, cambiar el tipo, borrar globalmente y
/// configurar reglas «al añadir X, añadir también Y y Z».
class TagManagerScreen extends StatefulWidget {
  const TagManagerScreen({super.key, required this.storage});

  final MediaStorage storage;

  @override
  State<TagManagerScreen> createState() => _TagManagerScreenState();
}

class _TagManagerScreenState extends State<TagManagerScreen> {
  static const _pageSize = 100;

  final _searchController = TextEditingController();
  List<TagCatalogEntry> _entries = [];
  List<String> _allNames = [];
  Map<String, TagRule> _rules = <String, TagRule>{};
  String _query = '';
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final results = await Future.wait([
      widget.storage.loadTagCatalog(query: _query, limit: _pageSize),
      widget.storage.loadRules(),
      widget.storage.loadAllTags(),
    ]);
    if (!mounted) return;
    final entries = results[0] as List<TagCatalogEntry>;
    final rules = results[1] as List<TagRule>;
    setState(() {
      _entries = List<TagCatalogEntry>.from(entries);
      _hasMore = entries.length == _pageSize;
      _rules = {for (final rule in rules) rule.source: rule};
      _allNames = results[2] as List<String>;
      _loading = false;
    });
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore || !mounted) return;
    _loadingMore = true;
    try {
      final more = await widget.storage.loadTagCatalog(
        query: _query,
        limit: _pageSize,
        offset: _entries.length,
      );
      if (!mounted) return;
      setState(() {
        _entries.addAll(more);
        _hasMore = more.length == _pageSize;
      });
    } finally {
      _loadingMore = false;
    }
  }

  void _message(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<bool> _confirm(
    BuildContext ctx,
    String title,
    String text,
    String action,
  ) async {
    final ok = await showDialog<bool>(
      context: ctx,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
    return ok == true;
  }

  IconData _iconFor(TagKind kind) => switch (kind) {
    TagKind.franchise => Icons.movie_outlined,
    TagKind.character => Icons.person_outline,
    TagKind.comic => Icons.auto_stories_outlined,
    TagKind.normal => Icons.label_outline,
  };

  Color _colorFor(TagKind kind, BuildContext context) => switch (kind) {
    TagKind.franchise => Colors.deepPurple,
    TagKind.character => Colors.green,
    TagKind.comic => Colors.orange,
    TagKind.normal => Theme.of(context).colorScheme.outline,
  };

  Future<void> _createTag() async {
    final controller = TextEditingController();
    var kind = TagKind.normal;
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            title: const Text('Nueva etiqueta'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: controller,
                  autofocus: true,
                  decoration: const InputDecoration(
                    hintText: 'Nombre de la etiqueta',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final value in TagKind.values)
                      if (value != TagKind.comic)
                        ChoiceChip(
                          label: Text(value.label),
                          avatar: Icon(_iconFor(value), size: 16),
                          selected: kind == value,
                          onSelected: (_) => setDialogState(() => kind = value),
                        ),
                  ],
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Crear'),
              ),
            ],
          ),
        ),
      );
      if (ok != true || !mounted) return;
      final name = controller.text.trim().toLowerCase();
      if (name.isEmpty) return;
      await widget.storage.createTag(name, kind);
      await _reload();
      if (!mounted) return;
      _message('Etiqueta «$name» creada');
    } finally {
      controller.dispose();
    }
  }

  Future<void> _openTagSheet(TagCatalogEntry entry) async {
    var kind = entry.kind;
    var rule = _rules[entry.name];

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final theme = Theme.of(sheetContext);
            final ruleExtras = (rule?.extras ?? const <TagEntry>[])
                .where((extra) => !isReservedTag(extra.name))
                .toList(growable: false);
            return scrollableSheet(
              sheetContext,
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          entry.name,
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.check),
                        tooltip: 'Listo',
                        onPressed: () => Navigator.of(sheetContext).pop(),
                      ),
                    ],
                  ),
                  Text(
                    '${entry.useCount} imágenes',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  if (isReservedTag(entry.name))
                    Text(
                      entry.name == comicTag
                          ? 'Etiqueta reservada: se añade y se quita sola al '
                                'gestionar los cómics. Aquí solo puedes verla.'
                          : 'Etiqueta reservada: se añade sola cuando la '
                                'imagen tiene 2 o más personajes. Aquí solo '
                                'puedes verla.',
                      style: theme.textTheme.bodySmall,
                    )
                  else ...[
                    Text('Tipo', style: theme.textTheme.labelLarge),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final value in TagKind.values)
                          if (value != TagKind.comic)
                            ChoiceChip(
                              label: Text(value.label),
                              avatar: Icon(_iconFor(value), size: 16),
                              selected: kind == value,
                              onSelected: (_) async {
                                setSheetState(() => kind = value);
                                await widget.storage.setTagKind(
                                  entry.name,
                                  value,
                                );
                                if (!mounted || !sheetContext.mounted) {
                                  return;
                                }
                                await _reload();
                                _message('Tipo actualizado');
                              },
                            ),
                      ],
                    ),
                    RuleEditor(
                      storage: widget.storage,
                      source: entry.name,
                      suggestions: _allNames,
                      initial: rule,
                      onSaved: () async {
                        await _reload();
                        final latest = await widget.storage.ruleFor(entry.name);
                        if (!mounted || !sheetContext.mounted) return;
                        setSheetState(() => rule = latest);
                      },
                    ),
                    if (ruleExtras.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: entry.useCount == 0
                            ? null
                            : () async {
                                final names = ruleExtras
                                    .map((extra) => extra.name)
                                    .join(', ');
                                final ok = await _confirm(
                                  sheetContext,
                                  '¿Aplicar la regla a las imágenes existentes?',
                                  'Se añadirán «$names» a las '
                                      '${entry.useCount} imágenes que ya '
                                      'tienen «${entry.name}». No se quita '
                                      'ninguna etiqueta.',
                                  'Aplicar',
                                );
                                if (!ok || !sheetContext.mounted) return;
                                final added = await widget.storage
                                    .applyRuleToExisting(entry.name);
                                if (!mounted || !sheetContext.mounted) return;
                                await _reload();
                                if (!mounted || !sheetContext.mounted) return;
                                _message(
                                  added == 0
                                      ? 'No faltaba ninguna etiqueta por añadir.'
                                      : 'Regla aplicada: $added etiquetas añadidas.',
                                );
                              },
                        icon: const Icon(Icons.playlist_add_check),
                        label: Text(
                          entry.useCount == 0
                              ? 'Aplicar regla (sin imágenes)'
                              : 'Aplicar regla a ${entry.useCount} imágenes',
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.colorScheme.error,
                      ),
                      onPressed: () async {
                        final inRules = _rules.values
                            .where(
                              (r) => r.extras.any((e) => e.name == entry.name),
                            )
                            .length;
                        final text =
                            'Se quitará de ${entry.useCount} imágenes'
                            '${inRules > 0 ? ' y de $inRules reglas' : ''}. '
                            'Esta acción no se puede deshacer.';
                        final ok = await _confirm(
                          sheetContext,
                          '¿Borrar la etiqueta «${entry.name}»?',
                          text,
                          'Borrar',
                        );
                        if (!ok || !sheetContext.mounted) return;
                        await widget.storage.deleteTagGlobally(entry.name);
                        if (!mounted || !sheetContext.mounted) return;
                        Navigator.of(sheetContext).pop();
                        await _reload();
                        _message('Etiqueta «${entry.name}» borrada');
                      },
                      icon: const Icon(Icons.delete_forever_outlined),
                      label: const Text('Borrar etiqueta globalmente'),
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Etiquetas'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_outlined),
            tooltip: 'Nueva etiqueta',
            onPressed: _createTag,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (value) {
                      _query = value.trim().toLowerCase();
                      _reload();
                    },
                    decoration: const InputDecoration(
                      hintText: 'Buscar etiqueta',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                Expanded(
                  child: _entries.isEmpty
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Text(
                              'No hay etiquetas que coincidan.\n'
                              'Puedes crear una con +.',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        )
                      : ListView.builder(
                          itemCount: _entries.length + (_hasMore ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (index == _entries.length) {
                              return Padding(
                                padding: const EdgeInsets.all(16),
                                child: Center(
                                  child: TextButton(
                                    onPressed: _loadingMore ? null : _loadMore,
                                    child: Text(
                                      _loadingMore
                                          ? 'Cargando...'
                                          : 'Cargar más',
                                    ),
                                  ),
                                ),
                              );
                            }
                            final entry = _entries[index];
                            final rule = _rules[entry.name];
                            final subtitle = StringBuffer(
                              '${entry.kind.label} · ${entry.useCount} imágenes',
                            );
                            if (rule != null && rule.extras.isNotEmpty) {
                              subtitle.write(
                                ' · → ${rule.extras.map((e) => e.name).join(', ')}',
                              );
                            }
                            return ListTile(
                              leading: CircleAvatar(
                                backgroundColor: _colorFor(
                                  entry.kind,
                                  context,
                                ).withValues(alpha: 0.25),
                                child: Icon(
                                  _iconFor(entry.kind),
                                  color: _colorFor(entry.kind, context),
                                  size: 20,
                                ),
                              ),
                              title: Text(entry.name),
                              subtitle: Text(
                                subtitle.toString(),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => _openTagSheet(entry),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}
