import 'package:material_ui/material_ui.dart';

import 'screens/gallery_home.dart';
import 'services/gallery_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = GalleryStore();
  await store.init();
  runApp(DGalleryApp(store: store));
}

class DGalleryApp extends StatelessWidget {
  final GalleryStore store;
  const DGalleryApp({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF0F766E); // Editorial deep teal — crisp in light & dark modes
    return MaterialApp(
      title: 'DGallery',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.light),
        appBarTheme: const AppBarTheme(centerTitle: false, elevation: 0, scrolledUnderElevation: 1),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark),
        appBarTheme: const AppBarTheme(centerTitle: false, elevation: 0, scrolledUnderElevation: 1),
      ),
      home: DGalleryHomeScreen(store: store),
    );
  }
}
