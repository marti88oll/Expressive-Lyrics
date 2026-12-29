import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../src/rust/model.dart';
import '../state/app_state.dart';
import '../theme/expressive.dart';
import 'settings_dialog.dart';
import 'smooth_scroll.dart';

/// Text controller that can paint LRC syntax in colors: line stamps, word tags, singers, background vocals, header tags.
class _LrcController extends TextEditingController {
  bool colorize = true;
  Color base = Colors.white, stamp = Colors.blue, wordTag = Colors.orange, voice = Colors.red, bg = Colors.purple, key_ = Colors.green, muted = Colors.grey;

  static final _tok = RegExp(r'(\[\s*\d{1,4}:\d{2}(?:[.:]\d{1,3})?\s*\])|(<\s*\d{1,4}:\d{2}(?:[.:]\d{1,3})?\s*>)|(^\s*v\d+:)|(\[bg:|(?<=\S)\]\s*$)');
  static final _meta = RegExp(r'^(\[[A-Za-z]+:)(.*)(\]\s*)$');

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    if (!colorize || text.length > 200000) return super.buildTextSpan(context: context, style: style, withComposing: withComposing);
    // the span is rebuilt on every cursor move; only re-tokenize when the text, colors or style changed
    final key = Object.hash(base, stamp, wordTag, voice, bg, key_, muted);
    if (_cache != null && _cText == text && _cKey == key && _cStyle == style) return _cache!;
    final out = <InlineSpan>[];
    TextSpan s(String t, Color c) => TextSpan(text: t, style: TextStyle(color: c));
    final lines = text.split('\n');
    for (var n = 0; n < lines.length; n++) {
      final line = lines[n];
      final m = _meta.firstMatch(line);
      if (m != null && m.group(1) != '[bg:') {
        out..add(s(m.group(1)!, key_))..add(s(m.group(2)!, muted))..add(s(m.group(3)!, key_));
      } else {
        var at = 0;
        for (final t in _tok.allMatches(line)) {
          if (t.start > at) out.add(s(line.substring(at, t.start), base));
          final c = t.group(1) != null ? stamp : (t.group(2) != null ? wordTag : (t.group(3) != null ? voice : bg));
          out.add(s(t.group(0)!, c));
          at = t.end;
        }
        if (at < line.length) out.add(s(line.substring(at), base));
      }
      if (n < lines.length - 1) out.add(const TextSpan(text: '\n'));
    }
    _cText = text;
    _cKey = key;
    _cStyle = style;
    return _cache = TextSpan(style: style, children: out);
  }

  TextSpan? _cache;
  String _cText = '';
  int _cKey = 0;
  TextStyle? _cStyle;
}

/// The lyrics as plain text (what the .lrc would look like in an editor). It follows every change made in the app and
/// can be edited here: the app view updates as you type (word-level format only).
class LyricsTextPane extends StatefulWidget {
  const LyricsTextPane({super.key, required this.app});
  final AppState app;
  @override
  State<LyricsTextPane> createState() => _LyricsTextPaneState();
}

class _LyricsTextPaneState extends State<LyricsTextPane> {
  final _LrcController _c = _LrcController();
  final FocusNode _f = FocusNode();
  Timer? _deb;
  Timer? _thr;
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
    _thr?.cancel();
    app.removeListener(_onApp);
    _f.removeListener(_onFocus);
    _c.dispose();
    _f.dispose();
    super.dispose();
  }

  void _onApp() {
    if (_applying) return;
    if (_fmt != app.textFormat) {
      _refresh(force: true);
      return;
    }
    // dragging blocks notifies on every frame: refresh the text at most a few times a second
    if (_thr?.isActive ?? false) return;
    _thr = Timer(const Duration(milliseconds: 180), _refresh);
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
    _c
      ..colorize = app.colorCodeText
      ..base = cs.onSurface
      ..stamp = cs.tertiary
      ..wordTag = cs.secondary
      ..voice = cs.error
      ..bg = cs.primary
      ..key_ = cs.primary
      ..muted = cs.onSurfaceVariant;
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
                IconButton(
                  tooltip: app.colorCodeText ? 'Color coding: on' : 'Color coding: off',
                  isSelected: app.colorCodeText,
                  onPressed: () => app.setColorCodeText(!app.colorCodeText),
                  icon: const Icon(Symbols.palette_rounded, size: 20),
                ),
                IconButton(tooltip: 'Formatting options', onPressed: () => showSettingsDialog(context, app, tab: 1), icon: const Icon(Symbols.tune_rounded, size: 20)),
                IconButton(tooltip: 'Copy', onPressed: app.copyFormattedLyrics, icon: const Icon(Symbols.content_copy_rounded, size: 20)),
              ]),
            ),
            if (!editable)
              Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 4), child: Text('Read-only: switch to “Word” to edit the text here.', style: Theme.of(context).textTheme.bodySmall)),
            Expanded(
              child: SmoothScroll(
                builder: (context, scroll, physics) => TextField(
                scrollController: scroll,
                scrollPhysics: physics,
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
            ),
          ]),
        );
      },
    );
  }
}
