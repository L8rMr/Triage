# Triage for Windows on the Microsoft Store

Store ID **9PH23BJ2138M** · Package family name `RetroGamingInsider.Triage_4drpkgeccqaw4`
Identity `RetroGamingInsider.Triage` / `CN=8200BDCD-1ED2-4E88-950C-962DE0B3A81B` · Publisher display name: whatever
`Windows/Store/store.json` says (change it there only; it has to match Partner Center).

## The package

- CI: `.github/workflows/store.yml` runs on pushes and PRs to `integrate/all` and `main`, on `v*` tags, and by hand
  (Actions › Microsoft Store package › Run workflow, with an optional version).
- Artifact **Triage-Store.msixupload**: x64 + arm64 bundle, unsigned (the Store signs it). Upload it as is in Partner
  Center › Triage › Submission › Packages.
- Version: the `v1.2.0` tag, or the version typed when run by hand, or `CFBundleShortVersionString` in
  `Resources/Info.plist`. The package is `A.B.C.0`. Each upload has to be higher than the last one, so bump it or tag.
- Local build on a Windows PC (needs the .NET 8 SDK, the Windows SDK, and Python with Pillow):
  `pwsh Windows/Store/build-msix.ps1 -Version 1.2.0 -TestSign`

### What the Store copy does differently (`-p:TriageStore=true`, the `STORE` constant)

| | Desktop installer (TriageSetup.exe) | Store package |
|---|---|---|
| Updates | Built-in updater (GitHub releases) | Off. The Store updates it; Settings › General shows "Open in Store" |
| `triage://` links | HKCU keys written on every launch | `windows.protocol` in the manifest |
| Open at sign-in | HKCU Run key | `windows.startupTask` (`TriageAtSignIn`, off until turned on in Settings) |
| `triage` command | `triage.cmd` → Triage.exe | Same shim, pointing at the `triage.exe` app alias (the real exe moves with every update) |
| Firewall | netsh rules + the "Triage Network Repair" task (admin, at install) | `windows.firewallRules` in the manifest (TCP 52384, UDP 52385, UDP 5353). No repair task |
| Pro | License key, Paddle "Buy" button | Same. Non-game apps may use their own commerce (Store policy 10.8.2) |

### Things the Store checks, and how they're handled

- **No admin needed.** Triage runs as the signed-in user (`asInvoker`). Two optional buttons still ask Windows for
  permission (UAC), only when clicked: Settings › iPhone › "Fix" for the firewall/Public network, and toggling another
  app's all-users Startup Item. Everything else works without them.
- **`runFullTrust`** (restricted): it's a Win32/WPF desktop app.
- **`unvirtualizedResources`** (restricted, needs the justification below): Triage is a system utility. Startup Items,
  the `triage` command on PATH, AI tool settings (`~/.claude`) and its own data must reach the real registry and AppData,
  not a private per-package copy.
- **UPnP / NAT-PMP**: plain UDP to the user's own router (port mapping for the paired iPhone). No raw sockets, no drivers,
  no services.
- **Startup task**: disabled by default; only the person turns it on.

## Partner Center: what to click

1. **Product setup / Pricing**: Free (Triage Pro is sold on triage.fyi with a license key). Markets: all.
2. **Properties**: Category **Utilities & tools**, subcategory none. Privacy policy URL https://triage.fyi/privacy/.
   Website https://triage.fyi. Support contact hello@triage.fyi.
   - System requirements: Windows 10 1809 or later, x64 or Arm64.
   - Product declarations: check "This product has been tested to meet accessibility guidelines" only if you have.
     Leave "depends on non-Microsoft drivers or NT services" unchecked.
3. **Age ratings** (IARC questionnaire): category *Utility/Productivity*. No violence, sex, language, gambling or
   controlled substances. "Users can interact or exchange content": **No** (remote control is only between the user's
   own paired devices; no chat, no user-to-user content). "Shares location": **No**. "Digital purchases": **Yes**
   (Triage Pro). Expected rating: 3+ / Everyone.
4. **Packages**: upload `Triage-Store.msixupload` from the latest green `Microsoft Store package` run.
   Device families: Desktop only.
5. **Submission options › Restricted capabilities**: paste the justifications below.
6. **Notes for certification**: paste the reviewer notes below.
7. **Store listing (English)**: paste the text below, add the screenshots from `Store/screenshots/` in order, and the
   1:1 app tile icon (300x300) from `Resources/AppIcon-1024.png`.

### Restricted capability justifications

