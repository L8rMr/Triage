; Triage for Windows installer (Inno Setup 6). CI passes /DSrc=<publish folder> and /DAppVer=<version>.
#ifndef Src
  #define Src "..\out"
#endif
#ifndef AppVer
  #define AppVer "1.0"
#endif

[Setup]
AppId={{6E0B7C2A-4B1F-4E4B-9D7A-5A1C2E7F9B31}
AppName=Triage
AppVersion={#AppVer}
AppPublisher=Alen Lvovich
DefaultDirName={autopf}\Triage
; the prompt service runs Triage.exe as the system: it must live where only administrators can change it
DisableDirPage=yes
UsePreviousAppDir=no
DefaultGroupName=Triage
DisableProgramGroupPage=yes
PrivilegesRequired=admin
OutputDir=Output
OutputBaseFilename=TriageSetup
SetupIconFile=Triage.App\Assets\Triage.ico
UninstallDisplayIcon={app}\Triage.exe
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
CloseApplications=yes
; tells Windows to draw icons again, or it goes on showing the one from before the update
ChangesAssociations=yes

[Files]
Source: "{#Src}\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion
; a new name with every new icon (Kit/ShellIcon.cs has the number too): Windows remembers pictures by where they are
Source: "Triage.App\Assets\Triage.ico"; DestDir: "{app}"; DestName: "Triage-2.ico"; Flags: ignoreversion
Source: "repair-network.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "register-repair.ps1"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\Triage"; Filename: "{app}\Triage.exe"; IconFilename: "{app}\Triage-2.ico"
Name: "{autodesktop}\Triage"; Filename: "{app}\Triage.exe"; IconFilename: "{app}\Triage-2.ico"; Tasks: desktopicon

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; Flags: unchecked
Name: "startup"; Description: "Open Triage when I sign in (it waits in the tray)"
; only when the Microsoft Store copy is on this PC, and never during a silent self-update (that would uninstall it unasked)
Name: "replacestore"; Description: "Replace the Microsoft Store version of Triage: bring over its license key, settings, and paired phones (no pairing again), then uninstall it"; Check: OfferStoreMove
Name: "prompts"; Description: "Let my phone answer Windows approval and sign-in prompts (adds a small Triage service; you then scan a code once with your phone)"; Flags: unchecked

[Registry]
; triage://license?key=… (the receipt email's Unlock Triage button, by way of the website) opens Triage. Triage also
; writes these on every launch, for the person actually using it.
Root: HKCU; Subkey: "Software\Classes\triage"; ValueType: string; ValueName: ""; ValueData: "URL:Triage"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\triage"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""
Root: HKCU; Subkey: "Software\Classes\triage\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: """{app}\Triage.exe"",0"
Root: HKCU; Subkey: "Software\Classes\triage\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\Triage.exe"" ""%1"""
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "Triage"; ValueData: """{app}\Triage.exe"" --background"; Tasks: startup; Flags: uninsdeletevalue

[Run]
; let the iPhone reach Triage on the local network (TCP for Wi-Fi, UDP for QUIC from anywhere)
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""Triage"""; Flags: runhidden
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall add rule name=""Triage"" dir=in action=allow program=""{app}\Triage.exe"" enable=yes profile=any"; Flags: runhidden
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall add rule name=""Triage"" dir=in action=allow protocol=TCP localport=52384 enable=yes profile=any"; Flags: runhidden
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall add rule name=""Triage"" dir=in action=allow protocol=UDP localport=52385 enable=yes profile=any"; Flags: runhidden
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall add rule name=""Triage"" dir=in action=allow protocol=UDP localport=52386 enable=yes profile=any"; Flags: runhidden
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall add rule name=""Triage"" dir=in action=allow protocol=UDP localport=5353 enable=yes profile=any"; Flags: runhidden
; a repair task Triage can start without asking again: removes Windows' block rules for Triage, restores the allow rules
Filename: "{sys}\WindowsPowerShell\v1.0\powershell.exe"; Parameters: "-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File ""{app}\register-repair.ps1"""; Flags: runhidden
; the prompt helper: installed when its box is ticked, removed (with its phone keys) when it isn't
Filename: "{sys}\sc.exe"; Parameters: "create TriageDesk binPath= ""\""{app}\Triage.exe\"" --service"" start= auto obj= LocalSystem DisplayName= ""Triage prompt helper"""; Flags: runhidden; Tasks: prompts
Filename: "{sys}\sc.exe"; Parameters: "config TriageDesk binPath= ""\""{app}\Triage.exe\"" --service"" start= auto"; Flags: runhidden; Tasks: prompts
Filename: "{sys}\sc.exe"; Parameters: "description TriageDesk ""Lets phones you set up in Triage answer Windows approval and sign-in prompts."""; Flags: runhidden; Tasks: prompts
Filename: "{sys}\sc.exe"; Parameters: "start TriageDesk"; Flags: runhidden; Tasks: prompts
; a quiet self-update never removes it: it may have been turned on in Triage's Settings since the first install
Filename: "{sys}\sc.exe"; Parameters: "delete TriageDesk"; Flags: runhidden; Tasks: not prompts; Check: not WizardSilent
Filename: "{cmd}"; Parameters: "/c rmdir /s /q ""{sys}\config\systemprofile\AppData\Local\TriageDesk"""; Flags: runhidden; Tasks: not prompts; Check: not WizardSilent
; after a quiet update, start it again if it's there (nothing happens when it isn't)
Filename: "{sys}\sc.exe"; Parameters: "start TriageDesk"; Flags: runhidden; Check: WizardSilent
; moving from the Store copy: as you (its data and the uninstall are yours, not the administrator's), before Triage opens
Filename: "{app}\Triage.exe"; Parameters: "--import-store --uninstall-store"; StatusMsg: "Bringing over your Triage from the Microsoft Store…"; Flags: runasoriginaluser waituntilterminated; Tasks: replacestore
Filename: "{app}\Triage.exe"; Description: "Open Triage"; Flags: nowait postinstall skipifsilent
; after a silent self-update, reopen Triage as you (not as the administrator who installed it)
Filename: "{app}\Triage.exe"; Flags: nowait runasoriginaluser; Check: WizardSilent

[UninstallRun]
Filename: "{sys}\net.exe"; Parameters: "stop TriageDesk"; Flags: runhidden; RunOnceId: "svcstop"
Filename: "{sys}\sc.exe"; Parameters: "delete TriageDesk"; Flags: runhidden; RunOnceId: "svcdel"
Filename: "{cmd}"; Parameters: "/c rmdir /s /q ""{sys}\config\systemprofile\AppData\Local\TriageDesk"""; Flags: runhidden; RunOnceId: "svckeys"
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""Triage"""; Flags: runhidden; RunOnceId: "fw"
Filename: "{sys}\taskkill.exe"; Parameters: "/IM Triage.exe /F"; Flags: runhidden; RunOnceId: "kill"
Filename: "{sys}\schtasks.exe"; Parameters: "/Delete /TN ""Triage Network Repair"" /F"; Flags: runhidden; RunOnceId: "repairtask"

[Code]
// The Microsoft Store copy is installed for this user (its package folder exists). Windows/Store/store.json's family name.
function OfferStoreMove: Boolean;
begin
  Result := (not WizardSilent) and DirExists(ExpandConstant('{localappdata}\Packages\RetroGamingInsider.Triage_4drpkgeccqaw4'));
end;

// The prompt service keeps Triage.exe open: stop it (net stop waits until it has) before the files are replaced.
function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  R: Integer;
begin
  Exec(ExpandConstant('{sys}\net.exe'), 'stop TriageDesk', '', SW_HIDE, ewWaitUntilTerminated, R);
  Result := '';
end;
