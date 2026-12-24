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
AppName=Nectar
AppVersion={#AppVersion}
AppPublisher=ARC
AppPublisherURL=https://github.com/itsARCn/Nectar
DefaultDirName={autopf}\Nectar
DefaultGroupName=Nectar
OutputDir=..\..\
OutputBaseFilename=nectar-{#AppTag}-windows-{#AppArch}-setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=lowest

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Nectar"; Filename: "{app}\nectar.exe"
Name: "{autodesktop}\Nectar"; Filename: "{app}\nectar.exe"; Tasks: desktopicon

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Additional shortcuts:"

[Run]
Filename: "{app}\nectar.exe"; Description: "Launch Nectar"; Flags: nowait postinstall skipifsilent
