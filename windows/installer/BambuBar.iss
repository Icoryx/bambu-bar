; Bambu Bar for Windows: the installer (ledger P5.1, O10). Inno Setup 6.3 or later, per user, no admin: installs to
; %LOCALAPPDATA%\Programs\Bambu Bar. One installer per architecture, built from the install image CI stages in
; build\windows\<rid>\ (dotnet publish + ffmpeg\ + Rainmeter\ + Skins\ + LICENSE.txt + THIRD-PARTY-NOTICES.txt):
;
;   ISCC /DAppVersion=3.0.0 /DArch=x64 /DSourceDir=<repo>\build\windows\win-x64 /DOutputDir=<repo>\build\installer BambuBar.iss
;
; AppVersion comes from windows\tools\version.ps1 (project.yml's MARKETING_VERSION, the one version line). Arch is x64
; or arm64; both carry the x64 Rainmeter, which runs under emulation on ARM64 (D9).
;
; Silent updates: /VERYSILENT /SUPPRESSMSGBOXES /NORESTART. A running Bambu Bar from this folder, and the Rainmeter
; it started from Rainmeter\, are stopped before the files are replaced; after a silent install the app is started
; again (with --background when it had been started with it, i.e. at sign-in), after an interactive one the last
; page offers to open it.
; Uninstall stops both, removes the bambubar:// and AppUserModelID keys, the sign-in (Run) entry and the .rmskin
; association our Rainmeter registers, and keeps the user's data (%APPDATA%\Bambu Bar, %LOCALAPPDATA%\Bambu Bar,
; the access codes and license in Credential Manager) unless the user says so, or /PURGE=1 on a silent uninstall.
;
; Signing (ledger section 9, not yet): sign BambuBar.exe in the image first, then pass a sign tool named "bambubar" and define
; SignTool, and Inno signs the installer and its uninstaller:
;   ISCC "/Sbambubar=signtool sign /fd SHA256 /f <pfx> /p <password> /tr http://timestamp.digicert.com /td SHA256 $f" /DSignTool=bambubar ...

#ifndef AppVersion
  #error Pass /DAppVersion=X.Y.Z (windows\tools\version.ps1)
#endif
#ifndef Arch
  #error Pass /DArch=x64 or /DArch=arm64
#endif
#ifndef SourceDir
  #error Pass /DSourceDir=<the install image, build\windows\win-x64 or win-arm64>
#endif
#ifndef OutputDir
  #define OutputDir "..\..\build\installer"
#endif

; This fork (github.com/Icoryx/bambu-bar) installs the same Bambu Bar with the same AppId, so it updates or replaces any
; Bambu Bar installed for this user, and is replaced by any later one; only the publisher and links point here.
; Rainmeter is bundled when the image has Rainmeter\ (as upstream's CI stages it); otherwise the installer offers
; it as the optional task "Desktop widgets" and downloads the installer pinned in rainmeter\version.txt (SHA-256
; checked), installs it portably and keeps only what the skins need, as rainmeter\ci\payload.ps1 does.
#define BuildPublisher "Bambu Bar Community"
#define BuildUrl "https://github.com/Icoryx/bambu-bar"
#define BundlesRainmeter DirExists(AddBackslash(SourceDir) + "Rainmeter")

; Read always (the preprocessor evaluates #elif even inside a skipped #if), needed only when Rainmeter isn't bundled.
#define RainmeterUrl ""
#define RainmeterSha256 ""
#define RainmeterVersion ""
#define RmFile FileOpen(AddBackslash(SourcePath) + "..\..\rainmeter\version.txt")
#if !RmFile
  #error Can't read rainmeter\version.txt
#endif
#sub ReadRainmeterPin
  #define public RmLine FileRead(RmFile)
  #if Pos("url=", RmLine) == 1
    #define public RainmeterUrl Trim(Copy(RmLine, 5))
  #elif Pos("sha256=", RmLine) == 1
    #define public RainmeterSha256 Trim(Copy(RmLine, 8))
  #elif Pos("version=", RmLine) == 1
    #define public RainmeterVersion Trim(Copy(RmLine, 9))
  #endif
#endsub
#for {0; !FileEof(RmFile); 0} ReadRainmeterPin
#expr FileClose(RmFile)
#if !BundlesRainmeter && (RainmeterUrl == "" || RainmeterSha256 == "")
  #error rainmeter\version.txt lacks url= or sha256=
#endif

#if Arch == "x64"
  #define Architectures "x64os"
#elif Arch == "arm64"
  #define Architectures "arm64"
#else
  #error Arch must be x64 or arm64
#endif

; The same as Notifications\AppIdentity.cs: the Start menu shortcut carries it so Windows ties the shortcut, the
; taskbar button and the toasts together (P3.7).
#define AppUserModelId "dev.rolottr.BambuBar"

[Setup]
; Never change AppId: updates find the installed copy by it.
AppId={{4EE34AFD-22B6-4447-84F3-ED113FD0A4F1}
AppName=Bambu Bar
AppVersion={#AppVersion}
AppVerName=Bambu Bar {#AppVersion}
AppPublisher={#BuildPublisher}
AppPublisherURL={#BuildUrl}
AppSupportURL={#BuildUrl}/issues
AppUpdatesURL={#BuildUrl}/releases
; Bambu Bar's own copyright and license, which the MIT License asks to keep with every copy.
AppCopyright=Copyright (C) 2026 NINA LABS, LLC. MIT License.
VersionInfoVersion={#AppVersion}.0
VersionInfoProductName=Bambu Bar
VersionInfoDescription=Bambu Bar Setup
PrivilegesRequired=lowest
DefaultDirName={autopf}\Bambu Bar
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableReadyPage=yes
ArchitecturesAllowed={#Architectures}
ArchitecturesInstallIn64BitMode={#Architectures}
MinVersion=10.0.18362
; We stop our own processes (PrepareToInstall); Restart Manager would only ask about others.
CloseApplications=no
RestartIfNeededByRun=no
WizardStyle=modern
; The welcome and finish pages carry the art (installer\art\make-art.py: the printer at work on a green glow), the
; other pages the app icon; Inno picks the size for the screen's scale. The welcome page is on so the art is seen.
WizardImageFile=art\wizard-*.bmp
WizardSmallImageFile=art\small-*.bmp
DisableWelcomePage=no
SetupIconFile=..\src\BambuBar.Windows\Assets\BambuBar.ico
UninstallDisplayIcon={app}\BambuBar.exe
UninstallDisplayName=Bambu Bar
OutputDir={#OutputDir}
OutputBaseFilename=Bambu-Bar-{#AppVersion}-windows-{#Arch}
Compression=lzma2/max
SolidCompression=yes
#ifdef SignTool
SignTool={#SignTool}
SignedUninstaller=yes
#endif

[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"

[Messages]
WelcomeLabel1=Welcome to Bambu Bar
WelcomeLabel2=Your Bambu Lab printers in the Windows tray: the print's progress at a glance, the camera, filament, alerts, and widgets for your desktop.%n%nBambu Bar {#AppVersion} installs just for you; no administrator needed.%n%nThis is an unofficial community build of Bambu Bar's open source code (MIT License), made at {#BuildUrl}. It isn't made or supported by Clever Mechanisms, Bambu Bar's creator.
FinishedHeadingLabel=Bambu Bar is ready
FinishedLabel=Bambu Bar lives in the tray, by the clock. If Windows tucked its icon away, click ^ there and drag it onto the taskbar.
FinishedLabelNoIcons=Bambu Bar lives in the tray, by the clock. If Windows tucked its icon away, click ^ there and drag it onto the taskbar.

[CustomMessages]
en.RemoveUserData=Also remove your Bambu Bar settings, print history and widgets from this PC?%n%nPrinter access codes and the supporter license stay in Windows Credential Manager.
en.AlreadyInstalled=Bambu Bar %1 is already installed on this PC.%n%nReplace it with Bambu Bar {#AppVersion}? Your printers, settings and history are kept.
#if !BundlesRainmeter
en.RainmeterTask=Desktop widgets (Rainmeter): downloads Rainmeter {#RainmeterVersion} from the Rainmeter project on GitHub
en.RainmeterDownloading=Downloading Rainmeter for the desktop widgets...
en.RainmeterInstalling=Setting up Rainmeter for the desktop widgets...
en.RainmeterFailed=Rainmeter couldn't be set up, so the desktop widgets won't work (%1). Everything else does. To try again, open Bambu Bar's Widgets page and click Install Rainmeter.

[Tasks]
Name: "widgets"; Description: "{cm:RainmeterTask}"
#endif

[InstallDelete]
; Folders the image owns wholesale: an update replaces them instead of leaving old files behind.
Type: filesandordirs; Name: "{app}\Assets"
Type: filesandordirs; Name: "{app}\ffmpeg"
Type: filesandordirs; Name: "{app}\Rainmeter"
Type: filesandordirs; Name: "{app}\Skins"

[Files]
Source: "{#SourceDir}\*"; Excludes: "*.pdb"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Bambu Bar"; Filename: "{app}\BambuBar.exe"; AppUserModelID: "{#AppUserModelId}"

[Registry]
; bambubar:// links (widget clicks, toasts), as Platform\Registration.cs writes them too.
Root: HKCU; Subkey: "Software\Classes\bambubar"; ValueType: string; ValueName: ""; ValueData: "URL:Bambu Bar"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\bambubar"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""
Root: HKCU; Subkey: "Software\Classes\bambubar\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: """{app}\BambuBar.exe"",0"
Root: HKCU; Subkey: "Software\Classes\bambubar\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\BambuBar.exe"" ""%1"""
; The AppUserModelID's name and icon for toasts, as Notifications\AppIdentity.cs writes them too.
Root: HKCU; Subkey: "Software\Classes\AppUserModelId\{#AppUserModelId}"; ValueType: string; ValueName: "DisplayName"; ValueData: "Bambu Bar"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\AppUserModelId\{#AppUserModelId}"; ValueType: string; ValueName: "IconUri"; ValueData: "{app}\AppIcon.png"

[Run]
; After a silent update: back as it was (the tray only when it had been started that way).
Filename: "{app}\BambuBar.exe"; Parameters: "{code:RelaunchParameters}"; Flags: nowait; Check: RelaunchAfterSilentInstall
Filename: "{app}\BambuBar.exe"; Description: "{cm:LaunchProgram,Bambu Bar}"; Flags: postinstall nowait skipifsilent

[UninstallDelete]
Type: filesandordirs; Name: "{app}"

[Code]
var
  WasRunning: Boolean;
  WasInTray: Boolean;

{ Ends every process called Name whose executable is inside Folder (with its trailing backslash), so a Bambu Bar or a
  Rainmeter run from anywhere else is left alone. Returns how many; InTray is set when one was started with
  --background. }
function StopProcesses(const Name, Folder: String; var InTray: Boolean): Integer;
var
  Locator, Service, Items, Item: Variant;
  I: Integer;
  Path, Line: String;
begin
  Result := 0;
  try
    Locator := CreateOleObject('WbemScripting.SWbemLocator');
    Service := Locator.ConnectServer('.', 'root\CIMV2');
    Items := Service.ExecQuery('SELECT ProcessId, ExecutablePath, CommandLine FROM Win32_Process WHERE Name = ''' + Name + '''');
    for I := 0 to Items.Count - 1 do
    begin
      Item := Items.ItemIndex(I);
      if not VarIsNull(Item.ExecutablePath) then
      begin
        Path := Item.ExecutablePath;
        if CompareText(Copy(Path, 1, Length(Folder)), Folder) = 0 then
        begin
          if not VarIsNull(Item.CommandLine) then
          begin
            Line := Item.CommandLine;
            if Pos('--background', Line) > 0 then InTray := True;
          end;
          Log('Stopping ' + Path);
          Item.Terminate(0);
          Result := Result + 1;
        end;
      end;
    end;
  except
    Log('Could not list or stop ' + Name + ': ' + GetExceptionMessage);
  end;
end;

{ Bambu Bar first (it would restart its Rainmeter), then our Rainmeter. }
function StopOurProcesses(var InTray: Boolean): Boolean;
var
  Folder: String;
  Ignored: Boolean;
begin
  Folder := AddBackslash(ExpandConstant('{app}'));
  Result := StopProcesses('BambuBar.exe', Folder, InTray) > 0;
  if StopProcesses('Rainmeter.exe', Folder + 'Rainmeter\', Ignored) > 0 then Result := True;
  if Result then Sleep(1000);
end;

{ Bambu Bar is installed once per user, whichever installer put it there (bambubar.app's, upstream's or this fork's:
  they share the AppId). An interactive install over one asks first; No ends setup and leaves it as it is. Silent
  installs (updates) go ahead. }
function InitializeSetup: Boolean;
var
  Installed: String;
begin
  Result := True;
  if WizardSilent then Exit;
  if not RegQueryStringValue(HKCU, 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{4EE34AFD-22B6-4447-84F3-ED113FD0A4F1}_is1',
    'DisplayVersion', Installed) then Exit;
  Result := MsgBox(FmtMessage(CustomMessage('AlreadyInstalled'), [Installed]), mbConfirmation, MB_YESNO) = IDYES;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  Result := '';
  WasInTray := False;
  WasRunning := StopOurProcesses(WasInTray);
end;

#if !BundlesRainmeter
{ Copies Source's files and folders into Target, recursively, leaving out the folders named in Skip (relative paths,
  lowercase, each between semicolons). }
procedure CopyTree(const Source, Target, Relative, Skip: String);
var
  Find: TFindRec;
  Name: String;
begin
  ForceDirectories(Target);
  if FindFirst(AddBackslash(Source) + '*', Find) then
  try
    repeat
      if (Find.Name = '.') or (Find.Name = '..') then Continue;
      Name := Relative + Find.Name;
      if Find.Attributes and FILE_ATTRIBUTE_DIRECTORY <> 0 then
      begin
        if Pos(';' + Lowercase(Name) + ';', Skip) = 0 then
          CopyTree(AddBackslash(Source) + Find.Name, AddBackslash(Target) + Find.Name, Name + '\', Skip);
      end
      else
        CopyFile(AddBackslash(Source) + Find.Name, AddBackslash(Target) + Find.Name, False);
    until not FindNext(Find);
  finally
    FindClose(Find);
  end;
end;

function OnRainmeterProgress(const Url, FileName: String; const Progress, ProgressMax: Int64): Boolean;
begin
  if ProgressMax > 0 then
  begin
    WizardForm.ProgressGauge.Max := 1000;
    WizardForm.ProgressGauge.Position := Integer(Progress * 1000 div ProgressMax);
  end;
  Result := True;
end;

{ The pinned Rainmeter installer (SHA-256 checked by DownloadTemporaryFile), installed portably into the temporary
  folder, then only what the skins need copied to the app's Rainmeter folder: Rainmeter.exe, the top-level DLLs (Rainmeter.dll
  has LuaJIT and every measure the skins use built in), Languages\1033.rmlang and Defaults\ without its example skins
  and layouts, as rainmeter\ci\payload.ps1 keeps them. Returns '' or what went wrong. }
function SetUpRainmeter: String;
var
  Setup, Portable, Target: String;
  Find: TFindRec;
  Code, I: Integer;
  Ignored: Boolean;
begin
  Result := '';
  Portable := ExpandConstant('{tmp}\rainmeter-portable');
  Target := ExpandConstant('{app}\Rainmeter');
  try
    WizardForm.StatusLabel.Caption := CustomMessage('RainmeterDownloading');
    DownloadTemporaryFile('{#RainmeterUrl}', 'rainmeter-setup.exe', '{#RainmeterSha256}', @OnRainmeterProgress);
  except
    Result := GetExceptionMessage;
    Exit;
  end;
  WizardForm.StatusLabel.Caption := CustomMessage('RainmeterInstalling');
  Setup := ExpandConstant('{tmp}\rainmeter-setup.exe');
  { NSIS: /D= comes last and unquoted. ShellExec, so Windows can ask for elevation should the installer want it. }
  if not ShellExec('', Setup, '/S /PORTABLE=1 /D=' + Portable, '', SW_HIDE, ewWaitUntilTerminated, Code) then
  begin
    Result := SysErrorMessage(Code);
    Exit;
  end;
  { Rainmeter's installer starts the Rainmeter it installed, with its example skins (illustro) on the desktop: stop it
    at once. It may start a moment after the installer ends, so keep looking for a few seconds. }
  for I := 1 to 10 do
  begin
    StopProcesses('Rainmeter.exe', AddBackslash(Portable), Ignored);
    Sleep(500);
  end;
  if not FileExists(Portable + '\Rainmeter.exe') then
  begin
    Result := 'the Rainmeter installer ended with code ' + IntToStr(Code) + ' and left no Rainmeter.exe';
    Exit;
  end;
  ForceDirectories(Target + '\Languages');
  CopyFile(Portable + '\Rainmeter.exe', Target + '\Rainmeter.exe', False);
  CopyFile(Portable + '\Languages\1033.rmlang', Target + '\Languages\1033.rmlang', False);
  if FindFirst(Portable + '\*.dll', Find) then
  try
    repeat
      CopyFile(Portable + '\' + Find.Name, Target + '\' + Find.Name, False);
    until not FindNext(Find);
  finally
    FindClose(Find);
  end;
  if DirExists(Portable + '\Defaults') then
    CopyTree(Portable + '\Defaults', Target + '\Defaults', '', ';skins;layouts;');
  if not FileExists(Target + '\Rainmeter.dll') or not FileExists(Target + '\Languages\1033.rmlang') then
    Result := 'the portable Rainmeter lacks Rainmeter.dll or Languages\1033.rmlang';
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  Problem: String;
begin
  if (CurStep = ssPostInstall) and WizardIsTaskSelected('widgets') then
  begin
    Problem := SetUpRainmeter;
    if Problem <> '' then
    begin
      Log('Rainmeter: ' + Problem);
      DelTree(ExpandConstant('{app}\Rainmeter'), True, True, True);
      SuppressibleMsgBox(FmtMessage(CustomMessage('RainmeterFailed'), [Problem]), mbError, MB_OK, IDOK);
    end;
  end;
end;
#endif

{ The app's own updater quits before the installer gets this far and passes /RELAUNCH=1 so it comes back. }
function RelaunchAfterSilentInstall: Boolean;
begin
  Result := WizardSilent and (WasRunning or (ExpandConstant('{param:RELAUNCH|0}') = '1'));
end;

function RelaunchParameters(Param: String): String;
begin
  if WasInTray then Result := '--background' else Result := '';
end;

{ Our Rainmeter registers .rmskin for this user when nothing else has (it runs with its settings outside its own
  folder): remove that only when it points into our folder. }
procedure RemoveRmskinAssociation;
var
  Command, Folder: String;
begin
  Folder := Lowercase(AddBackslash(ExpandConstant('{app}')) + 'Rainmeter\');
  if RegQueryStringValue(HKCU, 'Software\Classes\Rainmeter.SkinInstaller\shell\open\command', '', Command) and
     (Pos(Folder, Lowercase(Command)) > 0) then
  begin
    RegDeleteKeyIncludingSubkeys(HKCU, 'Software\Classes\Rainmeter.SkinInstaller');
    if RegQueryStringValue(HKCU, 'Software\Classes\.rmskin', '', Command) and (Command = 'Rainmeter.SkinInstaller') then
      RegDeleteKeyIncludingSubkeys(HKCU, 'Software\Classes\.rmskin');
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Ignored, Purge: Boolean;
begin
  if CurUninstallStep = usUninstall then
  begin
    StopOurProcesses(Ignored);
    { Opening at sign-in (Platform\Registration.cs) and Task Manager's on/off state for it. }
    RegDeleteValue(HKCU, 'Software\Microsoft\Windows\CurrentVersion\Run', 'Bambu Bar');
    RegDeleteValue(HKCU, 'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run', 'Bambu Bar');
    RemoveRmskinAssociation;
  end;
  if CurUninstallStep = usPostUninstall then
  begin
    if UninstallSilent then
      Purge := ExpandConstant('{param:PURGE|0}') = '1'
    else
      Purge := MsgBox(CustomMessage('RemoveUserData'), mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES;
    if Purge then
    begin
      DelTree(ExpandConstant('{userappdata}\Bambu Bar'), True, True, True);
      DelTree(ExpandConstant('{localappdata}\Bambu Bar'), True, True, True);
    end;
  end;
end;
