import 'package:flutter/material.dart';

import 'src/rust/frb_generated.dart';
import 'state/app_state.dart';
import 'theme/expressive.dart';
import 'ui/home_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await RustLib.init();
  final app = AppState();
  await app.loadSettings();
  runApp(LyricsEditorApp(app: app));
}

class LyricsEditorApp extends StatelessWidget {
  const LyricsEditorApp({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app,
        builder: (context, _) => MaterialApp(
<<<<<<< HEAD
          title: 'Lyrics Editor',
=======
          title: 'Expressive Lyric Studio',
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
          debugShowCheckedModeBanner: false,
          theme: Ex.theme(Brightness.light),
          darkTheme: Ex.theme(Brightness.dark, oled: app.oled),
          themeMode: app.oled ? ThemeMode.dark : app.themeMode,
          home: HomeShell(app: app),
        ),
      );
}
