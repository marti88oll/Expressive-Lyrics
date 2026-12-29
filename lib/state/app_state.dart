import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/material.dart' show Color, ThemeMode;
import 'package:path_provider/path_provider.dart';

import '../palette.dart';
import '../src/rust/api/library.dart';
import '../src/rust/api/lyrics.dart';
import '../src/rust/api/player.dart';
import '../src/rust/api/waveform.dart';
import '../src/rust/model.dart';
import '../src/rust/peaks.dart';
import '../src/rust/tags.dart';

class EditLine {
  EditLine(this.id, this.line);
  final int id;
  LyricLine line;
}

const Object _keep = Object();

/// Copy of a line with some fields replaced (pass `start: null` / `voice: null` to clear them).
LyricLine cl(LyricLine l, {Object? start = _keep, String? text, List<LyricWord>? words, Object? voice = _keep, bool? isBg}) => LyricLine(
  startMs: identical(start, _keep) ? l.startMs : start as int?,
  text: text ?? l.text,
  words: words ?? l.words,
  voice: identical(voice, _keep) ? l.voice : voice as String?,
  isBg: isBg ?? l.isBg,
);

/// Copy of a word (pass `end: null` to clear the end).
LyricWord cw(LyricWord w, {int? start, Object? end = _keep, String? text}) =>
    LyricWord(startMs: start ?? w.startMs, endMs: identical(end, _keep) ? w.endMs : end as int?, text: text ?? w.text);

typedef Snapshot = List<(int, LyricLine)>;

String fmtTs(int ms) {
  final cs = (ms + 5) ~/ 10;
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(cs ~/ 6000)}:${two((cs ~/ 100) % 60)}.${two(cs % 100)}';
}

/// Parses `mm:ss`, `mm:ss.x`, `mm:ss.xx`, `mm:ss.xxx`; null if invalid.
int? parseTs(String s) {
  final m = RegExp(r'^\s*(\d+):(\d{1,2})(?:[.:](\d{1,3}))?\s*$').firstMatch(s);
  if (m == null) return null;
  final frac = m[3] == null ? 0 : int.parse(m[3]!.padRight(3, '0'));
  return (int.parse(m[1]!) * 60 + int.parse(m[2]!)) * 1000 + frac;
}

/// First timed line start strictly after `s`, or null.
int? nextStartAfter(List<LyricLine> lines, int s) {
  int? best;
  for (final l in lines) {
    final v = l.startMs;
    if (l.isBg) continue;
    if (v != null && v > s && (best == null || v < best)) best = v;
  }
  return best;
}

class AppState extends ChangeNotifier {
  // ---- navigation / library ----
  int tab = 0; // 0 = library, 1 = editor
  List<String> roots = [];
  List<TrackInfo> tracks = [];
  List<String> scanErrors = [];
  bool scanning = false;
  String query = '';
  String libView = 'songs'; // songs | albums | singles | folders
  String? message;

  // ---- editor ----
  TrackInfo? current;
  List<EditLine> lines = [];
  List<LyricsMetaEntry> meta = [];
  int _nextId = 1;
  Waveform? waveform;
  int durationMs = 0;
  final ValueNotifier<int> pos = ValueNotifier(0);

  /// Index of the line being sung; notifies only when it changes (list rows listen to this, not to every position tick).
  final ValueNotifier<int> activeLineN = ValueNotifier(-1);

  AppState() {
    pos.addListener(() {
      final a = activeLine;
      if (a != activeLineN.value) activeLineN.value = a;
    });
  }
  bool playing = false;
  double speed = 1.0;
  bool preservePitch = true; // false: pitch follows the speed (plain resampling)
  int? loopA, loopB;
  bool loopOn = false;
  // selection: primary (selLine/selWord) + a set of (line id, word) for multi-select
  int _selLine = -1, _selWord = -1;
  Set<(int, int)> _sel = {};
  (int, int)? _anchor;
  int get selLine => _selLine;
  int get selWord => _selWord;
  set selLine(int v) {
    _selLine = v;
    _rebuildSel();
  }

  set selWord(int v) {
    _selWord = v;
    _rebuildSel();
  }

  void _rebuildSel() {
    if (_selLine >= 0 && _selLine < lines.length) {
      _sel = {(lines[_selLine].id, _selWord)};
      _anchor = (_selLine, _selWord);
    } else {
      _sel = {};
      _anchor = null;
    }
  }

  // snapping + BPM grid (grid is per song)
  bool snapToPlayhead = true;
  bool snapToGrid = true;
  bool snapToTransient = false;
  double? bpm;
  double gridOffsetMs = 0;
  int beatsPerBar = 4;
  List<int> transients = [];
  double viewPps = 120; // set by the waveform so snapping tolerance follows the zoom
  bool autoSort = false;
  Uint8List? cover; // album art of the open song (for the Player tab)
  List<Color> coverColors = []; // prominent colours of the cover
  // Player tab settings
  String playerBg = 'blur'; // blur | app | cover | gradient
  bool playerKeepBg = false; // background vocals stay after they are sung
  bool playerAlwaysBg = false; // background vocals always visible
  bool playerBgOnScroll = true; // show them while scrolling so they can be clicked
  bool playerLetters = true; // Player: up/down motion per letter (false = classic per-word motion)
  bool colorCodeText = true; // colors in the lyrics text view
  bool playerBlur = true; // progressive blur on lines that are not playing
  bool songLoop = false; // loop the whole song
  bool rgbWave = false; // Rekordbox-style colour by frequency
  bool detailedWave = true; // fade into a line / outline when zoomed in (off = bars only)
  bool oled = false; // pure black theme
  bool splitWordLanes = false; // editor: two word lanes (display only)
  bool laneBySinger = false; // editor: V2 lines/words in their own lanes (display only)
  bool refreshCover = true; // re-write the embedded cover on every save
  bool id3v23 = true; // write ID3v2.3 tags
  double waveFraction = 0.55; // share of the editor height used by the waveform
  Map<String, dynamic> _songGrid = {};
  bool loading = false;

  // ---- history ----
  final List<Snapshot> _undo = [];
  final List<Snapshot> _redo = [];
  bool _batch = false;
  int _textKey = -1;
  DateTime _textAt = DateTime.fromMillisecondsSinceEpoch(0);

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  Snapshot _snap() => [for (final e in lines) (e.id, e.line)];

  void _record() {
    _undo.add(_snap());
    if (_undo.length > 300) _undo.removeAt(0);
    _redo.clear();
    dirty = true;
  }

  void _push() {
    if (_batch) return;
    _textKey = -1;
    _record();
  }

  /// Call once when a drag actually starts so the whole drag is one undo step.
  void beginEdit() {
    if (_batch) return;
    _record();
    _batch = true;
  }

  void endEdit() {
    if (!_batch) return;
    _batch = false;
    _autoSortIfNeeded();
    notifyListeners(); // one full notification for the whole drag
  }

  /// Bumped by notifications that happen during a pointer drag: only the waveform listens to it.
  final ValueNotifier<int> waveformTick = ValueNotifier(0);
  bool _quiet = false;

  /// While a drag is going on (an edit batch or a selection box), changes only wake the waveform instead of every listener
  /// (lyrics list, text view, panels...); [endEdit] / [endQuiet] send the normal notification once.
  @override
  void notifyListeners() {
    if (_batch || _quiet) {
      waveformTick.value++;
      return;
    }
    super.notifyListeners();
  }

  void beginQuiet() => _quiet = true;

  void endQuiet() {
    if (!_quiet) return;
    _quiet = false;
    notifyListeners();
  }

  void _restore(Snapshot s) {
    lines = [for (final (id, l) in s) EditLine(id, l)];
    selLine = selLine.clamp(-1, lines.length - 1).toInt();
    selWord = -1;
    _textKey = -1;
    dirty = true;
    notifyListeners();
  }

  void undo() {
    if (_undo.isEmpty) return;
    _redo.add(_snap());
    _restore(_undo.removeLast());
  }

  void redo() {
    if (_redo.isEmpty) return;
    _undo.add(_snap());
    _restore(_redo.removeLast());
  }

  // ---- settings ----
  ThemeMode themeMode = ThemeMode.dark;
  int seekStepSec = 5;
  bool showWordEnds = false;
  bool dirty = false;
  LrcStyle style = LrcStyle(wordTags: WordTagStyle.startEndPaired, includeVoice: true, bgStyle: BgStyle.bracket, precision: TimePrecision.milliseconds);

  // ---- export options ----
  EditableTags tags = EditableTags();
  bool writeMetadata = false;
  bool embed = true;
  bool sidecar = true;
  LrcFormat embedFormat = LrcFormat.enhanced;
  LrcFormat sidecarFormat = LrcFormat.enhanced;
  String? sidecarDir;

  Timer? _ticker;

  // ===================== navigation =====================
  void setTab(int t) {
    tab = t;
    notifyListeners();
  }

  void setLibView(String v) {
    libView = v;
    _save();
    notifyListeners();
  }

