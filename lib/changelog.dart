/// In-app changelog (Keep a Changelog style). Keep in sync with CHANGELOG.md. Newest first.
const appVersion = '0.4.2';

class ChangelogEntry {
  const ChangelogEntry(this.version, this.date, this.sections);
  final String version;
  final String date;
  final Map<String, List<String>> sections;
}

const List<ChangelogEntry> kChangelog = [
  ChangelogEntry('0.4.2', '2026-12-09', {
    'Added': [
      'OLED look: a pure black theme (Settings > General > Appearance).',
      'Setting "Detailed waveform when zoomed in": turn it off to go back to bars only.',
      'Importing lyrics now understands a pasted LRC: timestamps, word timings, `[bg:]` lines and singer tags are kept instead of being treated as plain text.',
    ],
    'Changed': [
      'The waveform now fades gradually from bars into the waveform line as you zoom in, instead of switching at one zoom level.',
      'The waveform is drawn once and reused while playing; only the playhead, blocks and the dimmed unplayed part are redrawn.',
      'A background vocal bar now ends when its last word ends, so a few scattered background lines no longer look like a continuous background vocal.',
    ],
    'Fixed': [
      'Playback stuttering ("entrecortado") at the zoom level where the detailed waveform starts: reading the samples no longer blocks the audio thread.',
      'Alt+drag now picks up a copy of the selected lines (or words) and drags it around, keeping the timing between their words, instead of repeating the selection.',
      'Singer tags written as the first timed word (`<02:03.420>v1: <02:03.420>When …`) or in variants such as `V2:`, `[v1]`, `(v2)` or `v1 :` are removed from the words and applied as the line singer (v1 / v2).',
    ],
  }),
  ChangelogEntry('0.4.1', '2026-12-09', {
    'Changed': [
      'RGB waveform reworked to follow Rekordbox: the sound is split into bass, mid and treble and mixed as red, green and blue, so kicks and bass are clearly red, vocals and synths green, hi-hats blue, and mixes pink or white. The waveform data is recalculated once per song.',
      'The zoomed-in waveform line gets thicker or thinner with the zoom level.',
    ],
    'Removed': [
      'The sample dots drawn when zoomed in as far as possible.',
    ],
    'Fixed': [
      'The zoomed-in waveform no longer looks broken: bars always touch their neighbours, and the sample-accurate line is used from a few samples per pixel instead of dashed bars.',
    ],
  }),
  ChangelogEntry('0.4.0', '2026-12-09', {
    'Added': [
      'Alt+drag repeats the selected lines or words back-to-back up to where you drag (handy for loops that repeat the same phrase).',
      'Background vocals are edited like main lines: their own line lane and word lane on the waveform, drag, rename, enable word timing, split and merge, loop.',
      'Syllables: "Join with next word" removes the space between two words, and "Split word…" cuts a word at a letter and a moment. Glued parts are linked on the waveform and exported without a space (`tur<04:00.708>moil;`) in every word-tag style.',
      'The waveform becomes a real line when zoomed in (sample-accurate, up to 96000 px/s) and an outline in between, instead of coarse vertical bars.',
      'RGB waveform (Rekordbox style): colour by frequency, bass red to treble blue. Toggle with the palette button or in Settings > General.',
      'Resizable layout: drag the divider between the waveform and the lyrics (the size is remembered).',
      'Suggestions while typing: a phrase from the same song that starts the same shows as grey text; press Tab to complete it.',
      'Quick animations when deleting a line or word, when switching between Library and Editor, and when lines appear.',
      'Cover art refresh on every save (Settings > General > Saving): the embedded picture is re-written with a detected MIME type, ID3v2.3 is written by default, and Explorer is notified so the thumbnail shows instead of the player icon.',
      'Portable release: the build script makes a versioned zip that bundles the Visual C++ runtime DLLs, a portable mode (settings in `user_data` next to the exe) and an Install-Prerequisites fallback.',
    ],
    'Changed': [
      'Maximum waveform zoom raised from 8000 to 96000 px/s.',
      '`tools/build-windows.ps1` now produces `dist/LyricsEditor-<version>-windows-x64.zip`.',
    ],
    'Fixed': [
      'Background lines without word timing can be selected, dragged and renamed on the waveform.',
    ],
  }),
  ChangelogEntry('0.3.0', '2026-11-29', {
    'Added': [
      'BPM grid: type the song BPM (or tap it), beats per bar and the offset of the first beat. The grid is drawn on the waveform and adapts to the zoom: bars and beats are brighter, and eighths, sixteenths and 32nds appear as you zoom in.',
      'Snap to grid and snap to transient (detected onsets), next to snap to playhead. Without a BPM the editor works exactly as before.',
      'Multi-selection: Ctrl+click adds or removes a line or word, Shift+click selects a range. Singer, background vocal, word timing, nudge, delete and drag apply to the whole selection.',
      'Text view: a live plain-text view of the lyrics with the formatting options (word tags, precision, singer tags, background style) at the top, and a Copy button.',
      'Setting "Sort lines by time automatically".',
    ],
    'Changed': [
      'Speed menu: a draggable slider only (no arrow buttons) with the presets below it; double-click the slider to go back to 1×.',
      'The rewind and forward buttons now use a matching pair of icons.',
      '"Sort by time" sits next to "Add line" and "Text view" (and disappears when automatic sorting is on); "Import text" moved into the "More" menu.',
      'Singer (v1/v2), background vocal and word-end controls are hidden everywhere when they are turned off in Settings > Formatting.',
    ],
    'Removed': [
      'Android support: code, permissions and APK build script. The project targets Windows only.',
      'The fixed 50, 100 and 250 ms snap grid options (replaced by the BPM grid).',
    ],
    'Fixed': [
      '"Enable word timing" no longer removes the singer tag (v1/v2) or the background flag of the line.',
      'Text boxes in the selection bar and in the lyrics list can be edited directly again (the keyboard shortcut handler was taking their focus).',
    ],
  }),
  ChangelogEntry('0.2.0', '2026-11-29', {
    'Added': [
      'Background vocals: `[bg:…]` lines are read and written, shown in their own lane under the words, with a "Add background vocal below…" action.',
      'Singer tags (`v1:`, `v2:`, also `F:`/`M:`/`D:`): colour-coded on the waveform, quick set/remove from the context menu and the selection bar.',
      'Word end times: parsed, exported and editable (End field, drag the right edge of a word, "End = playhead", fill/clear all).',
      'Export formatting options: word tags (start only / start+end / start+end paired), 10 ms or 1 ms precision, singer tags on/off, background style (bracket / parentheses / omit), with live preview. The default matches the `v1:` / `[bg:…]` Apple-style format.',
      'Settings: General, Formatting, Keyboard shortcuts (Windows) and Changelog. Settings are saved between sessions.',
      'New shortcuts: ←/→ seek (configurable step, default 5 s), Ctrl+S export, L loop, Esc deselect, Home.',
      'Unsaved-changes dot next to the song title; "Clear waveform cache".',
      'Touch: pinch to zoom the waveform, larger touch targets, Android back button returns to the library.',
    ],
    'Changed': [
      'Windows and Android now behave separately: long-press opens menus only with a finger/stylus (never with a held mouse button), right-click only with a mouse, keyboard shortcuts only on desktop.',
      'Rewind/forward buttons use the configurable seek step.',
    ],
    'Fixed': [
      'The text-field context menu (Paste / Select all) now closes when you click elsewhere.',
      '`update.ps1` no longer deletes the generated Rust bindings.',
    ],
  }),
  ChangelogEntry('0.1.1', '2026-11-28', {
    'Added': [
      'Waveform-first editor: drag lines and words, double-click to rename, right-click quick actions, selection bar with exact time and nudges.',
      'Undo / redo (Ctrl+Z, Ctrl+Y), word timing for the whole song, drag & drop import, library search.',
      'Metadata dialog, Export split button with settings, Google Sans font.',
    ],
    'Changed': [
      'Library is its own tab instead of a sidebar; export moved into a submenu; cleaner blue colour palette.',
    ],
    'Fixed': [
      'The page no longer scrolls while the pointer is over the waveform (wheel scrolls/zooms the waveform).',
    ],
  }),
  ChangelogEntry('0.1.0', '2026-11-28', {
    'Added': [
      'First release: Rust core (LRC and enhanced-LRC parsing/export, tag embedding for MP3/FLAC/M4A/OGG/Opus, library scan, cached waveform peaks, pitch-preserving playback 0.25×–1.50×).',
      'Flutter UI with Material 3 Expressive styling for Windows and Android.',
    ],
  }),
];
