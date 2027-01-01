"""Everything Triage can do, once. `python3 Tools/guide/make.py` writes it out for the apps, the README, and the website.

An entry: E(id, title, what it does, where it is, how=..., new=..., keys=...)
  where: desk("tool:rewind"), mac(...), win(...), phone("tool:exposure"). A place left out means it isn't on that device;
         "" means it's there but has no page of its own to open.
  how:   the steps, when it needs any.   new: the version it came in.   keys: (Mac, Windows).
  {c} is Mac, PC, or computer; {trash} is Trash or Recycle Bin; {bar} is menu bar or tray; {phone} is iPhone or phone.
"""

def desk(r): return {"mac": r, "win": r}
def mac(r): return {"mac": r}
def win(r): return {"win": r}
def phone(r): return {"ios": r, "android": r}
def ios(r): return {"ios": r}
def android(r): return {"android": r}

SECTIONS = []
def S(title, *entries): SECTIONS.append({"title": title, "items": list(entries)})
def E(id, title, what, *where, how=None, new=None, keys=None):
    on = {}
    for w in where: on.update(w)
    e = {"id": id, "title": title, "what": what, "on": on}
    if how: e["how"] = [how] if isinstance(how, str) else how
    if new: e["new"] = new
    if keys: e["keys"] = {k: v for k, v in zip(("mac", "win"), keys) if v}
    return e

S("The basics",
  E("home", "Home", "How your {c} is, in one sentence. Anything that needs you comes first, with the button that deals with it.", desk("home"), phone("home")),
  E("heart", "Heart", "One heart rate for the whole {c}, from its processor, memory, heat, storage, and battery. A calm {c} beats slowly. A strained one beats fast, and Heart says why.",
    desk("heart"), phone("heart"), how="Press the pulse on Home to open it. Press a reading to see what's behind it."),
  E("search", "Say what you want", "Finds files (“pdfs from last week”), does math, converts money (“100 usd to eur”), and does things for you (“quit chrome”, “wifi off”, “theme xp”).",
    desk("search"), keys=("⌘K", "Ctrl+K")),
  E("search-anywhere", "Search from any app", "The same search, floating over whatever you're doing.", desk(""), keys=("⌥Space", "Alt+Space")),
  E("undo", "Undo", "Takes back the last thing Triage did: files moved, cleared, or renamed. Your phone can take back a change for a day.", desk(""), phone("alerts"), keys=("⌘Z", "Ctrl+Z")),
  E("tour", "The quick tour", "A minute or two through the main pages. There's also one for only what's new.", desk(""), phone(""), how="It's at the top of the guide."),
)

S("When it's slow",
  E("apps", "Apps", "What's running, counted under the app it belongs to, so a browser's 30 processes show up as one. Quit any of them.", desk("apps"), phone("tool:apps")),
  E("startup", "Startup Items", "What opens by itself when your {c} starts, with a switch for each.", desk("tool:startup"), phone("tool:startup")),
  E("network", "Network by App", "Which app is using the internet, and how much.", desk("tool:network"), phone("tool:network")),
  E("xray", "Process X-Ray", "Everything about one running program: what started it, who made it, and what it's doing.", desk("tool:xray"), new="1.1.23"),
  E("history", "Health History", "How hard your {c} worked over the last days, and what was behind each busy stretch.", desk("tool:history"), phone("tool:history")),
  E("overlay", "Game Overlay", "Frames a second, temperatures, and more, over your game.", win("tool:overlay"), how="Your phone can show the same numbers beside your keyboard: Tools › Game Stats."),
  E("game", "Game Stats", "Frames a second and temperatures from your PC while you play. Prop the {phone} beside your keyboard.", phone("tool:game")),
)

S("When it's full",
  E("clean", "Free Up Space", "What could go, biggest first. The safe ones are ticked for you, and nothing leaves until you press the button.", desk("clean"), phone("tool:space"),
    how="Your files go to the {trash} first, so you can undo. You get the space back when it's emptied."),
  E("diskmap", "Disk Map", "What's biggest on your disk, as a map you can press into.", desk("tool:diskmap"), phone("tool:diskmap")),
  E("duplicates", "Duplicate Finder", "Files that are truly the same, whatever they're called. It always keeps one.", desk("tool:duplicates"), phone("tool:dupes")),
  E("forgotten", "Forgotten Files", "Big files nobody has opened in a long time.", desk("tool:forgotten"), phone("tool:forgotten")),
  E("uninstaller", "App Uninstaller", "Removes an app and what it leaves behind.", desk("tool:uninstaller"), phone("tool:uninstall")),
  E("browsers", "Browser Cleanup", "Clears each browser's cache or cookies, and shows which extensions can read every site. Passwords, bookmarks, and history stay.", desk("tool:browsers"), phone("tool:browsers")),
)

