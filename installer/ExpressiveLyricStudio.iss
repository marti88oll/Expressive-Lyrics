; Inno Setup script for Expressive Lyric Studio. Built by tools\build-windows.ps1 (needs Inno Setup 6).
#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif
#ifndef ExeName
  #define ExeName "ExpressiveLyricStudio.exe"
#endif
#ifndef SourceDir
  #define SourceDir "..\dist\_installer_stage"
#endif
#ifndef OutputDir
  #define OutputDir "..\dist"
#endif
#define AppName "Expressive Lyric Studio"

[Setup]
AppId={{B5E0C6E4-6F0D-4C57-9E49-3D2C6A1F7E10}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher=Expressive Lyric Studio
; per-user install by default (no administrator needed); the folder can be changed on the "Select Destination" page
DefaultDirName={localappdata}\Programs\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
DisableDirPage=no
UsePreviousAppDir=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
WizardStyle=modern
SetupIconFile=..\branding\app_icon.ico
UninstallDisplayIcon={app}\{#ExeName}
OutputDir={#OutputDir}
OutputBaseFilename=ExpressiveLyricStudio-{#AppVersion}-setup
Compression=lzma2
SolidCompression=yes
CloseApplications=yes
RestartApplications=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "spanish"; MessagesFile: "compiler:Languages\Spanish.isl"

[Tasks]
; ticked by default
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
; the app, its DLLs and the bundled Visual C++ runtime (so no extra dependency has to be installed)
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#ExeName}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#ExeName}"; Tasks: desktopicon

[Run]
; "Finish" closes the installer and starts the program
Filename: "{app}\{#ExeName}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent
