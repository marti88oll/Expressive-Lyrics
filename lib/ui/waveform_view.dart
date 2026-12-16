import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

<<<<<<< HEAD
=======
import '../lanes.dart';
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
import '../src/rust/api/player.dart';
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
const double _maxPps = 96000;

enum _Kind { none, line, word, wordEnd }

/// Rekordbox-style colour from the three band levels (bass, mid, treble; strongest = 1):
/// bass -> red, mid -> green, treble -> blue, mixed additively (bass+treble = magenta, all = white).
Color _bandColor(double lo, double mid, double hi, {bool played = true}) {
  final r = math.pow(lo.clamp(0.0, 1.0), 0.75).toDouble();
  final g = math.pow(mid.clamp(0.0, 1.0), 1.15).toDouble() * 0.95;
  final b = math.pow(hi.clamp(0.0, 1.0), 1.0).toDouble();
  final m = math.max(0.001, math.max(r, math.max(g, b)));
  return Color.fromRGBO((r / m * 255).round(), (g / m * 255).round(), (b / m * 255).round(), played ? 1 : 0.5);
}

/// Main editing surface: waveform + BPM grid + ruler + line / word lanes (and the same two lanes for
/// background vocals). Left-drag retimes, Alt+drag repeats the selection, Ctrl/Shift+click extend the
/// selection, right-click opens quick actions, wheel scrolls, Ctrl+wheel zooms.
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
  bool _dupMode = false;
  (int, int)? _collapseTo;
  int _lastTarget = 0;
  int _dl = -1, _dw = -1;
  double _grabMs = 0;
  double _downX = 0;
  bool _moved = false;
  bool _fitted = false;
  final _WaveCache _cache = _WaveCache();
  List<double>? _win;
  String _winKey = '';

  @override
  void dispose() {
    _cache.picture?.dispose();
    super.dispose();
  }

  AppState get app => widget.app;
<<<<<<< HEAD
  bool get _hasBg => app.lines.any((e) => e.line.isBg);
  int get _lanes => _hasBg ? 4 : 2;
  double get _top => _rulerH + _laneH * _lanes;
=======
  LaneInfo _li = LaneInfo(2, const [], const [], const [], const [true, false], const {});
  Set<int> _dim = {};
  double get _top => _rulerH + _laneH * _li.rows;
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
  double get viewMs => _width / pps * 1000;
  double _msAt(double x) => scrollMs + x / pps * 1000;
  double _xAt(num ms) => (ms - scrollMs) * pps / 1000;

  void _clampScroll() => scrollMs = scrollMs.clamp(0, math.max(0, app.durationMs - viewMs * 0.1)).toDouble();

  void _zoom(double factor, [double? anchorX]) {
    final ax = anchorX ?? _width / 2;
    final anchorMs = _msAt(ax);
    pps = (pps * factor).clamp(8, _maxPps).toDouble();
    scrollMs = anchorMs - ax / pps * 1000;
    _clampScroll();
    app.viewPps = pps;
    setState(() {});
  }

  /// End (ms) used for the width of a line block.
  double _lineEndX(List<LyricLine> lines, int i) {
    final l = lines[i];
    final s = l.startMs!;
    if (l.isBg) {
      int? next;
      for (final o in lines) {
        final v = o.startMs;
        if (o.isBg && v != null && v > s && (next == null || v < next)) next = v;
      }
      // a background bar ends with its last word (not at the next background line)
      if (l.words.isNotEmpty) return _xAt(wordEndMs(lines, i, l.words.length - 1));
      return _xAt(s) + 160;
    }
<<<<<<< HEAD
    final end = nextStartAfter(lines, s);
    return end != null ? _xAt(end) : _xAt(s) + 220;
  }

  (_Kind, int, int) _hitLines(double px, {required bool bg}) {
=======
    final end = nextStartInGroup(lines, _li, i);
    return end != null ? _xAt(end) : _xAt(s) + 220;
  }

  (_Kind, int, int) _hitLines(double px, {required int row}) {
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
    final lines = app.plainLines;
    int best = -1, bestStart = -1;
    for (var i = 0; i < lines.length; i++) {
      final l = lines[i];
      final s = l.startMs;
<<<<<<< HEAD
      if (s == null || l.isBg != bg) continue;
=======
      if (s == null || i >= _li.lineRow.length || _li.lineRow[i] != row) continue;
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
      final x0 = _xAt(s) - _slop;
      final x1 = _lineEndX(lines, i);
      if (px >= x0 && px < math.max(x1, x0 + 40) && s >= bestStart) {
        best = i;
        bestStart = s;
      }
    }
    return best >= 0 ? (_Kind.line, best, -1) : (_Kind.none, -1, -1);
  }

