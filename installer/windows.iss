; İş Takip - Windows kurulum dosyası (Inno Setup)
#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif

[Setup]
AppId={{6B1F6D7E-3C1A-4E0B-9F3E-2A7C5D4B8E11}
AppName=İş Takip
AppVersion={#AppVersion}
AppPublisher=İş Takip
DefaultDirName={autopf}\IsTakip
DefaultGroupName=İş Takip
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
OutputDir=..\build\installer
OutputBaseFilename=IsTakip-Kurulum
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
UninstallDisplayIcon={app}\is_takip.exe

[Languages]
Name: "turkish"; MessagesFile: "compiler:Languages\Turkish.isl"

[Tasks]
Name: "desktopicon"; Description: "Masaüstüne kısayol oluştur"; GroupDescription: "Kısayollar:"

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\İş Takip"; Filename: "{app}\is_takip.exe"
Name: "{autodesktop}\İş Takip"; Filename: "{app}\is_takip.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\is_takip.exe"; Description: "İş Takip'i aç"; Flags: nowait postinstall skipifsilent