S("Files",
  E("files", "Files", "Your folders, cloud drives, disks, and servers, with real previews, filters, sorting, and groups.", desk("files"), phone("files")),
  E("delete-check", "Can I delete this?", "Pick any file and Triage says whether it's safe to delete, and why.", desk("files"), how="It's in Preview, on the right."),
  E("two-panes", "Two folders side by side", "Drag between them.", desk("files"), keys=("⌘D", None)),
  E("servers", "Servers and network drives", "Windows PCs, network drives, and shared Macs, kept in the Files sidebar.", mac("files")),
  E("phone-files", "Your phone's files", "See a paired phone's files from your {c}, when the phone shares them.", desk("files"), new="1.1.14", how="On the phone, open Files and choose the phone. Sharing them is a switch there."),
  E("send", "Send files to your {c}", "Photos and files go straight from your {phone} to your {c}.", phone("files"), how="Use the menu at the top of Files, or Share in any app."),
  E("tidy", "Tidy Downloads", "Sorts loose downloads into folders by kind.", desk("tool:tidy"), phone("tool:tidy")),
  E("autopilot", "Folder Autopilot", "Rules that keep folders tidy by themselves, like moving old screenshots off the desktop.", desk("tool:autopilot"), phone("tool:autopilot")),
  E("rename", "Batch Rename", "Renames many files at once, with patterns, numbers, and find and replace.", desk("tool:rename"), phone("tool:rename")),
  E("pdf", "PDF Editor", "Sign, fill in, mark up, black out, and rearrange pages.", desk("tool:pdf"), phone("tool:pdf")),
  E("converter", "Converter", "Pictures, documents, sound, and video, turned into another kind. Many at once.", desk("tool:converter"), phone("tool:convert")),
  E("clipboard", "Clipboard", "What you copied, searchable, with the ones you pinned.", desk("tool:clipboard"), phone("tool:clips"), keys=("⌥⇧V from any app", "Alt+Shift+V from any app")),
  E("grab", "Copy text from the screen", "Drag over words in a video, a picture, or a call, and they're copied.", desk("tool:clipboard"), keys=("⌘⇧2", "Ctrl+Shift+2")),
)

S("Your {c}",
  E("hardware", "Hardware", "The chip, memory, network, battery, and disk, and how each is doing.", desk("hardware")),
  E("sensors", "Temperatures and Fans", "How hot it is, how fast the fans spin, and how hard the graphics chip is working, and for which app.", desk("tool:sensors"), phone("tool:sensors")),
  E("drives", "Drive Health", "How worn each drive is, its temperature, and any errors.", desk("tool:diskhealth"), phone("tool:drives")),
  E("sound", "Sound Mixer", "A volume for every app.", desk("tool:sound"), phone("tool:sound")),
  E("wifi", "Wi-Fi", "Your network, how strong it is here, and the others nearby.", desk("tool:wifi"), phone("tool:wifi")),
  E("ports", "Servers and Ports", "What's listening on your {c}, and your Docker containers, each with a way to stop it.", desk("tool:ports"), phone("tool:ports")),
  E("crashes", "Crash History", "What crashed or froze, when, and why, in plain words.", desk("tool:crashes"), phone("tool:crashes")),
  E("rewind", "Rewind", "What happened on your {c}, and when: while you were away, last night, or right before a crash.", desk("tool:rewind"), new="1.1.24"),
  E("stats", "Your Stats", "What Triage has done for you, by day, week, month, and year.", desk("tool:stats"), phone("tool:stats"), new="1.1.22"),
  E("bar", "The {bar}", "Your {c}'s pulse and the numbers you pick, always in view. Press it for readings, Wi-Fi, Bluetooth, and sound.", mac("settings:menubar"), win("settings:tray"), how="Closing the window keeps Triage running there."),
  E("power", "Sleep, Display Off, and Keep Awake", "From the couch, or from anywhere.", phone("tools")),
)