- `runFullTrust`: Triage is a WPF desktop application (Win32). It reads system performance counters, lists and closes
  processes, manages files and startup items, and runs a local server for the user's paired iPhone.
- `unvirtualizedResources`: Triage is a system utility. Its Startup Items tool turns other apps' sign-in entries on and
  off (HKCU Run keys and the Startup folder), it adds a `triage` command to the user's PATH for terminal and AI-agent
  use, and it adds a short note to AI coding tools' settings under the user profile when asked. With write
  virtualization these changes would land in a private per-package copy and do nothing.

### Notes for certification (reviewers)

> Triage is a PC health monitor, file manager, and toolkit. It runs as the signed-in user and never needs administrator
> rights to work.
>
> **Remote access is between the user's own devices only.** Triage can let the user's own iPhone (the Triage iPhone
> app) see and control this PC. It's off until the user turns it on in Settings › iPhone, and a phone only gets in
> after the user types a 6-digit code shown on this PC's screen. There's no account and no relay through our servers;
> the phone connects straight to the PC, encrypted end to end. No one else can connect, and there is no way to reach
> other people's PCs. The inbound firewall rules (TCP 52384, UDP 52385, UDP 5353 for Bonjour on the local network) exist
> only for that paired phone. The app also asks the user's router for a port mapping (UPnP/NAT-PMP) when "From anywhere"
> is on.
>
> **How to test:** every feature is unlocked for 14 days on first launch (Pro trial), no key or purchase needed. After
> the trial, the free parts stay free (Heart, Checkup, Home, Files, safe cleanup). Without an iPhone, you can review
> Settings › iPhone (pairing code and status) and every other page; remote control needs the Triage iPhone app from the
> App Store. A license key is not needed for review; if you want one, write to hello@triage.fyi.
>
> **Purchases:** Triage Pro is a one-time license ($39, with a year of updates) sold on https://triage.fyi through
> Paddle; the app only opens that web page and accepts the key from the receipt email. Updates come only from the
> Microsoft Store: the built-in updater of our direct-download version is not in this build. Because the Store keeps the
> app up to date, a key whose year of updates has ended runs this copy on the free plan until it's renewed ($19 a year);
> the app says so 30, 7, and 1 days ahead.
>
> Optional buttons that show a Windows permission prompt (UAC), only when the user clicks them: Settings › iPhone ›
> "Fix" (marks a Public network Private and opens the firewall for Triage) and changing another app's all-users
> startup entry in Startup Items.

## Store listing text

**Product name:** Triage

**Short description** (Store limit ~270 characters):

> Your PC gets a heartbeat. Triage turns processor, memory, heat, disk, and battery into one heart rate, then gives you
> a fast file manager, 18 everyday tools, and 10 themes, with your iPhone as the remote.

**Description:**

> Triage gives your PC a pulse. One heart rate, built from processor, memory, heat, disk, and battery, drawn like a
> bedside monitor: calm when your PC is idle, racing when something's working it hard. Click the line to see what's
> behind it and fix it.
>
> Then it does the jobs you'd otherwise need five apps for.
>
> HEART AND CHECKUP
> • One bpm for your whole PC, in the tray and on Home
> • Every app with its CPU, memory, and a quit button
> • A checkup that tells you, in plain words, what's slowing things down
>
> FILES
> • A fast file manager: list or icons, columns, filters, previews
> • "Can I delete this?" answers before you clear anything
> • Free Up Space, Disk Map, Duplicate Finder, and Forgotten Files. Everything goes to the Recycle Bin first, with Undo
>
> TOOLS
> • Smart search: "pdfs from last week", "100 usd to eur", "quit chrome"
> • Clipboard history, Tidy Downloads, Batch Rename, Folder Autopilot, Converter
> • PDF Editor: edit text in scanned PDFs, sign, redact, export
> • Startup Items, App Uninstaller, Drive Health, Network by App, Dev Servers & Ports, Wi-Fi, Sound Mixer
>
> YOUR IPHONE AS THE REMOTE (Pro)
> • Pair once with a 6-digit code; then check vitals, files, and apps, or see and control the screen, from anywhere
> • Straight from your phone to your PC, encrypted end to end. No account, no servers in between
> • AI alerts: when Claude Code or another agent is stuck at a prompt, your iPhone buzzes
>
> MAKE IT YOURS
> • 10 themes: Triage, Apple Pro, Aqua, Windows 95, Windows XP, Windows 11, Macintosh, GNOME, Braun, and Phosphor CRT
>
> Free: Heart, Checkup, the tray pulse, Home, Files, and safe cleanup, for good. Every feature is on for 14 days.
> Triage Pro ($39, once) adds iPhone remote control, AI alerts, and every tool and theme, with 12 months of updates.
> The Store keeps Triage up to date, so after those 12 months Pro needs a $19-a-year renewal; until then it's the free plan.

