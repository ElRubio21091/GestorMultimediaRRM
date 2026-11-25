import 'package:material_ui/material_ui.dart';

/// Cuerpo de los paneles inferiores: se puede desplazar cuando aparece el
/// teclado (evita el "bottom overflowed") y deja hueco para la barra de
/// navegación de Android, para que los botones nunca queden tapados.
Widget scrollableSheet(BuildContext context, Widget child) {
  return SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: child,
    ),
  );
}
