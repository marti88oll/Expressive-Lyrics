import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../changelog.dart';
import '../src/rust/api/lyrics.dart';
import '../src/rust/model.dart';
import '../state/app_state.dart';
import '../theme/expressive.dart';

/// `tab`: 0 = General, 1 = Formatting, 2 = Player, 3 = Shortcuts, 4 = Changelog.
Future<void> showSettingsDialog(BuildContext context, AppState app, {int tab = 0}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 860, maxHeight: 700), child: _SettingsView(app: app, initial: tab)),
    ),
  );
}

class _SettingsView extends StatelessWidget {
  const _SettingsView({required this.app, required this.initial});
  final AppState app;
  final int initial;

  @override
  Widget build(BuildContext context) {
    final tabs = <(String, IconData, Widget)>[
      ('General', Symbols.tune_rounded, _General(app: app)),
      ('Formatting', Symbols.text_fields_rounded, _Formatting(app: app)),
      ('Player', Symbols.lyrics_rounded, _PlayerSettings(app: app)),
      ('Shortcuts', Symbols.keyboard_rounded, _Shortcuts(app: app)),
      ('Changelog', Symbols.history_rounded, const _Changelog()),
    ];
    final cs = Theme.of(context).colorScheme;
    return DefaultTabController(
      length: tabs.length,
      initialIndex: initial.clamp(0, tabs.length - 1).toInt(),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 12, 0),
          child: Row(children: [
            Icon(Symbols.settings_rounded, color: cs.primary, size: 28),
            const SizedBox(width: 12),
            Text('Settings', style: Theme.of(context).textTheme.headlineMedium),
            const Spacer(),
            IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Symbols.close_rounded)),
          ]),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            dividerColor: Colors.transparent,
            indicatorSize: TabBarIndicatorSize.tab,
            indicator: BoxDecoration(color: cs.secondaryContainer, borderRadius: BorderRadius.circular(100)),
            labelColor: cs.onSecondaryContainer,
            unselectedLabelColor: cs.onSurfaceVariant,
            splashBorderRadius: BorderRadius.circular(100),
            tabs: [
              for (final t in tabs)
                Tab(height: 40, child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(t.$2, size: 18), const SizedBox(width: 8), Text(t.$1)])),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(child: TabBarView(children: [for (final t in tabs) t.$3])),
      ]),
    );
  }
}

const Map<String, IconData> _sectionIcons = {
  'Appearance': Symbols.palette_rounded,
  'Editing': Symbols.edit_rounded,
  'Waveform': Symbols.graphic_eq_rounded,
  'Saving': Symbols.save_rounded,
  'Waveform lanes': Symbols.view_agenda_rounded,
  'Playback': Symbols.play_circle_rounded,
  'Maintenance': Symbols.build_rounded,
  'About': Symbols.info_rounded,
  'Word end times (editing)': Symbols.straighten_rounded,
  'Preview': Symbols.visibility_rounded,
  'Background': Symbols.wallpaper_rounded,
  'Lyrics': Symbols.lyrics_rounded,
  'Background vocals': Symbols.queue_music_rounded,
};

/// A settings group: rounded card with an icon pill and a title.
Widget _section(BuildContext context, String title, List<Widget> children) {
  final cs = Theme.of(context).colorScheme;
  return Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
      decoration: BoxDecoration(color: cs.surfaceContainer, borderRadius: BorderRadius.circular(28)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: cs.secondaryContainer, borderRadius: BorderRadius.circular(18)),
            child: Icon(_sectionIcons[title] ?? Symbols.tune_rounded, size: 20, color: cs.onSecondaryContainer),
          ),
          const SizedBox(width: 12),
          Text(title, style: Theme.of(context).textTheme.titleMedium),
        ]),
        const SizedBox(height: 10),
        ...children,
      ]),
    ),
  );
}

