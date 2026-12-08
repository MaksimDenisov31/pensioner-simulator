[Setup]
AppId={{80BCE89C-C21C-4D14-9791-798B4B4A3F67}
AppName=Симулятор пенсионера
AppVersion=0.1.0
AppPublisher=MaksimDenisov31
AppPublisherURL=https://github.com/MaksimDenisov31/pensioner-simulator
DefaultDirName={localappdata}\Programs\PensionerSimulator
DefaultGroupName=Симулятор пенсионера
PrivilegesRequired=lowest
OutputDir=..\dist
OutputBaseFilename=PensionerSimulator-Setup-0.1.0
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
Source: "..\dist\portable\PensionerSimulator.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\README.md"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\Симулятор пенсионера"; Filename: "{app}\PensionerSimulator.exe"
Name: "{autodesktop}\Симулятор пенсионера"; Filename: "{app}\PensionerSimulator.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\PensionerSimulator.exe"; Description: "Запустить игру"; Flags: nowait postinstall skipifsilent
