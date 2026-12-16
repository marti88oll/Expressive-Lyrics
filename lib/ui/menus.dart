import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../src/rust/tags.dart';
import '../state/app_state.dart';
import 'dialogs.dart';

PopupMenuItem<String> mi(String v, IconData i, String l) => PopupMenuItem<String>(value: v, height: 40, child: Row(children: [Icon(i, size: 18), const SizedBox(width: 12), Text(l)]));

Future<String?> _show(BuildContext context, Offset g, List<PopupMenuEntry<String>> items) {
  final box = Overlay.of(context).context.findRenderObject() as RenderBox;
  return showMenu<String>(context: context, position: RelativeRect.fromRect(Rect.fromLTWH(g.dx, g.dy, 0, 0), Offset.zero & box.size), items: items);
}

/// Context menu for a lyric line or (when `word >= 0`) one of its words.
Future<void> showLineMenu(BuildContext context, AppState app, Offset g, int line, {int word = -1}) async {
  if (line < 0 || line >= app.lines.length) return;
  final l = app.lines[line].line;
  final hasWords = l.words.isNotEmpty;
  final nextIsBg = line + 1 < app.lines.length && app.lines[line + 1].line.isBg;
  if (!app.isSel(line, word)) app.select(line, word);
  if (app.selCount > 1) {
    await _showMultiMenu(context, app, g);
    return;
  }
  final v = await _show(context, g, [
    mi('play', Icons.play_arrow, 'Play from here'),
    if (l.startMs != null) mi('loop', Icons.repeat, 'Loop this line'),
    mi('edit', Icons.edit_outlined, word >= 0 ? 'Edit word text…' : 'Edit line text…'),
    mi('stamp', Icons.place_outlined, 'Set start to playhead'),
    if (app.showWordEnds && word >= 0) mi('setEnd', Icons.last_page, 'Set word end to playhead'),
    if (app.showWordEnds && word >= 0 && l.words[word].endMs != null) mi('clearEnd', Icons.clear, 'Clear word end'),
    const PopupMenuDivider(),
    mi('words', hasWords ? Icons.timer_off_outlined : Icons.timer_outlined, hasWords ? 'Remove word timing' : 'Enable word timing'),
    if (word >= 0) mi('splitWord', Icons.content_cut, 'Split word…'),
<<<<<<< HEAD
    if (word >= 0 && app.wordGluedToNext(line, word)) mi('unglue', Icons.space_bar, 'Separate from next word (add space)'),
    if (word >= 0 && word + 1 < l.words.length && !app.wordGluedToNext(line, word)) mi('glue', Icons.link, 'Join with next word (remove space)'),
=======
    if (word >= 0 && app.wordGluedToNext(line, word)) mi('unglue', Icons.space_bar, 'Separate from next word'),
    if (word >= 0 && word + 1 < l.words.length && !app.wordGluedToNext(line, word)) mi('glue', Icons.link, 'Join with next word'),
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
    if (app.singersEnabled && !l.isBg && l.voice != 'v1') mi('v1', Icons.person_outline, 'Singer: v1'),
    if (app.singersEnabled && !l.isBg && l.voice != 'v2') mi('v2', Icons.people_outline, 'Singer: v2'),
    if (app.singersEnabled && !l.isBg && l.voice != null) mi('voiceNone', Icons.person_off_outlined, 'Remove singer tag'),
    if (app.bgEnabled && !l.isBg) mi('addBg', Icons.subdirectory_arrow_right, 'Add background vocal below…'),
    if (nextIsBg && !l.isBg) mi('delBg', Icons.playlist_remove, 'Delete background vocal below'),
    if (app.bgEnabled) mi('toggleBg', l.isBg ? Icons.arrow_upward : Icons.arrow_downward, l.isBg ? 'Make main line' : 'Make background vocal'),
    const PopupMenuDivider(),
    if (word > 0) mi('split', Icons.call_split, 'Split line before this word'),
    if (word >= 0) mi('mergeWord', Icons.merge, 'Merge word with next'),
    mi('mergeLine', Icons.vertical_align_bottom, 'Merge line with next'),
    mi('addBelow', Icons.add, 'Add line below'),
    const PopupMenuDivider(),
    if (word >= 0) mi('delWord', Icons.backspace_outlined, 'Delete word'),
    mi('delLine', Icons.delete_outline, l.isBg ? 'Delete background vocal' : 'Delete line'),
  ]);
  if (v == null || !context.mounted) return;
  switch (v) {
    case 'play':
      app.playFrom(word >= 0 ? l.words[word].startMs : (l.startMs ?? app.pos.value));
    case 'loop':
      app.loopLine(line);
    case 'edit':
      final t = await promptText(context, word >= 0 ? 'Edit word' : 'Edit line', word >= 0 ? l.words[word].text.trim() : l.text);
      if (t != null) {
        if (word >= 0) {
          app.setWordText(line, word, t);
        } else {
          app.setLineText(line, t);
        }
      }
    case 'stamp':
      if (word >= 0) {
        app.setWordStart(line, word, app.pos.value);
      } else {
        app.setLineStart(line, app.pos.value);
      }
    case 'setEnd':
      app.setWordEnd(line, word, app.pos.value);
    case 'clearEnd':
      app.setWordEnd(line, word, null);
    case 'words':
      if (hasWords) {
        app.disableWords(line);
      } else {
        await app.enableWords(line);
      }
    case 'splitWord':
      await showSplitWordDialog(context, app, line, word);
    case 'glue':
      app.setGlue(line, word, true);
    case 'unglue':
      app.setGlue(line, word, false);
    case 'v1':
      app.setVoice(line, 'v1');
    case 'v2':
      app.setVoice(line, 'v2');
    case 'voiceNone':
      app.setVoice(line, null);
    case 'addBg':
      final t = await promptText(context, 'Background vocal text', '');
      if (t != null) app.addBgLine(line, t);
    case 'delBg':
      app.deleteLine(line + 1);
    case 'toggleBg':
      app.toggleBg(line);
    case 'split':
      app.splitAtSelectedWord(line);
    case 'mergeWord':
      app.mergeWordWithNext(line, word);
    case 'mergeLine':
      app.mergeWithNext(line);
    case 'addBelow':
      app.addLineAt(app.pos.value, after: line);
    case 'delWord':
      app.deleteWord(line, word);
    case 'delLine':
      app.deleteLine(line);
  }
}

