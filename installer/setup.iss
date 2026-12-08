[Setup]
#ifdef TEST_INSTALLER
AppId={{B152816D-113B-4430-B74C-238FBAF49A03}
#else
AppId={{80BCE89C-C21C-4D14-9791-798B4B4A3F67}
#endif
AppName=Симулятор пенсионера
AppVersion=0.3.0
AppPublisher=MaksimDenisov31
AppPublisherURL=https://github.com/MaksimDenisov31/pensioner-simulator
DefaultDirName={localappdata}\Programs\PensionerSimulator
DefaultGroupName=Симулятор пенсионера
PrivilegesRequired=lowest
OutputDir=..\dist\0.3.0
OutputBaseFilename=PensionerSimulator-Setup-0.3.0
SetupIconFile=..\assets\icon.ico
UninstallDisplayIcon={app}\PensionerSimulator.exe
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
DisableProgramGroupPage=yes
CloseApplications=yes
RestartApplications=no

[Languages]
Name: "russian"; MessagesFile: "compiler:Languages\Russian.isl"

[Tasks]
Name: "desktopicon"; Description: "Создать ярлык на рабочем столе"; GroupDescription: "Ярлыки:"; Flags: unchecked

[Files]
Source: "..\dist\0.3.0\portable\PensionerSimulator.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\README.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\dist\0.3.0\portable\licenses\*"; DestDir: "{app}\licenses"; Flags: ignoreversion recursesubdirs
Source: "..\dist\0.3.0\portable\assets\*"; DestDir: "{app}\assets"; Flags: ignoreversion recursesubdirs

[Icons]
Name: "{group}\Симулятор пенсионера"; Filename: "{app}\PensionerSimulator.exe"
Name: "{autodesktop}\Симулятор пенсионера"; Filename: "{app}\PensionerSimulator.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\PensionerSimulator.exe"; Description: "Запустить игру"; Flags: nowait postinstall skipifsilent
