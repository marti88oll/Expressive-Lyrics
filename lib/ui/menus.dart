import 'dart:io';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/services.dart';

import '../src/rust/tags.dart';
import '../state/app_state.dart';
import 'dialogs.dart';

/// Important actions are colored (delete = red, playback / timing = accent, singers and background vocals = their own hue,
/// removing timing = amber); everything else stays gray.
Color _menuColor(ColorScheme cs, String v, String l) {
  switch (v) {
    case 'delLine':
    case 'delWord':
    case 'delBg':
    case 'delete':
    case 'remove':
      return cs.error;
    case 'play':
    case 'stamp':
    case 'setEnd':
    case 'addHere':
    case 'open':
      return cs.primary;
    case 'noWords':
      return const Color(0xFFFFB74D);
    case 'words':
      return l.startsWith('Remove') ? const Color(0xFFFFB74D) : cs.primary;
    case 'v1':
    case 'v2':
      return cs.tertiary;
    case 'addBg':
    case 'toggleBg':
      return cs.secondary;
    default:
      return cs.onSurfaceVariant;
  }
}

PopupMenuItem<String> mi(String v, IconData i, String l) => PopupMenuItem<String>(
      value: v,
      height: 40,
      child: Builder(builder: (ctx) {
        final c = _menuColor(Theme.of(ctx).colorScheme, v, l);
        return Row(children: [Icon(i, size: 18, color: c), const SizedBox(width: 12), Text(l, style: TextStyle(color: c))]);
      }),
    );

Future<String?> _show(BuildContext context, Offset g, List<PopupMenuEntry<String>> items) {
  final box = Overlay.of(context).context.findRenderObject() as RenderBox;
  return showMenu<String>(context: context, position: RelativeRect.fromRect(Rect.fromLTWH(g.dx, g.dy, 0, 0), Offset.zero & box.size), items: items, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)), popUpAnimationStyle: AnimationStyle(duration: const Duration(milliseconds: 260), reverseDuration: const Duration(milliseconds: 140), curve: Curves.easeOutCubic));
}