<<<<<<< HEAD
  (_Kind, int, int) _hitWords(double px, {required bool bg}) {
=======
  (_Kind, int, int) _hitWords(double px, {required int row}) {
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
    final lines = app.plainLines;
    int bl = -1, bw = -1, bestStart = -1;
    bool endHit = false;
    for (var i = 0; i < lines.length; i++) {
<<<<<<< HEAD
      if (lines[i].isBg != bg) continue;
=======
      if (i >= _li.wordRow.length || _li.wordRow[i] != row || _dim.contains(i)) continue; // words of lines that overlap the selected one are locked
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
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
    if (p.dy < _rulerH || p.dy >= _top) return (_Kind.none, -1, -1);
    final lane = ((p.dy - _rulerH) / _laneH).floor();
<<<<<<< HEAD
    switch (lane) {
      case 0:
        return _hitLines(p.dx, bg: false);
      case 1:
        return _hitWords(p.dx, bg: false);
      case 2:
        return _hitLines(p.dx, bg: true);
      default:
        return _hitWords(p.dx, bg: true);
    }
=======
    if (lane < 0 || lane >= _li.rows) return (_Kind.none, -1, -1);
    return _li.rowIsLine[lane] ? _hitLines(p.dx, row: lane) : _hitWords(p.dx, row: lane);
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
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
    _dupMode = false;
    _collapseTo = null;
    final (k, i, w) = _hitAt(e.localPosition);
    final word = k == _Kind.line ? -1 : w;
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final alt = HardwareKeyboard.instance.isAltPressed;
    if (k != _Kind.none && (ctrl || shift)) {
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
    if (k == _Kind.none) return;
    final l = app.lines[i].line;
    final ref = k == _Kind.line ? l.startMs! : (k == _Kind.wordEnd ? wordEndMs(app.plainLines, i, w) : l.words[w].startMs);
    _grabMs = _msAt(e.localPosition.dx) - ref;
    _lastTarget = ref;
    if (alt && k != _Kind.wordEnd) {
      // Alt+drag: repeat the selection (the clicked item joins it when it was not selected)
      if (!app.isSel(i, word)) app.select(i, word);
      _dupMode = true;
      return;
    }
    if (k != _Kind.wordEnd && app.isSel(i, word) && app.selCount > 1) {
      _multiDrag = true; // keep the multi-selection; a plain click collapses it on release
      _collapseTo = (i, word);
    } else {
      app.select(i, word);
    }
  }

  void _onMove(PointerMoveEvent e) {
    if (e.buttons != kPrimaryMouseButton) return;
    if (!_moved && (e.localPosition.dx - _downX).abs() > 3) {
      _moved = true;
      if (_dupMode) {
        app.beginDuplicate();
      } else if (_dragKind != _Kind.none) {
        app.beginEdit();
      }
    }
    if (!_moved) return;
    if (_scrolling) {
      scrollMs -= e.delta.dx / pps * 1000;
      _clampScroll();
      setState(() {});
      return;
    }
    if (_dupMode) {
      app.updateDuplicate(app.snap((_msAt(e.localPosition.dx) - _grabMs).round()) - _lastTarget);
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

  void _finish() {
    app.endDuplicate();
    app.endEdit();
    _dragKind = _Kind.none;
    _scrolling = false;
    _multiDrag = false;
    _dupMode = false;
    _collapseTo = null;
  }

  void _onUp(PointerUpEvent e) {
    if (!_moved && _scrolling) {
      app.clearSelection();
      app.seek(_msAt(e.localPosition.dx).round());
    } else if (!_moved && _collapseTo != null) {
      app.select(_collapseTo!.$1, _collapseTo!.$2);
    }
    _finish();
  }

  void _onCancel(PointerCancelEvent e) => _finish();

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
                  listenable: Listenable.merge([app, app.pos, app.animTick]),
                  builder: (context, _) {
                    final p = app.pos.value.toDouble();
                    if (app.playing && !_moved && (p < scrollMs || p > scrollMs + viewMs * 0.9)) {
                      scrollMs = math.max(0, p - viewMs * 0.1);
                    }
                    // Zoomed in past one peak per pixel: ask Rust for real samples (line / envelope).
                    List<double>? win;
                    var fade = 0.0; // 0 = bars only ... 1 = full waveform line
                    final wf = app.waveform;
                    if (app.detailedWave && wf != null && app.current != null) {
                      final spPx = wf.sampleRate / pps;
                      if (spPx < 256) {
                        fade = ((math.log(256) - math.log(spPx)) / (math.log(256) - math.log(24))).clamp(0.0, 1.0).toDouble();
                        // sample data is fetched only when the view changes, not on every playhead tick
                        final key = '${scrollMs.toStringAsFixed(3)}|${pps.toStringAsFixed(3)}|${c.maxWidth.floor()}|${app.current?.path}';
                        if (key != _winKey) {
                          final raw = playerWaveformWindow(startMs: scrollMs, endMs: scrollMs + viewMs, buckets: math.max(2, c.maxWidth.floor()));
                          _win = raw.length > 2 ? raw : null;
                          _winKey = key;
                        }
                        win = _win;
                      }
                    }
                    final lines = app.plainLines;
<<<<<<< HEAD
=======
                    _li = computeLanes(lines, splitWords: app.splitWordLanes, bySinger: app.laneBySinger, singers: app.singersEnabled);
                    _dim = overlappingWith(lines, {for (final it in app.selItems) it.$1});
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
                    final dyingLineIdx = <int>{for (var i = 0; i < app.lines.length; i++) if (app.dyingLines.contains(app.lines[i].id)) i};
                    final dyingWordIdx = <(int, int)>{
                      for (var i = 0; i < app.lines.length; i++)
                        for (final k in app.dyingWords)
                          if (k.$1 == app.lines[i].id) (i, k.$2),
                    };
                    return CustomPaint(
                      size: Size(c.maxWidth, c.maxHeight),
                      painter: _WavePainter(
                        wave: wf,
                        win: win,
                        fade: fade,
                        cache: _cache,
                        rgb: app.rgbWave,
                        lines: lines,
                        pos: app.pos.value,
                        scrollMs: scrollMs,
                        pps: pps,
                        selected: app.selSet,
                        dyingLines: dyingLineIdx,
                        dyingWords: dyingWordIdx,
                        dyingT: app.dyingProgress,
                        loop: app.loopOn ? (app.loopA, app.loopB) : (null, null),
<<<<<<< HEAD
                        lanes: _lanes,
=======
                        li: _li,
                        dim: _dim,
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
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
          builder: (context, _) => Row(mainAxisSize: MainAxisSize.min, children: [
<<<<<<< HEAD
=======
            PopupMenuButton<String>(
              tooltip: 'Lanes (display only)',
              icon: Icon(Icons.view_agenda_outlined, color: (app.splitWordLanes || app.laneBySinger) ? cs.primary : null),
              onSelected: (v) => v == 'split' ? app.setSplitWordLanes(!app.splitWordLanes) : app.setLaneBySinger(!app.laneBySinger),
              itemBuilder: (_) => [
                CheckedPopupMenuItem(value: 'split', checked: app.splitWordLanes, child: const Text('Two word lanes')),
                if (app.singersEnabled) CheckedPopupMenuItem(value: 'singer', checked: app.laneBySinger, child: const Text('V1 / V2 in separate lanes')),
              ],
            ),
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
            IconButton(
              tooltip: app.rgbWave ? 'Waveform colours: RGB (click for single colour)' : 'Waveform colours: single (click for RGB)',
              onPressed: () => app.setRgbWave(!app.rgbWave),
              icon: Icon(Icons.palette_outlined, color: app.rgbWave ? cs.primary : null),
            ),
            TextButton.icon(
              onPressed: () => showGridPanel(context, app),
              icon: Icon(Icons.grid_on, size: 18, color: app.bpm != null ? cs.primary : null),
              label: Text(app.bpm == null ? 'Grid' : '${app.bpm!.toStringAsFixed(app.bpm! % 1 == 0 ? 0 : 1)} BPM'),
            ),
          ]),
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

/// Holds the pre-rendered static layer (ruler, grid, waveform) so playback only redraws the playhead and blocks.
class _WaveCache {
  Object? key;
  ui.Picture? picture;
}

class _WavePainter extends CustomPainter {
  _WavePainter({
    required this.wave,
    required this.win,
    required this.fade,
    required this.cache,
    required this.rgb,
    required this.lines,
    required this.pos,
    required this.scrollMs,
    required this.pps,
    required this.selected,
    required this.dyingLines,
    required this.dyingWords,
    required this.dyingT,
    required this.loop,
<<<<<<< HEAD
    required this.lanes,
=======
    required this.li,
    required this.dim,
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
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
  final List<double>? win;
  final double fade;
  final _WaveCache cache;
  final bool rgb;
  final List<LyricLine> lines;
  final int pos;
  final double scrollMs, pps;
  final Set<(int, int)> selected;
  final Set<int> dyingLines;
  final Set<(int, int)> dyingWords;
  final double dyingT;
  final (int?, int?) loop;
<<<<<<< HEAD
  final int lanes;
=======
  final LaneInfo li;
  final Set<int> dim;
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
  final bool showEnds, showVoices;
  final double? bpm;
  final double gridOffsetMs, stepBeats;
  final int beatsPerBar;
  final ColorScheme scheme;
  final TextStyle textStyle;

<<<<<<< HEAD
  bool get hasBg => lanes == 4;
=======
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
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

  /// `fade` in 0..1 shrinks and fades the block (quick delete animation).
<<<<<<< HEAD
  Rect _block(Canvas canvas, Rect r0, Color fill, Color text, String label, {Color? border, bool bold = false, bool italic = false, double fade = 0}) {
    final r = fade <= 0 ? r0 : Rect.fromCenter(center: r0.center, width: r0.width * (1 - fade * 0.5), height: r0.height * (1 - fade * 0.7));
    final a = 1 - fade;
=======
  Rect _block(Canvas canvas, Rect r0, Color fill, Color text, String label, {Color? border, bool bold = false, bool italic = false, double fade = 0, double opacity = 1}) {
    final r = fade <= 0 ? r0 : Rect.fromCenter(center: r0.center, width: r0.width * (1 - fade * 0.5), height: r0.height * (1 - fade * 0.7));
    final a = (1 - fade) * opacity;
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
    final rr = RRect.fromRectAndRadius(r, const Radius.circular(10));
    canvas.drawRRect(rr, Paint()..color = fill.withValues(alpha: fill.a * a));
    if (border != null) {
      canvas.drawRRect(rr, Paint()
        ..color = border.withValues(alpha: a)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2);
    }
    if (fade < 0.6) _text(canvas, label, Offset(r.left + 8, r.top + (r.height - 14) / 2), text.withValues(alpha: text.a * a), r.width - 14, bold: bold, italic: italic);
    return r;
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
      final beats = k * stepBeats;
      final xx = x(gridOffsetMs + k * stepMs);
      if (xx < -2 || xx > w + 2) continue;
      final bars = beats / beatsPerBar;
      double alpha, width;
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

  Color _toneColor(double ms, [bool played = true]) {
    final wf = wave;
    if (wf == null || wf.levels.isEmpty) return scheme.primary;
    final l0 = wf.levels.first;
    if (l0.bands.length < 3) return scheme.primary;
    final idx = (ms / 1000 * wf.sampleRate / l0.samplesPerPeak).floor().clamp(0, l0.bands.length ~/ 3 - 1).toInt();
    return _bandColor(l0.bands[idx * 3], l0.bands[idx * 3 + 1], l0.bands[idx * 3 + 2], played: played);
  }

  /// Draws (min, max) bars so that neighbouring bars always touch (no gaps / dashes when zoomed in).
  void _bars(Canvas canvas, List<double> mn, List<double> mx, List<Color?> colors, double mid, double amp, double width, Paint fallback, {double alpha = 1}) {
    double? pTop, pBot;
    for (var k = 0; k < mn.length; k++) {
      if (mn[k] > mx[k]) {
        pTop = pBot = null;
        continue;
      }
      var top = mx[k], bot = mn[k];
      if (pTop != null && pBot != null) {
        if (bot > pTop) bot = pTop; // extend down to touch the previous bar
        if (top < pBot) top = pBot; // extend up to touch the previous bar
      }
      final c = colors[k] ?? fallback.color;
      final paint = Paint()
        ..color = alpha >= 1 ? c : c.withValues(alpha: c.a * alpha)
        ..strokeWidth = fallback.strokeWidth;
      final xx = width <= 1 ? k.toDouble() : k * width + width / 2;
      canvas.drawLine(Offset(xx, mid - top * amp), Offset(xx, mid - bot * amp - 0.5), paint);
      pTop = mx[k];
      pBot = mn[k];
    }
  }

  /// Polyline through (x, value) points, coloured in short chunks (RGB mode) or in one colour.
  void _polyline(Canvas canvas, List<Offset> pts, double lw, double alpha, {Color? single}) {
    if (pts.length < 2) return;
    if (single != null) {
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (var k = 1; k < pts.length; k++) {
        path.lineTo(pts[k].dx, pts[k].dy);
      }
      canvas.drawPath(
          path,
          Paint()
            ..color = single.withValues(alpha: single.a * alpha)
            ..style = PaintingStyle.stroke
            ..strokeWidth = lw
            ..strokeJoin = StrokeJoin.round
            ..strokeCap = StrokeCap.round);
      return;
    }
    var chunk = <Offset>[pts.first];
    var startX = pts.first.dx;
    for (var k = 1; k < pts.length; k++) {
      chunk.add(pts[k]);
      if (pts[k].dx - startX >= 20 || k == pts.length - 1) {
        final cx = (chunk.first.dx + chunk.last.dx) / 2;
        final path = Path()..moveTo(chunk.first.dx, chunk.first.dy);
        for (var j = 1; j < chunk.length; j++) {
          path.lineTo(chunk[j].dx, chunk[j].dy);
        }
        final c = _toneColor(scrollMs + cx / pps * 1000);
        canvas.drawPath(
            path,
            Paint()
              ..color = c.withValues(alpha: c.a * alpha)
              ..style = PaintingStyle.stroke
              ..strokeWidth = lw
              ..strokeJoin = StrokeJoin.round
              ..strokeCap = StrokeCap.round);
        chunk = [chunk.last];
        startX = chunk.first.dx;
      }
    }
  }

  void _paintWave(Canvas canvas, double w, double h, double top) {
    final mid = top + (h - top) / 2;
    final amp = math.max(4.0, (h - top) / 2 - 6);
    final wf = wave;
    if (wf == null || wf.levels.isEmpty) return;
    final solid = Paint()
      ..color = scheme.primary
      ..strokeWidth = 1;
    final win = this.win;
    if (win != null) {
      final mode = win[0];
      final sr = win[1];
      if (mode == 1) {
        // sample-accurate line; thickness grows with the zoom (more pixels per sample = thicker)
        final pxPerSample = pps / sr;
        final lw = (1.1 + math.log(math.max(1.0, pxPerSample)) / math.ln10 * 1.3).clamp(1.1, 3.4).toDouble();
        final i0 = (scrollMs * sr / 1000).floor();
        final n = win.length - 2;
        final pts = [for (var k = 0; k < n; k++) Offset(x((i0 + k) * 1000 / sr), mid - win[2 + k] * amp)];
        _polyline(canvas, pts, lw, 1, single: rgb ? null : scheme.primary);
        return;
      }
      // envelope: (min, max) per pixel bucket. Bars fade out while the outline fades in.
      final n = (win.length - 2) ~/ 2;
      final bw = w / n;
      final mns = [for (var k = 0; k < n; k++) win[2 + k * 2].toDouble()];
      final mxs = [for (var k = 0; k < n; k++) win[2 + k * 2 + 1].toDouble()];
      final cols = <Color?>[if (rgb) for (var k = 0; k < n; k++) _toneColor(scrollMs + (k * bw + bw / 2) / pps * 1000) else for (var k = 0; k < n; k++) null];
      final barAlpha = rgb ? (1 - 0.7 * fade) : (1 - fade);
      if (barAlpha > 0.02) _bars(canvas, mns, mxs, cols, mid, amp, bw, solid..strokeWidth = math.max(1.0, bw), alpha: barAlpha);
      if (fade > 0.02) {
        final topPts = [for (var k = 0; k < n; k++) Offset(k * bw + bw / 2, mid - mxs[k] * amp)];
        final botPts = [for (var k = 0; k < n; k++) Offset(k * bw + bw / 2, mid - mns[k] * amp)];
        if (rgb) {
          _polyline(canvas, topPts, 1.4, fade);
          _polyline(canvas, botPts, 1.4, fade);
        } else {
          final path = Path()..moveTo(topPts.first.dx, topPts.first.dy);
          for (var k = 1; k < n; k++) {
            path.lineTo(topPts[k].dx, topPts[k].dy);
          }
          for (var k = n - 1; k >= 0; k--) {
            path.lineTo(botPts[k].dx, botPts[k].dy);
          }
          path.close();
          canvas.drawPath(path, Paint()..color = scheme.primary.withValues(alpha: 0.45 * fade));
          canvas.drawPath(
              path,
              Paint()
                ..color = scheme.primary.withValues(alpha: fade)
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.4);
        }
      }
      return;
    }
    // zoomed out (or detail off): one bar per pixel from the multi-resolution peaks
    final spPx = wf.sampleRate / pps;
    var lvl = wf.levels.first;
    for (final l in wf.levels) {
      if (l.samplesPerPeak <= spPx) lvl = l;
    }
    final peaksPerSec = wf.sampleRate / lvl.samplesPerPeak;
    final n = lvl.data.length ~/ 2;
    final cols = w.ceil();
    final mns = List<double>.filled(cols, 1.0);
    final mxs = List<double>.filled(cols, -1.0);
    final colors = List<Color?>.filled(cols, null);
    for (var px = 0; px < cols; px++) {
      final i0 = (((scrollMs + px / pps * 1000) / 1000) * peaksPerSec).floor();
      final i1 = math.max(i0 + 1, (((scrollMs + (px + 1) / pps * 1000) / 1000) * peaksPerSec).ceil());
      if (i1 < 0 || i0 >= n) continue;
      var mn = 1.0, mx = -1.0, bl = 0.0, bm = 0.0, bh = 0.0, bc = 0;
      for (var i = math.max(0, i0); i < math.min(n, i1); i++) {
        mn = math.min(mn, lvl.data[i * 2]);
        mx = math.max(mx, lvl.data[i * 2 + 1]);
        if (i * 3 + 2 < lvl.bands.length) {
          final wgt = math.max(1e-4, lvl.data[i * 2 + 1] - lvl.data[i * 2]);
          bl += lvl.bands[i * 3] * wgt;
          bm += lvl.bands[i * 3 + 1] * wgt;
          bh += lvl.bands[i * 3 + 2] * wgt;
          bc++;
        }
      }
      if (mn > mx) continue;
      mns[px] = mn;
      mxs[px] = mx;
      if (rgb && bc > 0) {
        final m = math.max(bl, math.max(bm, bh));
        colors[px] = _bandColor(bl / m, bm / m, bh / m);
      }
    }
    _bars(canvas, mns, mxs, colors, mid, amp, 1, solid);
  }

  /// Static layer: background, loop, lanes, ruler, waveform and BPM grid (cached as a Picture).
  void _paintStatic(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    const laneH = _laneH;
<<<<<<< HEAD
    final top = _rulerH + laneH * lanes;
=======
    final top = _rulerH + laneH * li.rows;
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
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

<<<<<<< HEAD
    if (hasBg) {
      final r = Rect.fromLTWH(0, _rulerH + laneH * 2, w, laneH * 2);
      canvas.drawRect(r, Paint()..color = scheme.secondaryContainer.withValues(alpha: 0.16));
      _text(canvas, 'BACKGROUND VOCALS', Offset(8, r.top + 2), scheme.onSurfaceVariant.withValues(alpha: 0.7), 200);
    }
    final sep = Paint()..color = scheme.outlineVariant.withValues(alpha: 0.5);
    for (var k = 1; k <= lanes; k++) {
=======
    li.labels.forEach((row, text) {
      final r = Rect.fromLTWH(0, _rulerH + laneH * row, w, laneH * (text == 'BACKGROUND VOCALS' ? 2 : 1));
      if (text == 'BACKGROUND VOCALS') canvas.drawRect(r, Paint()..color = scheme.secondaryContainer.withValues(alpha: 0.16));
      _text(canvas, text, Offset(8, r.top + 2), scheme.onSurfaceVariant.withValues(alpha: 0.7), 200);
    });
    final sep = Paint()..color = scheme.outlineVariant.withValues(alpha: 0.5);
    for (var k = 1; k <= li.rows; k++) {
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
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

    _paintWave(canvas, w, h, top);
    _grid(canvas, w, h, viewMs);
  }

  /// Everything that changes while playing: dimmed unplayed part, line / word blocks, playhead.
  void _paintOverlay(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    const laneH = _laneH;
<<<<<<< HEAD
    final top = _rulerH + laneH * lanes;
=======
    final top = _rulerH + laneH * li.rows;
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
    final playX = x(pos);
    if (wave != null && playX < w) {
      canvas.drawRect(Rect.fromLTRB(math.max(0.0, playX), top, w, h), Paint()..color = scheme.surfaceContainerLowest.withValues(alpha: 0.5));
    }

    // line lanes (lane 0: main lines, lane 2: background lines)
    final active = _activeLine();
    for (var i = 0; i < lines.length; i++) {
      final l = lines[i];
      final s = l.startMs;
      if (s == null) continue;
<<<<<<< HEAD
      if (l.isBg && !hasBg) continue;
      final laneTop = l.isBg ? _rulerH + laneH * 2 : _rulerH;
=======
      if (i >= li.lineRow.length || li.lineRow[i] < 0) continue;
      final laneTop = _rulerH + laneH * li.lineRow[i];
      final op = dim.contains(i) ? 0.3 : 1.0;
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
      double x1;
      if (l.isBg) {
        // a background bar ends when its last word ends
        x1 = l.words.isNotEmpty ? x(wordEndMs(lines, i, l.words.length - 1)) : x(s) + 160;
      } else {
<<<<<<< HEAD
        final end = nextStartAfter(lines, s);
=======
        final end = nextStartInGroup(lines, li, i);
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
        x1 = end != null ? x(end) : x(s) + 220;
      }
      final x0 = x(s);
      if (x1 < -10 || x0 > w + 10) continue;
      final sel = selected.contains((i, -1));
      final isActive = i == active && !l.isBg;
      final voice = showVoices && !l.isBg ? l.voice : null;
      final (bg, fg, solid, onSolid) = l.isBg ? (scheme.secondaryContainer, scheme.onSecondaryContainer, scheme.secondary, scheme.onSecondary) : voiceColors(scheme, voice);
      final r = Rect.fromLTRB(x0, laneTop + 4, math.max(x0 + 8, x1 - 3), laneTop + laneH - 4);
      final label = '${voice != null ? '$voice · ' : ''}${l.text.isEmpty ? '♪' : l.text}';
<<<<<<< HEAD
      _block(canvas, r, isActive ? solid : bg, isActive ? onSolid : fg, label, border: sel ? Ex.accent : null, bold: isActive, italic: l.isBg, fade: dyingLines.contains(i) ? dyingT : 0);
      canvas.drawLine(Offset(x0, laneTop), Offset(x0, h), Paint()
        ..color = (sel ? Ex.accent : scheme.onSurface).withValues(alpha: sel ? 0.9 : 0.18)
=======
      _block(canvas, r, isActive ? solid : bg, isActive ? onSolid : fg, label, border: sel ? Ex.accent : null, bold: isActive, italic: l.isBg, fade: dyingLines.contains(i) ? dyingT : 0, opacity: op);
      canvas.drawLine(Offset(x0, laneTop), Offset(x0, h), Paint()
        ..color = (sel ? Ex.accent : scheme.onSurface).withValues(alpha: (sel ? 0.9 : 0.18) * op)
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
        ..strokeWidth = sel ? 2 : 1);
    }

    // word lanes (lane 1: main words, lane 3: background words); glued syllables are underlined and bridged
    for (var i = 0; i < lines.length; i++) {
      final l = lines[i];
<<<<<<< HEAD
      if (l.isBg && !hasBg) continue;
      final laneTop = _rulerH + laneH * (l.isBg ? 3 : 1);
=======
      if (i >= li.wordRow.length || li.wordRow[i] < 0) continue;
      final laneTop = _rulerH + laneH * li.wordRow[i];
      final op = dim.contains(i) ? 0.3 : 1.0;
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
      final (bg, fg, solid, onSolid) = l.isBg ? (scheme.secondaryContainer, scheme.onSecondaryContainer, scheme.secondary, scheme.onSecondary) : voiceColors(scheme, showVoices ? l.voice : null);
      Rect? prevRect;
      bool prevGlued = false;
      for (var k = 0; k < l.words.length; k++) {
        final s = l.words[k].startMs;
        final e = wordEndMs(lines, i, k);
        final x0 = x(s), x1 = x(e);
        final glued = k + 1 < l.words.length && !RegExp(r'\s$').hasMatch(l.words[k].text);
        if (x1 < -10 || x0 > w + 10) {
          prevRect = null;
          prevGlued = glued;
          continue;
        }
        final sel = selected.contains((i, k));
        final isActiveWord = pos >= s && pos < e && (l.isBg || i == active);
        final r0 = Rect.fromLTRB(x0, laneTop + 4, math.max(x0 + 8, x1 - 3), laneTop + laneH - 4);
        final r = _block(canvas, r0, isActiveWord ? solid : bg.withValues(alpha: 0.78), isActiveWord ? onSolid : fg, l.words[k].text.trim(),
<<<<<<< HEAD
            border: sel ? Ex.accent : null, bold: isActiveWord, italic: l.isBg, fade: dyingWords.contains((i, k)) ? dyingT : 0);
        if (prevGlued && prevRect != null) {
          // bridge between the two syllables + underline across the whole glued group
          final link = Paint()
            ..color = fg.withValues(alpha: 0.95)
=======
            border: sel ? Ex.accent : null, bold: isActiveWord, italic: l.isBg, fade: dyingWords.contains((i, k)) ? dyingT : 0, opacity: op);
        if (prevGlued && prevRect != null) {
          // bridge between the two syllables + underline across the whole glued group
          final link = Paint()
            ..color = fg.withValues(alpha: 0.95 * op)
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
            ..strokeWidth = 3
            ..strokeCap = StrokeCap.round;
          canvas.drawLine(Offset(prevRect.right - 5, r.center.dy), Offset(r.left + 5, r.center.dy), link);
          canvas.drawLine(Offset(prevRect.left + 5, r.bottom - 2.5), Offset(r.right - 5, r.bottom - 2.5), link);
        }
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
        prevRect = r;
        prevGlued = glued;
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

  @override
  void paint(Canvas canvas, Size size) {
<<<<<<< HEAD
    final key = (identityHashCode(wave), identityHashCode(win), rgb, scrollMs, pps, loop, lanes, bpm, gridOffsetMs, beatsPerBar, stepBeats, size.width, size.height, scheme, fade);
=======
    final key = (identityHashCode(wave), identityHashCode(win), rgb, scrollMs, pps, loop, li.rows, bpm, gridOffsetMs, beatsPerBar, stepBeats, size.width, size.height, scheme, fade);
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
    if (cache.picture == null || cache.key != key) {
      final rec = ui.PictureRecorder();
      _paintStatic(Canvas(rec), size);
      cache.picture?.dispose();
      cache.picture = rec.endRecording();
      cache.key = key;
    }
    canvas.drawPicture(cache.picture!);
    _paintOverlay(canvas, size);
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
