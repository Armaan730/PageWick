; Makes PageWick-Setup-<version>.exe from the built app, with Inno Setup 6.7 or newer.
; Steps in docs/releasing.md.
;
;   ISCC.exe windows\installer.iss             the release build
;   ISCC.exe /DTrial windows\installer.iss     the profile build, as "PageWick
;       Debug": it has its own name, folder and library, so it can be tried
;       beside the real one

#ifdef Trial
  #define Name "PageWick Debug"
  #define Id "com.armaan730.PageWick.Debug"
  #define Build "..\build\windows\x64\runner\Profile"
#else
  #define Name "PageWick"
  #define Id "com.armaan730.PageWick"
  #define Build "..\build\windows\x64\runner\Release"
#endif
#define Exe Build + "\pagewick.exe"
; Without the build number, which is after the "+".
#define FullVersion GetStringFileInfo(Exe, "ProductVersion")
#define Version Copy(FullVersion, 1, Pos("+", FullVersion) - 1)
; What Windows calls a PDF that opens in PageWick.
#define FileType StringChange(Name, " ", "") + ".pdf"

; A profile build in the wrong folder would open the wrong library.
#if GetStringFileInfo(Exe, "ProductName") != Name
  #error The app in the build folder isn't the one this installer is for
#endif

[Setup]
; Never change AppId: an update finds the installed PageWick by it.
AppId={#Id}
AppName={#Name}
AppVersion={#Version}
AppVerName={#Name}
AppPublisher=Armaan730
AppPublisherURL=https://github.com/Armaan730/PageWick
AppUpdatesURL=https://github.com/Armaan730/PageWick/releases
VersionInfoVersion={#GetVersionNumbersString(Exe)}
; For this user only, so Windows doesn't ask for an administrator.
PrivilegesRequired=lowest
DefaultDirName={autopf}\{#Name}
DisableProgramGroupPage=yes
DisableDirPage=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
; The lock in single_instance.cpp. Setup asks for PageWick to be closed rather
; than closing it, since something in it may not be saved.
AppMutex={#Id}
CloseApplications=no
ChangesAssociations=yes
UninstallDisplayIcon={app}\pagewick.exe
SetupIconFile=runner\resources\app_icon.ico
; Light or dark, as Windows is.
WizardStyle=modern dynamic
WizardImageFile=runner\resources\setup.png
WizardImageFileDynamicDark=runner\resources\setup.png
WizardSmallImageFile=runner\resources\setup_small.png
WizardSmallImageFileDynamicDark=runner\resources\setup_small.png
Compression=lzma2/max
SolidCompression=yes
OutputDir=..\build\windows
OutputBaseFilename={#StringChange(Name, " ", "-")}-Setup-{#Version}

[Tasks]
Name: desktop; Description: "Put PageWick on the desktop"; Flags: unchecked

[InstallDelete]
; What an older version had and this one doesn't.
Type: filesandordirs; Name: "{app}\data"
Type: files; Name: "{app}\*.dll"

[Files]
Source: "{#Build}\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{autoprograms}\{#Name}"; Filename: "{app}\pagewick.exe"
Name: "{autodesktop}\{#Name}"; Filename: "{app}\pagewick.exe"; Tasks: desktop

[Registry]
; Puts PageWick in "Open with" for PDFs and in Windows' Default apps. Windows
; lets only the user choose what opens PDFs by default.
Root: HKA; Subkey: "Software\Classes\{#FileType}"; ValueType: string; ValueData: "PDF document"; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\Classes\{#FileType}\DefaultIcon"; ValueType: string; ValueData: "{app}\pagewick.exe,0"
Root: HKA; Subkey: "Software\Classes\{#FileType}\shell\open\command"; ValueType: string; ValueData: """{app}\pagewick.exe"" ""%1"""
Root: HKA; Subkey: "Software\Classes\.pdf\OpenWithProgids"; ValueType: string; ValueName: "{#FileType}"; Flags: uninsdeletevalue
Root: HKA; Subkey: "Software\{#Id}"; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\{#Id}\Capabilities"; ValueType: string; ValueName: "ApplicationName"; ValueData: "{#Name}"
Root: HKA; Subkey: "Software\{#Id}\Capabilities"; ValueType: string; ValueName: "ApplicationDescription"; ValueData: "A calm, private PDF reader"
Root: HKA; Subkey: "Software\{#Id}\Capabilities\FileAssociations"; ValueType: string; ValueName: ".pdf"; ValueData: "{#FileType}"
Root: HKA; Subkey: "Software\RegisteredApplications"; ValueType: string; ValueName: "{#Name}"; ValueData: "Software\{#Id}\Capabilities"; Flags: uninsdeletevalue

[Run]
Filename: "{app}\pagewick.exe"; Description: "Open {#Name}"; Flags: postinstall nowait skipifsilent
