import 'package:material_ui/material_ui.dart';

import 'screens/home_screen.dart';
import 'screens/lock_screen.dart';
import 'screens/settings_screen.dart';
import 'services/auth_service.dart';
import 'services/media_storage.dart';

/// Decide si se muestra la galería o la pantalla de bloqueo con PIN.
///
/// También vigila el ciclo de vida: al enviar la app a segundo plano se cierran
/// las pantallas abiertas y se exige el PIN de nuevo al volver.
class AppGate extends StatefulWidget {
  const AppGate({super.key, required this.storage});

  final MediaStorage storage;

  @override
  State<AppGate> createState() => _AppGateState();
}

class _AppGateState extends State<AppGate> with WidgetsBindingObserver {
  bool _ready = false;
  bool _pinConfigured = false;
  bool _locked = false;
  int _mediaRevision =
      0; // cambia al volver de Ajustes para recargar la galería

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Vuelve a leer si hay PIN (inicio y ajustes).
  /// [relock] es false cuando acabamos de desbloquear: no queremos volver
  /// a bloquear justo después de que el usuario haya introducido el PIN.
  Future<void> _refresh({bool relock = true}) async {
    final configured = await AuthService.instance.isPinConfigured();

    if (!mounted) return;
    setState(() {
      _pinConfigured = configured;
      if (relock) _locked = configured;
      _ready = true;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.hidden) {
      _lock();
    }
  }

  /// Bloquea y cierra cualquier visor, diálogo o pantalla abierta para que
  /// no quede contenido a la vista al volver de segundo plano.
  void _lock() {
    if (!_pinConfigured || !mounted) return;
    Navigator.of(
      context,
      rootNavigator: true,
    ).popUntil((route) => route.isFirst);
    setState(() => _locked = true);
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => SettingsScreen(
          storage: widget.storage,
          onAuthChanged: () => _refresh(),
          onLockNow: _lock,
        ),
      ),
    );
    if (mounted) {
      await _refresh();
      // La papelera puede haber cambiado: se recrea HomeScreen para que
      // vuelva a consultar la primera página.
      setState(() => _mediaRevision++);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_locked) {
      return LockScreen(
        onUnlocked: () {
          setState(() => _locked = false);
          _refresh(relock: false);
        },
      );
    }

    return HomeScreen(
      key: ValueKey<int>(_mediaRevision),
      storage: widget.storage,
      onOpenSettings: _openSettings,
    );
  }
}
