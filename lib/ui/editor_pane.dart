import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../theme/expressive.dart';

import '../state/app_state.dart';
import 'lyrics_panel.dart';
import 'selection_bar.dart';
import 'transport_bar.dart';
import 'waveform_view.dart';

/// Waveform on top, controls under it, lyrics below. Drag the divider to give the waveform more or less room.
class EditorPane extends StatefulWidget {
  const EditorPane({super.key, required this.app});
  final AppState app;
  @override
  State<EditorPane> createState() => _EditorPaneState();
}

class _EditorPaneState extends State<EditorPane> {
  /// Smallest height of the waveform (px).
  static const double _minWave = 220;

  // The divider is dragged through this local value: only the waveform's SizedBox rebuilds while dragging. The app (and every
  // listener of it) is told once, when the drag ends.
  late final ValueNotifier<double> _frac = ValueNotifier(widget.app.waveFraction);
  bool _resizing = false;
  AppState get app => widget.app;

  @override
  void dispose() {
    _frac.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        if (app.loading) return const Center(child: ExLoading(label: 'Loading song'));
        if (app.current == null) {
          return Center(child: Text('Open a song from the Library tab\nor drop an audio file here', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineMedium));
        }
        if (!_resizing && _frac.value != app.waveFraction) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && !_resizing) _frac.value = app.waveFraction;
          });
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: LayoutBuilder(builder: (context, c) {
            final total = c.maxHeight;
            final maxWave = math.max(_minWave, total - 330);
            double heightFor(double f) => (f * total).clamp(_minWave, maxWave).toDouble();
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ValueListenableBuilder<double>(
                valueListenable: _frac,
                child: RepaintBoundary(child: WaveformView(app: app)),
                builder: (context, f, child) => SizedBox(height: heightFor(f), child: child),
              ),
              SelectionBar(app: app),
              TransportBar(app: app),
              _SplitHandle(
                onDrag: (dy) {
                  _resizing = true;
                  _frac.value = ((heightFor(_frac.value) + dy) / total).clamp(0.2, 0.85).toDouble();
                },
                onEnd: () {
                  _resizing = false;
                  app.setWaveFraction(_frac.value);
                  app.saveLayout();
                },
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