S("Privacy and safety",
  E("exposure", "Exposure Map", "What other devices, and the whole internet, can reach on your {c}, what lets them in, and how to close it.", desk("tool:exposure"), phone("tool:exposure"), new="1.1.25"),
  E("live", "Live Connections", "Who every app is talking to right now, and what's worth a second look.", desk("tool:live"), new="1.1.24"),
  E("sweep", "Secrets Sweep", "Finds passwords and keys left lying around in projects, command history, Downloads, and what AI agents wrote down.", desk("tool:sweep"), new="1.1.22"),
  E("guard", "Agent Guard", "Rules for the AI agents on your {c}, a record of what they did, and a warning when something changes their settings.", desk("tool:guard"), new="1.1.21"),
  E("camera", "Camera and Mic", "Which app has your camera or microphone on, and which ones had it before.", desk("tool:privacy"), phone("tool:privacy")),
  E("connection-log", "Connection Log", "Every time a phone connected, what it did, and why it failed when it didn't.", mac("settings:phone/Connection log"), win("settings:log"), phone("log")),
  E("lock", "Lock the app", "Triage asks for your face, your fingerprint, or your PIN before it opens.", phone("settings:general"), how="Settings › This phone, under Security."),
)

S("Alerts",
  E("alerts", "Alerts", "Pick what to watch, like heat, a full disk, or a busy processor, and hear about it on your {c} and every paired phone.", desk("tool:alerts"), phone("alerts"), new="1.1.14"),
  E("webhooks", "Webhooks", "Sends your alerts to Slack, Discord, or an address of your own.", desk("settings:ai/Webhooks"), new="1.1.27",
    how=["Make a webhook in Slack or Discord, and copy its address.", "Paste it in Settings › AI › Webhooks, and press Add.", "Press Test. It should show up within a few seconds."]),
)

S("Your phone",
  E("pair", "Connect your phone", "See and run your {c} from the couch, or from anywhere.", desk("settings:phone"), phone("settings:computer"),
    how=["On the {c}, open Settings › Phone and choose what your phone can do.", "Open Triage on the phone, on the same Wi-Fi.", "Type the 6-digit code the {c} shows."]),
  E("away", "Ready for away?", "Checks that your phone can reach your {c} once you leave home, with a fix for each problem.", desk("settings:phone/Ready for away?")),
  E("remote", "Remote", "Your {c}'s screen on your {phone}, with a trackpad and a full keyboard.", phone("remote"),
    how=["Cursor moves the pointer. Finger clicks right where you tap.", "On the trackpad: tap to click, two-finger tap to right-click, two fingers to scroll.", "Pinch to zoom. Half-fold a folding phone for the screen above and the keyboard below."]),
  E("terminal", "Terminal", "Your {c}'s command line on your phone, with Docker logs, a shell in a container, and Compose. What you start keeps running after you leave.", desk("settings:phone/Terminal"), phone("tool:terminal"), new="1.1.26",
    how=["On the {c}, open Settings › Phone › Terminal and switch it on next to the phone's name. The phone needs Full control.", "On the phone, open Tools › Terminal and unlock it with your face, your fingerprint, or your PIN."]),
  E("widgets", "Home screen widgets", "Your {c}'s pulse, storage, and more, without opening the app.", ios(""), android("widgets"), how="Touch and hold the home screen, add a widget, and pick Triage."),
  E("switch", "More than one computer", "Press the computer's name at the top to switch, or to change its volume, put it to sleep, or turn off its display.", phone("home")),
)

S("AI",
  E("ai-alerts", "Know when an AI is waiting", "Your phone buzzes when Claude Code, Codex, or another agent needs a password, an answer, or a yes.", desk("settings:ai"), phone("alerts"),
    how="It waits until you've stepped away from your {c}, so your desk stays quiet."),
  E("ai-answer", "Answer it from your phone", "Approve, deny, or reply, and the agent carries on.", desk("settings:ai"), phone("alerts"), new="1.1.14"),
  E("connector", "Let your AI use Triage", "Ask Claude, Codex, and others why your {c} is slow, what's filling it, or what happened last night. Each one starts by looking only.", desk("settings:ai"), new="1.1.20",
    how=["Open Settings › AI and switch on “Let AI apps use Triage”.", "Press Connect next to yours."]),
  E("scripts", "Triage in a script", "Use Triage from a terminal or a script. “triage overview” says how your {c} is, “triage quit-app Chrome” quits an app, and “triage ask-person” asks you something, on your phone too, and waits for the answer.", desk("settings:ai/Scripts"), new="1.1.27",
    how=["Open Settings › AI › Scripts and switch it on.", "Run `triage tools` to see everything it can do."]),
)

