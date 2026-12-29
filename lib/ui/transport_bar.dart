import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../state/app_state.dart';
import '../theme/expressive.dart';

class TransportBar extends StatelessWidget {
  const TransportBar({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) => Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        AnimatedContainer(
          duration: Ex.medium,
          curve: Ex.spring,
          decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(app.playing ? 18 : 30)),
          child: IconButton(iconSize: 30, color: cs.onPrimary, tooltip: 'Play / pause (Space)', onPressed: app.togglePlay, icon: Icon(app.playing ? Symbols.pause_rounded : Symbols.play_arrow_rounded, fill: 1)),
        ),
        IconButton(onPressed: () => app.seekBy(-app.seekStepSec * 1000), icon: const Icon(Symbols.fast_rewind_rounded, fill: 1), tooltip: 'Back ${app.seekStepSec} s (←)'),
        IconButton(onPressed: () => app.seekBy(app.seekStepSec * 1000), icon: const Icon(Symbols.fast_forward_rounded, fill: 1), tooltip: 'Forward ${app.seekStepSec} s (→)'),
        ValueListenableBuilder<int>(
          valueListenable: app.pos,
          builder: (_, p, __) => Text('${fmtTs(p)} / ${fmtTs(app.durationMs)}', style: tt.titleMedium?.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
        ),
        ExButton(label: 'Start line (Y)', icon: Symbols.flag_rounded, onPressed: app.startLine),
        ExButton(label: 'Stamp (T)', icon: Symbols.touch_app_rounded, onPressed: app.tapStamp),
        ExButton(label: 'Loop', icon: Symbols.repeat_rounded, selected: app.loopOn, tonal: false, onPressed: app.toggleLoop),
        MenuAnchor(
          builder: (context, ctl, _) => ExButton(label: '${app.speed.toStringAsFixed(2)}×', icon: Symbols.speed_rounded, tonal: false, onPressed: () => ctl.isOpen ? ctl.close() : ctl.open()),
          menuChildren: [SpeedPanel(app: app)],
        ),
      ]),
    );
  }
}

/// Speed menu: a draggable slider with the presets below it. Double-click the slider (or the readout) to reset to 1×.
class SpeedPanel extends StatefulWidget {
  const SpeedPanel({super.key, required this.app});
  final AppState app;
  @override
  State<SpeedPanel> createState() => _SpeedPanelState();
}

class _SpeedPanelState extends State<SpeedPanel> {
  DateTime _lastUp = DateTime.fromMillisecondsSinceEpoch(0);
  double? _drag; // speed shown while the slider is being dragged

  AppState get app => widget.app;

  void _onUp(PointerUpEvent e) {
    final now = DateTime.now();
    if (now.difference(_lastUp).inMilliseconds < 350) {
      setState(() => _drag = null);
      app.setSpeed(1.0);
    }
    _lastUp = now;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return SizedBox(
      width: 340,
      child: ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final speed = _drag ?? app.speed;
          return Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text('Speed', style: tt.titleMedium),
              const Spacer(),
              GestureDetector(onDoubleTap: () => app.setSpeed(1.0), child: Text('${speed.toStringAsFixed(2)}×', style: tt.headlineMedium?.copyWith(color: cs.primary))),
            ]),
            Listener(
              onPointerUp: _onUp,
              child: Slider(
                min: 0.25,
                max: 1.5,
                divisions: 125,
                value: speed.clamp(0.25, 1.5).toDouble(),
                label: '${speed.toStringAsFixed(2)}×',
                // while dragging only the audio engine follows (lock-free); the rest of the app is told once, on release
                onChanged: (v) {
                  setState(() => _drag = v);
                  app.setSpeed(v, commit: false);
                },
                onChangeEnd: (v) {
                  setState(() => _drag = null);
                  app.setSpeed(v);
                },
              ),
            ),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final v in const [0.25, 0.5, 0.75, 1.0]) ExButton(label: '$v×', compact: true, selected: speed == v, onPressed: () => app.setSpeed(v)),
            ]),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('Preserve pitch'),
              subtitle: const Text('Off: the pitch rises and falls with the speed'),
              value: app.preservePitch,
              onChanged: app.setPreservePitch,
            ),
            const SizedBox(height: 4),
            Text('Double-click the slider to go back to 1×', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          ]),
        );
        },
      ),
    );
  }
}
