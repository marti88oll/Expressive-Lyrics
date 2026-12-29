import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/services.dart';

import '../src/rust/api/lyrics.dart';

import '../src/rust/model.dart';
import '../src/rust/tags.dart';
import '../state/app_state.dart';
import '../theme/expressive.dart';
import 'settings_dialog.dart';

Future<String?> promptText(BuildContext context, String title, String initial) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 420,
        child: TextField(controller: c, autofocus: true, onSubmitted: (v) => Navigator.pop(ctx, v)),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('OK')),
      ],
    ),
  );
}

Future<void> showImportTextDialog(BuildContext context, AppState app) async {
  final c = TextEditingController();
  final text = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Import plain text lyrics'),
      content: SizedBox(
        width: 520,
        child: TextField(
          controller: c,
          maxLines: 14,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'One lyric line per row — or paste formatted lyrics: [mm:ss.xx] line stamps, <mm:ss.xx> word tags, v1:/v2: and [bg:] are detected',
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Import')),
      ],
    ),
  );
  if (text != null && text.trim().isNotEmpty) await app.importPlainText(text);
}

/// Metadata editor (title / artist / album / album artist): written to the .lrc header and the embedded lyrics text only.
/// The audio file's own tags are never touched (use a tag editor for those).
Future<void> showMetadataDialog(BuildContext context, AppState app) async {
  final t = app.tags;
  final title = TextEditingController(text: app.metaValue('ti') ?? t.title ?? '');
  final artist = TextEditingController(text: app.metaValue('ar') ?? t.artist ?? '');
  final album = TextEditingController(text: app.metaValue('al') ?? t.album ?? '');
  final albumArtist = TextEditingController(text: app.metaValue('aa') ?? t.albumArtist ?? '');
  Widget f(String label, TextEditingController c) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextField(
      controller: c,
      onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
      decoration: InputDecoration(labelText: label),
    ),
  );
  final save = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Lyrics metadata'),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                'Saved in the .lrc header and the embedded lyrics text. The audio file\'s own tags are not modified.',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
            ),
            f('Title  [ti:]', title),
            f('Artist  [ar:]', artist),
            f('Album  [al:]', album),
            f('Album artist  [aa:]', albumArtist),
            if (app.current != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 8,
                  children: [
                    Chip(label: Text(fmtTs(app.current!.durationMs))),
                    Chip(label: Text(app.current!.embeddedLyrics != null ? 'Has embedded lyrics' : 'No embedded lyrics')),
                    Chip(label: Text(app.current!.hasLrcSidecar ? 'Has .lrc file' : 'No .lrc file')),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
      ],
    ),
  );
  if (save == true) {
    app.setMetaFields({'ti': title.text, 'ar': artist.text, 'al': album.text, 'aa': albumArtist.text});
    await app.saveMetadata();
  }
}

/// Export targets and formats.
Future<void> showExportDialog(BuildContext context, AppState app) {
  Widget formats(LrcFormat v, ValueChanged<LrcFormat> on) => ExButtonGroup<LrcFormat>(
    items: const [(LrcFormat.enhanced, 'Word-level'), (LrcFormat.lines, 'Line-level'), (LrcFormat.plain, 'Plain text')],
    value: v,
    onChanged: on,
  );
  return showDialog<void>(
    context: context,
    builder: (ctx) => ListenableBuilder(
      listenable: app,
      builder: (ctx, _) => AlertDialog(
        title: const Text('Export settings'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Embed lyrics in the audio file'),
                  subtitle: const Text('MP3 USLT · FLAC/OGG/Opus LYRICS · M4A ©lyr'),
                  value: app.embed,
                  onChanged: (v) => app.setExport(embed: v),
                ),
                if (app.embed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: formats(app.embedFormat, (f) => app.setExport(embedFormat: f)),
                  ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Save a separate .lrc file'),
                  value: app.sidecar,
                  onChanged: (v) => app.setExport(sidecar: v),
                ),
                if (app.sidecar) ...[
                  formats(app.sidecarFormat, (f) => app.setExport(sidecarFormat: f)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(child: Text(app.sidecarDir ?? 'Next to the audio file', maxLines: 2, overflow: TextOverflow.ellipsis)),
                      TextButton(onPressed: app.pickSidecarDir, child: const Text('Choose folder')),
                      if (app.sidecarDir != null) IconButton(onPressed: app.clearSidecarDir, icon: const Icon(Symbols.close_rounded)),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              showSettingsDialog(context, app, tab: 1);
            },
            child: const Text('Formatting options…'),
          ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          FilledButton.icon(
            icon: const Icon(Symbols.download_rounded),
            label: const Text('Export now'),
            onPressed: () {
              Navigator.pop(ctx);
              app.export();
            },
          ),
        ],
      ),
    ),
  );
}

