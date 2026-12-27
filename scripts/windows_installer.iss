; Activity & Learning Tracker - Windows x64 Inno Setup Installer Script
; Per-user non-admin installation default with preserved local user database.
; Note: Requires Inno Setup Compiler (iscc.exe) and an optional Authenticode
; code-signing step (`SignTool`) in CI/release environments with a valid cert.

#ifndef MyAppVersion
  #define MyAppVersion "1.0.0"
#endif

[Setup]
AppId={{8EFD53F0-0684-469D-B499-C499921411EB}
AppName=Activity & Learning Tracker
AppVersion={#MyAppVersion}
AppVerName=Activity & Learning Tracker {#MyAppVersion}
AppPublisher=Activity & Learning Tracker Contributors
VersionInfoVersion={#MyAppVersion}.0
VersionInfoProductName=Activity & Learning Tracker
VersionInfoProductVersion={#MyAppVersion}.0
VersionInfoCompany=Activity & Learning Tracker Contributors
VersionInfoDescription=Activity & Learning Tracker Windows x64 Installer
DefaultDirName={localappdata}\Programs\ActivityLearningTracker
DefaultGroupName=Activity & Learning Tracker
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
MinVersion=10.0
CloseApplications=yes
CloseApplicationsFilter=activity_learning_tracker.exe
RestartApplications=no
OutputDir=..\dist
OutputBaseFilename=activity_learning_tracker-v{#MyAppVersion}-windows-x64-setup
Compression=lzma2/ultra64
SolidCompression=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
UninstallDisplayIcon={app}\activity_learning_tracker.exe
UninstallDisplayName=Activity & Learning Tracker
LicenseFile=..\LICENSE
#ifdef SignToolName
SignTool={#SignToolName}
SignedUninstaller=yes
#endif

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\LICENSE"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\THIRD_PARTY_NOTICES.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\RELEASE_NOTES.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\docs\user\USER_GUIDE.md"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\Activity & Learning Tracker"; Filename: "{app}\activity_learning_tracker.exe"
Name: "{autodesktop}\Activity & Learning Tracker"; Filename: "{app}\activity_learning_tracker.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\activity_learning_tracker.exe"; Description: "{cm:LaunchProgram,Activity & Learning Tracker}"; Flags: nowait postinstall skipifsilent

; Note: User data in {localappdata}\ActivityLearningTracker is intentionally
; NOT removed on uninstall so personal databases, encrypted backups, and keys remain safe.
