; Inno Setup script for the Windows installer. Built by
; .github/workflows/release-windows.yml; AppVersion comes from the tag.
#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif

[Setup]
AppId={{6B1E9C2A-4F7D-4E5B-9A31-0C8D2F7E5A10}
AppName=Halia
AppVersion={#AppVersion}
AppPublisher=Adrian
AppPublisherURL=https://github.com/adrian-cytrix/halia
DefaultDirName={localappdata}\Programs\Halia
DefaultGroupName=Halia
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
OutputDir=..
OutputBaseFilename=Halia-{#AppVersion}-setup
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\halia.exe
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Shortcuts:"

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Halia"; Filename: "{app}\halia.exe"
Name: "{autodesktop}\Halia"; Filename: "{app}\halia.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\halia.exe"; Description: "Open Halia"; Flags: nowait postinstall skipifsilent
