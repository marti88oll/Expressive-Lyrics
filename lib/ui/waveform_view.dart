import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../src/rust/model.dart';
import '../src/rust/peaks.dart';
import '../state/app_state.dart';
import '../theme/expressive.dart';
import 'dialogs.dart';
import 'grid_panel.dart';
import 'menus.dart';

const double _rulerH = 24;
const double _laneH = 38;
const double _slop = 6;

enum _Kind { none, line, word, wordEnd }

/// Main editing surface: waveform + BPM grid + ruler + line lane + word lane (+ background-vocal lane).
/// Left-drag blocks, Ctrl+click toggles, Shift+click selects a range, right-click opens quick actions,
/// wheel scrolls, Ctrl+wheel zooms.
class WaveformView extends StatefulWidget {
  const WaveformView({super.key, required this.app});
  final AppState app;
  @override
  State<WaveformView> createState() => _WaveformViewState();
}

class _WaveformViewState extends State<WaveformView> {
  double pps = 120;
  double scrollMs = 0;
  double _width = 600;
  _Kind _dragKind = _Kind.none;
  bool _scrolling = false;
  bool _multiDrag = false;
  (int, int)? _collapseTo;
  int _lastTarget = 0;
  int _dl = -1, _dw = -1;
  double _grabMs = 0;
  double _downX = 0;
  bool _moved = false;
  bool _fitted = false;

  AppState get app => widget.app;
  bool get _hasBg => app.lines.any((e) => e.line.isBg);
  double get _top => _rulerH + _laneH * (_hasBg ? 3 : 2);
  double get viewMs => _width / pps * 1000;
  double _msAt(double x) => scrollMs + x / pps * 1000;
  double _xAt(num ms) => (ms - scrollMs) * pps / 1000;

  void _clampScroll() => scrollMs = scrollMs.clamp(0, math.max(0, app.durationMs - viewMs * 0.1)).toDouble();

  void _zoom(double factor, [double? anchorX]) {
    final ax = anchorX ?? _width / 2;
    final anchorMs = _msAt(ax);
    pps = (pps * factor).clamp(8, 8000).toDouble();
    scrollMs = anchorMs - ax / pps * 1000;
    _clampScroll();
    app.viewPps = pps;
    setState(() {});
  }

  (_Kind, int, int) _hitWords(double px, {required bool bg}) {
    final lines = app.plainLines;
    int bl = -1, bw = -1, bestStart = -1;
    bool endHit = false;
    for (var i = 0; i < lines.length; i++) {
      if (lines[i].isBg != bg) continue;
      final ws = lines[i].words;
      for (var w = 0; w < ws.length; w++) {
        final s = ws[w].startMs;
        final x0 = _xAt(s) - _slop;
        final xEnd = _xAt(wordEndMs(lines, i, w));
        final x1 = math.max(xEnd, x0 + _slop + 24);
        if (app.showWordEnds && (px - xEnd).abs() <= _slop && px >= x0) {
          bl = i;
          bw = w;
          bestStart = 1 << 40;
          endHit = true;
        } else if (!endHit && px >= x0 && px < x1 && s >= bestStart) {
          bl = i;
          bw = w;
          bestStart = s;
        }
      }
    }
    if (bl < 0) return (_Kind.none, -1, -1);
    return (endHit ? _Kind.wordEnd : _Kind.word, bl, bw);
  }

  /// Block under `p`: (kind, line, word).
  (_Kind, int, int) _hitAt(Offset p) {
    final lines = app.plainLines;
    final px = p.dx;
    if (p.dy >= _rulerH && p.dy < _rulerH + _laneH) {
      int best = -1, bestStart = -1;
      for (var i = 0; i < lines.length; i++) {
        final l = lines[i];
        final s = l.startMs;
        if (s == null || l.isBg) continue;
        final end = nextStartAfter(lines, s);
        final x0 = _xAt(s) - _slop;
        final x1 = end != null ? _xAt(end) : _xAt(s) + 220;
        if (px >= x0 && px < math.max(x1, x0 + 40) && s >= bestStart) {
          best = i;
          bestStart = s;
        }
      }
      return best >= 0 ? (_Kind.line, best, -1) : (_Kind.none, -1, -1);
    }
    if (p.dy >= _rulerH + _laneH && p.dy < _rulerH + _laneH * 2) return _hitWords(px, bg: false);
    if (_hasBg && p.dy >= _rulerH + _laneH * 2 && p.dy < _top) return _hitWords(px, bg: true);
    return (_Kind.none, -1, -1);
  }

