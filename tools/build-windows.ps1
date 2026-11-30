# Builds the Windows release and zips it. Run from anywhere: .\tools\build-windows.ps1
$ErrorActionPreference = "Stop"
Set-Location (Split-Path $PSScriptRoot -Parent)
flutter build windows --release
$rel = "build\windows\x64\runner\Release"
New-Item -ItemType Directory -Force dist | Out-Null
$zip = "dist\LyricsEditor-windows.zip"
Compress-Archive -Path "$rel\*" -DestinationPath $zip -Force
Write-Host ""
Write-Host "EXE:  $((Resolve-Path "$rel\lyrics_editor.exe").Path)"
Write-Host "ZIP:  $((Resolve-Path $zip).Path)  (copy this whole zip to another PC, unzip, run lyrics_editor.exe)"
