import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../src/rust/model.dart';
import '../state/app_state.dart';
import '../theme/expressive.dart';

/// Spring used for every moving value on the stage (stiffness `k`, damping `c`).
class _Spring {
  _Spring(this.x, {this.k = 190, this.c = 24}) : target = x;
  double x;
  double v = 0;
  double target;
  double k, c;

  /// Returns true while still moving.
  bool step(double dt) {
    const sub = 2;
    final h = dt / sub;
    for (var i = 0; i < sub; i++) {
      v += (k * (target - x) - c * v) * h;
      x += v * h;
    }
    if ((target - x).abs() < 0.02 && v.abs() < 0.02) {
      x = target;
      v = 0;
      return false;
    }
    return true;
  }

  void snap(double value) {
    x = value;
    target = value;
    v = 0;
  }
}

bool _isSingleChar(String s) => RegExp(r'[\p{L}\p{N}]', unicode: true).allMatches(s).length <= 1;

/// One timed piece of a word (a syllable).
class _Part {
  _Part(this.text, this.start, this.end);
  final String text;
  final int start;
  int end;
  double x0 = 0, x1 = 0;
}

/// One letter of a word: its horizontal extent inside the word and the moment it is sung.
class _Letter {
  _Letter(this.x0, this.x1, this.ts, this.te);
  final double x0, x1;
  final double ts, te;
}

/// A visual word: glued syllables ("tur" + "moil;") count as one word.
class _Word {
  _Word(this.parts) : text = parts.map((p) => p.text).join();
  final List<_Part> parts;
  final String text;
  int get start => parts.first.start;
  int get end => parts.last.end;
  late final bool single = _isSingleChar(text);
  late TextPainter dim;
  late TextPainter white;
  late Size size;
  Offset pos = Offset.zero;
  double rowX = 0;
  List<_Letter> letters = const [];
  final _Spring lift = _Spring(0, k: 55, c: 11);
}

class _Line {
  _Line(this.src, {this.isBg = false, this.interlude = false, this.start = 0, this.end = 0});
  final LyricLine? src;
  final bool isBg;
  final bool interlude;
  int start;
  int end;
  int activeUntil = 0;
  bool synced = false;
  bool right = false;
  List<_Word> words = [];
  List<_Line> bgs = [];
  double fontSize = 40;
  double height = 0;
  final _Spring y = _Spring(0, k: 170, c: 22);
  final _Spring alpha = _Spring(0.4, k: 150, c: 20);
  final _Spring lit = _Spring(0, k: 150, c: 20);
  final _Spring presence = _Spring(0, k: 150, c: 19);
  final _Spring blur = _Spring(0, k: 110, c: 20);
  // own scroll position: lines follow the scroll one after another (nearest to the current line first)
  final _Spring sc = _Spring(0, k: 130, c: 21);
  double scGoal = double.nan;
  int scAt = 0;
}

class _Hit {
  _Hit(this.rect, this.ms, this.block, this.isWord);
  final Rect rect;
  final int ms;
  final int block;
  final bool isWord;
}

/// Apple-Music-like lyrics: spring-animated lines, white sweep per word (or the whole line at once when only
/// line-synced), a small slow lift on the sung word, a soft glow on long words, background vocals that drop out of
/// the main line, V2 aligned to the right, progressive blur and three bouncing dots for instrumental gaps.
/// Click a word or line to play from there.
class LyricsStage extends StatefulWidget {
  const LyricsStage({super.key, required this.app});
  final AppState app;
  @override
  State<LyricsStage> createState() => _LyricsStageState();
}

