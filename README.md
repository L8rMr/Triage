# Triage

> **License:** Triage is commercial software with published source. You may read it and use the free plan; Pro features need a paid key, and building around the license check or redistributing builds is not allowed. See [LICENSE](LICENSE).

An activity monitor and a file manager in one native SwiftUI Mac app. Your Mac gets a heartbeat: one heart rate built from processor, memory, heat, disk, and battery that speeds up as your Mac works harder, drawn as a real bedside ECG.

## Build & run

```bash
./build.sh            # swift build → build/Triage.app → opens it
```

Needs macOS 14+ and Xcode or the Command Line Tools (Swift 5.9+). Prefer Xcode? `open Package.swift`, pick the Triage scheme, ⌘R. Run from Xcode, Triage copies itself into `~/Applications/Triage.app` so macOS can grant it permissions like Location and Bluetooth.

## Everything it does

<!-- guide -->
<!-- Made from Tools/guide/guide.py by Tools/guide/make.py. Change it there. -->

74 things, in the same order as the guide inside the app (**?** on a computer, **Settings › Help** on a phone). Each name opens its place in the [guide](https://triage.fyi/guide/), which can open the app right there.

### New lately

- **[Your own background](https://triage.fyi/guide/#background)** (1.1.29): Any color under everything. If words would be hard to read on it, Triage uses its nearest readable shade.
- **[Wallpaper](https://triage.fyi/guide/#wallpaper)** (1.1.29): Five made for Triage, like a hard disk with its lid off and a waiting room full of computers that don't feel well, or a picture of your own.
- **[Invert colors](https://triage.fyi/guide/#invert)** (1.1.29): Light and dark trade places, or everything turns over like a photo negative.
- **[Webhooks](https://triage.fyi/guide/#webhooks)** (1.1.27): Sends your alerts to Slack, Discord, or an address of your own.
- **[Triage in a script](https://triage.fyi/guide/#scripts)** (1.1.27): Use Triage from a terminal or a script. “triage overview” says how your computer is, “triage quit-app Chrome” quits an app, and “triage ask-person” asks you something, on your phone too, and waits for the answer.
- **[Terminal](https://triage.fyi/guide/#terminal)** (1.1.26): Your computer's command line on your phone, with Docker logs, a shell in a container, and Compose. What you start keeps running after you leave.
- **[Exposure Map](https://triage.fyi/guide/#exposure)** (1.1.25): What other devices, and the whole internet, can reach on your computer, what lets them in, and how to close it.
- **[Rewind](https://triage.fyi/guide/#rewind)** (1.1.24): What happened on your computer, and when: while you were away, last night, or right before a crash.
- **[Live Connections](https://triage.fyi/guide/#live)** (1.1.24): Who every app is talking to right now, and what's worth a second look.
- **[Process X-Ray](https://triage.fyi/guide/#xray)** (1.1.23): Everything about one running program: what started it, who made it, and what it's doing.
- **[Your Stats](https://triage.fyi/guide/#stats)** (1.1.22): What Triage has done for you, by day, week, month, and year.
- **[Secrets Sweep](https://triage.fyi/guide/#sweep)** (1.1.22): Finds passwords and keys left lying around in projects, command history, Downloads, and what AI agents wrote down.
- **[Agent Guard](https://triage.fyi/guide/#guard)** (1.1.21): Rules for the AI agents on your computer, a record of what they did, and a warning when something changes their settings.
- **[Let your AI use Triage](https://triage.fyi/guide/#connector)** (1.1.20): Ask Claude, Codex, and others why your computer is slow, what's filling it, or what happened last night. Each one starts by looking only.

### The basics

- **[Home](https://triage.fyi/guide/#home)**: How your computer is, in one sentence. Anything that needs you comes first, with the button that deals with it. *Mac, Windows, iPhone, Android.*
- **[Heart](https://triage.fyi/guide/#heart)**: One heart rate for the whole computer, from its processor, memory, heat, storage, and battery. A calm computer beats slowly. A strained one beats fast, and Heart says why. *Mac, Windows, iPhone, Android.*
  Press the pulse on Home to open it. Press a reading to see what's behind it.
- **[Say what you want](https://triage.fyi/guide/#search)**: Finds files (“pdfs from last week”), does math, converts money (“100 usd to eur”), and does things for you (“quit chrome”, “wifi off”, “theme xp”). *Mac, Windows.*
- **[Search from any app](https://triage.fyi/guide/#search-anywhere)**: The same search, floating over whatever you're doing. *Mac, Windows.*
- **[Undo](https://triage.fyi/guide/#undo)**: Takes back the last thing Triage did: files moved, cleared, or renamed. Your phone can take back a change for a day. *Mac, Windows, iPhone, Android.*
- **[The quick tour](https://triage.fyi/guide/#tour)**: A minute or two through the main pages. There's also one for only what's new. *Mac, Windows, iPhone, Android.*
  It's at the top of the guide.

### When it's slow

- **[Apps](https://triage.fyi/guide/#apps)**: What's running, counted under the app it belongs to, so a browser's 30 processes show up as one. Quit any of them. *Mac, Windows, iPhone, Android.*
- **[Startup Items](https://triage.fyi/guide/#startup)**: What opens by itself when your computer starts, with a switch for each. *Mac, Windows, iPhone, Android.*
- **[Network by App](https://triage.fyi/guide/#network)**: Which app is using the internet, and how much. *Mac, Windows, iPhone, Android.*
- **[Process X-Ray](https://triage.fyi/guide/#xray)**: Everything about one running program: what started it, who made it, and what it's doing. *Mac, Windows.*
- **[Health History](https://triage.fyi/guide/#history)**: How hard your computer worked over the last days, and what was behind each busy stretch. *Mac, Windows, iPhone, Android.*
- **[Game Overlay](https://triage.fyi/guide/#overlay)**: Frames a second, temperatures, and more, over your game. *Windows.*
  Your phone can show the same numbers beside your keyboard: Tools › Game Stats.
- **[Game Stats](https://triage.fyi/guide/#game)**: Frames a second and temperatures from your PC while you play. Prop the phone beside your keyboard. *iPhone, Android.*

### When it's full

- **[Free Up Space](https://triage.fyi/guide/#clean)**: What could go, biggest first. The safe ones are ticked for you, and nothing leaves until you press the button. *Mac, Windows, iPhone, Android.*
  Your files go to the Trash or Recycle Bin first, so you can undo. You get the space back when it's emptied.
- **[Disk Map](https://triage.fyi/guide/#diskmap)**: What's biggest on your disk, as a map you can press into. *Mac, Windows, iPhone, Android.*
- **[Duplicate Finder](https://triage.fyi/guide/#duplicates)**: Files that are truly the same, whatever they're called. It always keeps one. *Mac, Windows, iPhone, Android.*
- **[Forgotten Files](https://triage.fyi/guide/#forgotten)**: Big files nobody has opened in a long time. *Mac, Windows, iPhone, Android.*
- **[App Uninstaller](https://triage.fyi/guide/#uninstaller)**: Removes an app and what it leaves behind. *Mac, Windows, iPhone, Android.*
- **[Browser Cleanup](https://triage.fyi/guide/#browsers)**: Clears each browser's cache or cookies, and shows which extensions can read every site. Passwords, bookmarks, and history stay. *Mac, Windows, iPhone, Android.*

### Files

- **[Files](https://triage.fyi/guide/#files)**: Your folders, cloud drives, disks, and servers, with real previews, filters, sorting, and groups. *Mac, Windows, iPhone, Android.*
- **[Can I delete this?](https://triage.fyi/guide/#delete-check)**: Pick any file and Triage says whether it's safe to delete, and why. *Mac, Windows.*
  It's in Preview, on the right.
- **[Two folders side by side](https://triage.fyi/guide/#two-panes)**: Drag between them. *Mac, Windows.*
- **[Servers and network drives](https://triage.fyi/guide/#servers)**: Windows PCs, network drives, and shared Macs, kept in the Files sidebar. *Mac.*
- **[Your phone's files](https://triage.fyi/guide/#phone-files)**: See a paired phone's files from your computer, when the phone shares them. *Mac, Windows.*
  On the phone, open Files and choose the phone. Sharing them is a switch there.
- **[Send files to your computer](https://triage.fyi/guide/#send)**: Photos and files go straight from your phone to your computer. *iPhone, Android.*
  Use the menu at the top of Files, or Share in any app.
- **[Tidy Downloads](https://triage.fyi/guide/#tidy)**: Sorts loose downloads into folders by kind. *Mac, Windows, iPhone, Android.*
- **[Folder Autopilot](https://triage.fyi/guide/#autopilot)**: Rules that keep folders tidy by themselves, like moving old screenshots off the desktop. *Mac, Windows, iPhone, Android.*
- **[Batch Rename](https://triage.fyi/guide/#rename)**: Renames many files at once, with patterns, numbers, and find and replace. *Mac, Windows, iPhone, Android.*
- **[PDF Editor](https://triage.fyi/guide/#pdf)**: Sign, fill in, mark up, black out, and rearrange pages. *Mac, Windows, iPhone, Android.*
- **[Converter](https://triage.fyi/guide/#converter)**: Pictures, documents, sound, and video, turned into another kind. Many at once. *Mac, Windows, iPhone, Android.*
- **[Clipboard](https://triage.fyi/guide/#clipboard)**: What you copied, searchable, with the ones you pinned. *Mac, Windows, iPhone, Android.*
- **[Copy text from the screen](https://triage.fyi/guide/#grab)**: Drag over words in a video, a picture, or a call, and they're copied. *Mac, Windows.*

### Your computer

- **[Hardware](https://triage.fyi/guide/#hardware)**: The chip, memory, network, battery, and disk, and how each is doing. *Mac, Windows.*
- **[Temperatures and Fans](https://triage.fyi/guide/#sensors)**: How hot it is, how fast the fans spin, and how hard the graphics chip is working, and for which app. *Mac, Windows, iPhone, Android.*
- **[Drive Health](https://triage.fyi/guide/#drives)**: How worn each drive is, its temperature, and any errors. *Mac, Windows, iPhone, Android.*
- **[Sound Mixer](https://triage.fyi/guide/#sound)**: A volume for every app. *Mac, Windows, iPhone, Android.*
- **[Wi-Fi](https://triage.fyi/guide/#wifi)**: Your network, how strong it is here, and the others nearby. *Mac, Windows, iPhone, Android.*
- **[Servers and Ports](https://triage.fyi/guide/#ports)**: What's listening on your computer, and your Docker containers, each with a way to stop it. *Mac, Windows, iPhone, Android.*
- **[Crash History](https://triage.fyi/guide/#crashes)**: What crashed or froze, when, and why, in plain words. *Mac, Windows, iPhone, Android.*
- **[Rewind](https://triage.fyi/guide/#rewind)**: What happened on your computer, and when: while you were away, last night, or right before a crash. *Mac, Windows.*
- **[Your Stats](https://triage.fyi/guide/#stats)**: What Triage has done for you, by day, week, month, and year. *Mac, Windows, iPhone, Android.*
- **[The menu bar and tray](https://triage.fyi/guide/#bar)**: Your computer's pulse and the numbers you pick, always in view. Press it for readings, Wi-Fi, Bluetooth, and sound. *Mac, Windows.*
  Closing the window keeps Triage running there.
- **[Sleep, Display Off, and Keep Awake](https://triage.fyi/guide/#power)**: From the couch, or from anywhere. *iPhone, Android.*

### Privacy and safety

- **[Exposure Map](https://triage.fyi/guide/#exposure)**: What other devices, and the whole internet, can reach on your computer, what lets them in, and how to close it. *Mac, Windows, iPhone, Android.*
- **[Live Connections](https://triage.fyi/guide/#live)**: Who every app is talking to right now, and what's worth a second look. *Mac, Windows.*
- **[Secrets Sweep](https://triage.fyi/guide/#sweep)**: Finds passwords and keys left lying around in projects, command history, Downloads, and what AI agents wrote down. *Mac, Windows.*
- **[Agent Guard](https://triage.fyi/guide/#guard)**: Rules for the AI agents on your computer, a record of what they did, and a warning when something changes their settings. *Mac, Windows.*
- **[Camera and Mic](https://triage.fyi/guide/#camera)**: Which app has your camera or microphone on, and which ones had it before. *Mac, Windows, iPhone, Android.*
- **[Connection Log](https://triage.fyi/guide/#connection-log)**: Every time a phone connected, what it did, and why it failed when it didn't. *Mac, Windows, iPhone, Android.*
- **[Lock the app](https://triage.fyi/guide/#lock)**: Triage asks for your face, your fingerprint, or your PIN before it opens. *iPhone, Android.*
  Settings › This phone, under Security.

### Alerts

- **[Alerts](https://triage.fyi/guide/#alerts)**: Pick what to watch, like heat, a full disk, or a busy processor, and hear about it on your computer and every paired phone. *Mac, Windows, iPhone, Android.*
- **[Webhooks](https://triage.fyi/guide/#webhooks)**: Sends your alerts to Slack, Discord, or an address of your own. *Mac, Windows.*
  1. Make a webhook in Slack or Discord, and copy its address.
  2. Paste it in Settings › AI › Webhooks, and press Add.
  3. Press Test. It should show up within a few seconds.

### Your phone

- **[Connect your phone](https://triage.fyi/guide/#pair)**: See and run your computer from the couch, or from anywhere. *Mac, Windows, iPhone, Android.*
  1. On the computer, open Settings › Phone and choose what your phone can do.
  2. Open Triage on the phone, on the same Wi-Fi.
  3. Type the 6-digit code the computer shows.
- **[Ready for away?](https://triage.fyi/guide/#away)**: Checks that your phone can reach your computer once you leave home, with a fix for each problem. *Mac, Windows.*
- **[Remote](https://triage.fyi/guide/#remote)**: Your computer's screen on your phone, with a trackpad and a full keyboard. *iPhone, Android.*
  1. Cursor moves the pointer. Finger clicks right where you tap.
  2. On the trackpad: tap to click, two-finger tap to right-click, two fingers to scroll.
  3. Pinch to zoom. Half-fold a folding phone for the screen above and the keyboard below.
- **[Terminal](https://triage.fyi/guide/#terminal)**: Your computer's command line on your phone, with Docker logs, a shell in a container, and Compose. What you start keeps running after you leave. *Mac, Windows, iPhone, Android.*
  1. On the computer, open Settings › Phone › Terminal and switch it on next to the phone's name. The phone needs Full control.
  2. On the phone, open Tools › Terminal and unlock it with your face, your fingerprint, or your PIN.
- **[Home screen widgets](https://triage.fyi/guide/#widgets)**: Your computer's pulse, storage, and more, without opening the app. *iPhone, Android.*
  Touch and hold the home screen, add a widget, and pick Triage.
- **[More than one computer](https://triage.fyi/guide/#switch)**: Press the computer's name at the top to switch, or to change its volume, put it to sleep, or turn off its display. *iPhone, Android.*

### AI

- **[Know when an AI is waiting](https://triage.fyi/guide/#ai-alerts)**: Your phone buzzes when Claude Code, Codex, or another agent needs a password, an answer, or a yes. *Mac, Windows, iPhone, Android.*
  It waits until you've stepped away from your computer, so your desk stays quiet.
- **[Answer it from your phone](https://triage.fyi/guide/#ai-answer)**: Approve, deny, or reply, and the agent carries on. *Mac, Windows, iPhone, Android.*
- **[Let your AI use Triage](https://triage.fyi/guide/#connector)**: Ask Claude, Codex, and others why your computer is slow, what's filling it, or what happened last night. Each one starts by looking only. *Mac, Windows.*
  1. Open Settings › AI and switch on “Let AI apps use Triage”.
  2. Press Connect next to yours.
- **[Triage in a script](https://triage.fyi/guide/#scripts)**: Use Triage from a terminal or a script. “triage overview” says how your computer is, “triage quit-app Chrome” quits an app, and “triage ask-person” asks you something, on your phone too, and waits for the answer. *Mac, Windows.*
  1. Open Settings › AI › Scripts and switch it on.
  2. Run `triage tools` to see everything it can do.

### How it looks

- **[Themes](https://triage.fyi/guide/#themes)**: 16 looks, from Windows 95 and Aqua to a paper planner. Each one changes everything, down to the buttons. *Mac, Windows, iPhone, Android.*
- **[Slumber Party](https://triage.fyi/guide/#slumber)**: A translucent pink case from 1998, with a mirror, lip gloss tubes, and your computer's name in beads. *Mac, Windows, iPhone, Android.*
- **[Your own colors and size](https://triage.fyi/guide/#colors)**: Buttons, highlights, text size, and spacing, in any color on the wheel. *Mac, Windows.*
- **[Your own background](https://triage.fyi/guide/#background)**: Any color under everything. If words would be hard to read on it, Triage uses its nearest readable shade. *Mac, Windows, iPhone, Android.*
  Pick a color, or the rainbow circle for a wheel with every other one.
- **[Wallpaper](https://triage.fyi/guide/#wallpaper)**: Five made for Triage, like a hard disk with its lid off and a waiting room full of computers that don't feel well, or a picture of your own. *Mac, Windows, iPhone, Android.*
- **[Invert colors](https://triage.fyi/guide/#invert)**: Light and dark trade places, or everything turns over like a photo negative. *Mac, Windows, iPhone, Android.*
- **[Show and hide](https://triage.fyi/guide/#show-hide)**: Pick what's on Home and in the sidebar. On the phone, pick your tools too. *Mac, Windows, iPhone, Android.*
- **[Keep a tool close](https://triage.fyi/guide/#pins)**: Pin the tools you use most. *Mac, Windows, iPhone, Android.*
  Right-click a tool on your computer, or touch and hold it on your phone.

### If something's wrong

- **[Your phone won't connect](https://triage.fyi/guide/#wont-connect)**: Check that Triage is open on your computer, that access is on in its Settings › Phone, and that no VPN is running. *Mac, Windows, iPhone, Android.*
  The Connection Log says why it failed.
- **[The screen is black](https://triage.fyi/guide/#black)**: Tap it to wake your computer. If it stays black, look in the Connection Log. *iPhone, Android.*
- **[You paid and it's still locked](https://triage.fyi/guide/#paid)**: Paste the key from your receipt email under your plan in Settings. *Mac, Windows, iPhone, Android.*
- **[Ask a person](https://triage.fyi/guide/#contact)**: Write to hello@triage.fyi. A person answers. *Mac, Windows, iPhone, Android.*

### Keys on a Mac

**⌘K** Search · **⌥Space** Search from any app · **⌘1 to ⌘6** Home to Tools, in order · **⌘[ and ⌘]** Back and forward · **⌘Z** Undo · **⌘D** Two folders side by side · **F5 and F6** Copy or move to the other folder · **Space** Preview a file · **⌘⌫** Move to the Trash · **⇧⌘N** New folder · **⇧⌘.** Hidden files · **⌘⇧2** Copy text from the screen · **⌥⇧V** Things you copied · **⌘,** Settings · **⇧⌘/** This guide

### Keys on Windows

**Ctrl+K** Search · **Alt+Space** Search from any app · **Ctrl+1 to 6** Home to Tools, in order · **Alt+Left and Alt+Right** Back and forward · **Ctrl+Z** Undo · **Ctrl+B** Hide or show the sidebar · **Ctrl+Shift+2** Copy text from the screen · **Alt+Shift+V** Things you copied · **Ctrl+comma** Settings · **F1** This guide
<!-- /guide -->

Every destructive action goes to the Trash first and shows an **Undo**. Your disk gets the space back when the Trash is emptied; Free Up Space offers to do that for you, now or after 7 days. Nothing leaves your Mac, except the currency rates lookup (open.er-api.com).

## Light on your Mac

Readings slow to every 5 seconds when no window is showing, and the heart line stops drawing when nobody can see it. Settings › Advanced shows how much memory Triage itself is using, and an optional usage log writes its CPU and memory once a minute.

## Notes

- Without root, macOS hides CPU and memory for root-owned processes (kernel_task, WindowServer). Everything you run is counted.
- Triage works straight away. macOS asks for each extra the first time you open the feature that needs it: folders in Files or Free Up Space, Location in Wi-Fi (to show network names), Bluetooth in Connectivity, audio in Sound Mixer. Screen Recording and Accessibility are asked for together in Settings › Phone, because your iPhone needs them and can't grant them later.
- Closing the window keeps Triage in the menu bar. Quit from the menu bar panel.

## Fonts

The theme fonts in `Resources/Fonts` are open-licensed and ship with their licenses: VT323, Space Grotesk, and Silkscreen under the SIL Open Font License 1.1, and Ubuntu under the Ubuntu Font Licence 1.0.