class _General extends StatelessWidget {
  const _General({required this.app});
  final AppState app;
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) => ListView(padding: const EdgeInsets.all(24), children: [
        _section(context, 'Appearance', [
          ExButtonGroup<String>(
            items: const [('system', 'System'), ('dark', 'Dark'), ('light', 'Light'), ('oled', 'OLED (black)')],
            value: app.themeChoice,
            onChanged: app.setThemeChoice,
            compact: false,
          ),
        ]),
        _section(context, 'Editing', [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Sort lines by time automatically'),
            subtitle: const Text('Keeps the lyrics in time order while you edit. The "Sort by time" button is hidden while this is on.'),
            value: app.autoSort,
            onChanged: app.setAutoSort,
          ),
        ]),
        _section(context, 'Waveform', [
          ExButtonGroup<bool>(items: const [(false, 'Single colour'), (true, 'RGB (by frequency)')], value: app.rgbWave, onChanged: app.setRgbWave, compact: false),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Detailed waveform when zoomed in'),
            subtitle: const Text('Fades from bars into a real waveform line as you zoom in. Turn off for bars only (lighter on slow PCs).'),
            value: app.detailedWave,
            onChanged: app.setDetailedWave,
          ),
          const SizedBox(height: 6),
          Text('RGB colours each slice by its sound: bass red, then yellow, green and cyan, to blue for treble. Handy to spot kicks and hi-hats. Also switchable from the palette button on the waveform.', style: Theme.of(context).textTheme.bodySmall),
        ]),
        _section(context, 'Saving', [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Refresh the cover art on every save'),
            subtitle: const Text('Re-writes the embedded picture (JPEG/PNG detected from the data) and tells Windows Explorer the file changed, so the thumbnail shows instead of the player icon. Like pressing Save in Mp3tag.'),
            value: app.refreshCover,
            onChanged: app.setRefreshCover,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Write ID3v2.3 tags (MP3)'),
            subtitle: const Text('The version Windows Explorer and Mp3tag use by default. Turn off for ID3v2.4.'),
            value: app.id3v23,
            onChanged: app.setId3v23,
          ),
        ]),
        _section(context, 'Waveform lanes', [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Two word lanes'),
            subtitle: const Text('Words of overlapping lines go to separate lanes. Only changes how things are drawn, never the lyrics or the export.'),
            value: app.splitWordLanes,
            onChanged: app.setSplitWordLanes,
          ),
          if (app.singersEnabled)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('V1 and V2 in separate lanes'),
              subtitle: const Text('V2 lines and words get their own lanes, like background vocals. Display only.'),
              value: app.laneBySinger,
              onChanged: app.setLaneBySinger,
            ),
        ]),
        _section(context, 'Playback', [
          Text('Rewind / forward step: ${app.seekStepSec} s'),
          Slider(min: 1, max: 30, divisions: 29, value: app.seekStepSec.toDouble(), label: '${app.seekStepSec} s', onChanged: (v) => app.setSeekStep(v.round())),
        ]),
        _section(context, 'Maintenance', [
          Wrap(spacing: 8, runSpacing: 8, children: [
            ExButton(label: 'Clear waveform cache', icon: Symbols.cleaning_services_rounded, tonal: false, onPressed: app.clearWaveformCache),
            ExButton(label: 'Rescan library', icon: Symbols.refresh_rounded, tonal: false, onPressed: app.roots.isEmpty ? null : app.rescan),
            ExButton(label: 'Reset settings', icon: Symbols.history_rounded, tonal: false, onPressed: app.resetSettings),
          ]),
        ]),
        _section(context, 'About', [
          Text('Expressive Lyric Studio $appVersion'),
          Text('Flutter UI · Rust core (symphonia, lofty, cpal) · Google Sans (OFL)', style: Theme.of(context).textTheme.bodySmall),
        ]),
      ]),
    );
  }
}

Lyrics _sample() => Lyrics(lines: [
      LyricLine(startMs: 11882, text: 'Real spring, beauty', voice: 'v1', isBg: false, words: [
        LyricWord(startMs: 11882, endMs: 12202, text: 'Real '),
        LyricWord(startMs: 12202, endMs: 13208, text: 'spring, '),
        LyricWord(startMs: 13821, endMs: 14264, text: 'beauty '),
      ]),
      LyricLine(startMs: 14806, text: "It's crazy", voice: null, isBg: true, words: [
        LyricWord(startMs: 14806, endMs: 15074, text: "It's "),
        LyricWord(startMs: 15074, endMs: 15416, text: 'crazy '),
      ]),
    ], meta: []);

/// The export formatting options (shared by Settings > Formatting and the "Text view" dialog).
class StyleControls extends StatelessWidget {
  const StyleControls({super.key, required this.app, this.format = LrcFormat.enhanced});
  final AppState app;
  final LrcFormat format;

  void _set({WordTagStyle? tags, bool? voice, BgStyle? bg, TimePrecision? precision}) {
    final s = app.style;
    app.setStyle(LrcStyle(wordTags: tags ?? s.wordTags, includeVoice: voice ?? s.includeVoice, bgStyle: bg ?? s.bgStyle, precision: precision ?? s.precision));
  }