/// Live text view of the lyrics with the same formatting options as Settings > Formatting.
Future<void> showLyricsTextDialog(BuildContext context, AppState app) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920, maxHeight: 760),
        child: _LyricsTextView(app: app),
      ),
    ),
  );
}

class _LyricsTextView extends StatefulWidget {
  const _LyricsTextView({required this.app});
  final AppState app;
  @override
  State<_LyricsTextView> createState() => _LyricsTextViewState();
}

class _LyricsTextViewState extends State<_LyricsTextView> {
  LrcFormat _fmt = LrcFormat.enhanced;

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final text = exportLrcText(lyrics: app.toLyrics(), format: _fmt, style: app.style).trimRight();
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('Lyrics as text', style: Theme.of(context).textTheme.headlineMedium),
                  const Spacer(),
                  IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Symbols.close_rounded)),
                ],
              ),
              const SizedBox(height: 8),
              ExButtonGroup<LrcFormat>(
                items: const [(LrcFormat.enhanced, 'Word-level'), (LrcFormat.lines, 'Line-level'), (LrcFormat.plain, 'Plain text')],
                value: _fmt,
                onChanged: (v) => setState(() => _fmt = v),
                compact: false,
              ),
              const SizedBox(height: 12),
              Flexible(
                flex: 0,
                child: SingleChildScrollView(
                  child: StyleControls(app: app, format: _fmt),
                ),
              ),
              const Divider(height: 20),
              Expanded(
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(16)),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      text.isEmpty ? '(no lyrics yet)' : text,
                      style: const TextStyle(fontFamily: 'Consolas', fontFamilyFallback: ['monospace'], fontSize: 13, height: 1.5),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Text('${text.isEmpty ? 0 : text.split('\n').length} lines', style: Theme.of(context).textTheme.bodySmall),
                  const Spacer(),
                  FilledButton.icon(
                    icon: const Icon(Symbols.content_copy_rounded),
                    label: const Text('Copy'),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: text));
                      if (context.mounted)
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied to the clipboard'), duration: Duration(seconds: 2)));
                    },
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Splits a word into two glued syllables: pick the letter and the moment where the second one starts.
Future<void> showSplitWordDialog(BuildContext context, AppState app, int line, int word) async {
  final w = app.lines[line].line.words[word];
  final core = w.text.trimRight();
  if (core.length < 2) {
    app.toast('A word needs at least 2 letters to be split.');
    return;
  }
  var cut = (core.length / 2).ceil().clamp(1, core.length - 1).toInt();
  final timeC = TextEditingController(text: fmtTs(app.splitDefaultTime(line, word)));
  final res = await showDialog<(int, int)>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) {
        final cs = Theme.of(ctx).colorScheme;
        return AlertDialog(
          title: const Text('Split word'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: core.substring(0, cut),
                          style: TextStyle(color: cs.primary),
                        ),
                        TextSpan(
                          text: ' | ',
                          style: TextStyle(color: cs.onSurfaceVariant),
                        ),
                        TextSpan(
                          text: core.substring(cut),
                          style: TextStyle(color: cs.tertiary),
                        ),
                      ],
                    ),
                    style: Theme.of(ctx).textTheme.headlineMedium,
                  ),
                ),
                if (core.length > 2)
                  Slider(
                    min: 1,
                    max: (core.length - 1).toDouble(),
                    divisions: core.length - 2,
                    value: cut.toDouble(),
                    label: '${core.substring(0, cut)} | ${core.substring(cut)}',
                    onChanged: (v) => setS(() => cut = v.round()),
                  ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    SizedBox(
                      width: 140,
                      child: TextField(
                        controller: timeC,
                        textAlign: TextAlign.center,
                        decoration: const InputDecoration(labelText: 'Second part starts at', hintText: 'mm:ss.xx'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ExButton(label: '= playhead', compact: true, onPressed: () => timeC.text = fmtTs(app.pos.value)),
                    const SizedBox(width: 6),
                    ExButton(
                      label: 'Middle',
                      compact: true,
                      tonal: false,
                      onPressed: () => timeC.text = fmtTs(
                        app.lines[line].line.words[word].startMs + (wordEndMs(app.plainLines, line, word) - app.lines[line].line.words[word].startMs) ~/ 2,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text('The two parts stay joined without a space (like “tur·moil;”) and are linked on the waveform.', style: Theme.of(ctx).textTheme.bodySmall),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                final ms = parseTs(timeC.text);
                if (ms == null) return;
                Navigator.pop(ctx, (cut, ms));
              },
              child: const Text('Split'),
            ),
          ],
        );
      },
    ),
  );
  if (res != null) app.splitWord(line, word, res.$1, res.$2);
}
