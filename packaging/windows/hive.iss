#ifndef AppVersion
  #define AppVersion "2.1.0"
#endif
#ifndef AppTag
  #define AppTag "v2.1"
#endif
#ifndef AppArch
  #define AppArch "amd64"
#endif
#ifndef SourceDir
  #define SourceDir "..\..\dist"
#endif

[Setup]
AppId={{7B6E8C4A-2E4D-4B9A-9D5E-8F1A2C3B4D5E}
AppName=Hive Launcher
AppVersion={#AppVersion}
AppVerName=Hive Launcher {#AppVersion}
AppPublisher=arcn-labs
AppPublisherURL=https://github.com/arcn-labs/Hive_Launcher
AppSupportURL=https://github.com/arcn-labs/Hive_Launcher/issues
AppUpdatesURL=https://github.com/arcn-labs/Hive_Launcher/releases
DefaultDirName={autopf}\Hive Launcher
DisableProgramGroupPage=yes
LicenseFile=..\..\LICENSE
OutputDir=..\..\
OutputBaseFilename=hive-{#AppTag}-windows-{#AppArch}-setup
SetupIconFile=..\..\assets\brand\hive-logo.ico
UninstallDisplayIcon={app}\hive-logo.ico
UninstallDisplayName=Hive Launcher
WizardStyle=modern
WizardImageFile=wizard-side.bmp
WizardSmallImageFile=wizard-small.bmp
WizardResizable=no
Compression=lzma2/max
SolidCompression=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible arm64
ArchitecturesInstallIn64BitMode=x64compatible arm64
VersionInfoVersion={#AppVersion}
VersionInfoCompany=arcn-labs
VersionInfoProductName=Hive Launcher
VersionInfoDescription=Hive Launcher Setup

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\..\assets\brand\hive-logo.ico"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
; Top-level Start Menu entry (no subfolder)
Name: "{autoprograms}\Hive Launcher"; Filename: "{app}\hive.exe"; IconFilename: "{app}\hive-logo.ico"; Comment: "Hive Minecraft Launcher"
; Optional Desktop shortcut
Name: "{autodesktop}\Hive Launcher"; Filename: "{app}\hive.exe"; IconFilename: "{app}\hive-logo.ico"; Comment: "Hive Minecraft Launcher"; Tasks: desktopicon

[Tasks]
Name: "desktopicon"; Description: "Create a &desktop shortcut"; GroupDescription: "Additional shortcuts:"

[Run]
Filename: "{app}\hive.exe"; Description: "Launch Hive Launcher"; Flags: nowait postinstall skipifsilent
