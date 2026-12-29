import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter/services.dart';

import '../state/app_state.dart';
import '../theme/expressive.dart';
import 'dialogs.dart';
import 'lyrics_text_pane.dart';
import 'smooth_scroll.dart';
import 'menus.dart';
import 'suggest_field.dart';

/// Compact lyrics list (reading / reordering). Timing is edited on the waveform.
class LyricsPanel extends StatelessWidget {
  const LyricsPanel({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('Lyrics', style: Theme.of(context).textTheme.titleMedium),
          const Spacer(),
          TextButton.icon(onPressed: app.addLineAtPlayhead, icon: const Icon(Symbols.add_rounded, size: 18), label: const Text('Add line')),
          if (!app.autoSort) TextButton.icon(onPressed: app.sortByTime, icon: const Icon(Symbols.sort_rounded, size: 18), label: const Text('Sort by time')),
          PopupMenuButton<String>(
            tooltip: 'More',
            icon: const Icon(Symbols.more_horiz_rounded),
            onSelected: (v) {
              switch (v) {
                case 'import':
                  showImportTextDialog(context, app);
                case 'importLrc':
                  app.importLrcFile();
                case 'copyFmt':
                  app.copyFormattedLyrics();
                case 'allWords':
                  app.enableWordsAll();
                case 'noWords':
                  app.disableWordsAll();
              }
            },
            itemBuilder: (_) => [
              mi('import', Symbols.content_paste_rounded, 'Import text…'),
              mi('importLrc', Symbols.file_open_rounded, 'Import LRC file…'),
              mi('copyFmt', Symbols.content_copy_rounded, 'Copy formatted vocals'),
              const PopupMenuDivider(),
              mi('allWords', Symbols.timer_rounded, 'Enable word timing for all lines'),
              mi('noWords', Symbols.timer_off_rounded, 'Remove word timing from all lines'),
            ],
          ),
        ]),
        const SizedBox(height: 4),
        Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              flex: 5,
              child: app.lines.isEmpty
                  ? Center(child: Text('No lyrics yet — use “More > Import text”, or right-click the waveform to add lines.', style: Theme.of(context).textTheme.bodyLarge, textAlign: TextAlign.center))
                  : SmoothScroll(
                      builder: (context, controller, physics) => ReorderableListView.builder(
                        scrollController: controller,
                        physics: physics,
                        buildDefaultDragHandles: false,
                        itemCount: app.lines.length,
                        onReorder: app.reorder,
                        itemBuilder: (context, i) => _LineRow(key: ValueKey(app.lines[i].id), app: app, index: i),
                      ),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(flex: 4, child: Padding(padding: const EdgeInsets.only(bottom: 2), child: LyricsTextPane(app: app))),
          ]),
        ),
      ]),
    );
  }
}

class _LineRow extends StatefulWidget {
  const _LineRow({super.key, required this.app, required this.index});
  final AppState app;
  final int index;
  @override
  State<_LineRow> createState() => _LineRowState();
}

class _LineRowState extends State<_LineRow> {
  late final TextEditingController _c = TextEditingController(text: widget.app.lines[widget.index].line.text);
  final FocusNode _f = FocusNode();

  AppState get app => widget.app;

  @override
  void didUpdateWidget(covariant _LineRow old) {
    super.didUpdateWidget(old);
    final t = app.lines[widget.index].line.text;
    if (!_f.hasFocus && _c.text != t) _c.text = t;
  }

  @override
  void dispose() {
    _c.dispose();
    _f.dispose();
    super.dispose();
  }

  void _clickRow(int i, int? startMs) {
    if (HardwareKeyboard.instance.isControlPressed) {
      app.toggleSelect(i, -1);
    } else if (HardwareKeyboard.instance.isShiftPressed) {
      app.rangeSelect(i, -1);
    } else {
      app.select(i);
      if (startMs != null) app.seek(startMs);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final i = widget.index;
    final l = app.lines[i].line;
    final selected = app.lineSelected(i);
    return ValueListenableBuilder<int>(
      valueListenable: app.activeLineN,
      builder: (context, _, __) {
        final isActive = app.activeLine == i;
        final dying = app.dyingLines.contains(app.lines[i].id);
        return TweenAnimationBuilder<double>(
          tween: Tween(begin: 1, end: dying ? 0 : 1),
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          builder: (context, v, child) => Opacity(opacity: v, child: Align(heightFactor: v, alignment: Alignment.topCenter, child: child)),
          child: Listener(
          onPointerDown: (e) {
            if (e.buttons == kSecondaryMouseButton) showLineMenu(context, app, e.position, i, field: _c);
          },
          child: Container(
            margin: EdgeInsets.fromLTRB(l.isBg ? 36 : 0, 2, 0, 2),
            decoration: BoxDecoration(
              color: isActive ? cs.primaryContainer : (l.isBg ? cs.secondaryContainer.withValues(alpha: 0.35) : cs.surfaceContainer),
              borderRadius: BorderRadius.circular(18),
              border: selected ? Border.all(color: Ex.accent, width: 1.5) : null,
            ),
            child: Row(children: [
              ReorderableDragStartListener(index: i, child: const Padding(padding: EdgeInsets.symmetric(horizontal: 8, vertical: 10), child: Icon(Symbols.drag_indicator_rounded, size: 20))),
              SizedBox(
                width: 84,
                child: TextButton(onPressed: () => _clickRow(i, l.startMs), child: Text(l.startMs == null ? '--:--.--' : fmtTs(l.startMs!))),
              ),
              Expanded(
                child: SuggestField(
                  app: app,
                  controller: _c,
                  focusNode: _f,
                  excludeLine: i,
                  noToolbar: true,
                  onTap: () {
                    if (!HardwareKeyboard.instance.isControlPressed && !HardwareKeyboard.instance.isShiftPressed) app.select(i);
                  },
                  onChanged: (v) => app.setLineText(i, v),
                  style: l.isBg ? const TextStyle(fontStyle: FontStyle.italic) : null,
                  decoration: InputDecoration(hintText: l.isBg ? '(background)' : '♪', fillColor: Colors.transparent, isDense: true),
                ),
              ),
              if (l.isBg) const Padding(padding: EdgeInsets.only(right: 6), child: Chip(label: Text('bg'), visualDensity: VisualDensity.compact, padding: EdgeInsets.zero)),
              if (app.singersEnabled && l.voice != null) Padding(padding: const EdgeInsets.only(right: 6), child: Chip(label: Text(l.voice!), visualDensity: VisualDensity.compact, padding: EdgeInsets.zero)),
              if (l.words.isNotEmpty) Tooltip(message: 'Word timing on', child: Icon(Symbols.timer_rounded, size: 18, color: cs.primary)),
              Builder(
                builder: (ctx) => IconButton(
                  icon: const Icon(Symbols.more_vert_rounded, size: 20),
                  onPressed: () {
                    final box = ctx.findRenderObject() as RenderBox;
                    showLineMenu(ctx, app, box.localToGlobal(Offset(0, box.size.height)), i);
                  },
                ),
              ),
            ]),
          ),
        ));
      },
    );
  }
}
