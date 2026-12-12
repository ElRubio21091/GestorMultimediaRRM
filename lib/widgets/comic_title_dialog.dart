import 'package:material_ui/material_ui.dart';

/// Pide el título de un cómic y devuelve el texto limpio, o null si se cancela.
///
/// Se usa al crear o renombrar un cómic y al crear uno desde la selección
/// múltiple de la galería.
Future<String?> askComicTitle(
  BuildContext context, {
  required String title,
  required String action,
  String initial = '',
}) async {
  final result = await showDialog<String>(
    context: context,
    builder: (_) =>
        _ComicTitleDialog(title: title, action: action, initial: initial),
  );
  return (result == null || result.isEmpty) ? null : result;
}

/// Diálogo con su propio `TextEditingController`.
///
/// El controlador se destruye en `dispose()`, cuando el diálogo ya ha salido
/// del árbol. Si se destruyera al completarse `showDialog`, el `TextField`
/// todavía podría estar animándose y saltaría el assert `_dependents.isEmpty`.
class _ComicTitleDialog extends StatefulWidget {
  const _ComicTitleDialog({
    required this.title,
    required this.action,
    required this.initial,
  });

  final String title;
  final String action;
  final String initial;

  @override
  State<_ComicTitleDialog> createState() => _ComicTitleDialogState();
}

class _ComicTitleDialogState extends State<_ComicTitleDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initial);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final clean = _controller.text.trim();
    if (clean.isEmpty) return;
    Navigator.of(context).pop(clean);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 60,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          hintText: 'Título del cómic',
          border: OutlineInputBorder(),
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _submit, child: Text(widget.action)),
      ],
    );
  }
}
