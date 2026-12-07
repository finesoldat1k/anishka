#ifndef AppVersion
  #error AppVersion is required. Run tool/package_windows.ps1 to read it from pubspec.yaml.
#endif
#ifndef BundleDirectory
  #define BundleDirectory "..\..\build\windows\x64\runner\Release"
#endif

[Setup]
AppId={{836062C4-453A-40B0-B88E-7E631B558970}
AppName=анишка
AppVersion={#AppVersion}
AppPublisher=finesoldat1k
AppPublisherURL=https://github.com/finesoldat1k/anishka
AppSupportURL=https://github.com/finesoldat1k/anishka/issues
DefaultDirName={localappdata}\Programs\Anishka
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
OutputDir=..\..\build\dist
OutputBaseFilename=anishka-windows-x64-setup
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\anishka.exe
LicenseFile=..\..\LICENSE
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes

[Languages]
Name: "russian"; MessagesFile: "compiler:Languages\Russian.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Создать ярлык на рабочем столе"; Flags: unchecked

[Files]
Source: "{#BundleDirectory}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{userprograms}\анишка"; Filename: "{app}\anishka.exe"; WorkingDir: "{app}"
Name: "{userdesktop}\анишка"; Filename: "{app}\anishka.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\anishka.exe"; Description: "Запустить анишку"; Flags: nowait postinstall skipifsilent
