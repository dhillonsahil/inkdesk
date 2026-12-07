#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif

[Setup]
AppId={{8D6B4F37-7E5A-4E2F-A11C-9C65B400F9E1}
AppName=InkDesk
AppVersion={#AppVersion}
AppPublisher=InkDesk
DefaultDirName={autopf}\InkDesk
DefaultGroupName=InkDesk
UninstallDisplayIcon={app}\inkdesk.exe
Compression=lzma2
SolidCompression=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
WizardStyle=modern
OutputDir=..\..\dist
OutputBaseFilename=InkDesk-{#AppVersion}-windows-x64-setup
SetupIconFile=..\..\windows\runner\resources\app_icon.ico
LicenseFile=..\..\LICENSE

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\InkDesk"; Filename: "{app}\inkdesk.exe"
Name: "{autodesktop}\InkDesk"; Filename: "{app}\inkdesk.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\inkdesk.exe"; Description: "{cm:LaunchProgram,InkDesk}"; Flags: nowait postinstall skipifsilent
