# Installs the Microsoft Visual C++ Redistributable (x64) if the app does not start on this PC.
# Normally NOT needed: the portable zip already contains the runtime DLLs next to lyrics_editor.exe.
$ErrorActionPreference = "Stop"
$url = "https://aka.ms/vs/17/release/vc_redist.x64.exe"
$exe = Join-Path $env:TEMP "vc_redist.x64.exe"
Write-Host "Downloading $url ..."
Invoke-WebRequest -Uri $url -OutFile $exe
Write-Host "Installing (needs administrator rights) ..."
$p = Start-Process -FilePath $exe -ArgumentList "/install", "/quiet", "/norestart" -Verb RunAs -Wait -PassThru
if ($p.ExitCode -eq 0 -or $p.ExitCode -eq 3010) { Write-Host "Done. You can run lyrics_editor.exe now." } else { Write-Host "Installer exit code: $($p.ExitCode)" }
