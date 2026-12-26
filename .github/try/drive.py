"""Uses the real Triage window the way a person does. drive.py "<theme ...> [only=part,part]" <out>"""
import sys, os, time, json, re, random, subprocess, threading, ctypes, shutil, traceback
from ctypes import wintypes as W
ctypes.windll.shcore.SetProcessDpiAwareness(2)
import psutil, win32file, win32gui, win32con, win32process, win32api, comtypes, comtypes.client
from PIL import Image, ImageGrab, ImageDraw
comtypes.client.GetModule("UIAutomationCore.dll")
from comtypes.gen import UIAutomationClient as U
uia = comtypes.client.CreateObject("{ff48dba4-60ef-4201-aa87-54103eef594e}", interface=U.IUIAutomation)
args = sys.argv[1].split(); ONLY = next((a[5:].split(",") for a in args if a.startswith("only=")), None)
FULL = next((a[5:].split(",") for a in args if a.startswith("full=")), []); THEMES = [a for a in args if "=" not in a]; OUT = sys.argv[2]; EXE = r"D:\app\Triage.exe"; T0 = time.time(); LIMIT = 1950
NAMES = {"vitalos":"Triage","apple":"Apple Pro","aqua":"Aqua","win95":"Windows 95","xp":"Windows XP","win11":"Windows 11","mac1bit":"Macintosh","gnome":"Linux","braun":"Ulm","phosphor":"Phosphor","daybook":"Daybook"}
user32 = ctypes.windll.user32
KIND = {50000:"Button",50002:"Check",50003:"Combo",50004:"Edit",50007:"Item",50008:"List",50011:"MenuItem",50013:"Radio",50014:"ScrollBar",50015:"Slider",50019:"Tab",50020:"Text",50009:"Menu",50032:"Window",50033:"Pane",50027:"Thumb",50026:"Group",50006:"Image"}
PRESS = {"Button","Check","Radio","MenuItem","Combo","Item","Tab"}
step = ["start"]; theme = ["-"]
def log(*a): print(f"{time.time()-T0:6.0f} {theme[0]:9}", *a, flush=True)
def bug(*a): log("!!", f"[{step[0]}]", *a)

class El:
    __slots__ = ("name","kind","r","off","on","foc","raw","cls")
    def __init__(s, e):
        s.raw = e; s.name = e.CachedName or ""; s.kind = KIND.get(e.CachedControlType, str(e.CachedControlType)); b = e.CachedBoundingRectangle
        s.r = (b.left, b.top, b.right, b.bottom); s.off = bool(e.CachedIsOffscreen); s.on = bool(e.CachedIsEnabled); s.foc = bool(e.CachedHasKeyboardFocus)
    w = property(lambda s: s.r[2]-s.r[0]); h = property(lambda s: s.r[3]-s.r[1]); c = property(lambda s: ((s.r[0]+s.r[2])//2, (s.r[1]+s.r[3])//2))
    def __repr__(s): return f"{s.kind}'{s.name[:50]}'{s.r}"
cr = uia.CreateCacheRequest()
for p in (30005,30003,30001,30022,30010,30008): cr.AddProperty(p)
def snap(h):
    for _ in range(3):
        try:
            a = uia.ElementFromHandle(h).FindAllBuildCache(4, uia.CreateTrueCondition(), cr); return [El(a.GetElement(i)) for i in range(a.Length)]
        except Exception as e: err = e; time.sleep(.3)
    bug("couldn't read the window:", err); return []

class App:
    p = None
    def start(s, wait=True):
        s.p = subprocess.Popen([EXE], env=dict(os.environ, TRIAGE_HOME=HOME)); s.ps = psutil.Process(s.p.pid); s.crashed = 0
        if wait: return until(lambda: s.main(), 25)
    def tops(s, every=False):
        o = []
        def f(h, _):
            if win32process.GetWindowThreadProcessId(h)[1] == s.p.pid and (every or win32gui.IsWindowVisible(h)): o.append(h)
        win32gui.EnumWindows(f, None); return o
    def main(s):
        for h in s.tops():
            if win32gui.GetWindowText(h) == "Triage" and win32gui.GetClassName(h).startswith("HwndWrapper") and not win32gui.GetWindowLong(h, -20) & 0x80000 and win32gui.GetWindow(h, 4) == 0: return h
    def panel(s):
        for h in s.tops():
            if win32gui.GetWindowText(h) == "Triage" and win32gui.GetWindowLong(h, -20) & 0x80000: return h
    def others(s):
        m = s.main(); return [h for h in s.tops() if h != m and win32gui.GetClassName(h).startswith(("HwndWrapper","#32770")) and (lambda r: r[2]-r[0] > 30 and r[3]-r[1] > 15)(win32gui.GetWindowRect(h))]
    def tray(s):
        """What Windows sends when the tray icon is clicked."""
        for h in s.tops(True):
            if win32gui.GetClassName(h).startswith("WindowsForms10.Window"): win32gui.PostMessage(h, 0x800, 1, 0x201); win32gui.PostMessage(h, 0x800, 1, 0x202)
    def again(s): subprocess.Popen([EXE], env=dict(os.environ, TRIAGE_HOME=HOME)).wait(15)
app = App()
def until(f, t=5, every=.1):
    end = time.time()+t
    while time.time() < end:
        try:
            v = f()
            if v: return v
        except Exception: pass
        time.sleep(every)
    return None

# MARK: hands
def move(x, y): user32.SetCursorPos(int(x), int(y)); user32.mouse_event(1, 0, 0, 0, 0)
def press(x, y, right=False, times=1):
    move(x, y); time.sleep(.07); d, u = (8, 16) if right else (2, 4)
    for _ in range(times): user32.mouse_event(d, 0, 0, 0, 0); time.sleep(.03); user32.mouse_event(u, 0, 0, 0, 0); time.sleep(.05)
def drag(a, b, hold=0):
    move(*a); time.sleep(.1); user32.mouse_event(2, 0, 0, 0, 0); time.sleep(.12)
    for i in range(1, 16): user32.SetCursorPos(int(a[0]+(b[0]-a[0])*i/15), int(a[1]+(b[1]-a[1])*i/15)); user32.mouse_event(1, 0, 0, 0, 0); time.sleep(.02)
    time.sleep(.15+hold); user32.mouse_event(4, 0, 0, 0, 0); time.sleep(.35)
VK = dict(TAB=9,ENTER=13,ESC=27,SPACE=32,PGUP=33,PGDN=34,END=35,HOME=36,LEFT=37,UP=38,RIGHT=39,DOWN=40,DEL=46,BACK=8,CTRL=17,SHIFT=16,ALT=18,WIN=91,SLASH=191,COMMA=188,**{f"F{i}":111+i for i in range(1,13)})
EXT = {33,34,35,36,37,38,39,40,46,91}
def key(combo, wait=.12):
    ks = [VK.get(k) or ord(k) for k in combo.split("+")]
    for k in ks: user32.keybd_event(k, user32.MapVirtualKeyW(k,0), 1 if k in EXT else 0, 0); time.sleep(.01)
    for k in reversed(ks): user32.keybd_event(k, user32.MapVirtualKeyW(k,0), 2|(1 if k in EXT else 0), 0)
    time.sleep(wait)
class KI(ctypes.Structure): _fields_=[("vk",W.WORD),("scan",W.WORD),("flags",W.DWORD),("time",W.DWORD),("extra",ctypes.c_void_p),("pad",ctypes.c_ulonglong)]
class INP(ctypes.Structure): _fields_=[("type",W.DWORD),("ki",KI)]
def typ(s):
    for ch in s:
        for fl in (4, 6): i = INP(1, KI(0, ord(ch), fl, 0, None, 0)); user32.SendInput(1, ctypes.byref(i), ctypes.sizeof(INP))
        time.sleep(.015)
    time.sleep(.1)
def wheel(x, y, n): move(x, y); user32.mouse_event(0x800, 0, 0, n*120 & 0xFFFFFFFF, 0); time.sleep(.12)

# MARK: eyes
def rect(h=None): return win32gui.GetWindowRect(h or app.main())
pics = []
def pic(name, group="pages", h=None, full=False, note=True):
    try:
        h = h or app.main(); r = rect(h) if h and not full else (0, 0, *SCREEN)
        r = (max(0,r[0]), max(0,r[1]), min(SCREEN[0],r[2]), min(SCREEN[1],r[3])); im = ImageGrab.grab(r)
        f = f"{theme[0]}-{name}.jpg"; im.save(os.path.join(OUT, f), quality=62); pics.append((theme[0], group, name, f)); return im
    except Exception as e: bug("no picture", name, e)
def sheets(t):
    for g in dict.fromkeys(p[1] for p in pics if p[0] == t):
        l = [p for p in pics if p[0] == t and p[1] == g]; cols = {"tools":4,"small":3}.get(g, 3); cw = 1700//cols
        for n in range(0, len(l), cols*4):
            part = l[n:n+cols*4]; ims = []
            for p in part:
                im = Image.open(os.path.join(OUT, p[3])); im.thumbnail((cw-6, 700)); ims.append((p[2], im))
            rows = [ims[i:i+cols] for i in range(0, len(ims), cols)]; S = Image.new("RGB", (1700, sum(max(i.height for _, i in r)+16 for r in rows)), "#444"); d = ImageDraw.Draw(S); y = 0
            for r in rows:
                for c, (nm, im) in enumerate(r): d.text((c*cw+3, y+2), nm, fill="#fff"); S.paste(im, (c*cw+3, y+14))
                y += max(i.height for _, i in r)+16
            S.save(os.path.join(OUT, f"_{t}-{g}{n//(cols*4) or ''}.jpg"), quality=80)
def crash():
    """Anything new in the app's own crash log."""
    if app.p and app.p.poll() is not None and not getattr(app, "gone", False): app.gone = True; bug("THE APP CLOSED BY ITSELF, exit", app.p.returncode)
    for n in ("crash.log", "errors.log"):
        try: s = open(os.path.join(HOME, n), encoding="utf8").read()
        except OSError: continue
        k = "at"+n; was = getattr(app, k, 0) if hasattr(app, k) else 0
        if len(s) > was: setattr(App, k, len(s)); bug(n, s[was:was+2600])
def watch():
    while True:
        time.sleep(1)
        try:
            h = app.p and app.p.poll() is None and app.main(); r = ctypes.c_size_t()
            if h and not user32.SendMessageTimeoutW(h, 0, 0, 0, 2, 4000, ctypes.byref(r)):
                bug("HANG: no answer in 4 s"); o = subprocess.run(["dotnet-stack","report","-p",str(app.p.pid)], capture_output=True, text=True, timeout=30).stdout
                i = o.find("Triage.App"); log(o[max(0,i-1500):i+2500]); time.sleep(5)
        except Exception as e: pass
def res(tag):
    try:
        app.ps.cpu_percent(); time.sleep(3); c = app.ps.cpu_percent(); m = app.ps.memory_info()
        log(f"## {tag}: processor {c:.0f}% of one core, private {m.private/1e6:.0f} MB, working {m.rss/1e6:.0f} MB, handles {app.ps.num_handles()}, gdi {user32.GetGuiResources(int(app.ps_handle()),0)}, threads {app.ps.num_threads()}"); return m.private/1e6
    except Exception as e: log("res", e)
App.ps_handle = lambda s: ctypes.windll.kernel32.OpenProcess(0x400, False, s.p.pid)
def setting(k):
    for _ in range(4):
        try:
            h = win32file.CreateFile(os.path.join(HOME, "settings.json"), 0x80000000, 7, None, 3, 0, None)      # never in the app's way
            try: v = json.loads(win32file.ReadFile(h, 1 << 20)[1].decode("utf8")).get(k); return "home" if v is None and k == "pending.route" else v
            finally: h.Close()
        except Exception: time.sleep(.05)
def look(h=None): return snap(h or app.main())
def inwin(e, r): x, y = e.c; return e.w > 2 and e.h > 2 and r[0] <= x < r[2] and r[1] <= y < r[3]
def cand(name, how="is", kinds=PRESS, h=None, els=None, on=True):
    h = h or app.main(); r = rect(h); n = name.lower()
    ok = {"is": lambda s: s == n, "starts": lambda s: s.startswith(n), "has": lambda s: n in s, "re": lambda s: re.search(name, s, re.I)}[how]
    return [e for e in (els or look(h)) if (kinds is None or e.kind in kinds) and ok(e.name.lower()) and not e.off and (e.on or not on) and inwin(e, r)]
def hit(name, how="is", kinds=PRESS, h=None, right=False, times=1, which=0, wait=.35, quiet=False):
    c = cand(name, how, kinds, h)
    if not c:
        if not quiet: bug(f"nothing to click called '{name}'")
        return None
    e = c[which] if which < len(c) else c[-1]; press(*e.c, right=right, times=times); time.sleep(wait); return e
def front():
    h = app.main()
    if not h: app.again(); h = until(app.main, 6)
    if win32gui.IsIconic(h): win32gui.ShowWindow(h, 9)
    if user32.GetForegroundWindow() != h:
        try: win32gui.SetForegroundWindow(h)
        except Exception: user32.keybd_event(18,0,0,0); user32.keybd_event(18,0,2,0); app.again()
        time.sleep(.2)
    return h
def size(x, y, w, h): m = front(); 
def place(x=60, y=40, w=1200, h=736):
    m = front()
    if user32.IsZoomed(m): win32gui.ShowWindow(m, 9); time.sleep(.4)
    win32gui.MoveWindow(m, x, y, w, h, True); time.sleep(.4)
def overlaps(name):
    """Words drawn over other words, or past the window's edge."""
    r = rect(); t = [e for e in look() if e.kind == "Text" and not e.off and e.w > 6 and e.h > 6 and e.name.strip()]; o = []
    for i, a in enumerate(t):
        if a.r[2] > r[2]+2 or a.r[3] > r[3]+2: o.append(f"past the edge {a}")
        for b in t[i+1:]:
            w = min(a.r[2],b.r[2])-max(a.r[0],b.r[0]); h = min(a.r[3],b.r[3])-max(a.r[1],b.r[1])
            if w > 4 and h > 5 and w*h > .22*min(a.w*a.h, b.w*b.h) and a.r != b.r and a.name != b.name: o.append(f"{a} over {b}")
    bad = [e for e in t if re.search(r"Something went wrong|Couldn't show", e.name)]
    if bad: bug(name, "TROUBLE CARD:", [e.name for e in t if inwin(e, r)][:12])
    if len(t) < 3 and theme[0] != "mac1bit": log(f"   only {len(t)} words on {name}")

# MARK: getting about
NAV = [("Home","home"),("Heart","heart"),("Files","files"),("Free Up Space","clean"),("Apps","apps"),("Hardware","hardware"),("Tools","utilities"),("Settings",None)]
def nav(n, r):
    front()
    for i in range(3):
        c = cand(n)
        if theme[0] in ("mac1bit", "aqua"): c = [e for e in c if e.kind == "Button"]
        if i >= len(c): break
        press(*c[i].c); time.sleep(.35)
        if r is None:
            if until(lambda: cand("Appearance", "has", None), 2): return True
        elif until(lambda: setting("pending.route") == r, 1.2): return True
    bug(f"couldn't get to {n}: {c[:3]}, at {setting('pending.route')}"); return False
def walk(group, only=None):
    for n, r in NAV:
        if only and n not in only: continue
        step[0] = f"{group} {n}"; nav(n, r); time.sleep(.6 if n != "Free Up Space" else 1.5); pic(f"{group}-{n}", group); overlaps(f"{group}-{n}"); crash()
TOOLS = ["Disk Map","Duplicate Finder","Forgotten Files","App Uninstaller","Browser Cleanup","Startup Items","Network by App","Servers and Ports","Tidy Downloads","PDF Editor","Converter","Batch Rename","Folder Autopilot","Clipboard","Drive Health","Temperatures and Fans","Health History","Crash History","Camera and Mic","Wi-Fi","Sound Mixer","Game Overlay","Alerts"]
IDS = dict(zip(TOOLS, "diskmap duplicates forgotten uninstaller browsers startup network ports tidy pdf converter rename autopilot clipboard diskhealth sensors history crashes privacy wifi sound overlay alerts".split()))
def tool(n):
    nav("Tools", "utilities"); r = rect(); mid = ((r[0]+r[2])//2, (r[1]+r[3])//2+60)
    for i in range(9):
        for e in reversed(cand(n, "starts")):
            press(*e.c); 
            if until(lambda: setting("pending.route") == "tool:"+IDS[n], 1.2): return True
            if setting("pending.route") != "utilities": nav("Tools", "utilities")
        if theme[0] == "phosphor": key("PGDN")
        else: wheel(*mid, -3)
    bug(f"couldn't open the tool {n}"); return False
def tools():
    for n in TOOLS:
        step[0] = "tool "+n
        if tool(n): time.sleep(.7); pic("tool-"+n, "tools"); overlaps(n)
        crash()
def tab(n):
    a = cand("Appearance", "is", None) or cand("Appearance", "has", None); c = cand(n, "is") or cand(n, "has")
    if not a or not c: bug("no settings tab", n); return
    y = cand("Advanced", "is", None) or a; m = ((a[0].c[0]+y[0].c[0])/2, (a[0].c[1]+y[0].c[1])/2)
    e = min(c, key=lambda e: abs(e.c[0]-m[0])+abs(e.c[1]-m[1])); press(*e.c); time.sleep(.5)
def settings():
    nav("Settings", None)
    for n in ["Phone","Alerts","Tray","Files","AI","Privacy","Advanced","Plan"]: step[0] = "settings "+n; tab(n); pic("settings-"+n, "settings"); overlaps("settings "+n); crash()
    tab("Appearance"); r = rect(); 
    for i in range(2):
        if theme[0] == "phosphor": key("PGDN")
        else: wheel((r[0]+r[2])//2, (r[1]+r[3])//2+80, -8)
        time.sleep(.3); pic(f"settings-Appearance-{i+2}", "settings")
    crash()

# MARK: the window itself
BAR = dict(apple=26,aqua=10,mac1bit=10,gnome=23,phosphor=15,braun=24,daybook=23)
def handle():
    """An empty place on the title bar: the middle of the widest gap."""
    r = rect(); y = r[1]+BAR[theme[0]]; z = [e.r for e in look() if e.kind in PRESS|{"Edit","Menu"} and not e.off and e.w > 3 and e.w < 900 and e.r[1]-3 <= y <= e.r[3]+3]; run = best = None
    for x in range(r[0]+8, r[2]-8, 4):
        if any(a-6 <= x <= c+6 for a, _, c, _ in z): run = None; continue
        run = (run[0], x) if run else (x, x)
        if not best or run[1]-run[0] > best[1]-best[0]: best = run
    return ((best[0]+best[1])//2, y)
def button(what):
    """Presses the theme's own window button."""
    if theme[0] == "mac1bit":
        hit("This window", "starts"); time.sleep(.2); want = {"Minimize":"Hide Triage","Maximize":"Fill the Screen","Restore":"Put It Back to Size","Close":"Close Triage"}[what]
        for h in app.others():
            if cand(want, "is", None, h): pic("menu-window", "menus", full=True) if what == "Maximize" else None; hit(want, "is", None, h); return True
        bug("no", want); return False
    return hit(what)
def window():
    place(); m = app.main(); a = rect(); step[0] = "maximize"; button("Maximize"); time.sleep(.5)
    if not user32.IsZoomed(m): bug("Maximize didn't")
    pic("max", "window", full=True); step[0] = "restore"; button("Restore"); time.sleep(.5)
    if user32.IsZoomed(m) or rect() != a: bug("Restore didn't put it back:", a, rect())
    if theme[0] != "mac1bit":
        c = cand("Maximize")
        if c:
            x, y = c[0].c; r = win32gui.SendMessage(m, 0x84, 0, (y << 16) | x)
            if r != 9: bug("pointing at Maximize isn't known to Windows (snap menu), hit", r)
            move(x, y); time.sleep(1.2); pic("snapmenu", "window")
            move(x, y+200)
        c = cand("Close")
        if c: move(*c[0].c); time.sleep(.3); pic("overclose", "window")
    step[0] = "minimize"; button("Minimize"); time.sleep(.6)
    if not win32gui.IsIconic(m): bug("Minimize didn't")
    app.again(); time.sleep(.5)
    if win32gui.IsIconic(m) or rect() != a: bug("coming back from minimized:", rect())
    step[0] = "drag"; p = handle(); log("   title bar held at", p[0]-a[0], p[1]-a[1]); drag(p, (p[0]+90, p[1]+70)); b = rect()
    if (b[0]-a[0], b[1]-a[1]) != (90, 70): bug("drag moved it", b[0]-a[0], b[1]-a[1], "not 90 70")
    step[0] = "double click"; press(*handle(), times=2); time.sleep(.6)
    if not user32.IsZoomed(m): bug("a double click on the title bar didn't fill the screen")
    step[0] = "drag off full size"; p = handle(); drag(p, (p[0]-60, p[1]+160)); time.sleep(.3)
    if user32.IsZoomed(m): bug("dragging a full-size window didn't bring it back")
    pic("dragged-off", "window", full=True); place()
    step[0] = "snap left"; p = handle(); drag(p, (1, 400), hold=.5); time.sleep(.8); r = rect(); log("   snapped to", r)
    if abs(r[2]-r[0]-SCREEN[0]//2) > 30: bug("Snap at the left edge didn't:", r)
    pic("snapped", "window", full=True); key("ESC"); key("ESC"); place()
    step[0] = "snap keys"; key("WIN+RIGHT", .9); r = rect(); key("ESC")
    if r[0] < SCREEN[0]//2-30: bug("Win+Right didn't snap:", r)
    place(); step[0] = "right click bar"; press(*handle(), right=True); time.sleep(.5); pic("barmenu", "window", full=True); key("ESC"); key("ESC")
    step[0] = "close"; button("Close"); time.sleep(.8)
    if app.main(): bug("Close left the window open")
    if app.p.poll() is not None: bug("Close ended Triage")
    app.tray(); q = until(app.panel, 3)
    if not q: bug("the tray icon opened nothing")
    else: hit("Open Triage", h=q)
    if not until(app.main, 4): bug("Open Triage in the tray panel opened nothing"); app.again()
    time.sleep(.6); pic("reopened", "window"); crash()
def small():
    place(); a = rect(); step[0] = "resize"; drag((a[2]-3, a[3]-3), (a[0]+300, a[1]+200)); r = rect(); log("   smallest", r[2]-r[0], r[3]-r[1])
    if r[2]-r[0] > 1000: bug("dragging the corner didn't make it smaller")
    walk("small"); step[0] = "full size"; front(); win32gui.ShowWindow(app.main(), 3); time.sleep(.5); walk("full", ["Home","Heart","Files","Apps","Tools","Settings"]); place(); crash()
def tray():
    step[0] = "tray"; front(); app.tray(); p = until(app.panel, 3)
    if not p: return bug("the tray icon opened no panel")
    time.sleep(.7); w = rect(p); log("   panel", w)
    if w[0] < 0 or w[1] < 0 or w[2] > SCREEN[0] or w[3] > SCREEN[1]: bug("the panel hangs off the screen", w)
    pic("panel-vitals", "panel", p)
    for t in ("Connectivity","Sound"):
        if hit(t, h=p, how="has"): time.sleep(1); pic("panel-"+t, "panel", app.panel() or p); overlaps_in(app.panel())
        if app.panel() and (w := rect(app.panel()))[3] > 1032: bug(t, "hangs off the bottom", w)
        if not app.panel(): bug("the panel went away at", t); app.tray(); p = until(app.panel, 3)
    hit("Vitals", h=p, how="has"); time.sleep(.3)
    if (m := cand("Quick fixes and more|^more$", "re", h=p)): press(*m[0].c); time.sleep(.5); (len(app.others()) < 2 and bug("More opened no menu")); time.sleep(1.6); pic("panel-menu", "panel", full=True); (len(app.others()) < 2 and bug("the menu closed by itself")); key("ESC", .3)
    if app.panel(): key("ESC"); time.sleep(.3)
    if app.panel(): press(400, 900); time.sleep(.4)
    if app.panel(): bug("Esc and a click outside left the panel open")
    crash()
def overlaps_in(h):
    if h and [e for e in snap(h) if re.search("Couldn't show|went wrong", e.name)]: bug("trouble in the panel")
def invoke(e): e.raw.GetCurrentPattern(10000).QueryInterface(U.IUIAutomationInvokePattern).Invoke()
def card(t):
    n = ALL[t]; c = [e for e in look() if e.kind in PRESS and e.name.startswith(n+". ")]
    if not c:      # some themes start Settings from its list of sections
        nav("Settings", None); a = cand("Appearance", "starts"); a and invoke(a[-1]); time.sleep(.5); c = [e for e in look() if e.kind in PRESS and e.name.startswith(n+". ")]
    if not c: bug("no theme card for", n); return False
    invoke(c[0]); ok = until(lambda: setting("theme.id") == t, 2); time.sleep(.45); return ok
ALL = {}
def switch():
    """To every other theme and back, with the tray panel open."""
    me = theme[0]; nav("Settings", None); tab("Appearance"); front(); app.tray(); p = until(app.panel, 3); a = res("before switching")
    for t in ALL:
        if t == me: continue
        for to in (t, me):
            step[0] = f"switch {me}>{t}" if to == t else f"switch {t}>{me}"
            if not card(to): bug("didn't switch"); continue
            if not app.panel(): app.tray(); until(app.panel, 2)
            if to == t and (me == "phosphor" or t in ("phosphor","win95","rig")) or to == me and t == "vitalos": time.sleep(.5); pic(f"{me} to {t}" if to == t else "back from "+t, "switch", full=True)
            crash()
    step[0] = "after switching"; b = res("after 26 switches"); key("ESC")
    if app.panel(): app.tray(); time.sleep(.3)
    walk("back", ["Home"])
def dark():
    if me() not in ("apple","gnome","braun","daybook"): return
    place(); nav("Settings", None); tab("Appearance"); r = rect(); c = None
    for i in range(12):
        c = cand("Dark")
        if c and c[0].c[1] < r[3]-60: break
        wheel((r[0]+r[2])//2, (r[1]+r[3])//2+80, -3)
    if not c: return bug("no Dark choice")
    step[0] = "dark"; press(*c[0].c); time.sleep(.8)
    if setting("theme.mode") != "dark": bug("Dark didn't take")
    walk("dark"); app.tray(); p = until(app.panel, 3); time.sleep(.6); p and pic("dark-panel", "dark", p); app.tray(); time.sleep(.3)
me = lambda: theme[0]

# MARK: files
def files():
    root = os.path.join(os.environ["USERPROFILE"], "AA tw2 test"); shutil.rmtree(root, ignore_errors=True); os.makedirs(os.path.join(root, "Sub folder"))
    long = "A very long file name that goes on and on, to see how it is cut off in every theme, final version 2.txt"
    for n, b in (("aaa notes.txt", b"hello\n"*40), (long, b"x"*2000), ("song.mp3", b"\0"*900000), ("big.bin", b"\0"*130000000), ("inside.txt", b"in")): open(os.path.join(root, n) if n != "inside.txt" else os.path.join(root, "Sub folder", n), "wb").write(b)
    Image.new("RGB", (640, 400), "#c85").save(os.path.join(root, "photo.png")); ls = lambda: set(os.listdir(root))
    place(); phos = me() == "phosphor"
    def row(n, **k):
        c = cand(n, "has", None); c = [e for e in c if e.kind in ("Text","Button","Item") and e.h < 170]
        if not c: bug("no row", n); return None
        e = min(c, key=lambda e: e.w*e.h); press(*e.c, **k); time.sleep(.45); return e
    step[0] = "files open"; nav("Files", "files"); time.sleep(.6)
    if not cand("AA tw2 test", "has", None):
        r = rect()
        for i in range(6):
            if phos: key("UP")
            wheel((r[0]+r[2])//2, (r[1]+r[3])//2, 5)
    row("AA tw2 test", times=2); time.sleep(.5)
    if not cand("aaa notes", "has", None): pic("files-not-open", "files"); return bug("a double click didn't open the folder")
    step[0] = "files pick"; row("aaa notes"); pic("files-picked", "files"); overlaps("files picked")
    step[0] = "files arrows"; key("DOWN"); key("DOWN"); key("UP"); key("SPACE", .7); q = [h for h in app.others()]; pic("files-look", "files", full=True)
    if not q: bug("Space showed no quick look")
    key("ESC", .4)
    if app.others(): bug("Esc left quick look open")
    step[0] = "rename"; row("aaa notes"); key("R" if phos else "F2", .7); pic("files-rename", "files"); key("CTRL+A"); typ("bbb renamed.txt"); key("ENTER", .8)
    if "bbb renamed.txt" not in ls(): bug("rename didn't:", ls()); pic("files-rename-after", "files"); key("ESC")
    step[0] = "undo rename"; key("U" if phos else "CTRL+Z", .7)
    if "aaa notes.txt" not in ls(): bug("Undo didn't put the name back:", ls())
    step[0] = "new folder"; row("aaa notes"); key("CTRL+SHIFT+N", .8); pic("files-new", "files"); typ("Made here"); key("ENTER", .8)
    if "Made here" not in ls(): bug("New Folder didn't:", ls()); key("ESC")
    step[0] = "copy"; row("aaa notes"); key("CTRL+C", .4); n = len(ls()); key("CTRL+V", 1)
    if len(ls()) != n+1: bug("copy and paste made", len(ls())-n)
    pic("files-pasted", "files"); step[0] = "delete"; row("photo.png"); key("D" if phos else "DEL", 1.2)
    if cand("Move to|^yes", "re", None) and "photo.png" in ls(): pic("files-delete-ask", "files"); key("ENTER", 1)
    if "photo.png" in ls(): bug("Delete didn't")
    pic("files-deleted", "files"); step[0] = "undo delete"; key("U" if phos else "CTRL+Z", 1.5)
    if "photo.png" not in ls(): bug("Undo didn't bring it back:", ls())
    step[0] = "row menu"; row("photo.png", right=True); time.sleep(.3); pic("files-menu", "menus", full=True)
    if not app.others(): bug("a right click opened no menu")
    key("DOWN"); key("ESC", .3)
    if app.others(): bug("Esc left the menu open")
    step[0] = "sort"
    for c in ("Size","Name"):
        if (x := cand(c, "starts")): press(*x[0].c); time.sleep(.4)
    pic("files-sorted", "files"); step[0] = "enter and back"; row("Sub folder"); key("ENTER", .7)
    if not cand("inside", "has", None): bug("Enter didn't open the folder"); pic("files-enter", "files")
    else:
        key("BACK" if not phos else "BACK", .6)
        if not cand("aaa notes", "has", None): bug("Backspace didn't go up"); pic("files-back", "files")
    for v in ("Icons","Columns","List"):
        step[0] = "view "+v
        if hit(v, "re", quiet=True): pic("files-"+v, "files"); overlaps(v)
        crash()
    crash(); shutil.rmtree(root, ignore_errors=True)
def apps():
    step[0] = "apps"; n = subprocess.Popen(["notepad.exe"]); time.sleep(1.5); place(); nav("Apps", "apps"); r = rect(); time.sleep(2.5); q = lambda: [p for p in psutil.process_iter(["name"]) if (p.info["name"] or "").lower() == "notepad.exe"]
    def find():
        for i in range(12):
            c = [e for e in cand("notepad", "has", None) if e.kind in ("Text","Button")]
            if c: return min(c, key=lambda e: e.r[0])
            if me() == "phosphor": key("PGDN")
            else: wheel((r[0]+r[2])//2, (r[1]+r[3])//2+60, -4)
        bug("Notepad isn't in Apps")
    e = find()
    if e:
        press(*e.c, right=True); time.sleep(.5); pic("apps-menu", "menus", full=True)
        got = [h for h in app.others() if hit("Force Quit", "has", None, h, quiet=True)]
        if not got: bug("no Force Quit in the menu"); key("ESC")
        else:
            time.sleep(.4); pic("apps-force", "menus"); key("ESC", .4)
            if not q(): bug("Esc quit it anyway")
            if cand("lost", "has", None): bug("Esc left the question up")
            e = find()
            if e: press(*e.c); time.sleep(.5); pic("apps-open", "menus"); 
            e = find()
            if e: press(*e.c, right=True); time.sleep(.4); [hit("Quit", "is", None, h, quiet=True) for h in app.others()[:1]]
            if not until(lambda: not q(), 5): bug("Quit didn't close Notepad"); pic("apps-quit", "menus")
    for p in q(): p.kill()
    crash()
def keyboard():
    step[0] = "keyboard"; place(); nav("Home", "home"); r = rect(); press(r[2]-300, r[3]-3) if 0 else None; seen = []
    for i in range(18):
        key("TAB", .09)
        try: f = uia.GetFocusedElement(); b = f.CurrentBoundingRectangle; seen.append((f.CurrentName or KIND.get(f.CurrentControlType, "?"))[:26])
        except Exception: seen.append("?")
        if i in (3, 11): pic(f"tab{i+1}", "keys")
    log("   Tab goes:", " > ".join(seen))
    if len(set(seen)) < 6: bug("Tab goes nowhere")
    key("CTRL+K", .4); typ("theme"); time.sleep(.7); pic("search-theme", "keys"); key("ESC", .3); key("ESC", .3)
    key("CTRL+K", .4); key("CTRL+A"); typ("aaa"); key("ENTER", 1.2); pic("search-page", "keys"); overlaps("search"); front(); nav("Home", "home"); key("F1", .8)
    if me() != "phosphor": pic("help", "keys", full=True)
    key("ESC", .3)
    [win32gui.PostMessage(h, 0x10, 0, 0) for h in app.others()]
    for i, (n, rt) in enumerate(NAV[:7]):
        key(f"CTRL+{i+1}", .35)
        if setting("pending.route") != rt: bug(f"Ctrl+{i+1} didn't open {n}")
    key("ALT+LEFT", .4)
    if setting("pending.route") != "hardware": bug("Alt+Left didn't go back")
    crash()
def phos():
    if me() != "phosphor": return
    place()
    at = lambda: setting("pending.route")
    for i, (n, rt) in enumerate(NAV):
        step[0] = f"F{i+1}"; key(f"F{i+1}", .5)
        if rt and at() != rt: bug("opened", at())
    step[0] = "F9-F11"
    for f, rt in (("F9","tool:tidy"),("F10","tool:clipboard"),("F11","tool:pdf")):
        key(f, .6); 
        if at() != rt: bug(f, "opened", at())
    step[0] = "leaving PDF by key"; key("F1", .5)
    if at() != "home": bug("F1 opened", at())
    step[0] = "arrows"; 
    for k in ("DOWN","DOWN","UP","TAB","TAB"): key(k)
    pic("phos-arrows", "keys"); key("ENTER", .6); log("   Return on Home opened", at()); key("ESC", .5); log("   Esc went to", at())
    step[0] = "digits"; key("F1", .4); key("4", .9); log("   4 on Home opened", at())
    step[0] = "slash"; key("F1", .4); key("SLASH", .4); typ("disk"); time.sleep(.8); pic("phos-search", "keys"); key("DOWN"); key("ENTER", .8); log("   search, Return opened", at()); pic("phos-searched", "keys"); key("ESC", .4); key("ESC", .4)
    step[0] = "help"; key("F1", .4); key("SHIFT+SLASH", .8); pic("phos-help", "keys", full=True); key("ESC", .5); [win32gui.PostMessage(h, 0x10, 0, 0) for h in app.others()]
    step[0] = "F12"; key("F12", .5); pic("phos-f12", "keys", full=True); key("ESC", .3); [bug("F12's menu stayed") for _ in app.others()[:1]]
    step[0] = "clean keys"; key("F4", 2.5); 
    for k in ("DOWN","SPACE","DOWN","SPACE"): key(k, .3)
    pic("phos-clean", "keys"); key("F", 1); pic("phos-free-ask", "keys"); key("RIGHT"); key("LEFT"); pic("phos-free-lr", "keys"); key("N", .4) ; key("ESC", .4); pic("phos-free-no", "keys")
    step[0] = "tools keys"; key("F7", .6); key("1", .3); key("2", .9); log("   12 in Tools opened", at()); key("F7", .4); key("DOWN"); key("ENTER", .6); log("   Down, Return in Tools opened", at())
    step[0] = "alerts key"; key("F1", .4); key("SHIFT+1", .6)
    if at() != "tool:alerts": bug("! opened", at())
    step[0] = "settings keys"; key("F8", .6)
    for k in ("DOWN","ENTER","TAB","TAB","SPACE"): key(k, .3)
    pic("phos-settings", "keys"); key("CTRL+4", .5)
    if at() != "clean": bug("Ctrl+4 opened", at())
    step[0] = "hammer"; 
    for i in range(60): key(random.choice(["F1","F2","F3","F4","F5","F6","F7","DOWN","UP","TAB","PGDN","PGUP","ESC","RIGHT"]), .05)
    crash(); front()
BAD = re.compile(r"quit|sleep|close|minimi|maximi|restore|uninstall|delete|remove|restart|bin|trash|recycle|force|end |explorer|open in|web|buy|clear|free|awake|grab|phone|pair|get |renew|support|policy|check|update|report|repair|allow|install|move|import|start|turn|stop|website|email|unlock|key|plan|hide triage|join|bluetooth|terminal|sign|let |mic|copy|extract|export|save|run|scan|test|choose|browse|tour|connect", re.I)
def monkey(secs=20):
    place(); random.seed(7); end = time.time()+secs; n = 0
    while time.time() < end:
        step[0] = "clicking about"; m = front(); r = rect(m)
        if not n % 9: nav(*random.choice(NAV[:7]))
        c = [e for e in look(m) if e.kind in ("Button","Radio","Check","Combo","MenuItem") and e.on and not e.off and inwin(e, r) and e.name and not BAD.search(e.name)]
        if not c: key("ESC"); n += 1; continue
        e = random.choice(c); step[0] = f"clicking {e.name[:40]}"; press(*e.c, right=random.random() < .15); time.sleep(.22); n += 1
        for h in app.others()[:2]: key("ESC", .1)
        fg = win32process.GetWindowThreadProcessId(user32.GetForegroundWindow())[1]
        if fg not in (app.p.pid, 0) and not n % 3: log("   in front:", win32gui.GetWindowText(user32.GetForegroundWindow())[:50], "after", e.name[:40])
        crash()
        if app.p.poll() is not None: return
    log(f"   {n} clicks"); key("ESC"); key("ESC")
def busy():
    step[0] = "busy"; place(); b = [subprocess.Popen([sys.executable, "-c", "import time\nt=time.time()\nwhile time.time()-t<14: pass"]) for _ in range(os.cpu_count() or 4)]; time.sleep(6); walk("busy", ["Home","Heart"]); app.tray(); p = until(app.panel, 3); time.sleep(.5); p and pic("busy-panel", "busy", p); app.tray(); [x.wait() for x in b]
def reopen():
    step[0] = "open and close"; a = res("before 10 reopenings")
    for _ in range(10): win32gui.PostMessage(app.main(), 0x10, 0, 0); until(lambda: not app.main(), 3); app.again(); until(app.main, 4); time.sleep(.3)
    b = res("after 10 reopenings"); crash()
def pages(): walk("pages"); settings()
PARTS = [("pages",pages),("tools",tools),("window",window),("tray",tray),("files",files),("apps",apps),("keyboard",keyboard),("phos",phos),("busy",busy),("small",small),("dark",dark),("clicks",monkey),("switch",switch),("reopen",reopen)]

def screen():
    dm = win32api.EnumDisplaySettings(None, -1); dm.PelsWidth, dm.PelsHeight = 1920, 1080; dm.Fields = 0x80000|0x100000; r = win32api.ChangeDisplaySettings(dm, 0); time.sleep(1.5)
    global SCREEN; SCREEN = (user32.GetSystemMetrics(0), user32.GetSystemMetrics(1)); log("screen", SCREEN, "asked", r, "Windows", sys.getwindowsversion().build)
def main():
    global HOME; screen(); threading.Thread(target=watch, daemon=True).start()
    for t in ALL_IDS: pass
    for t in THEMES:
        theme[0] = t; HOME = rf"D:\tw2-{t}"; shutil.rmtree(HOME, ignore_errors=True); os.makedirs(HOME); app.gone = False; App.atcrash = 0
        for n in ("crash.log","errors.log"): setattr(App, "at"+n, 0)
        [p.kill() for p in psutil.process_iter(["name"]) if (p.info["name"] or "").lower() == "notepad.exe"]
        json.dump({"tour.seen": True, "theme.id": t, "crash.send": "never", "update.auto": False, "storemove.asked": True, "ai.autoInstalled": True, "theme.mode": "light", "window.w": 1200.0, "window.h": 736.0}, open(os.path.join(HOME, "settings.json"), "w"))
        if not app.start(): bug("no window in 25 s"); pic("nowindow", full=True); app.p.kill(); continue
        time.sleep(1.5); a = res("at the start")
        for n, f in PARTS:
            if ONLY and n not in ONLY and t not in FULL: continue
            if time.time()-T0 > LIMIT: log("out of time at", n); break
            step[0] = n; s = time.time()
            try: f()
            except Exception: bug("the driver stumbled:", traceback.format_exc()[-900:]); pic("stumble-"+n, "stumble", full=True); key("ESC"); key("ESC")
            crash(); log(f"-- {n} {time.time()-s:.0f}s, handles {app.ps.num_handles() if app.p.poll() is None else 0}")
            if app.p.poll() is not None: bug("starting again"); app.gone = False; app.start(); time.sleep(1)
        res("at the end")
        try: app.p.kill(); app.p.wait(5)
        except Exception: pass
        sheets(t)
ALL_IDS = ["vitalos","apple","aqua","win95","xp","win11","mac1bit","gnome","braun","phosphor","daybook","flip","rig","rpg"]
N = json.load(open("Themes/names.json", encoding="utf8")) if os.path.exists("Themes/names.json") else {}
src = open("Windows/Triage.Core/Core/Theme.cs", encoding="utf8").read(); ALL = {a: b for a, b in re.findall(r'new\("(\w+)", "([^"]+)", "', src)}
log("themes", ALL)
main()
