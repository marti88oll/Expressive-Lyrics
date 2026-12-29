import 'package:flutter/material.dart';
import 'package:window_manager/legacy.dart';

import 'src/rust/frb_generated.dart';
import 'state/app_state.dart';
import 'theme/expressive.dart';
import 'ui/home_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await RustLib.init();
  // No OS title bar: the app draws its own window controls in the top bar.
  await windowManager.ensureInitialized();
  await windowManager.waitUntilReadyToShow(const WindowOptions(titleBarStyle: TitleBarStyle.hidden, title: 'Expressive Lyric Studio', minimumSize: Size(1100, 700)), () async {
    await windowManager.show();
    await windowManager.focus();
  });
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
      title: 'Expressive Lyric Studio',
      debugShowCheckedModeBanner: false,
      theme: Ex.theme(Brightness.light),
      darkTheme: Ex.theme(Brightness.dark, oled: app.oled),
      themeMode: app.oled ? ThemeMode.dark : app.themeMode,
      home: HomeShell(app: app),
    ),
  );
}
