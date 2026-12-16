<<<<<<< HEAD
# Builds the Windows release and makes a PORTABLE zip with everything needed to run on another PC.
=======
# Builds Expressive Lyric Studio for Windows and produces:
#   dist\ExpressiveLyricStudio-<version>-setup.exe                 (installer, needs Inno Setup 6)
#   dist\ExpressiveLyricStudio-<version>-windows-x64-portable.zip  (portable)
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
# Run from anywhere:  .\tools\build-windows.ps1
$ErrorActionPreference = "Stop"
Set-Location (Split-Path $PSScriptRoot -Parent)

flutter build windows --release
<<<<<<< HEAD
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
=======

# exe name = BINARY_NAME in windows\CMakeLists.txt
$bin = "lyrics_editor"
$m = [regex]::Match((Get-Content windows\CMakeLists.txt -Raw), 'set\(BINARY_NAME "([^"]+)"\)')
if ($m.Success) { $bin = $m.Groups[1].Value }
$exe = "$bin.exe"
$rel = "build\windows\x64\runner\Release"
if (-not (Test-Path "$rel\$exe")) { throw "Build failed: $rel\$exe not found" }

$ver = (Select-String -Path pubspec.yaml -Pattern '^version:\s*([0-9]+\.[0-9]+\.[0-9]+)').Matches[0].Groups[1].Value
New-Item -ItemType Directory -Force dist | Out-Null

function New-Stage($path) {
    Remove-Item $path -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force $path | Out-Null
    Copy-Item "$rel\*" $path -Recurse -Force
    # Visual C++ runtime next to the exe (app-local), so nothing else has to be installed
    $sys = Join-Path $env:WINDIR "System32"
    foreach ($d in "msvcp140.dll", "msvcp140_1.dll", "msvcp140_2.dll", "vcruntime140.dll", "vcruntime140_1.dll", "concrt140.dll") {
        if (Test-Path "$sys\$d") { Copy-Item "$sys\$d" $path -Force } else { Write-Warning "$d not found in System32 (skipped)" }
    }
    Copy-Item CHANGELOG.md $path -Force
    Copy-Item assets\fonts\OFL.txt "$path\OFL-GoogleSans.txt" -Force
}

# ---- portable zip
$pname = "ExpressiveLyricStudio-$ver-windows-x64-portable"
$pstage = "dist\$pname"
New-Stage $pstage
Set-Content "$pstage\portable.txt" "Portable mode: settings and the waveform cache are stored in the user_data folder next to the exe.`r`nDelete this file to use %APPDATA% instead."
Copy-Item "$PSScriptRoot\Install-Prerequisites.ps1", "$PSScriptRoot\Install-Prerequisites.cmd", "$PSScriptRoot\README-portable.txt" $pstage -Force
$zip = "dist\$pname.zip"
Remove-Item $zip -Force -ErrorAction SilentlyContinue
Compress-Archive -Path "$pstage\*" -DestinationPath $zip -Force
Write-Host "Portable zip: $((Resolve-Path $zip).Path)"

# ---- installer (Inno Setup)
function Find-Iscc {
    foreach ($p in @("$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe", "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe", "$env:ProgramFiles\Inno Setup 6\ISCC.exe")) {
        if (Test-Path $p) { return $p }
    }
    $c = Get-Command iscc -ErrorAction SilentlyContinue
    if ($c) { return $c.Source }
    return $null
}
$iscc = Find-Iscc
if (-not $iscc -and (Get-Command winget -ErrorAction SilentlyContinue)) {
    Write-Host "Installing Inno Setup with winget ..."
    winget install --id JRSoftware.InnoSetup -e --silent --accept-package-agreements --accept-source-agreements | Out-Null
    $iscc = Find-Iscc
}
if ($iscc) {
    $istage = "dist\_installer_stage"
    New-Stage $istage   # no portable.txt: the installed app keeps its settings in %APPDATA%
    & $iscc "/DAppVersion=$ver" "/DExeName=$exe" "/DSourceDir=$((Resolve-Path $istage).Path)" "/DOutputDir=$((Resolve-Path dist).Path)" "installer\ExpressiveLyricStudio.iss"
    if ($LASTEXITCODE -ne 0) { throw "Inno Setup failed" }
    Remove-Item $istage -Recurse -Force
    Write-Host "Installer:    $((Resolve-Path "dist\ExpressiveLyricStudio-$ver-setup.exe").Path)"
} else {
    Write-Warning "Inno Setup 6 not found, installer skipped. Install it (winget install JRSoftware.InnoSetup) and run this script again."
}
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