S("How it looks",
  E("themes", "Themes", "16 looks, from Windows 95 and Aqua to a paper planner. Each one changes everything, down to the buttons.", desk("settings:appearance"), phone("settings:appearance"), new="1.1.16"),
  E("slumber", "Slumber Party", "A translucent pink case from 1998, with a mirror, lip gloss tubes, and your {c}'s name in beads.", desk("settings:appearance"), phone("settings:appearance"), new="1.1.19"),
  E("colors", "Your own colors and size", "Buttons, highlights, text size, and spacing, in any color on the wheel.", desk("settings:appearance")),
  E("background", "Your own background", "Any color under everything. If words would be hard to read on it, Triage uses its nearest readable shade.", mac("settings:appearance/Colors"), win("settings:appearance/Background"), phone("settings:appearance"), new="1.1.29",
    how="Pick a color, or the rainbow circle for a wheel with every other one."),
  E("wallpaper", "Wallpaper", "Five made for Triage, like a hard disk with its lid off and a waiting room full of computers that don't feel well, or a picture of your own.", desk("settings:appearance/Wallpaper"), phone("settings:appearance"), new="1.1.29"),
  E("invert", "Invert colors", "Light and dark trade places, or everything turns over like a photo negative.", mac("settings:appearance/Colors"), win("settings:appearance/Background"), phone("settings:appearance"), new="1.1.29"),
  E("show-hide", "Show and hide", "Pick what's on Home and in the sidebar. On the phone, pick your tools too.", desk("settings:appearance"), phone("settings:appearance")),
  E("pins", "Keep a tool close", "Pin the tools you use most.", desk("utilities"), phone("tools"), how="Right-click a tool on your {c}, or touch and hold it on your phone."),
)

S("If something's wrong",
  E("wont-connect", "Your phone won't connect", "Check that Triage is open on your {c}, that access is on in its Settings › Phone, and that no VPN is running.", desk("settings:phone"), phone("log"), how="The Connection Log says why it failed."),
  E("black", "The screen is black", "Tap it to wake your {c}. If it stays black, look in the Connection Log.", phone("log")),
  E("paid", "You paid and it's still locked", "Paste the key from your receipt email under your plan in Settings.", desk("settings:plan"), phone("settings:pro")),
  E("contact", "Ask a person", "Write to hello@triage.fyi. A person answers.", desk("settings:advanced"), phone("settings:help")),
)

KEYS = {
  "mac": [("⌘K", "Search"), ("⌥Space", "Search from any app"), ("⌘1 to ⌘6", "Home to Tools, in order"), ("⌘[ and ⌘]", "Back and forward"), ("⌘Z", "Undo"), ("⌘D", "Two folders side by side"),
          ("F5 and F6", "Copy or move to the other folder"), ("Space", "Preview a file"), ("⌘⌫", "Move to the Trash"), ("⇧⌘N", "New folder"), ("⇧⌘.", "Hidden files"), ("⌘⇧2", "Copy text from the screen"),
          ("⌥⇧V", "Things you copied"), ("⌘,", "Settings"), ("⇧⌘/", "This guide")],
  "win": [("Ctrl+K", "Search"), ("Alt+Space", "Search from any app"), ("Ctrl+1 to 6", "Home to Tools, in order"), ("Alt+Left and Alt+Right", "Back and forward"), ("Ctrl+Z", "Undo"), ("Ctrl+B", "Hide or show the sidebar"),
          ("Ctrl+Shift+2", "Copy text from the screen"), ("Alt+Shift+V", "Things you copied"), ("Ctrl+comma", "Settings"), ("F1", "This guide")],
}

# the phones' quick tour: an entry, and what to say on its card
PHONE_TOUR = [
  ("home", "Welcome to Triage", "Home says how your {c} is, in one sentence. If something needs you, it's at the top with the button that fixes it."),
  ("remote", "Its screen, in your hand", "Remote shows your {c}'s screen, with a trackpad and a full keyboard under it."),
  ("files", "Its files", "Browse, open, send, and share. You can ask in plain words, like “pdfs from last month”."),
  ("pins", "Tools", "Free up space, quit a slow app, sign a PDF, and more. Touch and hold one to pin it to the top."),
  ("alerts", "It can tap you", "Heat, a full disk, or an AI waiting for your answer. Pick what's worth a buzz."),
  ("themes", "Make it yours", "16 looks. Match your {c}, or pick your own."),
  ("home", "That's the tour", "Everything else is in Settings › Help, and each line there takes you to its page."),
]
