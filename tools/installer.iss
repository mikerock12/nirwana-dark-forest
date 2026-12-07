#define RootDir AddBackslash(SourcePath) + ".."
#define BuildDir RootDir + "\\dist\\Windows"

[Setup]
AppId={{4B45524E-4946-4453-4F52-455354313030}
AppName=Nirwana: Dark Forest
AppVersion=1.0.0
AppPublisher=Smells Like Tech
AppPublisherURL=https://github.com/mikerock12/nirwana-dark-forest
DefaultDirName={autopf}\Smells Like Tech\Nirwana Dark Forest
DefaultGroupName=Smells Like Tech\Nirwana Dark Forest
OutputDir={#RootDir}\dist
OutputBaseFilename=NirwanaDarkForest-Setup-x64
SetupIconFile={#RootDir}\assets\ui\icon.ico
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
LicenseFile={#RootDir}\LICENSE

[Languages]
Name: "brazilianportuguese"; MessagesFile: "compiler:Languages\BrazilianPortuguese.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Criar atalho na Área de Trabalho / Create desktop shortcut"; GroupDescription: "Atalhos / Shortcuts:"

[Files]
Source: "{#BuildDir}\NirwanaDarkForest.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#BuildDir}\README.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#BuildDir}\THIRD_PARTY_NOTICES.txt"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\Nirwana Dark Forest"; Filename: "{app}\NirwanaDarkForest.exe"
Name: "{autodesktop}\Nirwana Dark Forest"; Filename: "{app}\NirwanaDarkForest.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\NirwanaDarkForest.exe"; Description: "Jogar agora / Play now"; Flags: nowait postinstall skipifsilent
