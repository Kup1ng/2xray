; Fastforge renders this template; EXE and ZIP share one Flutter build.
[Setup]
AppId={{APP_ID}}
AppName={{DISPLAY_NAME}}
AppVersion={{ APP_VERSION | split: '+' | first }}
AppPublisher={{PUBLISHER_NAME}}
AppPublisherURL={{PUBLISHER_URL}}
AppSupportURL=https://github.com/Kup1ng/2xray
AppUpdatesURL=https://github.com/Kup1ng/2xray/releases
DefaultDirName={{INSTALL_DIR_NAME}}
DisableProgramGroupPage=yes
OutputDir=.
OutputBaseFilename={{OUTPUT_BASE_FILENAME}}
Compression=lzma2
SolidCompression=yes
SetupIconFile={{SETUP_ICON_FILE}}
UninstallDisplayIcon={app}\{{EXECUTABLE_NAME}}
WizardStyle=modern
PrivilegesRequired={{PRIVILEGES_REQUIRED}}
ArchitecturesAllowed={{ ARCHITECTURES_ALLOWED | replace: 'x64compatible', 'x64os' }}
ArchitecturesInstallIn64BitMode={{ ARCHITECTURES_INSTALL_IN_64BIT_MODE | replace: 'x64compatible', 'x64os' }}
MinVersion=10.0.19042
CloseApplications=yes
RestartApplications=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: {% if CREATE_DESKTOP_ICON != true %}unchecked{% else %}checkedonce{% endif %}

[Files]
Source: "{{SOURCE_DIR}}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\{{DISPLAY_NAME}}"; Filename: "{app}\{{EXECUTABLE_NAME}}"; WorkingDir: "{app}"
Name: "{autodesktop}\{{DISPLAY_NAME}}"; Filename: "{app}\{{EXECUTABLE_NAME}}"; WorkingDir: "{app}"; Tasks: desktopicon

; 2xray never claims onexray:// links; they belong to an installed OneXray.

[Run]
Filename: "{app}\{{EXECUTABLE_NAME}}"; Description: "{cm:LaunchProgram,{{DISPLAY_NAME}}}"; Flags: nowait postinstall skipifsilent
Filename: "{app}\{{EXECUTABLE_NAME}}"; Flags: nowait skipifnotsilent; Check: ShouldRelaunchAfterSilentUpdate

[Code]
function ShouldRelaunchAfterSilentUpdate: Boolean;
begin
  Result := ExpandConstant('{param:ONEXRAY_RELAUNCH|0}') = '1';
end;

function StartupShortcutTargetsCurrentInstall(const ShortcutPath,
  ExpectedTarget: String): Boolean;
var
  Shell, Shortcut: Variant;
  TargetPath: String;
begin
  Result := False;
  if not FileExists(ShortcutPath) then
    Exit;
  try
    Shell := CreateOleObject('WScript.Shell');
    Shortcut := Shell.CreateShortcut(ShortcutPath);
    TargetPath := Shortcut.TargetPath;
    Result := (TargetPath <> '') and PathSame(TargetPath, ExpectedTarget);
  except
    Log('Unable to inspect the 2xray startup shortcut.');
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  ExpectedTarget, ShortcutPath: String;
begin
  if CurUninstallStep <> usUninstall then
    Exit;
  ExpectedTarget := ExpandConstant('{app}\{{EXECUTABLE_NAME}}');
  ShortcutPath := ExpandConstant('{userstartup}\{{DISPLAY_NAME}}.lnk');
  if StartupShortcutTargetsCurrentInstall(ShortcutPath, ExpectedTarget) and
     not DeleteFile(ShortcutPath) then
    Log('Unable to remove the 2xray startup shortcut.');
end;
