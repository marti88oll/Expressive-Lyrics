# Builds the Windows release and makes a PORTABLE zip with everything needed to run on another PC.
# Run from anywhere:  .\tools\build-windows.ps1
$ErrorActionPreference = "Stop"
Set-Location (Split-Path $PSScriptRoot -Parent)

flutter build windows --release
$rel = "build\windows\x64\runner\Release"
if (-not (Test-Path "$rel\lyrics_editor.exe")) { throw "Build failed: $rel\lyrics_editor.exe not found" }

$ver = (Select-String -Path pubspec.yaml -Pattern '^version:\s*([0-9]+\.[0-9]+\.[0-9]+)').Matches[0].Groups[1].Value
$name = "LyricsEditor-$ver-windows-x64"
$stage = "dist\$name"
Remove-Item $stage -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force $stage | Out-Null
Copy-Item "$rel\*" $stage -Recurse -Force

# 1) Bundle the Visual C++ runtime next to the exe (app-local deployment): no installer needed on other PCs.
$sys = Join-Path $env:WINDIR "System32"
foreach ($d in "msvcp140.dll", "msvcp140_1.dll", "msvcp140_2.dll", "vcruntime140.dll", "vcruntime140_1.dll", "concrt140.dll") {
    if (Test-Path "$sys\$d") { Copy-Item "$sys\$d" $stage -Force } else { Write-Warning "$d not found in System32 (skipped)" }
}

# 2) Portable mode: while portable.txt sits next to the exe, settings and caches go to .\user_data
Set-Content "$stage\portable.txt" "Portable mode: settings and the waveform cache are stored in the user_data folder next to the exe.`r`nDelete this file to use %APPDATA% instead."

# 3) Fallback installer for the runtime + docs
Copy-Item "$PSScriptRoot\Install-Prerequisites.ps1", "$PSScriptRoot\Install-Prerequisites.cmd", "$PSScriptRoot\README-portable.txt" $stage -Force
Copy-Item CHANGELOG.md $stage -Force
Copy-Item assets\fonts\OFL.txt "$stage\OFL-GoogleSans.txt" -Force

$zip = "dist\$name.zip"
Remove-Item $zip -Force -ErrorAction SilentlyContinue
Compress-Archive -Path "$stage\*" -DestinationPath $zip -Force
Write-Host ""
Write-Host "Portable folder: $((Resolve-Path $stage).Path)"
Write-Host "Portable zip:    $((Resolve-Path $zip).Path)"
Write-Host "Unzip anywhere (USB stick, another PC) and run lyrics_editor.exe"