class _LyricsStageState extends State<LyricsStage> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _repaint = ValueNotifier<int>(0);
  final _clock = Stopwatch()..start();
  final _cursorHand = ValueNotifier<bool>(false);
  Duration _prev = Duration.zero;
  List<_Line> _blocks = [];
  int _sig = 0;
  double _layoutW = -1;
  double _F = 40;
  final _scroll = _Spring(0, k: 130, c: 21);
  double _userScroll = 0;
  bool _userActive = false;
  Timer? _userTimer;
  double _base = 0, _scrollMin = 0, _scrollMax = 0;
  int _lastPos = -1;
  int _stamp = 0;
  double _t = 0;
  bool _moving = true;
  bool _snapAll = true;
  bool _snapAllScroll = true;
  int _prevActive = -1;
  int _noStaggerUntil = 0;
  Size _size = Size.zero;
  Offset? _hover;
  int _hoverBlock = -1;
  final List<_Hit> _hits = [];

  AppState get app => widget.app;

  static const double _padL = 10;
  static const double _padR = 24;
  static const double _gapBg = 6;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick)..start();
    app.addListener(_onApp);
    _sig = _signature();
    _rebuild();
  }

  @override
  void dispose() {
    app.removeListener(_onApp);
    _ticker.dispose();
    _userTimer?.cancel();
    _repaint.dispose();
    _cursorHand.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- model
  int _signature() => Object.hashAll([
        app.lines.length,
        app.durationMs,
        app.singersEnabled,
        for (final e in app.lines)
          Object.hash(e.id, e.line.text, e.line.startMs, e.line.isBg, e.line.voice, Object.hashAll([for (final w in e.line.words) Object.hash(w.startMs, w.endMs, w.text)])),
      ]);

  void _onApp() {
    final s = _signature();
    if (s != _sig) {
      _sig = s;
      final wasEmpty = _blocks.isEmpty;
      _rebuild();
      if (wasEmpty != _blocks.isEmpty && mounted) setState(() {});
    }
    _moving = true;
  }

  static int _natEnd(LyricLine l) {
    final s = l.startMs ?? 0;
    if (l.words.isNotEmpty) {
      final lw = l.words.last;
      return lw.endMs ?? (lw.startMs + math.max(500, lw.text.trim().length * 90));
    }
    return s + (l.text.length * 70).clamp(1500, 6000).toInt();
  }

  List<_Word> _wordsFor(LyricLine l, int lineStart) {
    final out = <_Word>[];
    if (l.words.isEmpty) {
      for (final m in RegExp(r'\S+').allMatches(l.text)) {
        out.add(_Word([_Part(m.group(0)!, lineStart, lineStart)]));
      }
      return out;
    }
    final ws = l.words;
    var i = 0;
    while (i < ws.length) {
      final parts = <_Part>[];
      var j = i;
      while (true) {
        final t = ws[j].text;
        if (t.trim().isNotEmpty) parts.add(_Part(t.trim(), ws[j].startMs, ws[j].endMs ?? -1));
        final glued = j + 1 < ws.length && t.isNotEmpty && !RegExp(r'\s$').hasMatch(t);
        if (!glued) break;
        j++;
      }
      if (parts.isNotEmpty) out.add(_Word(parts));
      i = j + 1;
    }
    return out;
  }

  _Line _mk(LyricLine l, bool bg) {
    final line = _Line(l, isBg: bg, start: l.startMs!);
    line.synced = l.words.isNotEmpty;
    line.words = _wordsFor(l, line.start);
    return line;
  }

  /// Fills missing word ends. The last word of a line without an end lasts until `lineEnd`
  /// (the start of the next line) unless `capLast` (no next line to wait for).
  void _finishTimes(_Line l, int lineEnd, {required bool capLast}) {
    for (var g = 0; g < l.words.length; g++) {
      final w = l.words[g];
      for (var k = 0; k < w.parts.length; k++) {
        final p = w.parts[k];
        if (p.end < 0) {
          if (k + 1 < w.parts.length) {
            p.end = w.parts[k + 1].start;
          } else if (g + 1 < l.words.length) {
            p.end = l.words[g + 1].parts.first.start;
          } else {
            p.end = capLast ? math.min(lineEnd, p.start + math.max(600, w.text.length * 110)) : lineEnd;
          }
        }
        if (p.end < p.start) p.end = p.start;
      }
    }
  }

  void _rebuild() {
    final singers = app.singersEnabled;
    final mains = <_Line>[];
    _Line? cur;
    for (final e in app.lines) {
      final l = e.line;
      if (l.startMs == null) continue;
      if (l.isBg && cur != null) {
        final b = _mk(l, true);
        b.right = cur.right;
        cur.bgs.add(b);
      } else {
        cur = _mk(l, false);
        cur.right = singers && l.voice == 'v2';
        mains.add(cur);
      }
    }
    final order = List<int>.generate(mains.length, (i) => i)..sort((a, b) => mains[a].start != mains[b].start ? mains[a].start.compareTo(mains[b].start) : a.compareTo(b));
    final sorted = [for (final i in order) mains[i]];
    bool marker(_Line m) => m.src!.text.trim().isEmpty && m.src!.words.isEmpty;
    final blocks = <_Line>[];
    if (sorted.isNotEmpty && sorted.first.start >= 3000) blocks.add(_Line(null, interlude: true, start: 0, end: sorted.first.start));
    for (var i = 0; i < sorted.length; i++) {
      final m = sorted[i];
      final next = i + 1 < sorted.length ? sorted[i + 1] : null;
      final prevRight = blocks.isEmpty ? false : blocks.last.right;
      if (marker(m)) {
        final ib = _Line(null, interlude: true, start: m.start, end: next?.start ?? math.max(m.start + 4000, app.durationMs))..right = prevRight;
        // background vocals attached to an instrumental marker line belong to that instrumental gap
        for (final b in m.bgs) {
          b.end = _natEnd(b.src!);
          _finishTimes(b, b.end, capLast: true);
          b.right = ib.right;
          ib.bgs.add(b);
        }
        blocks.add(ib);
        continue;
      }
      final lineEnd = next?.start ?? _natEnd(m.src!);
      m.end = lineEnd;
      _finishTimes(m, lineEnd, capLast: next == null);
      var until = lineEnd;
      for (final w in m.words) {
        until = math.max(until, w.end);
      }
      m.activeUntil = until; // lines that overlap the next one stay "selected" together
      for (final b in m.bgs) {
        b.end = _natEnd(b.src!);
        _finishTimes(b, b.end, capLast: true);
      }
      blocks.add(m);
      if (next != null && !marker(next)) {
        // gap detection: an explicit end of the last word, or an estimate for line-synced lines
        final gapStart = m.src!.words.isEmpty ? _natEnd(m.src!) : m.src!.words.last.endMs;
        if (gapStart != null && next.start - gapStart >= 4000) blocks.add(_Line(null, interlude: true, start: gapStart, end: next.start)..right = m.right);
      }
    }
    // background lines that are sung during an instrumental gap appear in that gap
    final gaps = [for (final b in blocks) if (b.interlude) b];
    for (final b in blocks) {
      if (b.interlude) continue;
      final moved = <_Line>[];
      for (final g in b.bgs) {
        for (final ib in gaps) {
          if (g.start >= ib.start && g.start < ib.end) {
            ib.bgs.add(g);
            moved.add(g);
            break;
          }
        }
      }
      b.bgs.removeWhere(moved.contains);
    }
    _blocks = blocks;
    _layoutW = -1;
    _snapAll = true;
    _moving = true;
  }

  // --------------------------------------------------------------- layout
  TextStyle _style(double f, {Paint? foreground, Color? color}) => TextStyle(fontFamily: Ex.font, fontSize: f, fontWeight: FontWeight.w700, height: 1.0, color: foreground == null ? color : null, foreground: foreground);

  double _measure(String s, double f) {
    final tp = TextPainter(text: TextSpan(text: s, style: _style(f, color: Colors.white)), textDirection: TextDirection.ltr)..layout();
    final w = tp.width;
    tp.dispose();
    return w;
  }

  void _layoutLine(_Line l, double maxW, double f) {
    l.fontSize = f;
    final spaceW = _measure('a a', f) - _measure('aa', f);
    final lineH = f * 1.3;
    final rows = <List<_Word>>[];
    var row = <_Word>[];
    var x = 0.0;
    for (final w in l.words) {
      w.dim = TextPainter(text: TextSpan(text: w.text, style: _style(f, color: Colors.white.withValues(alpha: 0.42))), textDirection: TextDirection.ltr)..layout();
      w.white = TextPainter(text: TextSpan(text: w.text, style: _style(f, color: Colors.white)), textDirection: TextDirection.ltr)..layout();
      w.size = Size(w.white.width, w.white.height);
      w.letters = l.synced && !w.single ? _lettersOf(w) : const [];
      if (x > 0 && x + w.size.width > maxW) {
        rows.add(row);
        row = <_Word>[];
        x = 0;
      }
      w.rowX = x;
      row.add(w);
      x += w.size.width + spaceW;
      var prefix = '';
      for (final p in w.parts) {
        p.x0 = _measure(prefix, f);
        prefix += p.text;
        p.x1 = _measure(prefix, f);
      }
    }
    if (row.isNotEmpty) rows.add(row);
    for (var r = 0; r < rows.length; r++) {
      final rowW = rows[r].last.rowX + rows[r].last.size.width;
      final shift = l.right ? maxW - rowW : 0.0;
      for (final w in rows[r]) {
        w.pos = Offset(w.rowX + shift, r * lineH);
      }
    }
    l.height = math.max(1, rows.length) * lineH;
  }

  /// Letter extents (from the laid-out text) and the time each letter is sung: a part's time is shared by its letters.
  List<_Letter> _lettersOf(_Word w) {
    final raw = <(double, double, double, double)>[]; // x0, x1, ts, te
    var off = 0;
    for (final p in w.parts) {
      final spans = <(int, int)>[];
      var o = off;
      for (final r in p.text.runes) {
        final len = r > 0xFFFF ? 2 : 1;
        if (String.fromCharCode(r).trim().isNotEmpty) spans.add((o, o + len));
        o += len;
      }
      off = o;
      final n = spans.length;
      for (var k = 0; k < n; k++) {
        final boxes = w.white.getBoxesForSelection(TextSelection(baseOffset: spans[k].$1, extentOffset: spans[k].$2));
        if (boxes.isEmpty) continue;
        final dur = math.max(1, p.end - p.start);
        raw.add((boxes.first.left, boxes.last.right, p.start + dur * k / n, p.start + dur * (k + 1) / n));
      }
    }
    // tile the word: each letter's region runs up to the next letter, so the clips leave no gaps
    return [
      for (var k = 0; k < raw.length; k++)
        _Letter(k == 0 ? -8.0 : raw[k].$1, k == raw.length - 1 ? w.size.width + 8 : raw[k + 1].$1, raw[k].$3, raw[k].$4),
    ];
  }

  double get _maxW => math.max(120.0, _size.width - _padL - _padR);

  void _ensureLayout(double width) {
    if ((width - _layoutW).abs() < 0.5) return;
    _layoutW = width;
    _F = (width * 0.05).clamp(26.0, 46.0).toDouble();
    final maxW = math.max(120.0, width - _padL - _padR);
    for (final b in _blocks) {
      if (b.interlude) {
        b.height = _F * 0.95;
      } else {
        _layoutLine(b, maxW, _F);
      }
      for (final g in b.bgs) {
        _layoutLine(g, maxW, _F * 0.62);
      }
    }
    _snapAll = true;
  }

  // --------------------------------------------------------------- frame
  void _onTick(Duration elapsed) {
    final dt = math.min(0.033, (elapsed - _prev).inMicroseconds / 1e6);
    _prev = elapsed;
    if (_size.isEmpty || _blocks.isEmpty) return;
    final p = app.pos.value;
    if (p != _lastPos) {
      _lastPos = p;
      _stamp = _clock.elapsedMilliseconds;
    }
    _t = p + (app.playing ? math.min(66, _clock.elapsedMilliseconds - _stamp) * app.speed : 0);
    _updateHover();
    final moving = _update(dt);
    if (moving || app.playing || _moving) {
      _moving = moving;
      _repaint.value++;
    }
  }

  void _updateHover() {
    var hit = -1;
    var hand = false;
    final h = _hover;
    if (h != null) {
      for (var i = _hits.length - 1; i >= 0; i--) {
        if (_hits[i].rect.contains(h)) {
          hit = _hits[i].block;
          hand = true;
          break;
        }
      }
    }
    _hoverBlock = hit;
    if (_cursorHand.value != hand) _cursorHand.value = hand;
  }

  double _bgTarget(_Line g, double t) {
    if (app.playerAlwaysBg) return 1;
    if (_userActive && app.playerBgOnScroll) return 1;
    if (app.playerKeepBg) return t >= g.start - 350 ? 1 : 0;
    return (t >= g.start - 350 && t < g.end + 800) ? 1 : 0;
  }

  bool _stepLine(_Line l, double dt) {
    var m = false;
    m |= l.alpha.step(dt);
    m |= l.lit.step(dt);
    m |= l.presence.step(dt);
    m |= l.blur.step(dt);
    return m;
  }

  bool _update(double dt) {
    final t = _t;
    final blocks = _blocks;
    var moving = false;
    var active = -1;
    for (var i = 0; i < blocks.length; i++) {
      if (blocks[i].start <= t) active = i;
    }
    final blurOn = app.playerBlur && !_userActive;
    var y = 0.0;
    final gap = _F * 0.5;
    double activeTop = 0, lastTop = 0;
    for (var i = 0; i < blocks.length; i++) {
      final b = blocks[i];
      double blurT = 0;
      if (b.interlude) {
        b.presence.target = (t >= b.start && t < b.end - 120) ? 1 : 0;
        b.y.target = y;
        var h = (b.height + gap) * b.presence.x.clamp(0.0, 1.0);
        for (final g in b.bgs) {
          g.presence.target = _bgTarget(g, t);
          h += (g.height + _gapBg) * g.presence.x.clamp(0.0, 1.0);
          g.alpha.target = g.presence.target * 0.85;
          g.lit.target = (t >= g.start - 100 && t < g.end + 400) ? 1 : 0;
          g.blur.target = (blurOn && g.lit.target < 0.5) ? 2.0 : 0;
        }
        y += h;
        b.alpha.target = 1;
      } else {
        b.presence.target = 1;
        b.y.target = y;
        var h = b.height;
        final isLit = t >= b.start && t < b.activeUntil;
        final d = (i - active).abs();
        if (blurOn && !isLit && i != _hoverBlock) blurT = math.min(5.5, d * 1.7);
        for (final g in b.bgs) {
          g.presence.target = _bgTarget(g, t);
          h += (g.height + _gapBg) * g.presence.x.clamp(0.0, 1.0);
          g.alpha.target = g.presence.target * 0.85;
          g.lit.target = (t >= g.start - 100 && t < g.end + 400) ? 1 : 0;
          g.blur.target = g.lit.target > 0.5 ? 0 : blurT;
        }
        y += h + gap;
        double a;
        if (isLit) {
          a = 1;
        } else if (i <= active) {
          a = 0.2; // already sung: darker than the lines that have not started yet
        } else if (i - active == 1) {
          a = 0.6;
        } else if (i - active == 2) {
          a = 0.48;
        } else {
          a = 0.38;
        }
        if (i == _hoverBlock && !isLit) a = math.min(1, a + 0.22);
        b.alpha.target = a;
        b.lit.target = isLit ? 1 : 0;
        b.blur.target = blurT;
        lastTop = b.y.target;
      }
      if (i == active) activeTop = b.y.target;
    }
    // scroll: follow the current line, free scrolling limited to 3/4 of the screen of empty space
    final anchor = _size.height * 0.34;
    _base = (active < 0 ? 0 : activeTop) - anchor;
    _scrollMin = -_size.height * 0.75;
    _scrollMax = math.max(_scrollMin, lastTop - _size.height * 0.25);
    _scroll.target = (_base + _userScroll).clamp(_scrollMin, _scrollMax).toDouble();
    if (_snapAll) {
      for (final b in blocks) {
        b.y.snap(b.y.target);
        b.alpha.snap(b.alpha.target);
        b.lit.snap(b.lit.target);
        b.presence.snap(b.presence.target);
        b.blur.snap(b.blur.target);
        for (final g in b.bgs) {
          g.alpha.snap(g.alpha.target);
          g.lit.snap(g.lit.target);
          g.presence.snap(g.presence.target);
          g.blur.snap(g.blur.target);
        }
      }
      _scroll.snap(_scroll.target);
      _snapAll = false;
      _snapAllScroll = true;
    }
    // lines follow the scroll one after another: the nearest to the current line first, the rest a beat later
    final goal = _scroll.target;
    final now = _clock.elapsedMilliseconds;
    // the wave is for the song moving on to the next line; after a seek (play from a line, clicking the timeline) everything moves together
    if (_prevActive >= 0 && (active - _prevActive).abs() > 1) _noStaggerUntil = now + 900;
    _prevActive = active;
    final stagger = now >= _noStaggerUntil;
    for (var i = 0; i < blocks.length; i++) {
      final b = blocks[i];
      if (_userActive || b.scGoal.isNaN) {
        b.sc.target = goal;
        b.scGoal = goal;
      } else if (b.scGoal != goal) {
        b.scGoal = goal;
        b.scAt = stagger ? now + math.min(8, (i - active).abs()) * 42 : now;
      }
      if (b.sc.target != b.scGoal && now >= b.scAt) b.sc.target = b.scGoal;
      moving |= b.sc.target != b.scGoal;
      if (_snapAllScroll) b.sc.snap(goal);
    }
    _snapAllScroll = false;
    for (final b in blocks) {
      moving |= b.sc.step(dt);
      moving |= b.y.step(dt);
      moving |= _stepLine(b, dt);
      if (!b.interlude) moving |= _liftWords(b, t, dt, b.lit.target > 0.5);
      for (final g in b.bgs) {
        moving |= _stepLine(g, dt);
        moving |= _liftWords(g, t, dt, g.lit.target > 0.5);
      }
    }
    return moving;
  }

  /// Sung words lift a little, slowly; very short words react faster. A word can come down while the next goes up.
  bool _liftWords(_Line l, double t, double dt, bool on) {
    if (!l.synced) return false;
    var moving = false;
    for (final w in l.words) {
      final dur = w.end - w.start;
      final fast = dur < 260;
      w.lift.k = fast ? 190 : 55;
      w.lift.c = fast ? 20 : 11;
      w.lift.target = (on && t >= w.start && t < w.end) ? 1 : 0;
      moving |= w.lift.step(dt);
    }
    return moving;
  }

  // ---------------------------------------------------------------- paint
  void _paint(Canvas canvas, Size size) {
    _size = size;
    _ensureLayout(size.width);
    _hits.clear();
    final gap = _F * 0.5;
    for (var i = 0; i < _blocks.length; i++) {
      final b = _blocks[i];
      final top = b.y.x - b.sc.x;
      final pr = b.presence.x.clamp(0.0, 1.0);
      var extent = b.interlude ? (b.height + gap) * pr : b.height;
      for (final g in b.bgs) {
        extent += (g.height + _gapBg) * g.presence.x.clamp(0.0, 1.0);
      }
      if (top > size.height + 80 || top + extent < -80) continue;
      var bgTop = top;
      if (b.interlude) {
        _paintDots(canvas, b, top);
        bgTop = top + (b.height + gap) * pr;
      } else {
        _paintLine(canvas, b, top, i);
        bgTop = top + b.height + _gapBg;
      }
      for (final g in b.bgs) {
        final gp = g.presence.x.clamp(0.0, 1.0);
        if (gp < 0.02) continue;
        // background lines drop out of the line above while fading in
        final drop = -(1 - gp) * (g.height + _gapBg) * 0.9;
        _paintLine(canvas, g, bgTop + drop, i);
        bgTop += (g.height + _gapBg) * gp;
      }
    }
  }

  void _paintLine(Canvas canvas, _Line l, double top, int block) {
    final t = _t;
    final a = l.alpha.x.clamp(0.0, 1.0);
    if (a < 0.01) return;
    final lit = l.lit.x.clamp(0.0, 1.0);
    final scale = 0.94 + 0.06 * (l.isBg ? 1.0 : lit);
    final maxW = _maxW;
    final ax = l.right ? maxW : 0.0; // scale around the aligned edge
    canvas.save();
    canvas.translate(_padL, top);
    canvas.translate(ax, l.height / 2);
    canvas.scale(scale);
    canvas.translate(-ax, -l.height / 2);
    final layerPaint = Paint()..color = Color.fromRGBO(255, 255, 255, a);
    final sigma = l.blur.x;
    if (sigma > 0.35) layerPaint.imageFilter = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma);
    canvas.saveLayer(Rect.fromLTWH(-30, -30, maxW + 60, l.height + 60), layerPaint);
    for (final w in l.words) {
      final letterMode = app.playerLetters && l.synced && !w.single && w.letters.isNotEmpty;
      final lift = (l.synced && !letterMode) ? lit * w.lift.x * 2.0 : 0.0;
      canvas.save();
      canvas.translate(w.pos.dx, w.pos.dy - lift);
      if (l.synced && lit > 0.05 && w.end - w.start >= 1100) _glow(canvas, w, t, l.fontSize, lit);
      double layerAlpha = lit;
      if (l.synced && w.single) {
        // a one-letter word only fades to white
        final dur = math.max(150.0, math.min((w.end - w.start).toDouble(), 320.0));
        layerAlpha *= ((t - w.start) / dur).clamp(0.0, 1.0);
      }
      if (letterMode) {
        _paintWordLetters(canvas, w, l, t, lit, layerAlpha);
      } else {
        w.dim.paint(canvas, Offset.zero);
        if (lit > 0.01 && layerAlpha > 0.01) _fillWhite(canvas, w, l, t, layerAlpha);
      }
      canvas.restore();
      _hits.add(_Hit(Rect.fromLTWH(_padL + w.pos.dx - 3, top + w.pos.dy - 2, w.size.width + 6, w.size.height + 4), w.start, block, true));
    }
    canvas.restore();
    canvas.restore();
    _hits.add(_Hit(Rect.fromLTWH(_padL, top, maxW, l.height), l.start, block, false));
  }

  /// Width (px) of the white sweep inside the word: piecewise over its syllables.
  double _front(_Word w, double t) {
    var front = 0.0;
    for (final p in w.parts) {
      if (t >= p.end) {
        front = p.x1;
      } else if (t > p.start) {
        final dur = math.max(1, p.end - p.start);
        front = p.x0 + (p.x1 - p.x0) * ((t - p.start) / dur);
        break;
      } else {
        break;
      }
    }
    return front;
  }

  /// The white sweep over a word (unchanged from the classic word animation).
  void _fillWhite(Canvas canvas, _Word w, _Line l, double t, double layerAlpha) {
    final r = Rect.fromLTWH(-8, -8, w.size.width + 16, w.size.height + 16);
    canvas.saveLayer(r, Paint()..color = Color.fromRGBO(255, 255, 255, layerAlpha));
    if (!l.synced || w.single) {
      w.white.paint(canvas, Offset.zero);
    } else {
      final f = _front(w, t);
      if (f >= w.size.width - 0.5) {
        w.white.paint(canvas, Offset.zero);
      } else if (f > 0) {
        canvas.saveLayer(r, Paint());
        w.white.paint(canvas, Offset.zero);
        final edge = l.fontSize * 0.45;
        canvas.drawRect(
          r,
          Paint()
            ..blendMode = BlendMode.dstIn
            ..shader = ui.Gradient.linear(Offset(f - edge, 0), Offset(f, 0), [Colors.white, Colors.white.withValues(alpha: 0)]),
        );
        canvas.restore();
      }
    }
    canvas.restore();
  }

  /// Vertical motion of one letter: a soft attack when it is sung and a long, slow release afterwards (0..1).
  double _env(double t, _Letter k) {
    if (t <= k.ts) return 0;
    final u = ((t - k.ts) / 280.0).clamp(0.0, 1.0);
    final rise = u * u * (3 - 2 * u);
    final fall = t <= k.te ? 1.0 : math.exp(-(t - k.te) / 450.0);
    return rise * fall;
  }

  /// Letter animation: the sweep is the same as the word animation, only the up / down motion is per letter.
  void _paintWordLetters(Canvas canvas, _Word w, _Line l, double t, double lit, double layerAlpha) {
    final ls = w.letters;
    final amp = math.max(3.0, l.fontSize * 0.06) * lit;
    final r = Rect.fromLTWH(-8, -8, w.size.width + 16, w.size.height + 16);
    // letters that are not moving are drawn together; moving letters one by one
    double? runStart;
    void segment(double x0, double x1, double lift) {
      canvas.save();
      canvas.clipRect(Rect.fromLTRB(x0, r.top, x1, r.bottom));
      canvas.translate(0, -lift);
      w.dim.paint(canvas, Offset.zero);
      if (lit > 0.01 && layerAlpha > 0.01) _fillWhite(canvas, w, l, t, layerAlpha);
      canvas.restore();
    }

    for (var k = 0; k < ls.length; k++) {
      final lift = amp * _env(t, ls[k]);
      if (lift < 0.04) {
        runStart ??= ls[k].x0;
        if (k == ls.length - 1) segment(runStart, ls[k].x1, 0);
      } else {
        if (runStart != null) {
          segment(runStart, ls[k].x0, 0);
          runStart = null;
        }
        segment(ls[k].x0, ls[k].x1, lift);
      }
    }
  }

  void _glow(Canvas canvas, _Word w, double t, double f, double lit) {
    final dur = (w.end - w.start).toDouble();
    if (t < w.start || t > w.end + 40) return;
    final p = ((t - w.start) / dur).clamp(0.0, 1.0);
    final remaining = w.end - t;
    final fadeWindow = math.min(380.0, dur * 0.4);
    final fade = remaining >= fadeWindow ? 1.0 : (remaining / fadeWindow).clamp(0.0, 1.0);
    final grow = p * p * (3 - 2 * p);
    final g = (0.22 + 0.78 * grow) * fade * lit;
    if (g < 0.02) return;
    final tp = TextPainter(
      text: TextSpan(
        text: w.text,
        style: _style(
          f,
          foreground: Paint()
            ..color = Colors.white.withValues(alpha: 0.6 * g)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 3 + 8 * g),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset.zero);
    tp.dispose();
  }

  void _paintDots(Canvas canvas, _Line b, double top) {
    final p = b.presence.x.clamp(0.0, 1.0);
    if (p < 0.02) return;
    final t = _t;
    final r = _F * 0.11;
    final sp = r * 3.4;
    final cy = top + b.height / 2 - (1 - p) * _F * 0.9;
    final span = math.max(1, b.end - b.start);
    final progress = ((t - b.start) / span).clamp(0.0, 1.0);
    // dots follow the side of the line above them
    final x0 = b.right ? _padL + _maxW - 2 * sp - r : _padL + _F * 0.25;
    for (var i = 0; i < 3; i++) {
      final bounce = math.max(0.0, math.sin((t / 1000 * 0.6 - i * 0.2) * 2 * math.pi));
      final up = math.pow(bounce, 1.4).toDouble() * _F * 0.16;
      final lit = (progress * 3 - i).clamp(0.0, 1.0);
      canvas.drawCircle(Offset(x0 + i * sp, cy - up), r * (0.85 + 0.2 * lit), Paint()..color = Colors.white.withValues(alpha: p * (0.35 + 0.65 * lit)));
    }
  }

  // ------------------------------------------------------------ interaction
  void _tap(Offset pos) {
    _Hit? line;
    for (var i = _hits.length - 1; i >= 0; i--) {
      final h = _hits[i];
      if (!h.rect.contains(pos)) continue;
      if (h.isWord) {
        _play(h.ms);
        return;
      }
      line ??= h;
    }
    if (line != null) _play(line.ms);
  }

  void _play(int ms) {
    app.playFrom(ms);
    _userTimer?.cancel();
    _userScroll = 0;
    _userActive = false;
    _moving = true;
  }

  void _onSignal(PointerSignalEvent e) {
    if (e is! PointerScrollEvent) return;
    GestureBinding.instance.pointerSignalResolver.register(e, (PointerSignalEvent ev) {
      final se = ev as PointerScrollEvent;
      // free scrolling stops 3/4 of a screen past the first and the last line
      _userScroll = (_userScroll + se.scrollDelta.dy).clamp(_scrollMin - _base, _scrollMax - _base).toDouble();
      _userActive = true;
      _userTimer?.cancel();
      _userTimer = Timer(const Duration(milliseconds: 2600), () {
        _userScroll = 0; // glide back to the current line and bring the blur back
        _userActive = false;
        _moving = true;
      });
      _moving = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_blocks.isEmpty) {
      return Center(child: Text('No synced lyrics yet.\nTime some lines in the Editor tab.', textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Colors.white60)));
    }
    return ValueListenableBuilder<bool>(
      valueListenable: _cursorHand,
      builder: (context, hand, child) => MouseRegion(
        cursor: hand ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onHover: (e) => _hover = e.localPosition,
        onExit: (_) => _hover = null,
        child: child,
      ),
      child: Listener(
        onPointerSignal: _onSignal,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) => _tap(d.localPosition),
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (r) => const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Colors.white, Colors.white, Colors.transparent], stops: [0, 0.07, 0.9, 1]).createShader(r),
            child: ClipRect(
              child: CustomPaint(
                painter: _StagePainter(this, _repaint),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StagePainter extends CustomPainter {
  _StagePainter(this.state, Listenable repaint) : super(repaint: repaint);
  final _LyricsStageState state;
  @override
  void paint(Canvas canvas, Size size) => state._paint(canvas, size);
  @override
  bool shouldRepaint(covariant _StagePainter old) => true;
}