  void _onDown(PointerDownEvent e) {
    if (e.buttons == kSecondaryMouseButton) {
      _contextMenu(e.position, e.localPosition);
      return;
    }
    if (e.buttons != kPrimaryMouseButton) return;
    _downX = e.localPosition.dx;
    _moved = false;
    _multiDrag = false;
    _collapseTo = null;
    final (k, i, w) = _hitAt(e.localPosition);
    final word = k == _Kind.line ? -1 : w;
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    if (k != _Kind.none && (ctrl || shift)) {
      // selection gestures: no drag
      if (ctrl) {
        app.toggleSelect(i, word);
      } else {
        app.rangeSelect(i, word);
      }
      _dragKind = _Kind.none;
      _scrolling = false;
      return;
    }
    _dragKind = k;
    _scrolling = k == _Kind.none;
    _dl = i;
    _dw = w;
    if (k != _Kind.none) {
      final l = app.lines[i].line;
      final ref = k == _Kind.line ? l.startMs! : (k == _Kind.wordEnd ? wordEndMs(app.plainLines, i, w) : l.words[w].startMs);
      _grabMs = _msAt(e.localPosition.dx) - ref;
      _lastTarget = ref;
      if (k != _Kind.wordEnd && app.isSel(i, word) && app.selCount > 1) {
        _multiDrag = true; // keep the multi-selection; a plain click collapses it on release
        _collapseTo = (i, word);
      } else {
        app.select(i, word);
      }
    }
  }

  void _onMove(PointerMoveEvent e) {
    if (e.buttons != kPrimaryMouseButton) return;
    if (!_moved && (e.localPosition.dx - _downX).abs() > 3) {
      _moved = true;
      if (_dragKind != _Kind.none) app.beginEdit();
    }
    if (!_moved) return;
    if (_scrolling) {
      scrollMs -= e.delta.dx / pps * 1000;
      _clampScroll();
      setState(() {});
      return;
    }
    final target = app.snap((_msAt(e.localPosition.dx) - _grabMs).round());
    if (_multiDrag) {
      final d = target - _lastTarget;
      if (d != 0) app.shiftSelected(d);
      _lastTarget = target;
      return;
    }
    switch (_dragKind) {
      case _Kind.line:
        app.setLineStart(_dl, target);
      case _Kind.word:
        app.setWordStart(_dl, _dw, target);
      case _Kind.wordEnd:
        app.setWordEnd(_dl, _dw, target);
      case _Kind.none:
        break;
    }
  }

  void _onUp(PointerUpEvent e) {
    app.endEdit();
    if (!_moved && _scrolling) {
      app.clearSelection();
      app.seek(_msAt(e.localPosition.dx).round());
    } else if (!_moved && _collapseTo != null) {
      app.select(_collapseTo!.$1, _collapseTo!.$2);
    }
    _dragKind = _Kind.none;
    _scrolling = false;
    _multiDrag = false;
    _collapseTo = null;
  }

  void _onCancel(PointerCancelEvent e) {
    app.endEdit();
    _dragKind = _Kind.none;
    _scrolling = false;
    _multiDrag = false;
  }

  void _onSignal(PointerSignalEvent e) {
    if (e is! PointerScrollEvent) return;
    // Claim the wheel event so the page behind never scrolls while the pointer is over the waveform.
    GestureBinding.instance.pointerSignalResolver.register(e, (PointerSignalEvent ev) {
      final se = ev as PointerScrollEvent;
      if (HardwareKeyboard.instance.isControlPressed) {
        _zoom(se.scrollDelta.dy < 0 ? 1.15 : 1 / 1.15, se.localPosition.dx);
      } else {
        scrollMs += (se.scrollDelta.dx != 0 ? se.scrollDelta.dx : se.scrollDelta.dy) / pps * 1000;
        _clampScroll();
        setState(() {});
      }
    });
  }

