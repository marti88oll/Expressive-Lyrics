<<<<<<< HEAD
Lyrics Editor - portable release
================================

1. Unzip this folder anywhere (a USB stick works too).
2. Double-click lyrics_editor.exe.
=======
Expressive Lyric Studio - portable release
==========================================

1. Unzip this folder anywhere (a USB stick works too).
2. Double-click ExpressiveLyricStudio.exe.
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)

Everything the app needs is in this folder: the Flutter and Rust DLLs, the data folder and the
Visual C++ runtime (msvcp140.dll, vcruntime140.dll, ...). Keep all files together.

Settings and the waveform cache are stored in the "user_data" folder next to the exe because of the
"portable.txt" file. Copy the whole folder to move your settings. Delete portable.txt to store them in
%APPDATA% instead.

If Windows says a DLL is missing (very old or stripped-down Windows), run Install-Prerequisites.cmd once.
If SmartScreen warns about an unknown publisher: More info > Run anyway (the exe is not code-signed).

<<<<<<< HEAD
=======
Prefer an installer? Use ExpressiveLyricStudio-<version>-setup.exe from the same release.
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
Changelog: CHANGELOG.md. Font: Google Sans (SIL Open Font License, see OFL-GoogleSans.txt).
