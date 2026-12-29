/// In-app changelog (Keep a Changelog style). Keep in sync with CHANGELOG.md. Newest first.
const appVersion = '1.2.0';

class ChangelogEntry {
  const ChangelogEntry(this.version, this.date, this.sections);
  final String version;
  final String date;
  final Map<String, List<String>> sections;
}

const List<ChangelogEntry> kChangelog = [
  ChangelogEntry('1.2.0', '2026-12-29', {
    'Added': [
      'Player: letter-by-letter motion. The color sweep is the same as before; each letter rises and settles on its own, with a soft attack and a long release. Switch it off in Settings > Player to get the classic per-word motion.',
      'Player: when the song moves on, the lines nearest to the current one glide first and the rest follow like a wave (spring cascade). Seeking to another line moves everything together.',
      'Text view: edit anything, including header lines such as [by:...] (delete or change them). Optional color coding (stamps, word tags, singers, background vocals, header) with an on/off button.',
      'Text view and lyrics list: smooth scrolling with momentum; the faster you spin the wheel, the further it travels, and it glides to a stop.',
      'Editor: \"Start line\" (Y) starts a sentence at the playhead without timing any word yet; its first word stays ready for the next stamp (T).',
      'Library: new Singles tab (songs without an album, or alone in theirs).',
      'Window: no OS title bar. Minimize / maximize / close sit on the far right of the top bar, the empty space of the bar drags the window, double-click maximizes, and the window cannot be made smaller than the layout needs.',
      'New loading animation, animated tab switching, and press / hover animations on buttons (shapes morph, spring scale).',
      'Speed menu: new \"Preserve pitch\" switch (saved). On keeps the pitch while the speed changes; off lets the pitch follow the speed.',
      'Context menus: important actions are color-coded (delete in red, playback and timing in the accent color, singers, background vocals and removing word timing in their own colors); the rest stay gray.',
    ],
    'Changed': [
      'Edit metadata now only changes the .lrc header ([ti:] [ar:] [al:] [aa:]) and the lyrics text embedded in the file. The audio file\'s own tags are never rewritten.',
      'Library: the Albums tab only shows albums with two or more songs; album songs are ordered by disc and track number.',
      'Context menus have rounder corners and open with a smoother animation.',
      'Icons use weight 500 (Material Symbols Rounded).',
      'Tabs stay loaded and switch instantly (with a very short fade); their state is kept.',
      'Waveform: resizing it is smooth and it cannot be made smaller than 220 px. Dragging blocks, timings or the selection box only repaints the waveform; the rest of the editor updates once on release.',
      'The speed slider no longer stalls the app or the audio: the audio engine reads the speed without waiting for a lock.',
      'Lyrics list: rows no longer animate in while scrolling and only repaint when the current line changes, so scrolling and dragging the waveform stay smooth. The text view refreshes in the background while blocks are dragged.',
    ],
    'Removed': [
      '\"Also write edited metadata\" in the export settings (see Edit metadata above).',
    ],
  }),
  ChangelogEntry('1.1.0', '2026-12-19', {
    'Added': [
      'Editor: the right side of the lyrics module now shows the lyrics as text (what the .lrc looks like in a text editor). It follows every change and you can edit it there: the app view updates as you type (Word-level view; Line and Plain are read-only).',
      'Lyrics menu: \"Import LRC file…\" and \"Copy formatted vocals\".',
      'Editor: drag on empty space inside the lanes to draw a selection box (Ctrl / Shift keeps the current selection). Dragging the waveform area still scrolls it.',
      'Settings: groups are rounded cards with icons, and the tabs are pills with icons.',
    ],
    'Changed': [
      'All icons are now Google Material Symbols (Rounded), drawn with a heavier weight (play, pause and seek icons filled) so they read well on 4K screens.',
      'Lyrics list: the text box grows with the text, and right-clicking anywhere on a row (also over the text) opens the full menu, with Cut / Copy / Paste / Select all at the top.',
      'Importing lyrics: words whose end is exactly the next word\'s start are detected as contiguous, so \"Start + end\" writes a single tag between them.',
      'Player: lines that were already sung are darker than the lines that have not started yet.',
    ],
    'Fixed': [
      'Importing pasted lyrics that only have word tags (<mm:ss.xx>) or odd spacing no longer keeps the tags as part of the text.',
    ],
  }),
  ChangelogEntry('1.0.0', '2026-12-13', {
    'Added': [
      'First stable release, now called Expressive Lyric Studio, with a new logo.',
      'Windows installer (per-user, in AppData\\Local\\Programs by default, folder can be changed, desktop shortcut ticked by default, starts the app when you click Finish) and a portable zip. Both bundle the Visual C++ runtime.',
      'Library views: All songs (list with cover art), Albums (grid, with an album page) and Folders (grid you navigate like a file browser, starting from the folders you imported). Cover thumbnails are cached.',
      'Editor: selecting a line dims the lines that overlap it and only lets you select the words of the selected line; select the other line to switch.',
      'Editor: optional two word lanes, and optional separate lanes for V1 and V2 (like background vocals). Display only, they never change the output.',
    ],
    'Changed': [
      'Player: one-letter words (like "I") lift and glow like any other word; only the sweep is replaced by a fade-in.',
      'The lyrics list in the Editor uses at most three quarters of the width.',
      'The menu entries "Join with next word" and "Separate from next word" have shorter names.',
    ],
    'Fixed': [
      'Background vocals attached to an instrumental (empty) line now appear in the Player during that instrumental gap.',
    ],
  }),
  ChangelogEntry('0.5.1', '2026-12-09', {
    'Added': [
      'Settings > Player (between Formatting and Shortcuts) with the player options.',
      'Player backdrop options: blurred cover (as before), flat app colour, flat cover colour, or a gradient of the cover colours.',
      'Progressive blur on lines that are not playing: the further from the current line, the blurrier. It fades out while you scroll and returns when the view goes back to the current line (toggle).',
      'Background vocals options: keep them on screen after they are sung (toggle), always show them even before they are sung (toggle), and show them while scrolling so you can click them (toggle).',
      'V2 lines are aligned to the right, together with their background vocals; the three dots stay on the side of the line above them.',
      'Lines that overlap in time (for example V1 and V2 singing together) stay selected together until each one really ends.',
      'Background vocals that are sung during an instrumental gap now appear in that gap, under the three dots.',
    ],
    'Changed': [
      'The word lift is smaller and slower; only very short words react quickly, and one word can come down while the next goes up.',
      'The last word of a line without an end time now lasts until the next line starts, and the long-word glow takes that duration into account.',
      'The three dots cycle more slowly.',
      'A one-letter word (like "I") only fades to white, with no sweep or lift.',
      'Scrolling the lyrics stops when the first line is three quarters of a screen down or the last line is a quarter from the top.',
      'The player controls sit right under the cover, forming one group.',
    ],
  }),
  ChangelogEntry('0.5.0', '2026-12-09', {
    'Added': [
      'Player tab (next to Library and Editor): plays the song you are working on with a preview of its lyrics, album art on a blurred backdrop, a seek bar, the file format chip (for example FLAC · 16-bit · 44.1 kHz) and the controls Play/Pause, Loop song, Back and Forward (5 s by default).',
      'Animated lyrics: every line moves on a spring when the next one comes in. Line-synced lines turn white all at once; word-synced lines get a white sweep from the start of each word to its end (or to the start of the next word), and the sung word lifts a couple of pixels.',
      'Long words (about a second or more) get a soft glow that grows while the word is sung and fades out using the time that is left. Glued syllables are treated as one word.',
      'Background vocals drop out of their main line with a fade-in, are smaller and have the same animations as main lines.',
      'During instrumental gaps (empty lines or gaps of 4 s or more) three dots drop out of the previous line, bounce one after another and light up with the gap, then disappear when the next line starts.',
      'Click a word or a line to play from there; the mouse wheel scrolls the lyrics and they glide back to the current line afterwards.',
      'Buttons, seek bar, album art, titles and tab changes all animate.',
      'Loop song button (loops the whole song without gaps).',
    ],
    'Changed': [
      'The T (stamp) and Delete shortcuts only act in the Editor tab.',
    ],
  }),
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
