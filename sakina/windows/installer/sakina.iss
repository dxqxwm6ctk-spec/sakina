; Sakina for Windows: per-user installer (no administrator prompt).
; Built by .github/workflows/windows.yml: iscc /DAppVersion=1.0.4 /DSourceDir=<Release folder> sakina.iss

#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif
#ifndef SourceDir
  #define SourceDir "..\..\build\windows\x64\runner\Release"
#endif

[Setup]
AppId={{6B0E2C1A-5D3F-4E8B-9A7C-2F1D3E4B5A60}
AppName=Sakina
AppVerName=Sakina {#AppVersion}
AppVersion={#AppVersion}
AppPublisher=Sakina
AppPublisherURL=https://apps.apple.com/app/id6839736048
VersionInfoVersion={#AppVersion}
DefaultDirName={autopf}\Sakina
DefaultGroupName=Sakina
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..\..\build\installer
OutputBaseFilename=Sakina-Setup-{#AppVersion}
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\sakina.exe
UninstallDisplayName=Sakina
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes

[Languages]
Name: "arabic"; MessagesFile: "compiler:Languages\Arabic.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Sakina"; Filename: "{app}\sakina.exe"
Name: "{autodesktop}\Sakina"; Filename: "{app}\sakina.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\sakina.exe"; Description: "{cm:LaunchProgram,Sakina}"; Flags: nowait postinstall skipifsilent