/// Context menu for a lyric line or (when `word >= 0`) one of its words.
Future<void> showLineMenu(BuildContext context, AppState app, Offset g, int line, {int word = -1, TextEditingController? field}) async {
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
    if (field != null) ...[
      if (!field.selection.isCollapsed) mi('tCut', Symbols.content_cut_rounded, 'Cut'),
      if (!field.selection.isCollapsed) mi('tCopy', Symbols.content_copy_rounded, 'Copy'),
      mi('tPaste', Symbols.content_paste_rounded, 'Paste'),
      mi('tAll', Symbols.select_all_rounded, 'Select all'),
      const PopupMenuDivider(),
    ],
    mi('play', Symbols.play_arrow_rounded, 'Play from here'),
    if (l.startMs != null) mi('loop', Symbols.repeat_rounded, 'Loop this line'),
    mi('edit', Symbols.edit_rounded, word >= 0 ? 'Edit word text…' : 'Edit line text…'),
    mi('stamp', Symbols.location_on_rounded, 'Set start to playhead'),
    if (app.showWordEnds && word >= 0) mi('setEnd', Symbols.last_page_rounded, 'Set word end to playhead'),
    if (app.showWordEnds && word >= 0 && l.words[word].endMs != null) mi('clearEnd', Symbols.close_rounded, 'Clear word end'),
    const PopupMenuDivider(),
    mi('words', hasWords ? Symbols.timer_off_rounded : Symbols.timer_rounded, hasWords ? 'Remove word timing' : 'Enable word timing'),
    if (word >= 0) mi('splitWord', Symbols.content_cut_rounded, 'Split word…'),
    if (word >= 0 && app.wordGluedToNext(line, word)) mi('unglue', Symbols.space_bar_rounded, 'Separate from next word'),
    if (word >= 0 && word + 1 < l.words.length && !app.wordGluedToNext(line, word)) mi('glue', Symbols.link_rounded, 'Join with next word'),
    if (app.singersEnabled && !l.isBg && l.voice != 'v1') mi('v1', Symbols.person_rounded, 'Singer: v1'),
    if (app.singersEnabled && !l.isBg && l.voice != 'v2') mi('v2', Symbols.group_rounded, 'Singer: v2'),
    if (app.singersEnabled && !l.isBg && l.voice != null) mi('voiceNone', Symbols.person_off_rounded, 'Remove singer tag'),
    if (app.bgEnabled && !l.isBg) mi('addBg', Symbols.subdirectory_arrow_right_rounded, 'Add background vocal below…'),
    if (nextIsBg && !l.isBg) mi('delBg', Symbols.playlist_remove_rounded, 'Delete background vocal below'),
    if (app.bgEnabled) mi('toggleBg', l.isBg ? Symbols.arrow_upward_rounded : Symbols.arrow_downward_rounded, l.isBg ? 'Make main line' : 'Make background vocal'),
    const PopupMenuDivider(),
    if (word > 0) mi('split', Symbols.call_split_rounded, 'Split line before this word'),
    if (word >= 0) mi('mergeWord', Symbols.merge_rounded, 'Merge word with next'),
    mi('mergeLine', Symbols.vertical_align_bottom_rounded, 'Merge line with next'),
    mi('addBelow', Symbols.add_rounded, 'Add line below'),
    const PopupMenuDivider(),
    if (word >= 0) mi('delWord', Symbols.backspace_rounded, 'Delete word'),
    mi('delLine', Symbols.delete_rounded, l.isBg ? 'Delete background vocal' : 'Delete line'),
  ]);
  if (v == null || !context.mounted) return;
  switch (v) {
    case 'tCut':
    case 'tCopy':
      final sel = field!.selection;
      await Clipboard.setData(ClipboardData(text: sel.textInside(field.text)));
      if (v == 'tCut') {
        field.value = TextEditingValue(text: sel.textBefore(field.text) + sel.textAfter(field.text), selection: TextSelection.collapsed(offset: sel.start));
        app.setLineText(line, field.text);
      }
    case 'tPaste':
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final txt = (data?.text ?? '').replaceAll(RegExp(r'[\r\n]+'), ' ');
      if (txt.isNotEmpty) {
        final sel = field!.selection.isValid ? field.selection : TextSelection.collapsed(offset: field.text.length);
        field.value = TextEditingValue(text: sel.textBefore(field.text) + txt + sel.textAfter(field.text), selection: TextSelection.collapsed(offset: sel.start + txt.length));
        app.setLineText(line, field.text);
      }
    case 'tAll':
      field!.selection = TextSelection(baseOffset: 0, extentOffset: field.text.length);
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
    mi('addHere', Symbols.add_rounded, 'Add line here'),
    mi('loopA', Symbols.first_page_rounded, 'Loop start here (A)'),
    mi('loopB', Symbols.last_page_rounded, 'Loop end here (B)'),
    if (app.loopA != null) mi('clearLoop', Symbols.close_rounded, 'Clear loop'),
    const PopupMenuDivider(),
    mi('allWords', Symbols.timer_rounded, 'Enable word timing for all lines'),
    mi('noWords', Symbols.timer_off_rounded, 'Remove word timing from all lines'),
    if (app.showWordEnds) mi('fillEnds', Symbols.straighten_rounded, 'Fill word end times'),
    const PopupMenuDivider(),
    if (app.canUndo) mi('undo', Symbols.undo_rounded, 'Undo'),
    if (app.canRedo) mi('redo', Symbols.redo_rounded, 'Redo'),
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
    mi('open', Symbols.edit_note_rounded, 'Open in editor'),
    mi('reveal', Symbols.folder_open_rounded, 'Show in folder'),
    mi('copy', Symbols.content_copy_rounded, 'Copy path'),
    const PopupMenuDivider(),
    mi('remove', Symbols.playlist_remove_rounded, 'Remove from library list'),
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
    if (app.singersEnabled && anyMain) mi('v1', Symbols.person_rounded, 'Singer: v1'),
    if (app.singersEnabled && anyMain) mi('v2', Symbols.group_rounded, 'Singer: v2'),
    if (app.singersEnabled && anyMain) mi('voiceNone', Symbols.person_off_rounded, 'Remove singer tag'),
    if (app.bgEnabled) mi('toggleBg', Symbols.swap_vert_rounded, 'Toggle background vocal'),
    const PopupMenuDivider(),
    mi('words', Symbols.timer_rounded, 'Enable word timing'),
    mi('noWords', Symbols.timer_off_rounded, 'Remove word timing'),
    const PopupMenuDivider(),
    mi('delete', Symbols.delete_rounded, 'Delete selected'),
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