**What's new in this version:**

> First release on the Microsoft Store. Updates now come straight from the Store.

**Product features** (up to 20, one per line):

- One heart rate for your whole PC, live in the tray
- See every app's CPU and memory, and quit the heavy ones
- Plain-English checkup of what's slowing your PC
- Fast file manager with previews and "Can I delete this?" answers
- Free Up Space, Disk Map, Duplicate Finder, Forgotten Files
- Everything you clear goes to the Recycle Bin first, with Undo
- Smart search: files, math, currency, and actions from one box
- Clipboard history and Tidy Downloads
- PDF Editor: edit scanned text, sign, redact
- Startup Items, App Uninstaller, Drive Health
- Network by App, Dev Servers & Ports, Wi-Fi, Sound Mixer
- Control this PC from your own iPhone, paired with a code
- End-to-end encrypted, device to device, no account
- AI alerts: your iPhone buzzes when an AI agent needs you
- 10 themes, from Windows 95 to a phosphor CRT

**Search terms** (up to 7): system monitor, file manager, disk cleanup, remote desktop iPhone, startup manager,
clipboard history, PDF editor

**Copyright:** © 2026 Alen Lvovich

**Privacy policy:** https://triage.fyi/privacy/ · **Website:** https://triage.fyi · **Support:** hello@triage.fyi

## Screenshots

`Store/screenshots/` has 1920x1080 PNGs in Store order, made from the Windows CI page shots (the `shots` branch,
`windows/`) by `Windows/Store/make-screenshots.py`:

| File | Shows |
|---|---|
| 01-home.png | Home: heart, storage, memory at a glance |
| 02-heart.png | The heart monitor |
| 03-files.png | Files |
| 04-free-up-space.png | Free Up Space |
| 05-iphone.png | Settings › iPhone (pairing and remote access) |
| 06-disk-map.png | Disk Map |
| 07-startup-items.png | Startup Items |
| 08-pdf-editor.png | PDF Editor |
| 09-theme-win95.png | The Windows 95 theme |
| 10-theme-dark.png | The Apple Pro dark theme |

Worth recapturing on your own PC before submitting (the CI runner shows a runner's PC name, no network and
"not in this build" for iCloud): **05-iphone** with a phone paired and From anywhere on, **02-heart** with some load, and
**03-files** in a real folder. Capture the Triage window at 150% or 200% display scaling so the Store's 1920x1080 isn't
upscaled, then run:

```
python Windows/Store/make-screenshots.py <folder with the PNGs, same names as the shots branch> Store/screenshots
```

Also nice to add: a photo-style shot of the iPhone controlling the PC (the Store allows up to 10 desktop screenshots;
drop 10-theme-dark for it).

## Testing the package on a PC before submitting

1. Download the **Triage-Store-test-signed** artifact from a green run: `Triage-Store-test.msixbundle` and
   `Triage-Store-test.cer`. The certificate is throwaway, made for that run only, and is not the Store's signature.
2. In an admin PowerShell: `Import-Certificate -FilePath Triage-Store-test.cer -CertStoreLocation Cert:\LocalMachine\TrustedPeople`
3. Uninstall the desktop Triage first (Settings › Apps) so the two copies don't fight over the tray and ports.
4. Double-click the `.msixbundle` (or `Add-AppxPackage Triage-Store-test.msixbundle`).
5. Check: Start menu tile and icon; Settings › General › Open at sign-in (then sign out and in); a `triage://license?key=…`
   link opens Triage; `triage notify "hi"` in a new terminal; pairing your iPhone on Wi-Fi without a firewall prompt.
6. Remove it: `Get-AppxPackage RetroGamingInsider.Triage | Remove-AppxPackage`, and delete the certificate from
   TrustedPeople (`certlm.msc`).

Windows App Certification Kit: CI runs it on the test-signed bundle (artifact **wack-report**) and fails if the overall
result isn't PASS. Its "Blocked executables" test always lists CreateProcess/ShellExecute and words like "cmd" or
"PowerShell" in Triage.exe and WPF's own DLLs: that's informational for full-trust desktop apps and doesn't fail it.
To run it yourself: Start › Windows App Cert Kit › Validate Store App, pick the installed Triage.
