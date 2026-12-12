import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

import '../services/backup_service.dart';
import '../services/media_storage.dart';

/// Pantalla de copias de seguridad: exportar ZIP e importar ZIP.
class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key, required this.storage});

  final MediaStorage storage;

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  final _passwordController = TextEditingController();
  File? _lastExport;
  String? _status;

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  void _message(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  void _showBusy(String text) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              const CircularProgressIndicator(),
              const SizedBox(width: 16),
              Expanded(child: Text(text)),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _export() async {
    final password = _passwordController.text;
    _showBusy('Creando copia...');
    try {
      final file = await BackupService(widget.storage)
          .export(password: password.isEmpty ? null : password);
      if (!mounted) return;
      Navigator.of(context).pop();
      setState(() {
        _lastExport = file;
        _status = 'Copia creada: ${p.basename(file.path)}';
      });
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop();
      _message('No se pudo exportar: $e');
    }
  }

  Future<String?> _askImportPassword() async {
    final controller = TextEditingController();
    try {
      return await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('¿Está cifrada la copia?'),
          content: TextField(
            controller: controller,
            autofocus: true,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Contraseña (vacía si no tiene)',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(controller.text),
              child: const Text('Importar'),
            ),
          ],
        ),
      );
    } finally {
      controller.dispose();
    }
  }

  Future<void> _import() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );
    if (picked == null || picked.path == null) return;
    final path = picked.path!;

    final password = await _askImportPassword();
    if (password == null || !mounted) return;

    _showBusy('Restaurando copia...');
    try {
      final summary = await BackupService(widget.storage)
          .import(zip: File(path), password: password);
      if (!mounted) return;
      Navigator.of(context).pop();
      setState(() {
        _status =
            'Restaurados: ${summary.restored} · '
            'Ya existían: ${summary.duplicates} · '
            'Cómics: ${summary.comics} · '
            'Errores: ${summary.errors.length}';
      });
      if (summary.errors.isNotEmpty) {
        _message(summary.errors.first);
      }
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop();
      final text =
          e.toString().contains('ArchivePassword') ||
              e.toString().toLowerCase().contains('password')
          ? 'Contraseña incorrecta.'
          : 'No se pudo importar: $e';
      _message(text);
    }
  }

  Future<void> _share() async {
    final file = _lastExport;
    if (file == null) return;
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        subject: 'Copia de la galería privada',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Copia de seguridad')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'La copia se guarda en la carpeta privada de la app. '
            'Los archivos se escriben de uno en uno, sin cargarlos todos '
            'en memoria. Si pones contraseña se cifran con AES-256.',
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _passwordController,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Contraseña para exportar (opcional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _export,
            icon: const Icon(Icons.archive_outlined),
            label: const Text('Exportar copia'),
          ),
          if (_lastExport != null) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _share,
              icon: const Icon(Icons.share),
              label: const Text('Compartir la última copia'),
            ),
          ],
          const SizedBox(height: 32),
          const Divider(),
          const SizedBox(height: 16),
          const Text(
            'Al importar, los archivos se comprueban por SHA-256 y se '
            'fusionan con los que ya tienes: no se borra nada.',
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _import,
            icon: const Icon(Icons.restore),
            label: const Text('Importar copia'),
          ),
          if (_status != null) ...[
            const SizedBox(height: 24),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(_status!),
              ),
            ),
          ],
          const SizedBox(height: 24),
          const Text(
            'Aviso: sin contraseña, cualquiera con el ZIP puede ver los '
            'archivos. Guárdalo en un lugar seguro.',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ],
      ),
    );
  }
}
