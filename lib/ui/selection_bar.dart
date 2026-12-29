import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../state/app_state.dart';
import '../theme/expressive.dart';
import 'dialogs.dart';
import 'menus.dart';
import 'suggest_field.dart';

/// Edits whatever is selected on the waveform: text, exact start/end time, singer, nudges.
/// With several items selected it offers the actions that apply to all of them.
class SelectionBar extends StatefulWidget {
  const SelectionBar({super.key, required this.app});
  final AppState app;
  @override
  State<SelectionBar> createState() => _SelectionBarState();
}

class _SelectionBarState extends State<SelectionBar> {
  final _text = TextEditingController();
  final _time = TextEditingController();
  final _end = TextEditingController();
  final _textFocus = FocusNode();
  final _timeFocus = FocusNode();
  final _endFocus = FocusNode();

  AppState get app => widget.app;

  @override
  void dispose() {
    _text.dispose();
    _time.dispose();
    _end.dispose();
    _textFocus.dispose();
    _timeFocus.dispose();
    _endFocus.dispose();
    super.dispose();
  }

  void _sync() {
    if (!_textFocus.hasFocus && _text.text != app.selectedText) _text.text = app.selectedText;
    final t = app.selectedTime;
    final ts = t == null ? '' : fmtTs(t);
    if (!_timeFocus.hasFocus && _time.text != ts) _time.text = ts;
    final e = app.selectedEnd;
    final es = e == null ? '' : fmtTs(e);
    if (!_endFocus.hasFocus && _end.text != es) _end.text = es;
  }

  Widget _timeField(TextEditingController c, FocusNode f, String label, void Function(int?) onValue) => SizedBox(
        width: 112,
        child: TextField(
          controller: c,
          focusNode: f,
          textAlign: TextAlign.center,
          onTapOutside: (_) => f.unfocus(),
          decoration: InputDecoration(labelText: label, hintText: 'mm:ss.xx'),
          onSubmitted: (v) {
            if (v.trim().isEmpty) {
              onValue(null);
            } else {
              final ms = parseTs(v);
              if (ms != null) onValue(ms);
            }
            f.unfocus();
          },
        ),
      );

  List<Widget> _nudges() => [
        for (final d in const [-100, -10, 10, 100]) ExButton(label: '${d > 0 ? '+' : ''}$d', compact: true, tonal: false, onPressed: () => app.nudgeSelected(d)),
      ];

  Widget _moreMenu() => Builder(
        builder: (ctx) => IconButton(
          tooltip: 'More actions',
          icon: const Icon(Symbols.more_horiz_rounded),
          onPressed: () {
            final box = ctx.findRenderObject() as RenderBox;
            showLineMenu(ctx, app, box.localToGlobal(Offset(0, box.size.height)), app.selLine, word: app.selWord);
          },
        ),
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        if (!app.hasSelection) {
          return SizedBox(
            height: 52,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Click a line or word on the waveform to edit it · Ctrl+click adds, Shift+click selects a range · drag to retime · double-click to rename · right-click for more', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
            ),
          );
        }
        // ---- several items selected ----
        if (app.selCount > 1) {
          final lines = app.selLines;
          final anyMain = lines.any((i) => !app.lines[i].line.isBg);
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Chip(avatar: const Icon(Symbols.checklist_rounded, size: 18), label: Text('${app.selCount} selected'), side: BorderSide(color: Ex.accent.withValues(alpha: 0.8))),
              if (app.singersEnabled && anyMain) ...[
                for (final v in const ['v1', 'v2']) ExButton(label: v, compact: true, tonal: false, onPressed: () => app.setVoiceSelected(v)),
                ExButton(label: 'No singer', compact: true, tonal: false, onPressed: () => app.setVoiceSelected(null)),
              ],
              if (app.bgEnabled) ExButton(label: 'Toggle bg', icon: Symbols.subdirectory_arrow_right_rounded, compact: true, tonal: false, onPressed: app.toggleBgSelected),
              ExButton(label: 'Word timing', icon: Symbols.timer_rounded, compact: true, tonal: false, onPressed: app.enableWordsSelected),
              ..._nudges(),
              IconButton(tooltip: 'Delete selected', onPressed: app.deleteSelected, icon: const Icon(Symbols.delete_rounded)),
              TextButton(onPressed: app.clearSelection, child: const Text('Clear selection')),
            ]),
          );
        }
        // ---- one item selected ----
        _sync();
        final line = app.lines[app.selLine].line;
        final isWord = app.selWord >= 0;
        final wordEnds = isWord && app.showWordEnds;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Chip(
              avatar: Icon(isWord ? Symbols.text_fields_rounded : (line.isBg ? Symbols.subdirectory_arrow_right_rounded : Symbols.notes_rounded), size: 18),
              label: Text(isWord ? 'Word' : (line.isBg ? 'Background' : 'Line ${app.selLine + 1}')),
              side: BorderSide(color: Ex.accent.withValues(alpha: 0.8)),
            ),
            SizedBox(
              width: 240,
              child: SuggestField(app: app, controller: _text, focusNode: _textFocus, excludeLine: app.selLine, suggest: !isWord, onChanged: app.setSelectedText, decoration: const InputDecoration(labelText: 'Text')),
            ),
            _timeField(_time, _timeFocus, 'Start', (ms) {
              if (ms != null) app.setSelectedTime(ms);
            }),
            if (wordEnds) _timeField(_end, _endFocus, 'End', app.setSelectedEnd),
            ..._nudges(),
            ExButton(label: '= playhead', compact: true, onPressed: app.snapSelectedToPlayhead),
            if (wordEnds) ExButton(label: 'End = playhead', compact: true, tonal: false, onPressed: () => app.setSelectedEnd(app.pos.value)),
            if (!isWord && !line.isBg && app.singersEnabled)
              for (final v in const ['v1', 'v2']) ExButton(label: v, compact: true, selected: line.voice == v, tonal: false, onPressed: () => app.setVoice(app.selLine, line.voice == v ? null : v)),
            if (!isWord && !line.isBg && app.bgEnabled)
              ExButton(label: 'Add bg', icon: Symbols.subdirectory_arrow_right_rounded, compact: true, tonal: false, onPressed: () async {
                final t = await promptText(context, 'Background vocal text', '');
                if (t != null) app.addBgLine(app.selLine, t);
              }),
            if (isWord)
              ExButton(label: 'Split…', icon: Symbols.content_cut_rounded, compact: true, tonal: false, onPressed: () => showSplitWordDialog(context, app, app.selLine, app.selWord)),
            if (isWord && app.selWord + 1 < line.words.length)
              ExButton(
                label: app.wordGluedToNext(app.selLine, app.selWord) ? 'Separate' : 'Join',
                icon: Symbols.link_rounded,
                compact: true,
                tonal: false,
                onPressed: () => app.setGlue(app.selLine, app.selWord, !app.wordGluedToNext(app.selLine, app.selWord)),
              ),
            if (!isWord)
              ExButton(
                label: line.words.isEmpty ? 'Word timing' : 'Remove words',
                icon: Symbols.timer_rounded,
                compact: true,
                tonal: false,
                onPressed: () => line.words.isEmpty ? app.enableWords(app.selLine) : app.disableWords(app.selLine),
              ),
            IconButton(tooltip: 'Play from here', onPressed: () => app.playFrom(app.selectedTime ?? app.pos.value), icon: const Icon(Symbols.play_circle_rounded, fill: 1)),
            IconButton(tooltip: 'Delete', onPressed: app.deleteSelected, icon: const Icon(Symbols.delete_rounded)),
            _moreMenu(),
          ]),
        );
      },
    );
  }
}
