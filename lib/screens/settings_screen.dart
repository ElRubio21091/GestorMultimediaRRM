import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/auth_service.dart';
import '../services/media_storage.dart';
import 'backup_screen.dart';
import 'tag_manager_screen.dart';
import 'trash_screen.dart';

/// Ajustes de seguridad: bloqueo con PIN, copias y bloqueo manual.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.storage,
    required this.onAuthChanged,
    required this.onLockNow,
  });

  final MediaStorage storage;
  final VoidCallback onAuthChanged;
  final VoidCallback onLockNow;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _loading = true;
  bool _pinSet = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final pinSet = await AuthService.instance.isPinConfigured();
    if (!mounted) return;
    setState(() {
      _pinSet = pinSet;
      _loading = false;
    });
  }

  void _message(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<String?> _askPin(String title) {
    return showDialog<String>(
      context: context,
      builder: (context) => _PinDialog(title: title),
    );
  }

  Future<void> _setPin({bool changing = false}) async {
    String? current;
    if (changing) {
      current = await _askPin('PIN actual');
      if (current == null) return;
    }

    final first = await _askPin('Nuevo PIN');
    if (first == null) return;
    final second = await _askPin('Repite el nuevo PIN');
    if (second == null) return;
    if (first != second) {
      _message('Los PIN no coinciden.');
      return;
    }

    try {
      await AuthService.instance.setPin(first, currentPin: current);
      await _reload();
      widget.onAuthChanged();
      _message(changing ? 'PIN actualizado.' : 'Bloqueo activado.');
    } on AuthException catch (e) {
      _message(e.message);
    }
  }

  Future<void> _disablePin() async {
    final current = await _askPin('PIN actual');
    if (current == null) return;
    if (!await AuthService.instance.verifyPin(current)) {
      _message('PIN incorrecto.');
      return;
    }
    await AuthService.instance.clearPin();
    await _reload();
    widget.onAuthChanged();
    _message('Bloqueo desactivado.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Seguridad')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.pin_outlined),
                  title: const Text('Bloqueo con PIN'),
                  subtitle: Text(
                    _pinSet
                        ? 'La app pide el PIN al abrir y al volver de fondo.'
                        : 'Sin bloqueo: cualquiera que coja el móvil puede ver la galería.',
                  ),
                  value: _pinSet,
                  onChanged: (value) => value ? _setPin() : _disablePin(),
                ),
                if (_pinSet)
                  ListTile(
                    leading: const Icon(Icons.edit_outlined),
                    title: const Text('Cambiar PIN'),
                    onTap: () => _setPin(changing: true),
                  ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.label_outline),
                  title: const Text('Etiquetas'),
                  subtitle: const Text(
                    'Buscar, cambiar tipo, borrar y reglas automáticas.',
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => TagManagerScreen(storage: widget.storage),
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.delete_outline),
                  title: const Text('Papelera'),
                  subtitle: const Text(
                    'Restaurar o borrar definitivamente lo eliminado.',
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => TrashScreen(storage: widget.storage),
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.backup_outlined),
                  title: const Text('Copia de seguridad'),
                  subtitle: const Text('Exportar o importar un ZIP.'),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => BackupScreen(storage: widget.storage),
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.folder_open_outlined),
                  title: const Text('Reparar biblioteca'),
                  subtitle: const Text(
                    'Vuelve a registrar los archivos de la carpeta privada.',
                  ),
                  onTap: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (dialogContext) => AlertDialog(
                        title: const Text('¿Reparar biblioteca?'),
                        content: const Text(
                          'Se volverán a registrar todos los archivos. '
                          'Puede tardar si hay vídeos grandes.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () =>
                                Navigator.of(dialogContext).pop(false),
                            child: const Text('Cancelar'),
                          ),
                          FilledButton(
                            onPressed: () =>
                                Navigator.of(dialogContext).pop(true),
                            child: const Text('Reparar'),
                          ),
                        ],
                      ),
                    );
                    if (ok != true || !mounted) return;
                    try {
                      final count = await widget.storage.syncFilesystem();
                      if (!mounted) return;
                      _message('$count archivos registrados');
                    } catch (e) {
                      if (!mounted) return;
                      _message('No se pudo reparar: $e');
                    }
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.lock_outline),
                  title: const Text('Bloquear ahora'),
                  subtitle: const Text(
                    'Para probar el bloqueo sin salir de la app.',
                  ),
                  enabled: _pinSet,
                  onTap: widget.onLockNow,
                ),
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Importante: si olvidas el PIN no hay forma de recuperarlo '
                    'sin borrar los datos de la app. Usa la exportación de '
                    'copia de seguridad cuando esté disponible.',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ),
              ],
            ),
    );
  }
}

/// Diálogo pequeño que pide un PIN y libera su controlador al cerrarse.
class _PinDialog extends StatefulWidget {
  const _PinDialog({required this.title});

  final String title;

  @override
  State<_PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends State<_PinDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        obscureText: true,
        keyboardType: TextInputType.number,
        maxLength: AuthService.maxPinLength,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: const InputDecoration(
          labelText: 'PIN (4-6 números)',
          counterText: '',
        ),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('Aceptar'),
        ),
      ],
    );
  }
}