  // ---- cover thumbnails for the library (small JPEGs cached on disk by Rust, kept in memory here)
  final Map<String, Uint8List?> _thumbCache = {};
  final Map<String, Future<Uint8List?>> _thumbPending = {};
  String? _thumbDir;

  Future<Uint8List?> coverThumb(String path) {
    if (_thumbCache.containsKey(path)) return Future.value(_thumbCache[path]);
    return _thumbPending[path] ??= () async {
      _thumbDir ??= '${(await dataDir()).path}${Platform.pathSeparator}cache';
      final b = await getCoverThumb(path: path, cacheDir: _thumbDir!, size: 256);
      if (_thumbCache.length > 1500) _thumbCache.clear();
      _thumbCache[path] = b;
      _thumbPending.remove(path);
      return b;
    }();
  }

  void setQuery(String q) {
    query = q;
    notifyListeners();
  }

  List<TrackInfo> get filtered {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return tracks;
    return tracks.where((t) => '${t.title ?? ''} ${t.artist ?? ''} ${t.album ?? ''} ${t.fileName}'.toLowerCase().contains(q)).toList();
  }

  // ===================== library =====================
  Future<void> addFolder() async {
    final dir = await FilePicker.platform.getDirectoryPath();
    if (dir == null) return;
    await importPaths([dir]);
  }

