import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../src/rust/model.dart';
import '../state/app_state.dart';
import '../theme/expressive.dart';
import 'settings_dialog.dart';

/// The lyrics as plain text (what the .lrc would look like in an editor). It follows every change made in the app and
/// can be edited here: the app view updates as you type (word-level format only).
class LyricsTextPane extends StatefulWidget {
  const LyricsTextPane({super.key, required this.app});
  final AppState app;
  @override
  State<LyricsTextPane> createState() => _LyricsTextPaneState();
}

class _LyricsTextPaneState extends State<LyricsTextPane> {
  final TextEditingController _c = TextEditingController();
  final FocusNode _f = FocusNode();
  Timer? _deb;
  String _synced = '';
  LrcFormat? _fmt;
  bool _applying = false;

  AppState get app => widget.app;
  bool get _editable => app.textFormat == LrcFormat.enhanced;

  @override
  void initState() {
    super.initState();
    app.addListener(_onApp);
    _f.addListener(_onFocus);
    _refresh(force: true);
  }

  @override
  void dispose() {
    _deb?.cancel();
    app.removeListener(_onApp);
    _f.removeListener(_onFocus);
    _c.dispose();
    _f.dispose();
    super.dispose();
  }

  void _onApp() {
    if (_applying) return;
    _refresh(force: _fmt != app.textFormat);
  }

  void _onFocus() {
    if (!_f.hasFocus) {
      _flush();
      _refresh(force: true);
    }
  }

  /// Shows the model as text. While you type here the field is left alone (unless `force`).
  void _refresh({bool force = false}) {
    if (!mounted) return;
    if (_f.hasFocus && !force) return;
    final t = app.lyricsText();
    _fmt = app.textFormat;
    if (_c.text != t) {
      final sel = _c.selection;
      _c.value = TextEditingValue(text: t, selection: sel.isValid ? TextSelection.collapsed(offset: math.min(sel.baseOffset, t.length)) : const TextSelection.collapsed(offset: 0));
    }
    _synced = t;
  }

  void _flush() {
    _deb?.cancel();
    if (!_editable || _c.text == _synced) return;
    _applying = true;
    try {
      app.applyLyricsText(_c.text, _synced);
    } finally {
      _applying = false;
    }
    _synced = _c.text;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final editable = _editable;
        return Container(
          decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(24), border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.5))),
          clipBehavior: Clip.antiAlias,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 6, 4),
              child: Row(children: [
                Icon(Symbols.code_rounded, size: 20, color: cs.primary),
                const SizedBox(width: 8),
                Text('Text', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(width: 12),
                Flexible(
                  child: ExButtonGroup<LrcFormat>(
                    items: const [(LrcFormat.enhanced, 'Word'), (LrcFormat.lines, 'Line'), (LrcFormat.plain, 'Plain')],
                    value: app.textFormat,
                    onChanged: (v) {
                      _flush();
                      app.setTextFormat(v);
                    },
                  ),
                ),
                const Spacer(),
                IconButton(tooltip: 'Formatting options', onPressed: () => showSettingsDialog(context, app, tab: 1), icon: const Icon(Symbols.tune_rounded, size: 20)),
                IconButton(tooltip: 'Copy', onPressed: app.copyFormattedLyrics, icon: const Icon(Symbols.content_copy_rounded, size: 20)),
              ]),
            ),
            if (!editable)
              Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 4), child: Text('Read-only: switch to “Word” to edit the text here.', style: Theme.of(context).textTheme.bodySmall)),
            Expanded(
              child: TextField(
                controller: _c,
                focusNode: _f,
                readOnly: !editable,
                expands: true,
                maxLines: null,
                minLines: null,
                textAlignVertical: TextAlignVertical.top,
                onTapOutside: (_) => _f.unfocus(),
                onChanged: (_) {
                  _deb?.cancel();
                  _deb = Timer(const Duration(milliseconds: 350), _flush);
                },
                style: const TextStyle(fontFamily: 'Consolas', fontFamilyFallback: ['monospace'], fontSize: 13, height: 1.5),
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  hintText: '(no lyrics yet)',
                  contentPadding: EdgeInsets.fromLTRB(16, 8, 16, 16),
                ),
              ),
            ),
          ]),
        );
      },
    );
  }
}