  Future<void> _contextMenu(Offset global, Offset local) async {
    final (k, i, w) = _hitAt(local);
    if (k == _Kind.none) {
      await showWaveMenu(context, app, global, _msAt(local.dx).round().clamp(0, app.durationMs).toInt());
    } else {
      await showLineMenu(context, app, global, i, word: k == _Kind.line ? -1 : w);
    }
  }

  Future<void> _editAt(Offset local) async {
    final (k, i, w) = _hitAt(local);
    if (k == _Kind.none) return;
    final word = k == _Kind.line ? -1 : w;
    app.select(i, word);
    final l = app.lines[i].line;
    final t = await promptText(context, word >= 0 ? 'Edit word' : 'Edit line', word >= 0 ? l.words[word].text.trim() : l.text);
    if (t == null) return;
    if (word >= 0) {
      app.setWordText(i, word, t);
    } else {
      app.setLineText(i, t);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: LayoutBuilder(builder: (context, c) {
        _width = c.maxWidth;
        if (!_fitted && app.durationMs > 0) {
          _fitted = true;
          pps = math.max(40, math.min(160, _width / (app.durationMs / 1000) * 12));
        }
        app.viewPps = pps;
        return Stack(children: [
          Positioned.fill(
            child: Listener(
              onPointerDown: _onDown,
              onPointerMove: _onMove,
              onPointerUp: _onUp,
              onPointerCancel: _onCancel,
              onPointerSignal: _onSignal,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onDoubleTapDown: (d) => _editAt(d.localPosition),
                onDoubleTap: () {},
                child: ListenableBuilder(
                  listenable: Listenable.merge([app, app.pos]),
                  builder: (context, _) {
                    final p = app.pos.value.toDouble();
                    if (app.playing && !_moved && (p < scrollMs || p > scrollMs + viewMs * 0.9)) {
                      scrollMs = math.max(0, p - viewMs * 0.1);
                    }
                    return CustomPaint(
                      size: Size(c.maxWidth, c.maxHeight),
                      painter: _WavePainter(
                        wave: app.waveform,
                        lines: app.plainLines,
                        pos: app.pos.value,
                        scrollMs: scrollMs,
                        pps: pps,
                        selected: app.selSet,
                        loop: app.loopOn ? (app.loopA, app.loopB) : (null, null),
                        hasBg: _hasBg,
                        showEnds: app.showWordEnds,
                        showVoices: app.singersEnabled,
                        bpm: app.bpm,
                        gridOffsetMs: app.gridOffsetMs,
                        beatsPerBar: app.beatsPerBar,
                        stepBeats: app.gridStepBeats(pps),
                        scheme: cs,
                        textStyle: (Theme.of(context).textTheme.labelMedium ?? const TextStyle(fontSize: 12)).copyWith(fontFamily: Ex.font),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          Positioned(
            right: 10,
            bottom: 10,
            child: _Overlay(
              app: app,
              zoomIn: () => _zoom(1.5),
              zoomOut: () => _zoom(1 / 1.5),
              fit: () {
                pps = _width / math.max(1, app.durationMs) * 1000;
                scrollMs = 0;
                app.viewPps = pps;
                setState(() {});
              },
            ),
          ),
        ]);
      }),
    );
  }
}

class _Overlay extends StatelessWidget {
  const _Overlay({required this.app, required this.zoomIn, required this.zoomOut, required this.fit});
  final AppState app;
  final VoidCallback zoomIn, zoomOut, fit;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surfaceContainerHigh.withValues(alpha: 0.92),
      borderRadius: BorderRadius.circular(20),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(onPressed: zoomOut, icon: const Icon(Icons.remove), tooltip: 'Zoom out (Ctrl + wheel)'),
        IconButton(onPressed: zoomIn, icon: const Icon(Icons.add), tooltip: 'Zoom in (Ctrl + wheel)'),
        IconButton(onPressed: fit, icon: const Icon(Icons.fit_screen), tooltip: 'Fit whole song'),
        ListenableBuilder(
          listenable: app,
          builder: (context, _) => TextButton.icon(
            onPressed: () => showGridPanel(context, app),
            icon: Icon(Icons.grid_on, size: 18, color: app.bpm != null ? cs.primary : null),
            label: Text(app.bpm == null ? 'Grid' : '${app.bpm!.toStringAsFixed(app.bpm! % 1 == 0 ? 0 : 1)} BPM'),
          ),
        ),
      ]),
    );
  }
}

/// (background, foreground, solid, on-solid) colours for a singer tag.
(Color, Color, Color, Color) voiceColors(ColorScheme cs, String? voice) {
  switch (voice) {
    case 'v1':
    case 'F':
      return (cs.primaryContainer, cs.onPrimaryContainer, cs.primary, cs.onPrimary);
    case 'v2':
    case 'M':
      return (cs.tertiaryContainer, cs.onTertiaryContainer, cs.tertiary, cs.onTertiary);
    case null:
      return (cs.surfaceContainerHighest, cs.onSurface, cs.primary, cs.onPrimary);
    default:
      return (cs.secondaryContainer, cs.onSecondaryContainer, cs.secondary, cs.onSecondary);
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter({
    required this.wave,
    required this.lines,
    required this.pos,
    required this.scrollMs,
    required this.pps,
    required this.selected,
    required this.loop,
    required this.hasBg,
    required this.showEnds,
    required this.showVoices,
    required this.bpm,
    required this.gridOffsetMs,
    required this.beatsPerBar,
    required this.stepBeats,
    required this.scheme,
    required this.textStyle,
  });
  final Waveform? wave;
  final List<LyricLine> lines;
  final int pos;
  final double scrollMs, pps;
  final Set<(int, int)> selected;
  final (int?, int?) loop;
  final bool hasBg, showEnds, showVoices;
  final double? bpm;
  final double gridOffsetMs, stepBeats;
  final int beatsPerBar;
  final ColorScheme scheme;
  final TextStyle textStyle;

  double x(num ms) => (ms - scrollMs) * pps / 1000;

  void _text(Canvas c, String s, Offset o, Color color, double maxW, {bool bold = false, bool italic = false}) {
    if (maxW < 10) return;
    final tp = TextPainter(
      text: TextSpan(text: s, style: textStyle.copyWith(color: color, fontWeight: bold ? FontWeight.w700 : FontWeight.w500, fontStyle: italic ? FontStyle.italic : FontStyle.normal)),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxW);
    tp.paint(c, o);
  }

  void _block(Canvas canvas, Rect r, Color fill, Color text, String label, {Color? border, bool bold = false, bool italic = false}) {
    final rr = RRect.fromRectAndRadius(r, const Radius.circular(10));
    canvas.drawRRect(rr, Paint()..color = fill);
    if (border != null) {
      canvas.drawRRect(rr, Paint()
        ..color = border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2);
    }
    _text(canvas, label, Offset(r.left + 8, r.top + (r.height - 14) / 2), text, r.width - 14, bold: bold, italic: italic);
  }

  bool _on(double v) => (v - v.roundToDouble()).abs() < 1e-6;

  void _grid(Canvas canvas, double w, double h, double viewMs) {
    final b = bpm;
    if (b == null) return;
    final beatMs = 60000 / b;
    final stepMs = stepBeats * beatMs;
    if (stepMs * pps / 1000 < 3) return;
    final first = ((scrollMs - gridOffsetMs) / stepMs).floor() - 1;
    final last = ((scrollMs + viewMs - gridOffsetMs) / stepMs).ceil() + 1;
    final barPx = beatsPerBar * beatMs * pps / 1000;
    for (var k = first; k <= last; k++) {
      final beats = k * stepBeats; // position in beats (quarter notes)
      final xx = x(gridOffsetMs + k * stepMs);
      if (xx < -2 || xx > w + 2) continue;
      final bars = beats / beatsPerBar;
      double alpha;
      double width;
      if (_on(bars)) {
        alpha = 0.60;
        width = 2;
      } else if (_on(beats)) {
        alpha = 0.34;
        width = 1.4;
      } else if (_on(beats * 2)) {
        alpha = 0.18;
        width = 1;
      } else if (_on(beats * 4)) {
        alpha = 0.11;
        width = 1;
      } else {
        alpha = 0.07;
        width = 1;
      }
      canvas.drawLine(Offset(xx, _rulerH), Offset(xx, h), Paint()
        ..color = scheme.onSurface.withValues(alpha: alpha)
        ..strokeWidth = width);
      if (_on(bars) && barPx >= 34 && bars >= 0) {
        _text(canvas, '${bars.round() + 1}', Offset(xx + 4, h - 18), scheme.onSurface.withValues(alpha: 0.6), 40, bold: true);
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    const laneH = _laneH;
    final top = _rulerH + laneH * (hasBg ? 3 : 2);
    canvas.drawRect(Offset.zero & size, Paint()..color = scheme.surfaceContainerLowest);
    final viewMs = w / pps * 1000;

    final (la, lb) = loop;
    if (la != null && lb != null && lb > la) {
      canvas.drawRect(Rect.fromLTRB(x(la), _rulerH, x(lb), h), Paint()..color = scheme.primary.withValues(alpha: 0.12));
      for (final v in [la, lb]) {
        canvas.drawLine(Offset(x(v), _rulerH), Offset(x(v), h), Paint()
          ..color = scheme.primary.withValues(alpha: 0.6)
          ..strokeWidth = 1.5);
      }
    }

    if (hasBg) {
      final r = Rect.fromLTWH(0, _rulerH + laneH * 2, w, laneH);
      canvas.drawRect(r, Paint()..color = scheme.secondaryContainer.withValues(alpha: 0.16));
      _text(canvas, 'BACKGROUND VOCALS', Offset(8, r.top + 2), scheme.onSurfaceVariant.withValues(alpha: 0.7), 200);
    }
    final sep = Paint()..color = scheme.outlineVariant.withValues(alpha: 0.5);
    for (var k = 1; k <= (hasBg ? 3 : 2); k++) {
      final yy = _rulerH + laneH * k;
      canvas.drawLine(Offset(0, yy), Offset(w, yy), sep);
    }

    // ruler
    const steps = [10, 20, 50, 100, 200, 500, 1000, 2000, 5000, 10000, 15000, 30000, 60000, 120000, 300000];
    final step = steps.firstWhere((s) => s * pps / 1000 >= 80, orElse: () => steps.last);
    canvas.drawRect(Rect.fromLTWH(0, 0, w, _rulerH), Paint()..color = scheme.surfaceContainer);
    final tick = Paint()..color = scheme.outline.withValues(alpha: 0.7);
    for (var t = (scrollMs / step).floor() * step; t <= scrollMs + viewMs + step; t += step) {
      final tx = x(t);
      canvas.drawLine(Offset(tx, _rulerH - 7), Offset(tx, _rulerH), tick);
      _text(canvas, fmtTs(t), Offset(tx + 4, 4), scheme.onSurfaceVariant, 90);
    }

    // waveform (played part brighter)
    final mid = top + (h - top) / 2;
    final amp = math.max(4.0, (h - top) / 2 - 6);
    final wf = wave;
    final playX = x(pos);
    if (wf != null && wf.levels.isNotEmpty) {
      final spPx = wf.sampleRate / pps;
      var lvl = wf.levels.first;
      for (final l in wf.levels) {
        if (l.samplesPerPeak <= spPx) lvl = l;
      }
      final peaksPerSec = wf.sampleRate / lvl.samplesPerPeak;
      final n = lvl.data.length ~/ 2;
      final played = Paint()
        ..color = scheme.primary
        ..strokeWidth = 1;
      final rest = Paint()
        ..color = scheme.primary.withValues(alpha: 0.42)
        ..strokeWidth = 1;
      for (var px = 0; px < w; px++) {
        final i0 = (((scrollMs + px / pps * 1000) / 1000) * peaksPerSec).floor();
        final i1 = math.max(i0 + 1, (((scrollMs + (px + 1) / pps * 1000) / 1000) * peaksPerSec).ceil());
        if (i1 < 0 || i0 >= n) continue;
        var mn = 1.0, mx = -1.0;
        for (var i = math.max(0, i0); i < math.min(n, i1); i++) {
          mn = math.min(mn, lvl.data[i * 2]);
          mx = math.max(mx, lvl.data[i * 2 + 1]);
        }
        if (mn > mx) continue;
        canvas.drawLine(Offset(px.toDouble(), mid - mx * amp), Offset(px.toDouble(), mid - mn * amp - 0.5), px < playX ? played : rest);
      }
    }

    _grid(canvas, w, h, viewMs);

    // line lane (main lines only; colour = singer when singer tags are enabled)
    final active = _activeLine();
    for (var i = 0; i < lines.length; i++) {
      final l = lines[i];
      final s = l.startMs;
      if (s == null || l.isBg) continue;
      final end = nextStartAfter(lines, s);
      final x0 = x(s), x1 = end != null ? x(end) : x0 + 220;
      if (x1 < -10 || x0 > w + 10) continue;
      final sel = selected.contains((i, -1));
      final isActive = i == active;
      final voice = showVoices ? l.voice : null;
      final (bg, fg, solid, onSolid) = voiceColors(scheme, voice);
      final r = Rect.fromLTRB(x0, _rulerH + 4, math.max(x0 + 8, x1 - 3), _rulerH + laneH - 4);
      final label = '${voice != null ? '$voice · ' : ''}${l.text.isEmpty ? '♪' : l.text}';
      _block(canvas, r, isActive ? solid : bg, isActive ? onSolid : fg, label, border: sel ? Ex.accent : null, bold: isActive);
      canvas.drawLine(Offset(x0, _rulerH), Offset(x0, h), Paint()
        ..color = (sel ? Ex.accent : scheme.onSurface).withValues(alpha: sel ? 0.9 : 0.18)
        ..strokeWidth = sel ? 2 : 1);
    }

    // word lane + background lane
    for (var i = 0; i < lines.length; i++) {
      final l = lines[i];
      final laneTop = l.isBg ? _rulerH + laneH * 2 : _rulerH + laneH;
      if (l.isBg && !hasBg) continue;
      final (bg, fg, solid, onSolid) = l.isBg ? (scheme.secondaryContainer, scheme.onSecondaryContainer, scheme.secondary, scheme.onSecondary) : voiceColors(scheme, showVoices ? l.voice : null);
      if (l.words.isEmpty && l.isBg && l.startMs != null) {
        final x0 = x(l.startMs!);
        _block(canvas, Rect.fromLTWH(x0, laneTop + 4, 160, laneH - 8), bg.withValues(alpha: 0.8), fg, l.text, italic: true, border: selected.contains((i, -1)) ? Ex.accent : null);
        continue;
      }
      for (var k = 0; k < l.words.length; k++) {
        final s = l.words[k].startMs;
        final e = wordEndMs(lines, i, k);
        final x0 = x(s), x1 = x(e);
        if (x1 < -10 || x0 > w + 10) continue;
        final sel = selected.contains((i, k));
        final isActiveWord = pos >= s && pos < e && (l.isBg || i == active);
        final r = Rect.fromLTRB(x0, laneTop + 4, math.max(x0 + 8, x1 - 3), laneTop + laneH - 4);
        _block(canvas, r, isActiveWord ? solid : bg.withValues(alpha: 0.78), isActiveWord ? onSolid : fg, l.words[k].text.trim(), border: sel ? Ex.accent : null, bold: isActiveWord, italic: l.isBg);
        if (showEnds) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromLTWH(r.right - 4, r.top + 6, 4, r.height - 12), const Radius.circular(2)),
            Paint()..color = (sel ? Ex.accent : fg).withValues(alpha: l.words[k].endMs != null ? 0.9 : 0.35),
          );
        }
        if (sel) {
          canvas.drawLine(Offset(x0, laneTop), Offset(x0, h), Paint()
            ..color = Ex.accent.withValues(alpha: 0.9)
            ..strokeWidth = 2);
        }
      }
    }

    // playhead
    if (playX >= 0 && playX <= w) {
      final p = Paint()
        ..color = scheme.onSurface
        ..strokeWidth = 2;
      canvas.drawLine(Offset(playX, 0), Offset(playX, h), p);
      canvas.drawPath(Path()
        ..moveTo(playX - 6, 0)
        ..lineTo(playX + 6, 0)
        ..lineTo(playX, 9)
        ..close(), Paint()..color = scheme.onSurface);
    }

    if (wave == null) {
      _text(canvas, 'Loading waveform…', Offset(w / 2 - 50, h / 2), scheme.onSurfaceVariant, 200);
    }
  }

  int _activeLine() {
    int best = -1, bestStart = -1;
    for (var i = 0; i < lines.length; i++) {
      final s = lines[i].startMs;
      if (lines[i].isBg) continue;
      if (s != null && s <= pos && s >= bestStart) {
        best = i;
        bestStart = s;
      }
    }
    return best;
  }

  @override
  bool shouldRepaint(covariant _WavePainter o) => true;
}