  Future<void> addFiles() async {
    final res = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: ['mp3', 'flac', 'm4a', 'aac', 'ogg', 'opus', 'wav'],
    );
    if (res == null) return;
    await importPaths(res.paths.whereType<String>().toList());
  }

  static String _norm(String p) => p.replaceAll('\\', '/').toLowerCase();

  /// Adds files/folders to the library (also used by drag & drop). A single dropped file opens in the editor.
  Future<void> importPaths(List<String> paths) async {
    if (paths.isEmpty) return;
    roots = {...roots, ...paths}.toList();
    await rescan();
    if (paths.length == 1) {
      final i = tracks.indexWhere((t) => _norm(t.path) == _norm(paths.first));
      if (i >= 0) await openTrack(tracks[i]);
    }
  }

  Future<void> rescan() async {
    scanning = true;
    notifyListeners();
    final r = await scanLibrary(paths: roots);
    tracks = r.tracks;
    scanErrors = r.errors;
    scanning = false;
    notifyListeners();
  }

  void removeFromLibrary(TrackInfo t) {
    tracks = tracks.where((x) => x.path != t.path).toList();
    notifyListeners();
  }

  // ===================== open track =====================
  Future<void> openTrack(TrackInfo t) async {
    loading = true;
    tab = 1;
    _stopTicker();
    current = t;
    lines = [];
    waveform = null;
    playing = false;
    selLine = selWord = -1;
    loopA = loopB = null;
    loopOn = false;
    _undo.clear();
    _redo.clear();
    _batch = false;
    transients = [];
    cover = null;
    coverColors = [];
    _loadGridFor(t.path);
    tags = EditableTags(title: t.title, artist: t.artist, album: t.album, albumArtist: t.albumArtist);
    writeMetadata = false;
    dirty = false;
    notifyListeners();
    try {
      final cache = '${(await dataDir()).path}${Platform.pathSeparator}peaks';
      final results = await Future.wait<Object>([playerLoad(path: t.path), getWaveform(path: t.path, cacheDir: cache), loadLyrics(path: t.path)]);
      durationMs = results[0] as int;
      waveform = results[1] as Waveform;
      transients = detectTransients(waveform!);
      cover = await readCoverArt(path: t.path);
      coverColors = cover == null ? [] : await extractPalette(cover!);
      final loaded = results[2] as LoadedLyrics;
      meta = [for (final m in loaded.lyrics.meta) LyricsMetaEntry(m.key, m.value)];
      lines = [for (final l in _normalizeEnds(loaded.lyrics.lines)) EditLine(_nextId++, l)];
      playerSetSpeed(speed: speed, preservePitch: preservePitch);
      pos.value = 0;
      if (songLoop) _applyLoop();
      _startTicker();
    } catch (e) {
      message = 'Could not open ${t.fileName}: $e';
      current = null;
      tab = 0;
    }
    loading = false;
    notifyListeners();
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 33), (_) {
      final p = playerPositionMs();
      if (p != pos.value) pos.value = p;
      final pl = playerIsPlaying();
      if (pl != playing) {
        playing = pl;
        notifyListeners();
      }
    });
  }

  void _stopTicker() => _ticker?.cancel();

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  // ===================== transport =====================
  void togglePlay() {
    if (current == null) return;
    if (playing) {
      playerPause();
    } else {
      playerPlay();
    }
    playing = !playing;
    notifyListeners();
  }

  void seek(int ms) {
    final v = ms.clamp(0, durationMs).toInt();
    playerSeekMs(ms: v);
    pos.value = v;
  }

  void playFrom(int ms) {
    seek(ms);
    if (!playing) {
      playerPlay();
      playing = true;
      notifyListeners();
    }
  }

  /// `commit: false` while a slider is being dragged: only the audio engine changes (lock-free); call again with the final
  /// value (commit) so the rest of the UI settles once.
  void setSpeed(double s, {bool commit = true}) {
    speed = (s.clamp(0.25, 1.5) * 100).round() / 100;
    playerSetSpeed(speed: speed, preservePitch: preservePitch);
    if (commit) notifyListeners();
  }

  void setPreservePitch(bool v) {
    preservePitch = v;
    playerSetSpeed(speed: speed, preservePitch: v);
    _save();
    notifyListeners();
  }

  void stepSpeed(double d) => setSpeed(speed + d);

  void setLoop(int? a, int? b) {
    loopA = a;
    loopB = b;
    if (a != null && b != null && b > a) loopOn = true;
    _applyLoop();
  }

  void toggleLoop() {
    loopOn = !loopOn;
    if (loopOn && (loopA == null || loopB == null || loopB! <= loopA!)) {
      loopA = math.max(0, pos.value - 2000);
      loopB = pos.value + 2000;
    }
    _applyLoop();
  }

  void clearLoop() {
    loopA = loopB = null;
    loopOn = false;
    _applyLoop();
  }

  void loopLine(int i) {
    final s = lines[i].line.startMs;
    if (s == null) return;
    loopA = s;
    final l = lines[i].line;
    loopB = l.isBg
        ? (l.words.isNotEmpty ? wordEndMs(plainLines, i, l.words.length - 1) : s + 2000)
        : (nextStartAfter([for (final e in lines) e.line], s) ?? math.min(durationMs, s + 4000));
    loopOn = true;
    _applyLoop();
    seek(s);
  }

  void _applyLoop() {
    if (loopOn && loopA != null && loopB != null && loopB! > loopA!) {
      playerSetLoop(startMs: loopA!, endMs: loopB!);
    } else if (songLoop && durationMs > 0) {
      playerSetLoop(startMs: 0, endMs: durationMs);
    } else {
      playerClearLoop();
    }
    notifyListeners();
  }

  void setSongLoop(bool v) {
    songLoop = v;
    _applyLoop();
  }

  // ===================== snapping =====================
  void setSnapToPlayhead(bool v) {
    snapToPlayhead = v;
    _save();
    notifyListeners();
  }

  void clearMessage() => message = null;

  void toast(String m) {
    message = m;
    notifyListeners();
  }

  /// Snaps a time: playhead / transient when within ~14 px, otherwise the BPM grid (when on).
  int snap(int ms) {
    final v = ms.clamp(0, durationMs).toInt();
    final tol = (14 / viewPps * 1000).clamp(4, 250).toDouble();
    int? best;
    double bestD = double.infinity;
    void cand(num t) {
      final d = (t - v).abs().toDouble();
      if (d <= tol && d < bestD) {
        bestD = d;
        best = t.round();
      }
    }

    if (snapToPlayhead) cand(pos.value);
    if (snapToTransient && transients.isNotEmpty) {
      var lo = 0, hi = transients.length;
      while (lo < hi) {
        final mid = (lo + hi) >> 1;
        if (transients[mid] < v) {
          lo = mid + 1;
        } else {
          hi = mid;
        }
      }
      if (lo < transients.length) cand(transients[lo]);
      if (lo > 0) cand(transients[lo - 1]);
    }
    if (best != null) return best!;
    if (snapToGrid && bpm != null) {
      final step = gridStepBeats(viewPps) * beatMs;
      if (step > 0) return (((v - gridOffsetMs) / step).round() * step + gridOffsetMs).round().clamp(0, durationMs).toInt();
    }
    return v;
  }

  // ===================== BPM grid =====================
  double get beatMs => bpm == null ? 0 : 60000 / bpm!;

  /// Finest subdivision (in beats) that is wide enough to be useful at this zoom.
  double gridStepBeats(double pps) {
    if (bpm == null) return 1;
    final beatPx = beatMs * pps / 1000;
    for (final d in const [0.125, 0.25, 0.5, 1.0]) {
      if (d * beatPx >= 14) return d;
    }
    var m = 1;
    while (beatsPerBar * m * beatPx < 14 && m < 4096) {
      m *= 2;
    }
    return (beatsPerBar * m).toDouble();
  }

  void setBpm(double? v) {
    bpm = (v == null || v.isNaN || v <= 0) ? null : v.clamp(20, 400).toDouble();
    _persistGrid();
  }

  void setGridOffset(double ms) {
    gridOffsetMs = ms;
    _persistGrid();
  }

  void setBeatsPerBar(int n) {
    beatsPerBar = n.clamp(1, 16).toInt();
    _persistGrid();
  }

  void setSnapToGrid(bool v) {
    snapToGrid = v;
    _save();
    notifyListeners();
  }

  void setSnapToTransient(bool v) {
    snapToTransient = v;
    _save();
    notifyListeners();
  }

  void setRgbWave(bool v) {
    rgbWave = v;
    _save();
    notifyListeners();
  }

  void setPlayerBg(String v) {
    playerBg = v;
    _save();
    notifyListeners();
  }

  void setPlayerKeepBg(bool v) {
    playerKeepBg = v;
    _save();
    notifyListeners();
  }

  void setPlayerAlwaysBg(bool v) {
    playerAlwaysBg = v;
    _save();
    notifyListeners();
  }

  void setPlayerBgOnScroll(bool v) {
    playerBgOnScroll = v;
    _save();
    notifyListeners();
  }

  void setPlayerBlur(bool v) {
    playerBlur = v;
    _save();
    notifyListeners();
  }

  void setSplitWordLanes(bool v) {
    splitWordLanes = v;
    _save();
    notifyListeners();
  }

  void setLaneBySinger(bool v) {
    laneBySinger = v;
    _save();
    notifyListeners();
  }

  void setDetailedWave(bool v) {
    detailedWave = v;
    _save();
    notifyListeners();
  }

  /// 'system' | 'dark' | 'light' | 'oled'
  String get themeChoice => oled ? 'oled' : themeMode.name;

  void setThemeChoice(String c) {
    oled = c == 'oled';
    themeMode = oled ? ThemeMode.dark : ThemeMode.values.firstWhere((m) => m.name == c, orElse: () => ThemeMode.dark);
    _save();
    notifyListeners();
  }

  void setRefreshCover(bool v) {
    refreshCover = v;
    _save();
    notifyListeners();
  }

  void setId3v23(bool v) {
    id3v23 = v;
    _save();
    notifyListeners();
  }

  void setWaveFraction(double v) {
    waveFraction = v.clamp(0.2, 0.85).toDouble();
    notifyListeners();
  }

  void saveLayout() => _save();

  void setAutoSort(bool v) {
    autoSort = v;
    _autoSortIfNeeded();
    _save();
    notifyListeners();
  }

  void _persistGrid() {
    final path = current?.path;
    if (path != null) {
      if (bpm == null) {
        _songGrid.remove(path);
      } else {
        _songGrid[path] = {'bpm': bpm, 'offset': gridOffsetMs, 'bars': beatsPerBar};
      }
    }
    _save();
    notifyListeners();
  }

  void _loadGridFor(String path) {
    final g = _songGrid[path];
    if (g is Map) {
      bpm = (g['bpm'] as num?)?.toDouble();
      gridOffsetMs = (g['offset'] as num?)?.toDouble() ?? 0;
      beatsPerBar = ((g['bars'] as num?)?.toInt() ?? 4).clamp(1, 16).toInt();
    } else {
      bpm = null;
      gridOffsetMs = 0;
      beatsPerBar = 4;
    }
  }

  /// Onset times (ms) from the base waveform peaks: positive jumps in peak amplitude.
  static List<int> detectTransients(Waveform w) {
    if (w.levels.isEmpty) return [];
    final lvl = w.levels.first;
    final n = lvl.data.length ~/ 2;
    if (n < 16) return [];
    final a = List<double>.generate(n, (i) => math.max(lvl.data[i * 2].abs(), lvl.data[i * 2 + 1].abs()));
    final f = List<double>.filled(n, 0);
    for (var i = 6; i < n; i++) {
      var m = 0.0;
      for (var k = 1; k <= 6; k++) {
        m += a[i - k];
      }
      f[i] = math.max(0, a[i] - m / 6);
    }
    final sorted = [...f]..sort();
    final thr = math.max(0.03, sorted[(n * 0.9).floor().clamp(0, n - 1).toInt()]);
    final msPer = lvl.samplesPerPeak * 1000 / w.sampleRate;
    final out = <int>[];
    var last = -1000;
    for (var i = 1; i < n - 1; i++) {
      if (f[i] >= thr && f[i] >= f[i - 1] && f[i] > f[i + 1]) {
        final t = (i * msPer).round();
        if (t - last >= 60) {
          out.add(t);
          last = t;
        }
      }
    }
    return out;
  }

  // ===================== auto sort =====================
  void _autoSortIfNeeded() {
    if (!autoSort || _batch) return;
    final idx = [
      for (var i = 0; i < lines.length; i++)
        if (lines[i].line.startMs != null) i,
    ];
    final sorted = [...idx]
      ..sort((x, y) {
        final c = lines[x].line.startMs!.compareTo(lines[y].line.startMs!);
        return c != 0 ? c : x.compareTo(y);
      });
    if (listEquals(idx, sorted)) return;
    final pid = hasSelection ? lines[_selLine].id : null;
    final copy = [for (final i in sorted) lines[i]];
    for (var k = 0; k < idx.length; k++) {
      lines[idx[k]] = copy[k];
    }
    if (pid != null) _selLine = lines.indexWhere((e) => e.id == pid);
  }

  // ===================== singers / background gating =====================
  bool get singersEnabled => style.includeVoice;
  bool get bgEnabled => style.bgStyle != BgStyle.omit;

  // ===================== selection =====================
  Lyrics toLyrics() => Lyrics(
    lines: [for (final e in lines) e.line],
    meta: [for (final m in meta) LrcMeta(key: m.key, value: m.value)],
  );

  List<LyricLine> get plainLines => [for (final e in lines) e.line];

  void select(int line, [int word = -1]) {
    selLine = line;
    selWord = word;
    notifyListeners();
  }

  void clearSelection() {
    selLine = selWord = -1;
    notifyListeners();
  }

  int get selCount => _sel.length;

  /// Selected items as (line index, word) with word == -1 for a whole line, in reading order.
  List<(int, int)> get selItems {
    final out = <(int, int)>[];
    for (final (id, w) in _sel) {
      final i = lines.indexWhere((e) => e.id == id);
      if (i >= 0) out.add((i, w));
    }
    out.sort((x, y) => x.$1 != y.$1 ? x.$1.compareTo(y.$1) : x.$2.compareTo(y.$2));
    return out;
  }

  Set<(int, int)> get selSet => selItems.toSet();

  /// True when the line or any of its words is selected.
  bool lineSelected(int line) => line >= 0 && line < lines.length && _sel.any((k) => k.$1 == lines[line].id);

  bool isSel(int line, int word) => line >= 0 && line < lines.length && _sel.contains((lines[line].id, word));

  /// Distinct line indexes touched by the selection.
  List<int> get selLines => {for (final it in selItems) it.$1}.toList()..sort();

  /// Ctrl+click: add or remove one item.
  void toggleSelect(int line, int word) {
    if (line < 0 || line >= lines.length) return;
    final k = (lines[line].id, word);
    if (_sel.contains(k)) {
      _sel = {..._sel}..remove(k);
      if (_sel.isEmpty) {
        _selLine = -1;
        _selWord = -1;
        _anchor = null;
      } else {
        final it = selItems.last;
        _selLine = it.$1;
        _selWord = it.$2;
      }
    } else {
      _sel = {..._sel, k};
      _selLine = line;
      _selWord = word;
      _anchor = (line, word);
    }
    notifyListeners();
  }

  /// Shift+click: select everything between the anchor and this item.
  void rangeSelect(int line, int word) {
    if (line < 0 || line >= lines.length) return;
    final a = _anchor;
    if (a == null || a.$1 >= lines.length) {
      select(line, word);
      return;
    }
    final next = <(int, int)>{};
    if (a.$2 >= 0 && word >= 0) {
      var from = a, to = (line, word);
      if (from.$1 > to.$1 || (from.$1 == to.$1 && from.$2 > to.$2)) {
        final t = from;
        from = to;
        to = t;
      }
      for (var i = from.$1; i <= to.$1; i++) {
        final n = lines[i].line.words.length;
        final lo = i == from.$1 ? from.$2 : 0;
        final hi = i == to.$1 ? to.$2 : n - 1;
        for (var w = lo; w <= hi && w < n; w++) {
          next.add((lines[i].id, w));
        }
      }
    } else {
      final lo = math.min(a.$1, line), hi = math.max(a.$1, line);
      for (var i = lo; i <= hi; i++) {
        next.add((lines[i].id, -1));
      }
    }
    _sel = next;
    _selLine = line;
    _selWord = word;
    notifyListeners();
  }

  /// Replaces (or, with `add`, extends) the selection with a set of (line index, word) items — used by the rubber-band box.
  void selectItems(Iterable<(int, int)> items, {bool add = false}) {
    final next = <(int, int)>{if (add) ..._sel};
    for (final (i, w) in items) {
      if (i >= 0 && i < lines.length) next.add((lines[i].id, w));
    }
    if (next.isEmpty) {
      selLine = selWord = -1;
    } else {
      final prev = _sel;
      _sel = next;
      final fresh = next.difference(prev);
      final focus = fresh.isNotEmpty ? fresh.first : next.first;
      final idx = lines.indexWhere((e) => e.id == focus.$1);
      _selLine = idx;
      _selWord = focus.$2;
      _anchor = (idx, focus.$2);
    }
    notifyListeners();
  }

  bool get hasSelection => selLine >= 0 && selLine < lines.length;

  int get activeLine {
    final p = pos.value;
    int best = -1, bestStart = -1;
    for (var i = 0; i < lines.length; i++) {
      if (lines[i].line.isBg) continue;
      final s = lines[i].line.startMs;
      if (s != null && s <= p && s >= bestStart) {
        best = i;
        bestStart = s;
      }
    }
    return best;
  }

  static int activeWordIn(LyricLine l, int p) {
    int w = -1;
    for (var k = 0; k < l.words.length; k++) {
      if (l.words[k].startMs <= p) w = k;
    }
    return w;
  }

  /// Time of the selected word/line, or null.
  int? get selectedTime {
    if (!hasSelection) return null;
    final l = lines[selLine].line;
    if (selWord >= 0 && selWord < l.words.length) return l.words[selWord].startMs;
    return l.startMs;
  }

  String get selectedText {
    if (!hasSelection) return '';
    final l = lines[selLine].line;
    if (selWord >= 0 && selWord < l.words.length) return l.words[selWord].text.trim();
    return l.text;
  }

  // ===================== lyrics editing =====================
  void setLineStart(int i, int ms) {
    if (i < 0 || i >= lines.length) return;
    _push();
    final l = lines[i].line;
    final d = l.startMs == null ? 0 : ms - l.startMs!;
    lines[i].line = cl(
      l,
      start: ms,
      words: [for (final w in l.words) cw(w, start: math.max(0, w.startMs + d), end: w.endMs == null ? null : math.max(0, w.endMs! + d))],
    );
    _autoSortIfNeeded();
    notifyListeners();
  }

  void setWordStart(int i, int w, int ms, {bool clamp = true}) {
    if (i < 0 || i >= lines.length) return;
    final l = lines[i].line;
    if (w < 0 || w >= l.words.length) return;
    _push();
    var v = ms;
    if (clamp) {
      final lo = w > 0 ? l.words[w - 1].startMs : 0;
      var hi = w < l.words.length - 1 ? l.words[w + 1].startMs : durationMs;
      final e = l.words[w].endMs;
      if (e != null) hi = math.min(hi, e);
      v = v.clamp(lo, math.max(lo, hi)).toInt();
    }
    final words = [...l.words];
    words[w] = cw(words[w], start: v);
    lines[i].line = cl(l, start: w == 0 ? v : l.startMs, words: words);
    _autoSortIfNeeded();
    notifyListeners();
  }

  void setSelectedTime(int ms) {
    if (!hasSelection) return;
    final l = lines[selLine].line;
    if (selWord >= 0 && selWord < l.words.length) {
      setWordStart(selLine, selWord, ms.clamp(0, durationMs).toInt());
    } else {
      setLineStart(selLine, ms.clamp(0, durationMs).toInt());
    }
  }

  void nudgeSelected(int delta) {
    if (selCount > 1) {
      beginEdit();
      shiftSelected(delta);
      endEdit();
      return;
    }
    final t = selectedTime;
    if (t != null) setSelectedTime(math.max(0, t + delta));
  }

  /// Moves every selected line/word by `delta` ms (call inside beginEdit/endEdit).
  void shiftSelected(int delta) {
    final items = selItems;
    final lineItems = {
      for (final it in items)
        if (it.$2 < 0) it.$1,
    };
    for (final i in lineItems) {
      final s = lines[i].line.startMs;
      if (s != null) setLineStart(i, math.max(0, s + delta));
    }
    final words = [
      for (final it in items)
        if (it.$2 >= 0 && !lineItems.contains(it.$1)) it,
    ];
    if (delta > 0) words.sort((x, y) => x.$1 != y.$1 ? y.$1.compareTo(x.$1) : y.$2.compareTo(x.$2));
    for (final (i, w) in words) {
      if (w < lines[i].line.words.length) setWordStart(i, w, math.max(0, lines[i].line.words[w].startMs + delta));
    }
  }

  void snapSelectedToPlayhead() => setSelectedTime(pos.value);

  void setSelectedText(String text) {
    if (!hasSelection) return;
    if (selWord >= 0 && selWord < lines[selLine].line.words.length) {
      setWordText(selLine, selWord, text);
    } else {
      setLineText(selLine, text);
    }
  }

  static final _token = RegExp(r'\S+\s*');

  void setLineText(int i, String text) {
    if (i < 0 || i >= lines.length) return;
    final now = DateTime.now();
    if (!(_textKey == lines[i].id && now.difference(_textAt).inMilliseconds < 1200)) {
      _push();
    }
    _textKey = lines[i].id;
    _textAt = now;
    final l = lines[i].line;
    var words = l.words;
    if (words.isNotEmpty) {
      final toks = _token.allMatches(text).map((m) => m.group(0)!).toList();
      if (toks.length == words.length) {
        words = [for (var k = 0; k < toks.length; k++) cw(words[k], text: toks[k])];
      } else if (toks.isEmpty) {
        words = [];
      } else {
        final start = l.startMs ?? words.first.startMs;
        final end = math.max(start + toks.length * 150, words.last.startMs + 300);
        final n = toks.length;
        words = [for (var k = 0; k < n; k++) LyricWord(startMs: start + ((end - start) ~/ n) * k, endMs: null, text: toks[k])];
      }
    }
    lines[i].line = cl(l, text: text, words: words);
    notifyListeners();
  }

  void setWordText(int i, int w, String text) {
    if (i < 0 || i >= lines.length) return;
    final l = lines[i].line;
    if (w < 0 || w >= l.words.length) return;
    final now = DateTime.now();
    final key = lines[i].id * 1000 + w;
    if (!(_textKey == key && now.difference(_textAt).inMilliseconds < 1200)) {
      _push();
    }
    _textKey = key;
    _textAt = now;
    final old = l.words[w].text;
    final trailing = old.substring(old.trimRight().length);
    final words = [...l.words];
    words[w] = cw(words[w], text: text.trim() + trailing);
    lines[i].line = cl(l, text: words.map((x) => x.text).join().trim(), words: words);
    notifyListeners();
  }

  Future<LyricLine?> _evenWords(int i) async {
    final l = lines[i].line;
    if (l.text.trim().isEmpty) return null;
    final start = l.startMs ?? pos.value;
    final end = l.isBg ? start + 2000 : (nextStartAfter(plainLines, start) ?? math.min(durationMs, start + 3000));
    return lineWithEvenWords(text: l.text, startMs: start, endMs: math.max(end, start + 300));
  }

  Future<void> enableWords(int i) async {
    if (i < 0 || i >= lines.length) return;
    final nl = await _evenWords(i);
    if (nl == null) return;
    _push();
    lines[i].line = cl(lines[i].line, start: lines[i].line.startMs ?? nl.startMs, words: nl.words);
    selLine = i;
    selWord = 0;
    _autoSortIfNeeded();
    notifyListeners();
  }

  /// Word timing for every timed line that has text and no word timing yet.
  Future<void> enableWordsAll() async {
    final results = <int, LyricLine>{};
    for (var i = 0; i < lines.length; i++) {
      final l = lines[i].line;
      if (l.words.isEmpty && l.startMs != null && l.text.trim().isNotEmpty) {
        final nl = await _evenWords(i);
        if (nl != null) results[i] = nl;
      }
    }
    if (results.isEmpty) {
      message = 'No timed lines without word timing were found.';
      notifyListeners();
      return;
    }
    _push();
    results.forEach((i, nl) {
      if (i < lines.length) lines[i].line = cl(lines[i].line, words: nl.words);
    });
    message = 'Word timing added to ${results.length} lines (evenly spread - drag to refine).';
    notifyListeners();
  }

  void disableWords(int i) {
    if (i < 0 || i >= lines.length) return;
    _push();
    final l = lines[i].line;
    lines[i].line = cl(l, words: const []);
    selWord = -1;
    notifyListeners();
  }

  void disableWordsAll() {
    _push();
    for (final e in lines) {
      e.line = cl(e.line, words: const []);
    }
    selWord = -1;
    notifyListeners();
  }

  void addLineAt(int ms, {int? after}) {
    _push();
    final at = after != null ? after + 1 : lines.length;
    lines.insert(at, EditLine(_nextId++, LyricLine(startMs: ms, text: '', words: const [], voice: null, isBg: false)));
    selLine = at;
    selWord = -1;
    _autoSortIfNeeded();
    notifyListeners();
  }

  void addLineAtPlayhead() => addLineAt(pos.value, after: selLine >= 0 ? selLine : null);

  void deleteLine(int i) {
    if (i < 0 || i >= lines.length) return;
    final id = lines[i].id;
    _animateRemoval(
      lineIds: {id},
      apply: () {
        final idx = lines.indexWhere((e) => e.id == id);
        if (idx >= 0) _deleteLineNow(idx);
      },
    );
  }

  void _deleteLineNow(int i) {
    if (i < 0 || i >= lines.length) return;
    _push();
    lines.removeAt(i);
    selLine = selWord = -1;
    notifyListeners();
  }

  void deleteSelected() {
    if (!hasSelection) return;
    final lineIds = <int>{};
    final wordKeys = <(int, int)>{};
    for (final (i, w) in selItems) {
      if (w < 0) {
        lineIds.add(lines[i].id);
      } else {
        wordKeys.add((lines[i].id, w));
      }
    }
    _animateRemoval(lineIds: lineIds, wordKeys: wordKeys, apply: _deleteSelectedNow);
  }

  void _deleteSelectedNow() {
    if (!hasSelection) return;
    if (selCount > 1) {
      _push();
      final items = selItems;
      final lineItems = {
        for (final it in items)
          if (it.$2 < 0) it.$1,
      };
      final words = [
        for (final it in items)
          if (it.$2 >= 0 && !lineItems.contains(it.$1)) it,
      ]..sort((x, y) => x.$1 != y.$1 ? y.$1.compareTo(x.$1) : y.$2.compareTo(x.$2));
      for (final (i, w) in words) {
        final l = lines[i].line;
        if (w >= l.words.length) continue;
        final ws = [...l.words]..removeAt(w);
        lines[i].line = cl(l, text: ws.map((x) => x.text).join().trim(), words: ws);
      }
      for (final i in lineItems.toList()..sort((x, y) => y.compareTo(x))) {
        lines.removeAt(i);
      }
      selLine = -1;
      selWord = -1;
      notifyListeners();
      return;
    }
    if (selWord >= 0 && selWord < lines[selLine].line.words.length) {
      _deleteWordNow(selLine, selWord);
    } else {
      _deleteLineNow(selLine);
    }
  }

  void mergeWithNext(int i) {
    if (i < 0 || i + 1 >= lines.length) return;
    _push();
    final a = lines[i].line, b = lines[i + 1].line;
    final bothWords = a.words.isNotEmpty && b.words.isNotEmpty;
    final aWords = [
      for (var k = 0; k < a.words.length; k++)
        cw(a.words[k], text: k == a.words.length - 1 && !a.words[k].text.endsWith(' ') ? '${a.words[k].text} ' : a.words[k].text),
    ];
    lines[i].line = cl(a, start: a.startMs ?? b.startMs, text: '${a.text} ${b.text}'.trim(), words: bothWords ? [...aWords, ...b.words] : const []);
    lines.removeAt(i + 1);
    selLine = i;
    selWord = -1;
    notifyListeners();
  }

  void splitAtSelectedWord(int i) {
    final l = lines[i].line;
    final w = selLine == i ? selWord : -1;
    if (w <= 0 || w >= l.words.length) {
      message = 'Select a word (other than the first) to split the line before it.';
      notifyListeners();
      return;
    }
    _push();
    final a = l.words.sublist(0, w), b = l.words.sublist(w);
    String join(List<LyricWord> ws) => ws.map((x) => x.text).join().trim();
    lines[i].line = cl(l, text: join(a), words: a);
    lines.insert(i + 1, EditLine(_nextId++, LyricLine(startMs: b.first.startMs, text: join(b), words: b, voice: l.voice, isBg: l.isBg)));
    selLine = i + 1;
    selWord = 0;
    notifyListeners();
  }

  void deleteWord(int i, int w) {
    if (i < 0 || i >= lines.length || w < 0 || w >= lines[i].line.words.length) return;
    final id = lines[i].id;
    _animateRemoval(
      wordKeys: {(id, w)},
      apply: () {
        final idx = lines.indexWhere((e) => e.id == id);
        if (idx >= 0) _deleteWordNow(idx, w);
      },
    );
  }

  void _deleteWordNow(int i, int w) {
    final l = lines[i].line;
    if (w < 0 || w >= l.words.length) return;
    _push();
    final words = [...l.words]..removeAt(w);
    lines[i].line = cl(l, text: words.map((x) => x.text).join().trim(), words: words);
    selWord = -1;
    notifyListeners();
  }

  void mergeWordWithNext(int i, int w) {
    final l = lines[i].line;
    if (w < 0 || w + 1 >= l.words.length) return;
    _push();
    final words = [...l.words];
    words[w] = cw(words[w], text: words[w].text + words[w + 1].text, end: words[w + 1].endMs);
    words.removeAt(w + 1);
    lines[i].line = cl(l, words: words);
    notifyListeners();
  }

  void reorder(int oldIndex, int newIndex) {
    _push();
    if (newIndex > oldIndex) newIndex -= 1;
    final e = lines.removeAt(oldIndex);
    lines.insert(newIndex, e);
    selLine = newIndex;
    notifyListeners();
  }

  void sortByTime() {
    _push();
    lines.sort((a, b) => (a.line.startMs ?? 1 << 30).compareTo(b.line.startMs ?? 1 << 30));
    selLine = selWord = -1;
    notifyListeners();
  }

  /// Plain lyrics (one line per row) or a pasted LRC (timestamps, `<..>` word tags, `v1:`/`v2:` tags and `[bg:]` lines are detected).
  Future<void> importPlainText(String text) async {
    final looksLrc =
        RegExp(r'\[\s*\d{1,4}:\d{2}').hasMatch(text) ||
        RegExp(r'<\s*\d{1,4}:\d{2}').hasMatch(text) ||
        RegExp(r'^\s*\[bg:', multiLine: true, caseSensitive: false).hasMatch(text);
    final l = looksLrc ? parseLrcText(text: text) : await plainToLyrics(text: text);
    _push();
    lines = [for (final x in _normalizeEnds(l.lines)) EditLine(_nextId++, x)];
    selLine = lines.isEmpty ? -1 : 0;
    selWord = -1;
    notifyListeners();
  }

  /// Picks an .lrc / .txt file and imports it (replaces the current lyrics; undoable).
  Future<void> importLrcFile() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['lrc', 'txt']);
    final path = res?.files.single.path;
    if (path == null) return;
    try {
      final bytes = await File(path).readAsBytes();
      await importPlainText(utf8.decode(bytes, allowMalformed: true));
    } catch (e) {
      toast('Could not read the file: $e');
    }
  }

  void setPlayerLetters(bool v) {
    playerLetters = v;
    _save();
    notifyListeners();
  }

  void setColorCodeText(bool v) {
    colorCodeText = v;
    _save();
    notifyListeners();
  }

  /// Format shown (and copied) from the text view.
  LrcFormat textFormat = LrcFormat.enhanced;
  void setTextFormat(LrcFormat f) {
    textFormat = f;
    notifyListeners();
  }

  /// The lyrics as text with the current formatting settings.
  String lyricsText([LrcFormat? f]) => exportLrcText(lyrics: toLyrics(), format: f ?? textFormat, style: style).trimRight();

  /// Copies the lyrics, formatted like the export, to the clipboard.
  Future<void> copyFormattedLyrics() async {
    await Clipboard.setData(ClipboardData(text: lyricsText()));
    toast('Formatted lyrics copied');
  }

  /// Words whose end is exactly the next word's start are contiguous: the explicit end is dropped (the output is identical
  /// in every tag style, and the end then follows the next word when it is moved).
  List<LyricLine> _normalizeEnds(List<LyricLine> ls) => [for (final l in ls) _normLine(l)];

  LyricLine _normLine(LyricLine l) {
    if (l.words.length < 2) return l;
    var changed = false;
    final ws = <LyricWord>[];
    for (var k = 0; k < l.words.length; k++) {
      final w = l.words[k];
      if (k + 1 < l.words.length && w.endMs != null && w.endMs == l.words[k + 1].startMs) {
        ws.add(cw(w, end: null));
        changed = true;
      } else {
        ws.add(w);
      }
    }
    return changed ? cl(l, words: ws) : l;
  }

  static String _sig(LyricLine l) => '${l.startMs}|${l.voice}|${l.isBg}|${l.text}|${[for (final w in l.words) '${w.startMs},${w.endMs},${w.text}'].join(';')}';

  /// Applies text edited in the text view. Lines that did not change keep their id and exact timing.
  /// `previous` is the text the view showed before the edit.
  void applyLyricsText(String text, String previous) {
    if (text == previous) return;
    final old = parseLrcText(text: previous).lines;
    final parsedNew = parseLrcText(text: text);
    final nu = _normalizeEnds(parsedNew.lines);
    final newMeta = [for (final m in parsedNew.meta) LyricsMetaEntry(m.key, m.value)];
    final metaChanged =
        newMeta.length != meta.length ||
        [
          for (var k = 0; k < newMeta.length; k++)
            if (newMeta[k].key != meta[k].key || newMeta[k].value != meta[k].value) k,
        ].isNotEmpty;
    if (metaChanged) {
      meta = newMeta;
      dirty = true;
    }
    final inSync = old.length == lines.length; // otherwise (blank rows etc.) everything is replaced
    final os = inSync ? [for (final l in old) _sig(l)] : <String>[];
    final ns = [for (final l in nu) _sig(l)];
    var pre = 0;
    while (pre < os.length && pre < ns.length && os[pre] == ns[pre]) {
      pre++;
    }
    var suf = 0;
    while (suf < os.length - pre && suf < ns.length - pre && os[os.length - 1 - suf] == ns[ns.length - 1 - suf]) {
      suf++;
    }
    if (inSync && pre == os.length && pre == ns.length) {
      if (metaChanged) notifyListeners();
      return;
    }
    final now = DateTime.now();
    if (!(_textKey == -2 && now.difference(_textAt).inMilliseconds < 1200)) _push();
    _textKey = -2;
    _textAt = now;
    final selIds = {for (final it in selItems) lines[it.$1].id};
    lines = [...lines.sublist(0, pre), for (final l in nu.sublist(pre, ns.length - suf)) EditLine(_nextId++, l), ...lines.sublist(lines.length - suf)];
    if (selIds.isNotEmpty && lines.every((e) => !selIds.contains(e.id))) {
      selLine = selWord = -1;
    } else if (selLine >= lines.length) {
      selLine = lines.length - 1;
    }
    dirty = true;
    notifyListeners();
  }

  /// Tap-to-stamp: stamps the selected word/line at the playhead, then advances.
  void tapStamp() {
    if (lines.isEmpty) return;
    if (!hasSelection) {
      final firstUntimed = lines.indexWhere((e) => e.line.startMs == null);
      selLine = firstUntimed >= 0 ? firstUntimed : 0;
      selWord = lines[selLine].line.words.isEmpty ? -1 : 0;
    }
    final i = selLine;
    final l = lines[i].line;
    if (l.words.isEmpty || selWord < 0) {
      setLineStart(i, pos.value);
      _advance(i, -1);
    } else {
      final w = selWord.clamp(0, l.words.length - 1).toInt();
      setWordStart(i, w, pos.value, clamp: false);
      _advance(i, w);
    }
  }

  /// Starts the selected sentence at the playhead without timing any word yet: the first word stays selected so the
  /// next stamp times it.
  void startLine() {
    if (lines.isEmpty) return;
    if (!hasSelection) {
      final firstUntimed = lines.indexWhere((e) => e.line.startMs == null);
      selLine = firstUntimed >= 0 ? firstUntimed : 0;
    }
    final i = selLine;
    setLineStart(i, pos.value);
    selLine = i;
    selWord = lines[i].line.words.isEmpty ? -1 : 0;
    notifyListeners();
  }

  void _advance(int i, int w) {
    final l = lines[i].line;
    if (w >= 0 && w + 1 < l.words.length) {
      selWord = w + 1;
    } else if (i + 1 < lines.length) {
      selLine = i + 1;
      selWord = lines[i + 1].line.words.isEmpty ? -1 : 0;
    }
    notifyListeners();
  }

  // ===================== quick removal animation =====================
  final Set<int> dyingLines = {};
  final Set<(int, int)> dyingWords = {};
  final ValueNotifier<int> animTick = ValueNotifier(0);
  DateTime? _dyingStart;
  Timer? _dyingTimer;
  static const int _dyingMs = 160;

  double get dyingProgress => _dyingStart == null ? 0 : (DateTime.now().difference(_dyingStart!).inMilliseconds / _dyingMs).clamp(0, 1).toDouble();

  void _animateRemoval({Set<int> lineIds = const {}, Set<(int, int)> wordKeys = const {}, required VoidCallback apply}) {
    if (_dyingTimer != null) {
      apply();
      return;
    }
    dyingLines
      ..clear()
      ..addAll(lineIds);
    dyingWords
      ..clear()
      ..addAll(wordKeys);
    _dyingStart = DateTime.now();
    notifyListeners();
    _dyingTimer = Timer.periodic(const Duration(milliseconds: 16), (t) {
      animTick.value++;
      if (DateTime.now().difference(_dyingStart!).inMilliseconds >= _dyingMs) {
        t.cancel();
        _dyingTimer = null;
        _dyingStart = null;
        dyingLines.clear();
        dyingWords.clear();
        apply();
      }
    });
  }

  // ===================== syllables: glue / split words =====================
  /// True when word `w` is a syllable of the same word as `w + 1` (no space between them).
  bool wordGluedToNext(int i, int w) {
    if (i < 0 || i >= lines.length) return false;
    final ws = lines[i].line.words;
    if (w < 0 || w + 1 >= ws.length) return false;
    final t = ws[w].text;
    return t.isNotEmpty && !RegExp(r'\s$').hasMatch(t);
  }

  static String _joinText(List<LyricWord> ws) => ws.map((x) => x.text).join().trim();

  /// Removes (glue = true) or adds the space between word `w` and the next one.
  void setGlue(int i, int w, bool glue) {
    if (i < 0 || i >= lines.length) return;
    final l = lines[i].line;
    if (w < 0 || w + 1 >= l.words.length) return;
    _push();
    final words = [...l.words];
    final core = words[w].text.trimRight();
    words[w] = cw(words[w], text: glue ? core : '$core ');
    lines[i].line = cl(l, text: _joinText(words), words: words);
    notifyListeners();
  }

  /// Sensible default split moment: the playhead when it is inside the word, otherwise the middle.
  int splitDefaultTime(int i, int w) {
    final all = plainLines;
    final s = all[i].words[w].startMs, e = wordEndMs(all, i, w);
    final p = pos.value;
    return (p > s && p < e) ? p : s + (e - s) ~/ 2;
  }

  /// Splits word `w` before character `charPos` into two glued syllables; the second starts at `timeMs`.
  void splitWord(int i, int w, int charPos, int timeMs) {
    if (i < 0 || i >= lines.length) return;
    final l = lines[i].line;
    if (w < 0 || w >= l.words.length) return;
    final word = l.words[w];
    final core = word.text.trimRight();
    final trailing = word.text.substring(core.length);
    if (charPos <= 0 || charPos >= core.length) return;
    _push();
    final end = wordEndMs(plainLines, i, w);
    final split = timeMs.clamp(word.startMs + 1, math.max(word.startMs + 1, end - 1)).toInt();
    final first = LyricWord(startMs: word.startMs, endMs: word.endMs != null ? split : null, text: core.substring(0, charPos));
    final second = LyricWord(startMs: split, endMs: word.endMs, text: core.substring(charPos) + trailing);
    final words = [...l.words]..replaceRange(w, w + 1, [first, second]);
    lines[i].line = cl(l, words: words);
    selLine = i;
    selWord = w + 1;
    notifyListeners();
  }

  // ===================== alt+drag: drag a copy =====================
  Snapshot? _dupBase;
  List<int> _dupCopyIds = [];

  void beginDuplicate() {
    beginEdit();
    _dupBase = _snap();
    _dupCopyIds = [];
  }

  /// Selects the copy that was just dropped (so it can be dragged again).
  void endDuplicate() {
    if (_dupBase != null && _dupCopyIds.isNotEmpty) {
      final ids = _dupCopyIds;
      final last = lines.indexWhere((e) => e.id == ids.last);
      if (last >= 0) {
        _sel = {for (final id in ids) (id, -1)};
        _selLine = last;
        _selWord = -1;
        _anchor = (last, -1);
        notifyListeners();
      }
    }
    _dupBase = null;
    _dupCopyIds = [];
  }

  /// Shows a copy of the selection moved by `delta` ms (the original stays where it is). The copy keeps
  /// the relative timing between its words. Call repeatedly while dragging.
  void updateDuplicate(int delta) {
    final base = _dupBase;
    if (base == null) return;
    lines = [for (final (id, l) in base) EditLine(id, l)];
    _dupCopyIds = [];
    final items = selItems;
    if (items.isEmpty || delta.abs() < 10) {
      notifyListeners();
      return;
    }
    if (items.every((it) => it.$2 >= 0)) {
      // words of one line: copies are added to the same line at the shifted time
      final li = items.first.$1;
      final l = lines[li].line;
      final ws = {
        for (final it in items)
          if (it.$1 == li && it.$2 < l.words.length) it.$2,
      }.toList()..sort();
      if (ws.isEmpty) return;
      final minStart = ws.map((w) => l.words[w].startMs).reduce(math.min);
      final d = math.max(delta, -minStart);
      final copies = [
        for (var j = 0; j < ws.length; j++)
          () {
            final w = l.words[ws[j]];
            final shifted = cw(w, start: w.startMs + d, end: w.endMs == null ? null : w.endMs! + d);
            return j == ws.length - 1 ? cw(shifted, text: '${shifted.text.trimRight()} ') : shifted;
          }(),
      ];
      final all = [...l.words, ...copies];
      final order = List<int>.generate(all.length, (i) => i)
        ..sort((x, y) => all[x].startMs != all[y].startMs ? all[x].startMs.compareTo(all[y].startMs) : x.compareTo(y));
      final merged = [for (final i in order) all[i]];
      lines[li].line = cl(l, text: _joinText(merged), words: merged);
      notifyListeners();
      return;
    }
    // whole lines (together with the background lines right below each selected main line)
    final unit = <int>{};
    for (final it in items) {
      unit.add(it.$1);
      if (!lines[it.$1].line.isBg) {
        for (var k = it.$1 + 1; k < lines.length && lines[k].line.isBg; k++) {
          unit.add(k);
        }
      }
    }
    final idx = unit.toList()..sort();
    final starts = [
      for (final i in idx)
        if (lines[i].line.startMs != null) lines[i].line.startMs!,
    ];
    if (starts.isEmpty) return;
    final d = math.max(delta, -starts.reduce(math.min));
    final copies = <EditLine>[];
    for (final i in idx) {
      final l = lines[i].line;
      copies.add(
        EditLine(
          _nextId++,
          cl(
            l,
            start: l.startMs == null ? null : l.startMs! + d,
            words: [for (final w in l.words) cw(w, start: w.startMs + d, end: w.endMs == null ? null : w.endMs! + d)],
          ),
        ),
      );
    }
    _dupCopyIds = [for (final c in copies) c.id];
    lines.insertAll(idx.last + 1, copies);
    notifyListeners();
  }

  // ===================== suggestions from the same song =====================
  /// Another line of this song that starts with `typed` (most repeated first), or null.
  String? suggestFor(String typed, {int excludeLine = -1}) {
    final t = typed.trimLeft();
    if (t.isEmpty) return null;
    final low = t.toLowerCase();
    final counts = <String, int>{};
    final first = <String, String>{};
    for (var i = 0; i < lines.length; i++) {
      final txt = lines[i].line.text.trim();
      if (txt.isEmpty) continue;
      final k = txt.toLowerCase();
      counts[k] = (counts[k] ?? 0) + 1;
      first.putIfAbsent(k, () => txt);
    }
    String? best;
    var bestCount = 0;
    counts.forEach((k, c) {
      if (k.length > low.length && k.startsWith(low) && c > bestCount) {
        best = k;
        bestCount = c;
      }
    });
    return best == null ? null : first[best];
  }

  // ===================== multi-selection actions =====================
  void setVoiceSelected(String? v) {
    final idx = [
      for (final i in selLines)
        if (!lines[i].line.isBg) i,
    ];
    if (idx.isEmpty) return;
    _push();
    for (final i in idx) {
      lines[i].line = cl(lines[i].line, voice: v);
    }
    notifyListeners();
  }

  void toggleBgSelected() {
    final idx = selLines;
    if (idx.isEmpty) return;
    _push();
    final makeBg = !lines[idx.first].line.isBg;
    for (final i in idx) {
      lines[i].line = cl(lines[i].line, isBg: makeBg, voice: null);
    }
    notifyListeners();
  }

  Future<void> enableWordsSelected() async {
    final results = <int, LyricLine>{};
    for (final i in selLines) {
      final l = lines[i].line;
      if (l.words.isEmpty && l.startMs != null && l.text.trim().isNotEmpty) {
        final nl = await _evenWords(i);
        if (nl != null) results[i] = nl;
      }
    }
    if (results.isEmpty) return;
    _push();
    results.forEach((i, nl) {
      if (i < lines.length) lines[i].line = cl(lines[i].line, words: nl.words);
    });
    notifyListeners();
  }

  void disableWordsSelected() {
    _push();
    for (final i in selLines) {
      lines[i].line = cl(lines[i].line, words: const []);
    }
    notifyListeners();
  }

  // ===================== singers, background vocals, word ends =====================
  void setVoice(int i, String? v) {
    if (i < 0 || i >= lines.length) return;
    _push();
    lines[i].line = cl(lines[i].line, voice: v);
    notifyListeners();
  }

  /// Adds a background vocal line right below main line `after`, starting at the playhead.
  void addBgLine(int after, String text) {
    if (after < 0 || after >= lines.length || text.trim().isEmpty) return;
    final start = pos.value;
    final end = math.max(math.min(durationMs, start + 2000), start + 300);
    final nl = lineWithEvenWords(text: text.trim(), startMs: start, endMs: end);
    _push();
    lines.insert(after + 1, EditLine(_nextId++, cl(nl, isBg: true)));
    selLine = after + 1;
    selWord = -1;
    notifyListeners();
  }

  void toggleBg(int i) {
    if (i < 0 || i >= lines.length) return;
    _push();
    final l = lines[i].line;
    lines[i].line = cl(l, isBg: !l.isBg, voice: null);
    notifyListeners();
  }

  int? get selectedEnd {
    if (!hasSelection || selWord < 0) return null;
    final l = lines[selLine].line;
    return selWord < l.words.length ? l.words[selWord].endMs : null;
  }

  /// Sets (or clears with null) the explicit end of a word.
  void setWordEnd(int i, int w, int? ms) {
    if (i < 0 || i >= lines.length) return;
    final l = lines[i].line;
    if (w < 0 || w >= l.words.length) return;
    _push();
    final words = [...l.words];
    final start = words[w].startMs;
    words[w] = cw(words[w], end: ms == null ? null : ms.clamp(start, math.max(start, durationMs)).toInt());
    lines[i].line = cl(l, words: words);
    notifyListeners();
  }

  void setSelectedEnd(int? ms) {
    if (hasSelection && selWord >= 0) setWordEnd(selLine, selWord, ms);
  }

  /// Gives every word without an end an explicit one (next word start / line end).
  void fillWordEnds() {
    _push();
    final all = plainLines;
    var n = 0;
    for (final e in lines) {
      final l = e.line;
      if (l.words.isEmpty) continue;
      final lineEnd = l.isBg || l.startMs == null ? null : nextStartAfter(all, l.startMs!);
      final words = [
        for (var k = 0; k < l.words.length; k++)
          if (l.words[k].endMs != null)
            l.words[k]
          else
            cw(l.words[k], end: k + 1 < l.words.length ? l.words[k + 1].startMs : (lineEnd ?? l.words[k].startMs + 600)),
      ];
      n += l.words.where((w) => w.endMs == null).length;
      e.line = cl(l, words: words);
    }
    message = 'Filled $n word end times.';
    notifyListeners();
  }

  void clearWordEnds() {
    _push();
    for (final e in lines) {
      if (e.line.words.isNotEmpty) e.line = cl(e.line, words: [for (final w in e.line.words) cw(w, end: null)]);
    }
    notifyListeners();
  }

  void seekBy(int deltaMs) => seek(pos.value + deltaMs);

  // ===================== settings =====================
  void setThemeMode(ThemeMode m) {
    themeMode = m;
    _save();
    notifyListeners();
  }

  void setSeekStep(int s) {
    seekStepSec = s.clamp(1, 30).toInt();
    _save();
    notifyListeners();
  }

  void setShowWordEnds(bool v) {
    showWordEnds = v;
    _save();
    notifyListeners();
  }

  void setStyle(LrcStyle s) {
    style = s;
    _save();
    notifyListeners();
  }

  /// Settings and caches live next to the exe in `user_data` when a `portable.txt` file sits beside it.
  Future<Directory> dataDir() async {
    final exeDir = File(Platform.resolvedExecutable).parent;
    if (await File('${exeDir.path}${Platform.pathSeparator}portable.txt').exists()) {
      final d = Directory('${exeDir.path}${Platform.pathSeparator}user_data');
      await d.create(recursive: true);
      return d;
    }
    final d = await getApplicationSupportDirectory();
    if (!_migrated) {
      _migrated = true;
      try {
        // before 1.0.0 the app was called "lyrics_editor": keep the user's settings
        final sep = Platform.pathSeparator;
        final oldFile = File('${d.parent.path}${sep}lyrics_editor${sep}settings.json');
        final newFile = File('${d.path}${sep}settings.json');
        if (!await newFile.exists() && await oldFile.exists()) {
          await d.create(recursive: true);
          await oldFile.copy(newFile.path);
        }
      } catch (_) {}
    }
    return d;
  }

  bool _migrated = false;

  Future<File> _settingsFile() async => File('${(await dataDir()).path}${Platform.pathSeparator}settings.json');

  static T _en<T extends Enum>(List<T> values, Object? name, T fallback) {
    for (final e in values) {
      if (e.name == name) return e;
    }
    return fallback;
  }

  Future<void> loadSettings() async {
    try {
      final f = await _settingsFile();
      if (!await f.exists()) return;
      final m = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      themeMode = _en(ThemeMode.values, m['theme'], themeMode);
      seekStepSec = ((m['seekStep'] as num?)?.toInt() ?? 5).clamp(1, 30).toInt();
      showWordEnds = m['showWordEnds'] == true;
      snapToPlayhead = m['snapPlayhead'] != false;
      snapToGrid = m['snapGrid'] != false;
      snapToTransient = m['snapTransient'] == true;
      autoSort = m['autoSort'] == true;
      rgbWave = m['rgbWave'] == true;
      detailedWave = m['detailedWave'] != false;
      final pb = m['playerBg'];
      playerBg = (pb is String && ['blur', 'app', 'cover', 'gradient'].contains(pb)) ? pb : 'blur';
      playerKeepBg = m['playerKeepBg'] == true;
      playerAlwaysBg = m['playerAlwaysBg'] == true;
      playerBgOnScroll = m['playerBgOnScroll'] != false;
      playerBlur = m['playerBlur'] != false;
      preservePitch = m['preservePitch'] != false;
      colorCodeText = m['colorCodeText'] != false;
      playerLetters = m['playerLetters'] != false;
      oled = m['oled'] == true;
      final lv = m['libView'];
      libView = (lv is String && ['songs', 'albums', 'singles', 'folders'].contains(lv)) ? lv : 'songs';
      splitWordLanes = m['splitWordLanes'] == true;
      laneBySinger = m['laneBySinger'] == true;
      refreshCover = m['refreshCover'] != false;
      id3v23 = m['id3v23'] != false;
      waveFraction = ((m['waveFraction'] as num?)?.toDouble() ?? 0.55).clamp(0.2, 0.85).toDouble();
      final sg = m['songGrid'];
      if (sg is Map) _songGrid = Map<String, dynamic>.from(sg);
      embed = m['embed'] != false;
      sidecar = m['sidecar'] != false;
      embedFormat = _en(LrcFormat.values, m['embedFormat'], embedFormat);
      sidecarFormat = _en(LrcFormat.values, m['sidecarFormat'], sidecarFormat);
      style = LrcStyle(
        wordTags: _en(WordTagStyle.values, m['wordTags'], style.wordTags),
        includeVoice: m['includeVoice'] != false,
        bgStyle: _en(BgStyle.values, m['bgStyle'], style.bgStyle),
        precision: _en(TimePrecision.values, m['precision'], style.precision),
      );
    } catch (_) {
      // corrupt settings file: keep defaults
    }
  }

  void _save() {
    unawaited(() async {
      try {
        final f = await _settingsFile();
        await f.create(recursive: true);
        await f.writeAsString(
          jsonEncode({
            'theme': themeMode.name,
            'seekStep': seekStepSec,
            'showWordEnds': showWordEnds,
            'snapPlayhead': snapToPlayhead,
            'snapGrid': snapToGrid,
            'snapTransient': snapToTransient,
            'autoSort': autoSort,
            'rgbWave': rgbWave,
            'detailedWave': detailedWave,
            'playerBg': playerBg,
            'playerKeepBg': playerKeepBg,
            'playerAlwaysBg': playerAlwaysBg,
            'playerBgOnScroll': playerBgOnScroll,
            'playerBlur': playerBlur,
            'preservePitch': preservePitch,
            'colorCodeText': colorCodeText,
            'playerLetters': playerLetters,
            'oled': oled,
            'libView': libView,
            'splitWordLanes': splitWordLanes,
            'laneBySinger': laneBySinger,
            'refreshCover': refreshCover,
            'id3v23': id3v23,
            'waveFraction': waveFraction,
            'songGrid': _songGrid,
            'embed': embed,
            'sidecar': sidecar,
            'embedFormat': embedFormat.name,
            'sidecarFormat': sidecarFormat.name,
            'wordTags': style.wordTags.name,
            'includeVoice': style.includeVoice,
            'bgStyle': style.bgStyle.name,
            'precision': style.precision.name,
          }),
        );
      } catch (_) {}
    }());
  }

  Future<void> resetSettings() async {
    themeMode = ThemeMode.dark;
    seekStepSec = 5;
    showWordEnds = false;
    snapToPlayhead = true;
    snapToGrid = true;
    snapToTransient = false;
    autoSort = false;
    rgbWave = false;
    detailedWave = true;
    playerBg = 'blur';
    playerKeepBg = false;
    playerAlwaysBg = false;
    playerBgOnScroll = true;
    playerBlur = true;
    colorCodeText = true;
    playerLetters = true;
    oled = false;
    splitWordLanes = false;
    laneBySinger = false;
    refreshCover = true;
    id3v23 = true;
    waveFraction = 0.55;
    embed = true;
    sidecar = true;
    embedFormat = LrcFormat.enhanced;
    sidecarFormat = LrcFormat.enhanced;
    style = LrcStyle(wordTags: WordTagStyle.startEndPaired, includeVoice: true, bgStyle: BgStyle.bracket, precision: TimePrecision.milliseconds);
    _save();
    notifyListeners();
  }

  Future<void> clearWaveformCache() async {
    try {
      final d = Directory('${(await dataDir()).path}${Platform.pathSeparator}peaks');
      if (await d.exists()) await d.delete(recursive: true);
      message = 'Waveform cache cleared.';
    } catch (e) {
      message = 'Could not clear cache: $e';
    }
    notifyListeners();
  }

  // ===================== export =====================
  void updateTags(EditableTags t) {
    tags = t;
    writeMetadata = true;
    notifyListeners();
  }

  void setExport({bool? embed, bool? sidecar, bool? writeMetadata, LrcFormat? embedFormat, LrcFormat? sidecarFormat}) {
    this.embed = embed ?? this.embed;
    this.sidecar = sidecar ?? this.sidecar;
    this.writeMetadata = writeMetadata ?? this.writeMetadata;
    this.embedFormat = embedFormat ?? this.embedFormat;
    this.sidecarFormat = sidecarFormat ?? this.sidecarFormat;
    _save();
    notifyListeners();
  }

  void clearSidecarDir() {
    sidecarDir = null;
    notifyListeners();
  }

  Future<void> pickSidecarDir() async {
    sidecarDir = await FilePicker.platform.getDirectoryPath();
    notifyListeners();
  }

  /// Value of an LRC header entry (`ti`, `ar`, `al`, `aa`...), or null.
  String? metaValue(String key) {
    for (final m in meta) {
      if (m.key == key) return m.value;
    }
    return null;
  }

  /// Sets (or, when empty, removes) LRC header entries. New entries go to the top of the header in the given order.
  void setMetaFields(Map<String, String> values) {
    final next = [...meta];
    var at = 0;
    values.forEach((k, v) {
      final value = v.trim();
      final i = next.indexWhere((m) => m.key == k);
      if (value.isEmpty) {
        if (i >= 0) next.removeAt(i);
      } else if (i >= 0) {
        next[i] = LyricsMetaEntry(k, value);
      } else {
        next.insert(math.min(at, next.length), LyricsMetaEntry(k, value));
        at++;
      }
    });
    meta = next;
    dirty = true;
    notifyListeners();
  }

  /// Metadata (title / artist / album) lives in the .lrc header and in the embedded lyrics text only;
  /// the audio file's own tags are never rewritten.
  Future<void> saveMetadata() => _export(embedLyrics: embed, lrcFile: sidecar);

  Future<void> export() => _export(embedLyrics: embed, lrcFile: sidecar);

  Future<void> _export({required bool embedLyrics, required bool lrcFile}) async {
    final t = current;
    if (t == null) return;
    if (!embedLyrics && !lrcFile) {
      message = 'Nothing selected to export. Open Export settings to choose targets.';
      notifyListeners();
      return;
    }
    try {
      final report = await exportLyrics(
        req: ExportRequest(
          audioPath: t.path,
          lyrics: toLyrics(),
          tags: tags,
          writeMetadata: false,
          embedLyrics: embedLyrics,
          embedFormat: embedFormat,
          writeSidecar: lrcFile,
          sidecarFormat: sidecarFormat,
          style: style,
          legacyId3: id3v23,
          refreshCover: refreshCover,
          sidecarDir: sidecarDir,
        ),
      );
      final parts = <String>[
        if (report.embedded) 'Embedded in tags',
        if (report.coverRefreshed) 'Cover art refreshed',
        if (report.sidecarPath != null) 'Saved ${report.sidecarPath}',
      ];
      message = '${parts.join(' · ')}${report.warnings.isEmpty ? '' : '\n${report.warnings.join('\n')}'}';
      dirty = false;
      final info = await readTrackInfo(path: t.path);
      current = info;
      final idx = tracks.indexWhere((x) => x.path == info.path);
      if (idx >= 0) tracks[idx] = info;
    } catch (e) {
      message = 'Export failed: $e';
    }
    notifyListeners();
  }
}

/// Key/value LRC header entry kept separate from the generated type.
class LyricsMetaEntry {
  LyricsMetaEntry(this.key, this.value);
  final String key;
  final String value;
}

/// Effective end of word `k` of line `i`: explicit end, else next word start, else line end.
int wordEndMs(List<LyricLine> lines, int i, int k) {
  final l = lines[i];
  final w = l.words[k];
  if (w.endMs != null) return w.endMs!;
  if (k + 1 < l.words.length) return l.words[k + 1].startMs;
  if (!l.isBg && l.startMs != null) {
    final n = nextStartAfter(lines, l.startMs!);
    if (n != null) return n;
  }
  return w.startMs + 600;
}
