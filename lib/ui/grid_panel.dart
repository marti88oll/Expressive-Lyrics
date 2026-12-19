import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../state/app_state.dart';
import '../theme/expressive.dart';

/// Floating "Grid & snapping" panel anchored to the bottom-right; the waveform stays live behind it.
Future<void> showGridPanel(BuildContext context, AppState app) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 120),
    pageBuilder: (ctx, _, __) => SafeArea(
      child: Align(
        alignment: Alignment.bottomRight,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 24, 90),
          child: Material(
            elevation: 6,
            color: Theme.of(ctx).colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(24),
            child: SizedBox(width: 360, child: _GridPanel(app: app)),
          ),
        ),
      ),
    ),
  );
}

class _GridPanel extends StatefulWidget {
  const _GridPanel({required this.app});
  final AppState app;
  @override
  State<_GridPanel> createState() => _GridPanelState();
}

class _GridPanelState extends State<_GridPanel> {
  final _bpm = TextEditingController();
  final _offset = TextEditingController();
  final _bpmF = FocusNode();
  final _offF = FocusNode();
  final List<DateTime> _taps = [];

  AppState get app => widget.app;

  @override
  void dispose() {
    _bpm.dispose();
    _offset.dispose();
    _bpmF.dispose();
    _offF.dispose();
    super.dispose();
  }

  String _fmtBpm(double? v) => v == null ? '' : (v % 1 == 0 ? v.toStringAsFixed(0) : v.toStringAsFixed(2));

  void _sync() {
    if (!_bpmF.hasFocus && _bpm.text != _fmtBpm(app.bpm)) _bpm.text = _fmtBpm(app.bpm);
    final o = app.gridOffsetMs.round().toString();
    if (!_offF.hasFocus && _offset.text != o) _offset.text = o;
  }

  void _tap() {
    final now = DateTime.now();
    if (_taps.isNotEmpty && now.difference(_taps.last).inMilliseconds > 2500) _taps.clear();
    _taps.add(now);
    if (_taps.length > 8) _taps.removeAt(0);
    if (_taps.length >= 3) {
      final total = _taps.last.difference(_taps.first).inMilliseconds;
      final avg = total / (_taps.length - 1);
      if (avg > 0) app.setBpm((60000 / avg * 10).round() / 10);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        _sync();
        final hasBpm = app.bpm != null;
        return Padding(
          padding: const EdgeInsets.all(18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Grid & snapping', style: tt.titleLarge),
            const SizedBox(height: 4),
            Text('Without a BPM the grid is hidden and you edit freely.', style: tt.bodySmall),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _bpm,
                  focusNode: _bpmF,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onTapOutside: (_) => _bpmF.unfocus(),
                  decoration: const InputDecoration(labelText: 'BPM'),
                  onChanged: (v) => app.setBpm(double.tryParse(v.replaceAll(',', '.'))),
                ),
              ),
              const SizedBox(width: 8),
              ExButton(label: 'Tap', icon: Symbols.touch_app_rounded, compact: true, onPressed: _tap),
              if (hasBpm) IconButton(tooltip: 'Remove BPM', onPressed: () => app.setBpm(null), icon: const Icon(Symbols.close_rounded)),
            ]),
            if (hasBpm) ...[
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _offset,
                    focusNode: _offF,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                    onTapOutside: (_) => _offF.unfocus(),
                    decoration: const InputDecoration(labelText: 'Offset (ms) of the first beat'),
                    onChanged: (v) {
                      final d = double.tryParse(v.replaceAll(',', '.'));
                      if (d != null) app.setGridOffset(d);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                ExButton(label: '= playhead', compact: true, onPressed: () => app.setGridOffset(app.pos.value.toDouble())),
              ]),
              const SizedBox(height: 10),
              Text('Beats per bar', style: tt.labelLarge),
              const SizedBox(height: 4),
              ExButtonGroup<int>(items: const [(2, '2'), (3, '3'), (4, '4'), (5, '5'), (6, '6'), (7, '7')], value: app.beatsPerBar, onChanged: app.setBeatsPerBar),
            ],
            const Divider(height: 24),
            Text('Snap', style: tt.titleMedium),
            CheckboxListTile(dense: true, contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, title: const Text('Snap to playhead'), value: app.snapToPlayhead, onChanged: (v) => app.setSnapToPlayhead(v ?? false)),
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('Snap to grid'),
              subtitle: hasBpm ? null : const Text('Set a BPM first'),
              value: hasBpm && app.snapToGrid,
              onChanged: hasBpm ? (v) => app.setSnapToGrid(v ?? false) : null,
            ),
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('Snap to transient'),
              subtitle: Text('${app.transients.length} detected in this song'),
              value: app.snapToTransient,
              onChanged: (v) => app.setSnapToTransient(v ?? false),
            ),
          ]),
        );
      },
    );
  }
}
