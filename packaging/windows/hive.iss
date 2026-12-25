#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif
#ifndef AppTag
  #define AppTag "v1.0"
#endif
#ifndef AppArch
  #define AppArch "amd64"
#endif
#ifndef SourceDir
  #define SourceDir "..\..\dist"
#endif

[Setup]
AppName=Hive Launcher
AppVersion={#AppVersion}
AppPublisher=ARC
AppPublisherURL=https://github.com/arcn-labs/Hive_Launcher
DefaultDirName={autopf}\Hive
DefaultGroupName=Hive Launcher
OutputDir=..\..\
OutputBaseFilename=hive-{#AppTag}-windows-{#AppArch}-setup
SetupIconFile=..\..\assets\brand\hive-logo.ico
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=lowest

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Hive"; Filename: "{app}\hive.exe"
Name: "{autodesktop}\Hive"; Filename: "{app}\hive.exe"; Tasks: desktopicon

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Additional shortcuts:"

[Run]
Filename: "{app}\hive.exe"; Description: "Launch Hive Launcher"; Flags: nowait postinstall skipifsilent
