import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:photo_manager/photo_manager.dart';

import '../models/comic.dart';
import '../models/media_item.dart';
import '../services/media_storage.dart';
import '../widgets/app_cover.dart';
import '../widgets/comic_title_dialog.dart';
import '../widgets/rule_editor.dart';
import '../widgets/sheet_body.dart';
import '../widgets/tag_input.dart';
import 'comics_screen.dart';
import 'picker_screen.dart';
import 'viewer_screen.dart';

/// Valor especial del selector de cómic para indicar «crear uno nuevo».
const _newComicId = -1;

const _dateFilterLabels = <DateFilter, String>{
  DateFilter.all: 'Cualquier fecha',
  DateFilter.today: 'Hoy',
  DateFilter.last7: 'Últimos 7 días',
  DateFilter.last30: 'Últimos 30 días',
  DateFilter.thisYear: 'Este año',
};

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.storage,
    required this.onOpenSettings,
  });

  final MediaStorage storage;
  final VoidCallback onOpenSettings;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<MediaItem> _allItems = [];
  List<String> _allTags = [];
  Map<String, TagKind> _tagKinds = <String, TagKind>{};
  String? _selectedFranchise;
  TagKind _newTagKind = TagKind.normal;
  bool _loading = true;

  // Paginación incremental (keyset por fecha + id).
  static const _pageSize = 80;
  final _scrollController = ScrollController();
  bool _loadingMore = false;
  bool _hasMore = false;
  int _reloadGeneration = 0;

  // Selección múltiple.
  bool _selecting = false;
  final Set<String> _selectedIds = <String>{};

  // Filtros activos.
  MediaType? _typeFilter;
  DateFilter _dateFilter = DateFilter.all;
  final Set<String> _includeTags = <String>{};
  final Set<String> _excludeTags = <String>{};

  int get _activeFilterCount =>
      _includeTags.length +
      _excludeTags.length +
      (_dateFilter == DateFilter.all ? 0 : 1);

  bool get _hasAnyFilter =>
      _typeFilter != null ||
      _dateFilter != DateFilter.all ||
      _includeTags.isNotEmpty ||
      _excludeTags.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  /// Primera página. Se usa al arrancar y cada vez que cambian los filtros.
  Future<void> _reload() async {
    final generation = ++_reloadGeneration;
    final items = await widget.storage.loadAll(
      type: _typeFilter,
      since: _sinceFor(_dateFilter),
      includeTags: _includeTags,
      excludeTags: _excludeTags,
      limit: _pageSize,
    );
    final tags = await widget.storage.loadAllTags();
    final kinds = await widget.storage.loadTagKinds();
    if (!mounted || generation != _reloadGeneration) return;
    setState(() {
      _allItems = List<MediaItem>.from(items);
      _hasMore = items.length == _pageSize;
      // La etiqueta reservada de cómics no se ofrece en filtros ni
      // sugerencias: sus páginas están ocultas de la galería.
      _allTags = tags.where((tag) => tag != comicTag).toList();
      _tagKinds = kinds;
      _selectedIds.clear();
      _loadingMore = false;
      _loading = false;
    });
  }

  /// Página siguiente. Carga de 80 en 80 al acercarse al final del grid.
  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore || _allItems.isEmpty || !mounted) return;
    final generation = _reloadGeneration;
    final last = _allItems.last;
    setState(() => _loadingMore = true);

    try {
      final more = await widget.storage.loadAll(
        type: _typeFilter,
        since: _sinceFor(_dateFilter),
        includeTags: _includeTags,
        excludeTags: _excludeTags,
        limit: _pageSize,
        beforeDate: last.date,
        beforeId: last.id,
      );
      debugPrint(
        'Paginación: cursor=${last.date.millisecondsSinceEpoch}/${last.id}, '
        'recibidos=${more.length}',
      );
      if (!mounted) return;
      if (generation != _reloadGeneration) {
        // Hubo un _reload() mientras cargábamos: descartamos esta página.
        _loadingMore = false;
        return;
      }
      if (more.isEmpty) _showMessage('No hay más archivos');
      setState(() {
        _allItems.addAll(more);
        _hasMore = more.length == _pageSize && more.isNotEmpty;
        _loadingMore = false;
      });
    } catch (e) {
      debugPrint('Paginación: error $e');
      if (!mounted) return;
      _showMessage('No se pudo cargar más: $e');
      setState(() => _loadingMore = false);
    }
  }

  /// Actualiza solo etiquetas y sus tipos (para sugerencias nuevas).
  Future<void> _reloadTags() async {
    final tags = await widget.storage.loadAllTags();
    final kinds = await widget.storage.loadTagKinds();
    if (!mounted) return;
    setState(() {
      _allTags = tags.where((tag) => tag != comicTag).toList();
      _tagKinds = kinds;
    });
  }

  /// Al crear una etiqueta nueva desde un panel, abrimos su regla en el
  /// momento. Se puede dejar sin regla y seguir con el etiquetado.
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
                onSaved: _reloadTags,
              ),
            ],
          ),
        );
      },
    );
  }

  List<String> get _franchises =>
      _tagKinds.entries
          .where((entry) => entry.value == TagKind.franchise)
          .map((entry) => entry.key)
          .toList()
        ..sort();

  Color _tagColor(String tag) => switch (_tagKinds[tag] ?? TagKind.normal) {
    TagKind.franchise => Colors.deepPurple,
    TagKind.character => Colors.teal,
    TagKind.comic => Colors.orange,
    TagKind.normal => Colors.blueGrey,
  };

  IconData _kindIcon(TagKind kind) => switch (kind) {
    TagKind.franchise => Icons.category_outlined,
    TagKind.character => Icons.person_outline,
    TagKind.comic => Icons.auto_stories_outlined,
    TagKind.normal => Icons.label_outline,
  };

  /// Cambia el tipo de una etiqueta ya creada (global: afecta a todas las
  /// imágenes que la usen).
  Future<void> _changeTagKind(
    String tag,
    void Function(void Function()) setSheet,
  ) async {
    final current = _tagKinds[tag] ?? TagKind.normal;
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
                    Icon(_kindIcon(kind)),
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
    await _reloadTags();
    await _reload();
    setSheet(() {});
  }

  DateTime? _sinceFor(DateFilter filter) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    switch (filter) {
      case DateFilter.all:
        return null;
      case DateFilter.today:
        return today;
      case DateFilter.last7:
        return today.subtract(const Duration(days: 6));
      case DateFilter.last30:
        return today.subtract(const Duration(days: 29));
      case DateFilter.thisYear:
        return DateTime(now.year);
    }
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

  // ---------- Selección múltiple ----------

  List<MediaItem> get _selectedItems => _allItems
      .where((item) => _selectedIds.contains(item.id))
      .toList(growable: false);

  void _enterSelection(String? id) {
    setState(() {
      _selecting = true;
      if (id != null) _selectedIds.add(id);
    });
  }

  void _toggleSelection(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  void _exitSelection() {
    setState(() {
      _selecting = false;
      _selectedIds.clear();
    });
  }

  /// Marca todos los archivos ya cargados (una página = 80) para no tener
  /// que tocarlos uno por uno. Los que no estén cargados no se marcan.
  void _selectAllVisible() {
    if (_allItems.isEmpty) return;
    setState(() {
      _selecting = true;
      _selectedIds
        ..clear()
        ..addAll(_allItems.map((item) => item.id));
    });
  }

  /// Quita la marca «Pendientes» a los seleccionados que ya tienen tags.
  /// Los que siguen sin etiquetas se quedan en la lista de trabajo.
  Future<void> _clearPendingFromSelection() async {
    final ids = _selectedIds.toList();
    if (ids.isEmpty) return;
    final count = await widget.storage.clearUntagged(ids);
    if (!mounted) return;
    _exitSelection();
    await _reload();
    if (!mounted) return;
    _showMessage(
      count == 0
          ? 'Ninguno de los seleccionados tiene etiquetas todavía'
          : '$count ${count == 1 ? 'archivo marcado' : 'archivos marcados'} '
                'como revisados',
    );
  }

  /// Añade las imágenes y GIF seleccionados a un cómic existente o a uno
  /// nuevo. Los vídeos no pueden ser páginas y se ignoran con un aviso.
  Future<void> _addSelectionToComic() async {
    final items = _selectedItems;
    if (items.isEmpty) return;

    final images = items
        .where(
          (item) => item.type == MediaType.image || item.type == MediaType.gif,
        )
        .toList(growable: false);
    final skippedVideos = items.length - images.length;
    if (images.isEmpty) {
      _showMessage('Un cómic solo admite imágenes y GIF.');
      return;
    }

    final comics = await widget.storage.loadComics();
    if (!mounted) return;

    final choice = await _pickComicForSelection(comics, images.length);
    if (choice == null || !mounted) return;

    int comicId;
    String comicTitle;
    if (choice == _newComicId) {
      final title = await askComicTitle(
        context,
        title: 'Nuevo cómic',
        action: 'Crear y añadir',
      );
      if (title == null || !mounted) return;
      comicTitle = title;
      comicId = await widget.storage.createComic(title);
    } else {
      comicId = choice;
      comicTitle = 'el cómic';
      for (final comic in comics) {
        if (comic.id == choice) {
          comicTitle = comic.title;
          break;
        }
      }
    }

    final ids = images.map((item) => item.id).toList(growable: false);
    final added = await widget.storage.addPagesToComic(comicId, ids);
    if (!mounted) return;

    _exitSelection();
    await _reload();
    if (!mounted) return;

    final parts = <String>[
      '$added ${added == 1 ? 'imagen añadida' : 'imágenes añadidas'} '
          'a «$comicTitle»',
    ];
    final alreadyThere = ids.length - added;
    if (alreadyThere > 0) {
      parts.add(
        '$alreadyThere '
        '${alreadyThere == 1 ? 'ya estaba' : 'ya estaban'} en el cómic',
      );
    }
    if (skippedVideos > 0) {
      parts.add(
        '$skippedVideos '
        '${skippedVideos == 1 ? 'vídeo ignorado' : 'vídeos ignorados'}',
      );
    }
    _showMessage(parts.join(' · '));
  }

  /// Hoja para elegir el cómic de destino. Devuelve su id, [_newComicId] para
  /// crear uno nuevo, o null si se cancela.
  Future<int?> _pickComicForSelection(List<Comic> comics, int count) {
    return showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(sheetContext).size.height * 0.7,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 8, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          count == 1
                              ? 'Añadir 1 imagen a un cómic'
                              : 'Añadir $count imágenes a un cómic',
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        tooltip: 'Cancelar',
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      ListTile(
                        leading: const Icon(Icons.add),
                        title: const Text('Crear un cómic nuevo'),
                        subtitle: const Text(
                          'Se creará y se añadirán las imágenes.',
                        ),
                        onTap: () =>
                            Navigator.of(sheetContext).pop(_newComicId),
                      ),
                      const Divider(height: 1),
                      if (comics.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'Todavía no hay cómics. Crea el primero.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      for (final comic in comics)
                        ListTile(
                          leading: const Icon(Icons.auto_stories_outlined),
                          title: Text(
                            comic.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            comic.pageCount == 1
                                ? '1 página'
                                : '${comic.pageCount} páginas',
                          ),
                          onTap: () => Navigator.of(sheetContext).pop(comic.id),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<bool> _confirm(String title, String text, String actionLabel) async {
    final ok = await showDialog<bool>(
      context: context,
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
            child: Text(actionLabel),
          ),
        ],
      ),
    );
    return ok == true;
  }

  /// Acumula varias etiquetas (cada una con su tipo) y las aplica a todos los
  /// seleccionados. La hoja no se cierra al añadirlas: muestra también las
  /// etiquetas que ya tienen los seleccionados para poder quitarlas (por
  /// ejemplo «Pendiente») sin perder la selección.
  Future<void> _openBulkTagSheet() async {
    if (_selectedIds.isEmpty) return;

    final pending = <TagEntry>[];
    var kind = TagKind.normal;
    var existing = await widget.storage.tagCountsForMedia(_selectedIds);
    var changed = false;
    String? notice;
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final theme = Theme.of(sheetContext);
            final count = _selectedIds.length;
            final label = pending.length == 1 ? 'etiqueta' : 'etiquetas';

            Future<void> refreshExisting() async {
              final counts = await widget.storage.tagCountsForMedia(
                _selectedIds,
              );
              if (!mounted || !sheetContext.mounted) return;
              setSheetState(() => existing = counts);
            }

            Future<void> apply({bool close = false}) async {
              if (pending.isNotEmpty) {
                final ids = _selectedIds.toList();
                final tags = pending.toList();
                await widget.storage.addTagsToMediaBatch(ids, tags);
                changed = true;
                if (!mounted || !sheetContext.mounted) return;
                setSheetState(() {
                  pending.clear();
                  notice =
                      '${tags.length} ${tags.length == 1 ? 'etiqueta añadida' : 'etiquetas añadidas'} '
                      'a $count ${count == 1 ? 'archivo' : 'archivos'}.';
                });
                await _reloadTags();
                await refreshExisting();
                if (!sheetContext.mounted) return;
              }
              if (close && sheetContext.mounted) {
                Navigator.of(sheetContext).pop();
              }
            }

            Future<void> removeExisting(String tag) async {
              final ids = _selectedIds.toList();
              final removed = tag == untaggedTag
                  ? await widget.storage.clearUntagged(ids)
                  : await widget.storage.removeTagFromMediaBatch(ids, tag);
              if (removed > 0) changed = true;
              if (!mounted || !sheetContext.mounted) return;

              if (removed == 0) {
                setSheetState(() {
                  notice = tag == untaggedTag
                      ? 'Añade al menos una etiqueta antes de quitar «Pendiente».'
                      : 'No se pudo quitar «$tag».';
                });
                return;
              }

              await refreshExisting();
              if (!mounted || !sheetContext.mounted) return;
              setSheetState(() {
                final noun = removed == 1 ? 'archivo' : 'archivos';
                notice = tag == untaggedTag
                    ? '«Pendiente» quitado a $removed $noun.'
                    : '«$tag» quitada a $removed $noun.';
              });
            }

            final existingEntries = existing.entries.toList()
              ..sort((a, b) {
                if (a.key == untaggedTag) return -1;
                if (b.key == untaggedTag) return 1;
                final byCount = b.value.compareTo(a.value);
                if (byCount != 0) return byCount;
                return a.key.toLowerCase().compareTo(b.key.toLowerCase());
              });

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
                          'Etiquetar $count ${count == 1 ? 'archivo' : 'archivos'}',
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.check),
                        tooltip: pending.isEmpty
                            ? 'Cerrar'
                            : 'Aplicar y cerrar',
                        onPressed: () => apply(close: true),
                      ),
                    ],
                  ),
                  if (notice != null) ...[
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(notice!, style: theme.textTheme.bodySmall),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    'Tipo de la siguiente etiqueta',
                    style: theme.textTheme.labelLarge,
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final value in TagKind.values)
                        if (value != TagKind.comic)
                          ChoiceChip(
                            label: Text(value.label),
                            avatar: Icon(_kindIcon(value), size: 16),
                            selected: kind == value,
                            onSelected: (_) =>
                                setSheetState(() => kind = value),
                          ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text('Etiquetas a añadir', style: theme.textTheme.labelLarge),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 2,
                    children: [
                      for (final entry in pending)
                        Chip(
                          backgroundColor: _tagColor(entry.name)
                              .withValues(alpha: 0.35),
                          label: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(_kindIcon(entry.kind), size: 16),
                              const SizedBox(width: 4),
                              Text('${entry.kind.label}: ${entry.name}'),
                            ],
                          ),
                          onDeleted: () =>
                              setSheetState(() => pending.remove(entry)),
                        ),
                      if (pending.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            'Ninguna todavía',
                            style: TextStyle(color: Colors.grey),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TagInput(
                    suggestions: _allTags
                        .where(
                          (tag) =>
                              tag != untaggedTag &&
                              !isReservedTag(tag) &&
                              !pending.any((e) => e.name == tag),
                        )
                        .toList(),
                    onPick: (tag) async {
                      if (tag == untaggedTag || isReservedTag(tag)) {
                        setSheetState(
                          () => notice = 'Esa etiqueta es interna de la app.',
                        );
                        return;
                      }
                      final isNew = !_allTags.contains(tag);
                      setSheetState(() => pending.add(TagEntry(tag, kind)));
                      if (!isNew) return;
                      await _reloadTags();
                      if (!mounted || !sheetContext.mounted) return;
                      await _openRulePrompt(sheetContext, tag);
                    },
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: pending.isEmpty ? null : apply,
                    icon: const Icon(Icons.label_outlined),
                    label: Text(
                      pending.isEmpty
                          ? 'Elige al menos una etiqueta'
                          : 'Añadir ${pending.length} $label sin cerrar',
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Divider(height: 1),
                  const SizedBox(height: 12),
                  Text(
                    'Quitar de los seleccionados',
                    style: theme.textTheme.labelLarge,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Toca la × de una etiqueta para quitarla de todos.',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 2,
                    children: [
                      for (final entry in existingEntries)
                        Chip(
                          backgroundColor:
                              (entry.key == untaggedTag
                                      ? Colors.amber
                                      : _tagColor(entry.key))
                                  .withValues(alpha: 0.35),
                          label: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                entry.key == untaggedTag
                                    ? Icons.schedule_outlined
                                    : _kindIcon(
                                        _tagKinds[entry.key] ?? TagKind.normal,
                                      ),
                                size: 16,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                entry.key == untaggedTag
                                    ? 'Pendiente ${entry.value}/$count'
                                    : '${entry.key} ${entry.value}/$count',
                              ),
                            ],
                          ),
                          onDeleted: () => removeExisting(entry.key),
                        ),
                      if (existingEntries.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            'Los seleccionados no tienen etiquetas.',
                            style: TextStyle(color: Colors.grey),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    if (!mounted || !changed) return;
    _exitSelection();
    await _reload();
  }

  Future<void> _bulkTrash() async {
    final count = _selectedIds.length;
    if (count == 0) return;
    if (!await _confirm(
      '¿Mover a la papelera?',
      '$count archivos dejarán de verse en la galería. '
          'Puedes restaurarlos desde Ajustes → Papelera.',
      'Mover a papelera',
    )) {
      return;
    }
    await widget.storage.setTrashed(_selectedIds.toList(), trashed: true);
    if (!mounted) return;
    _exitSelection();
    await _reload();
    _showMessage('$count archivos movidos a la papelera');
  }

  /// Copia archivos a la galería del sistema sin quitarlos de la app.
  Future<void> _exportToGallery() async {
    final items = _selectedItems;
    if (items.isEmpty) return;
    if (!await _confirm(
      '¿Copiar a la galería del sistema?',
      '${items.length} archivos pasarán a verse en la galería de Android. '
          'Se crea una copia: la app conserva los suyos en privado.',
      'Copiar',
    )) {
      return;
    }
    final permission = await PhotoManager.requestPermissionExtend();
    if (!permission.hasAccess) {
      _showMessage('Permiso de galería denegado.');
      return;
    }

    var ok = 0;
    final errors = <String>[];
    for (final item in items) {
      try {
        final file = widget.storage.resolve(item.relativePath);
        if (item.type == MediaType.video) {
          await PhotoManager.editor.saveVideo(
            file,
            title: item.hash.substring(0, 8),
            creationDate: item.date,
          );
        } else {
          await PhotoManager.editor.saveImageWithPath(
            file.path,
            title: item.hash.substring(0, 8),
            creationDate: item.date,
          );
        }
        ok++;
      } catch (e) {
        errors.add('$e');
      }
    }
    if (!mounted) return;
    _exitSelection();
    _showMessage(
      '$ok copiados a la galería'
      '${errors.isEmpty ? '' : ' · ${errors.length} con error'}',
    );
  }

  // ---------- Interfaz ----------

  Future<void> _openComics() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ComicsScreen(storage: widget.storage),
      ),
    );
    if (!mounted) return;
    // Al volver, recargamos por si la portada o las páginas han cambiado.
    await _reload();
  }

  AppBar _buildAppBar() {
    if (_selecting) {
      return AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: _exitSelection,
          tooltip: 'Cancelar selección',
        ),
        title: Text('${_selectedIds.length} seleccionados'),
        actions: [
          IconButton(
            icon: const Icon(Icons.select_all),
            onPressed: () => setState(
              () => _selectedIds.addAll(_allItems.map((item) => item.id)),
            ),
            tooltip: 'Seleccionar lo cargado',
          ),
        ],
      );
    }
    return AppBar(
      title: const Text('Gestor multimedia'),
      actions: [
        IconButton(
          icon: const Icon(Icons.auto_stories_outlined),
          onPressed: _openComics,
          tooltip: 'Cómics',
        ),
        IconButton(
          icon: const Icon(Icons.checklist_outlined),
          onPressed: () => _enterSelection(null),
          tooltip: 'Seleccionar varias',
        ),
        IconButton(
          icon: Badge(
            isLabelVisible: _activeFilterCount > 0,
            label: Text('$_activeFilterCount'),
            child: const Icon(Icons.filter_list),
          ),
          onPressed: _openFilters,
          tooltip: 'Filtros',
        ),
        IconButton(
          icon: const Icon(Icons.settings_outlined),
          onPressed: widget.onOpenSettings,
          tooltip: 'Seguridad',
        ),
      ],
    );
  }

  Widget _buildSelectionBar() {
    final count = _selectedIds.length;
    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          boxShadow: const [BoxShadow(blurRadius: 8, color: Colors.black26)],
        ),
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: count == 0 ? null : _addSelectionToComic,
                child: const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.auto_stories_outlined),
                    Text('A cómic', style: TextStyle(fontSize: 11)),
                  ],
                ),
              ),
            ),
            Expanded(
              child: InkWell(
                onTap: count == 0 ? null : _openBulkTagSheet,
                child: const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.label_outline),
                    Text('Etiquetar', style: TextStyle(fontSize: 11)),
                  ],
                ),
              ),
            ),
            Expanded(
              child: InkWell(
                onTap: count == 0 ? null : _bulkTrash,
                child: const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.delete_outline),
                    Text('Papelera', style: TextStyle(fontSize: 11)),
                  ],
                ),
              ),
            ),
            Expanded(
              child: InkWell(
                onTap: count == 0 ? null : _exportToGallery,
                child: const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.ios_share),
                    Text('A galería', style: TextStyle(fontSize: 11)),
                  ],
                ),
              ),
            ),
            Expanded(
              child: InkWell(
                onTap: count == 0 ? null : _clearPendingFromSelection,
                child: const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.task_alt),
                    Text('Revisado', style: TextStyle(fontSize: 11)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _allItems;

    return Scaffold(
      appBar: _buildAppBar(),
      bottomNavigationBar: _selecting ? _buildSelectionBar() : null,
      floatingActionButton: _selecting
          ? null
          : FloatingActionButton(
              onPressed: _startImport,
              child: const Icon(Icons.add),
            ),
      body: Column(
        children: [
          AppCover.banner(
            subtitle:
                '${_allItems.length} archivos visibles · '
                'etiquetas por franquicia, personaje y tipo normal',
          ),
          _buildFilterBar(),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : items.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _hasAnyFilter
                            ? 'No hay resultados con estos filtros.'
                            : 'Todavía no hay nada.\nPulsa + para importar.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : NotificationListener<ScrollNotification>(
                    onNotification: (notification) {
                      if (notification is ScrollUpdateNotification &&
                          notification.metrics.extentAfter < 600) {
                        _loadMore();
                      }
                      return false;
                    },
                    child: GridView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.all(4),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            mainAxisSpacing: 4,
                            crossAxisSpacing: 4,
                          ),
                      itemCount: items.length + (_hasMore ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index == items.length) {
                          return Padding(
                            padding: const EdgeInsets.all(16),
                            child: Center(
                              child: _loadingMore
                                  ? const CircularProgressIndicator()
                                  : FilledButton.icon(
                                      onPressed: _loadMore,
                                      icon: const Icon(Icons.expand_more),
                                      label: const Text('Cargar más'),
                                    ),
                            ),
                          );
                        }
                        return _buildTile(items[index]);
                      },
                    ),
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
          onSelected: (_) async {
            setState(() => _typeFilter = type);
            await _reload();
          },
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
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilterChip(
              label: const Text('Pendientes'),
              selected: _includeTags.contains(untaggedTag),
              onSelected: (selected) async {
                setState(() {
                  if (selected) {
                    _excludeTags.remove(untaggedTag);
                    _includeTags.add(untaggedTag);
                  } else {
                    _includeTags.remove(untaggedTag);
                  }
                });
                await _reload();
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ActionChip(
              label: const Text('Sel. todo'),
              onPressed: _allItems.isEmpty ? null : _selectAllVisible,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTile(MediaItem item) {
    final file = widget.storage.resolve(item.relativePath);
    final previewPath = item.thumbnailPath;
    final previewFile = previewPath == null
        ? file
        : widget.storage.resolve(previewPath);

    final selected = _selectedIds.contains(item.id);
    return GestureDetector(
      onTap: () {
        if (_selecting) {
          _toggleSelection(item.id);
          return;
        }
        Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => ViewerScreen(
              storage: widget.storage,
              items: _allItems,
              initialIndex: _allItems.indexOf(item),
              onNearEnd: _loadMore,
            ),
          ),
        );
      },
      onLongPress: () => _enterSelection(item.id),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (item.type == MediaType.video && previewPath == null)
            Container(
              color: Colors.grey.shade900,
              child: const Center(
                child: Icon(Icons.movie, color: Colors.white38, size: 32),
              ),
            )
          else
            Image.file(
              previewFile,
              fit: BoxFit.cover,
              cacheWidth: 300,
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
          if (_selecting)
            Positioned.fill(
              child: Container(
                color: selected
                    ? Colors.indigo.withValues(alpha: 0.45)
                    : Colors.transparent,
                child: selected
                    ? const Center(
                        child: Icon(Icons.check_circle, color: Colors.white),
                      )
                    : null,
              ),
            ),
          // Botón pequeño para editar etiquetas sin abrir el visor.
          if (!_selecting)
            Positioned(
              top: 4,
              right: 4,
              child: Material(
                color: item.tags.isNotEmpty ? Colors.black87 : Colors.black38,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => _openMediaDetails(item),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(Icons.label, color: Colors.white, size: 16),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ---------- Filtros ----------

  /// Elige un personaje al azar entre los que comparten imagen con la
  /// franquicia seleccionada, y deja la galería filtrada por ambos.
  Future<void> _pickRandomCharacter(
    void Function(void Function()) setSheet,
  ) async {
    final franchise = _selectedFranchise;
    if (franchise == null) {
      _showMessage('Elige una franquicia primero.');
      return;
    }
    final characters = await widget.storage.charactersForFranchise(franchise);
    if (characters.isEmpty) {
      _showMessage('No hay personajes etiquetados en «$franchise».');
      return;
    }
    final character = characters[Random().nextInt(characters.length)];
    setSheet(() {
      _includeTags
        ..clear()
        ..add(franchise)
        ..add(character);
    });
    await _reload();
    if (!mounted) return;
    Navigator.of(context).pop();
    _showMessage('Personaje al azar: $character · $franchise');
  }

  Future<void> _openFilters() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            return scrollableSheet(
              sheetContext,
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Text(
                        'Filtros',
                        style: Theme.of(sheetContext).textTheme.titleLarge,
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.check),
                        tooltip: 'Listo',
                        onPressed: () => Navigator.of(sheetContext).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _buildTagSection(
                    label: 'Incluir (debe tener TODAS)',
                    selected: _includeTags,
                    suggestions: _allTags,
                    onAdd: (tag) async {
                      setSheetState(() => _includeTags.add(tag));
                      await _reload();
                    },
                    onRemove: (tag) async {
                      setSheetState(() => _includeTags.remove(tag));
                      await _reload();
                    },
                  ),
                  const SizedBox(height: 12),
                  _buildTagSection(
                    label: 'Excluir (no debe tener NINGUNA)',
                    selected: _excludeTags,
                    suggestions: _allTags,
                    onAdd: (tag) async {
                      setSheetState(() => _excludeTags.add(tag));
                      await _reload();
                    },
                    onRemove: (tag) async {
                      setSheetState(() => _excludeTags.remove(tag));
                      await _reload();
                    },
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.casino_outlined,
                                color: Theme.of(sheetContext)
                                    .colorScheme
                                    .primary,
                              ),
                              const SizedBox(width: 8),
                              const Text('Franquicia → personaje al azar'),
                            ],
                          ),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<String>(
                            initialValue: _selectedFranchise,
                            decoration: const InputDecoration(
                              labelText: 'Franquicia',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            isExpanded: true,
                            items: [
                              for (final franchise in _franchises)
                                DropdownMenuItem(
                                  value: franchise,
                                  child: Text(franchise),
                                ),
                            ],
                            onChanged: (value) =>
                                setSheetState(() => _selectedFranchise = value),
                          ),
                          if (_franchises.isEmpty)
                            const Padding(
                              padding: EdgeInsets.only(top: 8),
                              child: Text(
                                'Marca alguna etiqueta como «Franquicia» '
                                'al editar una imagen.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey,
                                ),
                              ),
                            ),
                          const SizedBox(height: 8),
                          FilledButton.icon(
                            onPressed: _franchises.isEmpty
                                ? null
                                : () => _pickRandomCharacter(setSheetState),
                            icon: const Icon(Icons.shuffle),
                            label: const Text('Elegir personaje al azar'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<DateFilter>(
                    initialValue: _dateFilter,
                    decoration: const InputDecoration(
                      labelText: 'Fecha',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      for (final entry in _dateFilterLabels.entries)
                        DropdownMenuItem(
                          value: entry.key,
                          child: Text(entry.value),
                        ),
                    ],
                    onChanged: (value) async {
                      if (value == null) return;
                      setSheetState(() => _dateFilter = value);
                      await _reload();
                    },
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TextButton(
                        onPressed: () async {
                          setSheetState(() {
                            _includeTags.clear();
                            _excludeTags.clear();
                            _dateFilter = DateFilter.all;
                            _selectedFranchise = null;
                          });
                          await _reload();
                        },
                        child: const Text('Limpiar'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        child: const Text('Listo'),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildTagSection({
    required String label,
    required Set<String> selected,
    required List<String> suggestions,
    required Future<void> Function(String) onAdd,
    required Future<void> Function(String) onRemove,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 2,
          children: [
            for (final tag in selected)
              Chip(
                label: Text(tag),
                backgroundColor: _tagColor(tag).withValues(alpha: 0.35),
                onDeleted: () => onRemove(tag),
              ),
            if (selected.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text('Ninguna', style: TextStyle(color: Colors.grey)),
              ),
          ],
        ),
        const SizedBox(height: 6),
        TagInput(
          suggestions: suggestions.where((t) => !selected.contains(t)).toList(),
          onPick: onAdd,
          createVerb: 'Filtrar',
        ),
      ],
    );
  }

  // ---------- Etiquetas de un archivo ----------

  Future<void> _openMediaDetails(MediaItem item) async {
    final tags = item.tags.toList();
    _newTagKind = TagKind.normal;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            return scrollableSheet(
              sheetContext,
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      height: 180,
                      child: item.type == MediaType.video
                          ? Container(
                              color: Colors.grey.shade900,
                              child: const Center(
                                child: Icon(Icons.movie, size: 48),
                              ),
                            )
                          : Image.file(
                              widget.storage.resolve(item.relativePath),
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) =>
                                  Container(
                                    color: Colors.grey.shade800,
                                    child: const Center(
                                      child: Icon(Icons.broken_image),
                                    ),
                                  ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    item.relativePath.split('/').last,
                    style: Theme.of(sheetContext).textTheme.titleMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '${item.type.name} · ${_formatDate(item.date)} · '
                    '${_formatSize(item.size)}',
                    style: Theme.of(sheetContext).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Etiquetas (toca una para cambiar su tipo)',
                          style: Theme.of(sheetContext).textTheme.labelLarge,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.check),
                        tooltip: 'Listo',
                        onPressed: () => Navigator.of(sheetContext).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final kind in TagKind.values)
                        if (kind != TagKind.comic)
                          ChoiceChip(
                            label: Text(kind.label),
                            avatar: Icon(_kindIcon(kind), size: 16),
                            selected: _newTagKind == kind,
                            onSelected: (_) =>
                                setSheetState(() => _newTagKind = kind),
                          ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final tag in tags)
                        Chip(
                          // Solo el texto cambia el tipo. Si el GestureDetector
                          // envolviera al Chip entero, la X también abriría el
                          // diálogo de tipo y parecería que no se puede quitar.
                          label: GestureDetector(
                            onTap: isReservedTag(tag)
                                ? null
                                : () => _changeTagKind(tag, setSheetState),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  tag == multipleTag
                                      ? Icons.groups_outlined
                                      : _kindIcon(
                                          _tagKinds[tag] ?? TagKind.normal,
                                        ),
                                  size: 16,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  tag == comicTag
                                      ? 'Cómic'
                                      : tag == multipleTag
                                      ? 'Varios personajes (multiple)'
                                      : '${(_tagKinds[tag] ?? TagKind.normal).label}: $tag',
                                ),
                              ],
                            ),
                          ),
                          backgroundColor: _tagColor(tag)
                              .withValues(alpha: 0.35),
                          onDeleted: isReservedTag(tag)
                              ? null
                              : () async {
                                  await widget.storage.removeTagFromMedia(
                                    item.id,
                                    tag,
                                  );
                                  tags.remove(tag);
                                  setSheetState(() {});
                                  await _reload();
                                },
                        ),
                      if (tags.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            'Sin etiquetas',
                            style: TextStyle(color: Colors.grey),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  TagInput(
                    suggestions: _allTags
                        .where((t) => !isReservedTag(t) && !tags.contains(t))
                        .toList(),
                    onPick: (tag) async {
                      if (isReservedTag(tag) || tag == untaggedTag) {
                        _showMessage('Esa etiqueta es interna de la app.');
                        return;
                      }
                      final kind = _newTagKind;
                      final isNew = !_allTags.contains(tag);
                      await widget.storage.addTagToMediaWithRules(
                        item.id,
                        tag,
                        kind,
                      );
                      tags.add(tag);
                      await _reloadTags();
                      setSheetState(() {});
                      await _reload();
                      if (!isNew || !mounted || !sheetContext.mounted) return;
                      await _openRulePrompt(sheetContext, tag);
                    },
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton(
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      child: const Text('Listo'),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  String _formatDate(DateTime value) =>
      value.toLocal().toString().split('.').first.replaceFirst('T', ' ');

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
