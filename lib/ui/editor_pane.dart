import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../state/app_state.dart';
import 'lyrics_panel.dart';
import 'selection_bar.dart';
import 'transport_bar.dart';
import 'waveform_view.dart';

/// Waveform on top, controls under it, lyrics below. Drag the divider to give the waveform more or less room.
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
          child: LayoutBuilder(builder: (context, c) {
            final total = c.maxHeight;
            final maxWave = math.max(140.0, total - 330);
            final waveH = (app.waveFraction * total).clamp(140.0, maxWave).toDouble();
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(height: waveH, child: WaveformView(app: app)),
              SelectionBar(app: app),
              TransportBar(app: app),
              _SplitHandle(
                onDrag: (dy) => app.setWaveFraction(app.waveFraction + dy / total),
                onEnd: app.saveLayout,
              ),
              Expanded(child: LyricsPanel(app: app)),
            ]);
          }),
        );
      },
    );
  }
}

class _SplitHandle extends StatelessWidget {
  const _SplitHandle({required this.onDrag, required this.onEnd});
  final ValueChanged<double> onDrag;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return MouseRegion(
      cursor: SystemMouseCursors.resizeRow,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragUpdate: (d) => onDrag(d.delta.dy),
        onVerticalDragEnd: (_) => onEnd(),
        child: SizedBox(
          height: 18,
          child: Center(child: Container(width: 64, height: 4, decoration: BoxDecoration(color: cs.outlineVariant, borderRadius: BorderRadius.circular(2)))),
        ),
      ),
    );
  }
}
