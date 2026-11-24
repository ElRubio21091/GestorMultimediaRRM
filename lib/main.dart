import 'package:material_ui/material_ui.dart';

import 'screens/home_screen.dart';
import 'services/media_storage.dart';

Future<void> main() async {
  // Necesario para usar plugins antes de runApp.
  WidgetsFlutterBinding.ensureInitialized();

  // Abre (o crea) la carpeta privada y la base de datos antes de mostrar nada.
  final storage = await MediaStorage.open();

  runApp(GestorMultimediaApp(storage: storage));
}

class GestorMultimediaApp extends StatelessWidget {
  const GestorMultimediaApp({super.key, required this.storage});

  final MediaStorage storage;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Gestor multimedia',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.indigo,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: HomeScreen(storage: storage),
    );
  }
}
