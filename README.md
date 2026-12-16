# Expressive Lyric Studio

Expressive Lyric Studio is a Windows desktop app for creating, editing, and playing back synchronized song lyrics. Import audio and lyrics, refine line and word timings against the waveform, and export timed lyrics with your preferred formatting.

## Download

**[Download the latest version from GitHub Releases](https://github.com/marti88oll/Expressive-Lyrics/releases/latest)**

For version 1.0.0, visit the [1.0.0 release](https://github.com/marti88oll/Expressive-Lyrics/releases/tag/v1.0.0). Available Windows packages may include:

- **Installer** (`ExpressiveLyricStudio-<version>-setup.exe`): installs the app for your Windows user.
- **Portable ZIP** (`LyricsEditor-<version>-windows-x64.zip`): extract the archive and run `ExpressiveLyricStudio.exe`. Keep the extracted files together.

The portable package stores settings and waveform cache in its `user_data` folder. Keep that folder when moving the app if you want to preserve them. If Windows reports a missing runtime DLL, run `Install-Prerequisites.cmd` from the extracted folder.

## Features

- Organize songs in a library by song, album, and imported folders, with cover art.
- Edit lyrics alongside an interactive audio waveform; create and adjust line and word timings.
- Use BPM and transient snapping, multi-selection, undo and redo, and keyboard shortcuts.
- Handle singers, background vocals, syllables, and instrumental gaps.
- Preview synchronized lyrics in the animated player, with playback speed and looping controls.
- Import and export LRC and enhanced LRC, with configurable timing precision and formatting.
- Embed lyrics and metadata in supported audio files, including MP3, FLAC, M4A, OGG, and Opus.

## Getting started

1. Download the installer or portable ZIP from [GitHub Releases](https://github.com/marti88oll/Expressive-Lyrics/releases/latest).
2. Install the app, or extract the ZIP and open `ExpressiveLyricStudio.exe`.
3. Import a song or lyrics file into the library, then open it in the editor to add or refine timings.
4. Preview the result in the Player and export the lyrics when ready.

## Build from source

This project uses Flutter and Rust and targets Windows desktop. Install the Flutter SDK, Rust toolchain, and Windows desktop build prerequisites, then from this directory run:

```powershell
flutter pub get
flutter run -d windows
```

## Version history

See the [changelog](CHANGELOG.md) for release notes.

## License

See [LICENSE](LICENSE).
