import 'dart:math' as math;

import 'src/rust/model.dart';
import 'state/app_state.dart';

/// Which row of the waveform each line (and its words) is drawn on.
class LaneInfo {
  LaneInfo(this.rows, this.lineRow, this.wordRow, this.group, this.rowIsLine, this.labels);
  final int rows;
  final List<int> lineRow; // per line index: row of its line block (-1 = not drawn)
  final List<int> wordRow; // per line index: row of its words (-1 = not drawn)
  final List<int> group; // 0 = main / V1, 1 = V2 (own lanes), 2 = background
  final List<bool> rowIsLine;
  final Map<int, String> labels; // row -> caption drawn at the left edge
}

/// (first word start, last word end) of a line with word timing, or null.
(int, int)? lineSpan(List<LyricLine> lines, int i) {
  final l = lines[i];
  if (l.startMs == null || l.words.isEmpty) return null;
  var s = math.min(l.startMs!, l.words.first.startMs);
  var e = l.words.first.startMs;
  for (var k = 0; k < l.words.length; k++) {
    e = math.max(e, wordEndMs(lines, i, k));
    s = math.min(s, l.words[k].startMs);
  }
  return (s, e);
}

/// Lines whose words overlap in time with the words of a selected line (same kind: main or background).
Set<int> overlappingWith(List<LyricLine> lines, Set<int> selected) {
  final out = <int>{};
  for (final s in selected) {
    if (s >= lines.length) continue;
    final a = lineSpan(lines, s);
    if (a == null) continue;
    for (var j = 0; j < lines.length; j++) {
      if (j == s || selected.contains(j) || lines[j].isBg != lines[s].isBg) continue;
      final b = lineSpan(lines, j);
      if (b != null && a.$1 < b.$2 && b.$1 < a.$2) out.add(j);
    }
  }
  return out;
}

/// `splitWords`: two word lanes per group (overlapping lines go to different lanes, display only).
/// `bySinger`: V2 lines and their words get their own pair of lanes (like background vocals).
LaneInfo computeLanes(List<LyricLine> lines, {required bool splitWords, required bool bySinger, required bool singers}) {
  final n = lines.length;
  final group = List<int>.filled(n, 0);
  var hasV2 = false, hasBg = false;
  for (var i = 0; i < n; i++) {
    final l = lines[i];
    if (l.isBg) {
      group[i] = 2;
      hasBg = true;
    } else if (bySinger && singers && l.voice == 'v2') {
      group[i] = 1;
      hasV2 = true;
    }
  }
  final lineRow = List<int>.filled(n, -1), wordRow = List<int>.filled(n, -1);
  final rowIsLine = <bool>[];
  final labels = <int, String>{};
  int addRow(bool isLine, {String? label}) {
    rowIsLine.add(isLine);
    final r = rowIsLine.length - 1;
    if (label != null) labels[r] = label;
    return r;
  }

  void mainGroup(int g, String? label) {
    final lr = addRow(true, label: label);
    final w0 = addRow(false);
    final w1 = splitWords ? addRow(false) : w0;
    final idx = [for (var i = 0; i < n; i++) if (group[i] == g && lines[i].startMs != null) i]..sort((a, b) => lines[a].startMs!.compareTo(lines[b].startMs!));
    var end0 = -(1 << 40), end1 = -(1 << 40);
    for (final i in idx) {
      lineRow[i] = lr;
      final s = lines[i].startMs!;
      final e = lineSpan(lines, i)?.$2 ?? s;
      if (!splitWords || s >= end0) {
        wordRow[i] = w0;
        end0 = e;
      } else if (s >= end1) {
        wordRow[i] = w1;
        end1 = e;
      } else {
        wordRow[i] = w1;
        end1 = math.max(end1, e);
      }
    }
  }

  mainGroup(0, hasV2 ? 'V1' : null);
  if (hasV2) mainGroup(1, 'V2');
  if (hasBg) {
    final lr = addRow(true, label: 'BACKGROUND VOCALS');
    final wr = addRow(false);
    for (var i = 0; i < n; i++) {
      if (group[i] == 2 && lines[i].startMs != null) {
        lineRow[i] = lr;
        wordRow[i] = wr;
      }
    }
  }
  return LaneInfo(rowIsLine.length, lineRow, wordRow, group, rowIsLine, labels);
}

/// Start of the next line in the same lane group (where the block of line `i` ends), or null.
int? nextStartInGroup(List<LyricLine> lines, LaneInfo li, int i) {
  final s = lines[i].startMs;
  if (s == null) return null;
  int? best;
  for (var j = 0; j < lines.length; j++) {
    final v = lines[j].startMs;
    if (j == i || v == null || li.group[j] != li.group[i] || lines[j].isBg) continue;
    if (v > s && (best == null || v < best)) best = v;
  }
  return best;
}