  Widget _group(BuildContext context, String title, Widget child, {String? hint}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 4),
          child,
          if (hint != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(hint, style: Theme.of(context).textTheme.bodySmall)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        if (format == LrcFormat.plain) {
          return Text('Plain text has no timing or tags.', style: Theme.of(context).textTheme.bodySmall);
        }
        final s = app.style;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (format == LrcFormat.enhanced)
            _group(
              context,
              'Word tags',
              ExButtonGroup<WordTagStyle>(
                items: const [(WordTagStyle.startOnly, 'Start only'), (WordTagStyle.startEnd, 'Start + end'), (WordTagStyle.startEndPaired, 'Start + end (paired)')],
                value: s.wordTags,
                onChanged: (v) => _set(tags: v),
                compact: false,
              ),
              hint: switch (s.wordTags) {
                WordTagStyle.startOnly => '<start>word  — the standard enhanced LRC.',
                WordTagStyle.startEnd => '<start>word <end>  — one tag where a word ends exactly when the next begins.',
                WordTagStyle.startEndPaired => '<start>word <end><start>word <end>  — always an end tag and a start tag between words.',
              },
            ),
          _group(context, 'Timestamp precision', ExButtonGroup<TimePrecision>(items: const [(TimePrecision.centiseconds, '[mm:ss.xx]'), (TimePrecision.milliseconds, '[mm:ss.xxx]')], value: s.precision, onChanged: (v) => _set(precision: v), compact: false)),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Write singer tags (v1:, v2: …)'), value: s.includeVoice, onChanged: (v) => _set(voice: v)),
          _group(context, 'Background vocals', ExButtonGroup<BgStyle>(items: const [(BgStyle.bracket, '[bg:…] line'), (BgStyle.parentheses, '(text) line'), (BgStyle.omit, 'Leave out')], value: s.bgStyle, onChanged: (v) => _set(bg: v), compact: false)),
        ]);
      },
    );
  }
}

class _Formatting extends StatelessWidget {
  const _Formatting({required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final preview = exportLrcText(lyrics: _sample(), format: LrcFormat.enhanced, style: app.style);
        return ListView(padding: const EdgeInsets.all(24), children: [
          Text('Applies to word-level (enhanced) export; line-level keeps singers, background lines and precision, plain text ignores all of it. Turning singers off (or background vocals to "Leave out") also hides their buttons and menu entries.', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 14),
          StyleControls(app: app),
          _section(context, 'Word end times (editing)', [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Edit word end times'),
              subtitle: const Text('Shows end handles on words, an End field in the selection bar, and lets you drag the right edge of a word.'),
              value: app.showWordEnds,
              onChanged: app.setShowWordEnds,
            ),
            if (app.showWordEnds)
              Wrap(spacing: 8, runSpacing: 8, children: [
                ExButton(label: 'Fill missing ends', icon: Symbols.straighten_rounded, tonal: false, onPressed: app.current == null ? null : app.fillWordEnds),
                ExButton(label: 'Clear all ends', icon: Symbols.clear_all_rounded, tonal: false, onPressed: app.current == null ? null : app.clearWordEnds),
              ]),
          ]),
          _section(context, 'Preview', [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(16)),
              child: SelectableText(preview.trimRight(), style: const TextStyle(fontFamily: 'Consolas', fontFamilyFallback: ['monospace'], fontSize: 13)),
            ),
          ]),
        ]);
      },
    );
  }
}

