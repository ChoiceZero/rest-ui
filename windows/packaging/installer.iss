; Inno Setup script for the Windows installer.
; Built by CI:  iscc /DAppVersion=1.2.3 /DSourceDir=<release dir> /DOutputDir=<dir> installer.iss

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef SourceDir
  #define SourceDir "..\..\build\windows\x64\runner\Release"
#endif
#ifndef OutputDir
  #define OutputDir "..\..\build\installer"
#endif

[Setup]
AppId={{6C1F3E0B-5A43-4E2B-9C1D-7E4F2B8A9D10}
AppName=Rest UI
AppVersion={#AppVersion}
AppPublisher=Rest UI
AppPublisherURL=https://github.com/ChoiceZero/rest-ui
DefaultDirName={autopf}\Rest UI
DefaultGroupName=Rest UI
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir={#OutputDir}
OutputBaseFilename=rest-ui-{#AppVersion}-windows-x64-setup
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\rest_ui.exe
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Rest UI"; Filename: "{app}\rest_ui.exe"
Name: "{autodesktop}\Rest UI"; Filename: "{app}\rest_ui.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\rest_ui.exe"; Description: "{cm:LaunchProgram,Rest UI}"; Flags: nowait postinstall skipifsilent
