import 'package:flutter/material.dart';

import '../state/app_state.dart';
import 'lyrics_panel.dart';
import 'selection_bar.dart';
import 'transport_bar.dart';
import 'waveform_view.dart';

/// Waveform-first layout: the waveform gets most of the height, everything else is compact.
class EditorPane extends StatelessWidget {
  const EditorPane({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        if (app.loading) return const Center(child: CircularProgressIndicator());
        if (app.current == null) {
          return Center(child: Text('Open a song from the Library tab\nor drop an audio file here', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineMedium));
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(flex: 5, child: WaveformView(app: app)),
            SelectionBar(app: app),
            TransportBar(app: app),
            const SizedBox(height: 8),
            const Divider(),
            const SizedBox(height: 8),
            Expanded(flex: 4, child: LyricsPanel(app: app)),
          ]),
        );
      },
    );
  }
}