class _PlayerSettings extends StatelessWidget {
  const _PlayerSettings({required this.app});
  final AppState app;
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) => ListView(padding: const EdgeInsets.all(24), children: [
        _section(context, 'Background', [
          ExButtonGroup<String>(
            items: const [('blur', 'Blurred cover'), ('app', 'App colour'), ('cover', 'Cover colour'), ('gradient', 'Cover gradient')],
            value: app.playerBg,
            onChanged: app.setPlayerBg,
            compact: false,
          ),
          const SizedBox(height: 6),
          Text(switch (app.playerBg) {
            'app' => 'A flat background in the colour of the app theme.',
            'cover' => 'The main colour of the album art.',
            'gradient' => 'A gradient built from the colours of the album art.',
            _ => 'The album art, blurred and darkened.',
          }, style: Theme.of(context).textTheme.bodySmall),
        ]),
        _section(context, 'Lyrics', [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Blur lines that are not playing'),
            subtitle: const Text('Progressive blur: the further a line is from the current one, the blurrier. It fades out while you scroll and comes back when the view returns to the current line.'),
            value: app.playerBlur,
            onChanged: app.setPlayerBlur,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Letter-by-letter motion'),
            subtitle: const Text('Each letter rises and settles on its own as it is sung. Off: the whole word rises (classic).'),
            value: app.playerLetters,
            onChanged: app.setPlayerLetters,
          ),
        ]),
        _section(context, 'Background vocals', [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Keep background vocals'),
            subtitle: const Text('They appear when they are sung and stay on screen. Off: they disappear after they finish.'),
            value: app.playerKeepBg,
            onChanged: app.setPlayerKeepBg,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Always show background vocals'),
            subtitle: const Text('They are visible even before they are sung.'),
            value: app.playerAlwaysBg,
            onChanged: app.setPlayerAlwaysBg,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Show them while scrolling'),
            subtitle: const Text('Background vocals come out temporarily while you scroll the lyrics so you can click them.'),
            value: app.playerBgOnScroll,
            onChanged: app.setPlayerBgOnScroll,
          ),
        ]),
      ]),
    );
  }
}

class _Shortcuts extends StatelessWidget {
  const _Shortcuts({required this.app});
  final AppState app;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final rows = <(String, String)>[
      ('Space', 'Play / pause'),
      ('←  /  →', 'Back / forward ${app.seekStepSec} s'),
      ('Shift + ←  /  →', 'Back / forward 1 s'),
      ('T', 'Add timing: stamp the selected word or line at the playhead, then advance'),
      ('Y', 'Start the sentence only: stamp the line start at the playhead and keep its first word ready for the next T'),
      ('L', 'Loop on / off'),
      ('Home', 'Jump to the start'),
      ('Ctrl + Z', 'Undo'),
      ('Ctrl + Y  /  Ctrl + Shift + Z', 'Redo'),
      ('Ctrl + S', 'Export (current export settings)'),
      ('Delete', 'Delete the selection'),
      ('Esc', 'Deselect'),
      ('Click', 'Select a line or word'),
      ('Ctrl + click', 'Add / remove a line or word from the selection'),
      ('Shift + click', 'Select a range (from the last clicked item)'),
      ('Alt + drag', 'Pick up a copy of the selected lines (or words) and drop it elsewhere; the timing between their words is kept'),
      ('Drag on empty lane space', 'Rubber-band box: selects every line or word block it touches (Ctrl / Shift keeps the current selection)'),
      ('Drag on the waveform', 'Scroll the waveform'),
      ('Left-drag a block', 'Retime it (all selected items move together; right edge = word end, when enabled)'),
      ('Double-click a block', 'Rename it'),
      ('Right-click', 'Quick actions for a word, a line, a song or empty waveform'),
      ('Mouse wheel', 'Scroll the waveform'),
      ('Ctrl + wheel', 'Zoom the waveform'),
    ];
    return ListView(padding: const EdgeInsets.all(24), children: [
      Text('Shortcuts are inactive while you type in a text field.', style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 12),
      for (final r in rows)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 250,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(10)),
              child: Text(r.$1, style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
            const SizedBox(width: 16),
            Expanded(child: Padding(padding: const EdgeInsets.only(top: 6), child: Text(r.$2))),
          ]),
        ),
    ]);
  }
}

class _Changelog extends StatelessWidget {
  const _Changelog();
  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return ListView(padding: const EdgeInsets.all(24), children: [
      Text('Format: Keep a Changelog · Versioning: Semantic Versioning', style: tt.bodySmall),
      const SizedBox(height: 12),
      for (final e in kChangelog) ...[
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Text(e.version, style: tt.headlineMedium?.copyWith(color: cs.primary)),
          const SizedBox(width: 12),
          Text(e.date, style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
        ]),
        for (final sec in e.sections.entries) ...[
          Padding(padding: const EdgeInsets.only(top: 10, bottom: 4), child: Text(sec.key, style: tt.titleMedium)),
          for (final item in sec.value)
            Padding(
              padding: const EdgeInsets.only(left: 8, bottom: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('•  '), Expanded(child: Text(item.replaceAll('`', '')))]),
            ),
        ],
        const SizedBox(height: 22),
      ],
    ]);
  }
}
