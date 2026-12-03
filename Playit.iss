
#define MyAppName "Playit Media Player"
#define MyAppVersion "1.0.0"
#define MyAppExeName "playit.exe"

[Setup]
AppId={{A7B2D901-5F31-4C82-9D61-7A4B3E8F1026}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
DefaultDirName={localappdata}\Programs\Playit Media Player
DefaultGroupName={#MyAppName}
ArchitecturesAllowed=x64
ArchitecturesInstallIn64BitMode=x64
PrivilegesRequired=lowest
OutputDir=installer-output
OutputBaseFilename=Playit-Setup
Compression=lzma
SolidCompression=yes
WizardStyle=modern
UninstallDisplayIcon={app}\{#MyAppExeName}

[Files]
Source: "build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Tasks]
Name: "desktopicon"; Description: "Create a Desktop shortcut"; GroupDescription: "Additional icons:"

[Icons]
Name: "{autoprograms}\Playit Media Player"; Filename: "{app}\{#MyAppExeName}"
Name: "{autodesktop}\Playit Media Player"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "Launch Playit Media Player"; Flags: postinstall nowait skipifsilent
