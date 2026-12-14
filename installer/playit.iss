#define MyAppName "Playit"
#define MyAppExeName "playit.exe"
#ifndef MyAppVersion
  #define MyAppVersion "0.1.0"
#endif

[Setup]
AppId={{D42F0A8B-5F7D-4A63-8D6C-0A4F7E91B2C3}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher=Playit
DefaultDirName={localappdata}\Programs\Playit Media Player
DefaultGroupName=Playit
DisableProgramGroupPage=yes
OutputDir=..\installer-output
OutputBaseFilename=Playit-Setup
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
ArchitecturesInstallIn64BitMode=x64
PrivilegesRequired=lowest
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes
RestartApplications=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Additional shortcuts:"; Flags: unchecked

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Playit"; Filename: "{app}\{#MyAppExeName}"
Name: "{autodesktop}\Playit"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "Launch Playit"; Flags: postinstall nowait skipifsilent