/// Context menu for empty waveform space at time `ms`.
Future<void> showWaveMenu(BuildContext context, AppState app, Offset g, int ms) async {
  final v = await _show(context, g, [
    mi('addHere', Icons.add, 'Add line here'),
    mi('loopA', Icons.first_page, 'Loop start here (A)'),
    mi('loopB', Icons.last_page, 'Loop end here (B)'),
    if (app.loopA != null) mi('clearLoop', Icons.clear, 'Clear loop'),
    const PopupMenuDivider(),
    mi('allWords', Icons.timer_outlined, 'Enable word timing for all lines'),
    mi('noWords', Icons.timer_off_outlined, 'Remove word timing from all lines'),
    if (app.showWordEnds) mi('fillEnds', Icons.straighten, 'Fill word end times'),
    const PopupMenuDivider(),
    if (app.canUndo) mi('undo', Icons.undo, 'Undo'),
    if (app.canRedo) mi('redo', Icons.redo, 'Redo'),
  ]);
  if (v == null) return;
  switch (v) {
    case 'addHere':
      app.addLineAt(ms, after: app.selLine >= 0 ? app.selLine : null);
    case 'loopA':
      app.setLoop(ms, app.loopB);
    case 'loopB':
      app.setLoop(app.loopA, ms);
    case 'clearLoop':
      app.clearLoop();
    case 'allWords':
      await app.enableWordsAll();
    case 'noWords':
      app.disableWordsAll();
    case 'fillEnds':
      app.fillWordEnds();
    case 'undo':
      app.undo();
    case 'redo':
      app.redo();
  }
}

/// Context menu for a library entry.
Future<void> showTrackMenu(BuildContext context, AppState app, Offset g, TrackInfo t) async {
  final v = await _show(context, g, [
    mi('open', Icons.edit_note, 'Open in editor'),
    mi('reveal', Icons.folder_open, 'Show in folder'),
    mi('copy', Icons.copy, 'Copy path'),
    const PopupMenuDivider(),
    mi('remove', Icons.playlist_remove, 'Remove from library list'),
  ]);
  if (v == null) return;
  switch (v) {
    case 'open':
      await app.openTrack(t);
    case 'reveal':
      await Process.run('explorer.exe', ['/select,', t.path]);
    case 'copy':
      await Clipboard.setData(ClipboardData(text: t.path));
    case 'remove':
      app.removeFromLibrary(t);
  }
}

Future<void> _showMultiMenu(BuildContext context, AppState app, Offset g) async {
  final anyMain = app.selLines.any((i) => !app.lines[i].line.isBg);
  final v = await _show(context, g, [
    PopupMenuItem<String>(enabled: false, height: 32, child: Text('${app.selCount} selected', style: const TextStyle(fontWeight: FontWeight.w600))),
    if (app.singersEnabled && anyMain) mi('v1', Icons.person_outline, 'Singer: v1'),
    if (app.singersEnabled && anyMain) mi('v2', Icons.people_outline, 'Singer: v2'),
    if (app.singersEnabled && anyMain) mi('voiceNone', Icons.person_off_outlined, 'Remove singer tag'),
    if (app.bgEnabled) mi('toggleBg', Icons.swap_vert, 'Toggle background vocal'),
    const PopupMenuDivider(),
    mi('words', Icons.timer_outlined, 'Enable word timing'),
    mi('noWords', Icons.timer_off_outlined, 'Remove word timing'),
    const PopupMenuDivider(),
    mi('delete', Icons.delete_outline, 'Delete selected'),
  ]);
  if (v == null) return;
  switch (v) {
    case 'v1':
      app.setVoiceSelected('v1');
    case 'v2':
      app.setVoiceSelected('v2');
    case 'voiceNone':
      app.setVoiceSelected(null);
    case 'toggleBg':
      app.toggleBgSelected();
    case 'words':
      await app.enableWordsSelected();
    case 'noWords':
      app.disableWordsSelected();
    case 'delete':
      app.deleteSelected();
  }
}
