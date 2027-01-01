"""Writes the guide out: Themes/guide.json (all four apps carry that folder), README.md's list, and the website's page."""
import json, pathlib, re, sys
sys.path.insert(0, str(pathlib.Path(__file__).parent)); sys.dont_write_bytecode = True
import guide as G
root = pathlib.Path(__file__).resolve().parents[2]
items = [e for s in G.SECTIONS for e in s["items"]]; ids = [e["id"] for e in items]
assert len(ids) == len(set(ids)), "two entries with one id"
for e in items: assert re.fullmatch(r"[a-z][a-z-]*", e["id"]) and e["on"] and e["what"].endswith((".", "!", "?")), e["id"]
for i, *_ in G.PHONE_TOUR: assert i in ids, i
out = {"sections": G.SECTIONS, "keys": {k: [list(x) for x in v] for k, v in G.KEYS.items()}, "phoneTour": [{"id": i, "title": t, "what": w} for i, t, w in G.PHONE_TOUR]}
text = "{\n \"sections\": [\n" + ",\n".join("  {\"title\": %s, \"items\": [\n%s\n  ]}" % (json.dumps(s["title"], ensure_ascii=False), ",\n".join("   " + json.dumps(e, ensure_ascii=False) for e in s["items"])) for s in G.SECTIONS)
text += "\n ],\n \"keys\": " + json.dumps(out["keys"], ensure_ascii=False) + ",\n \"phoneTour\": " + json.dumps(out["phoneTour"], ensure_ascii=False) + "\n}\n"
assert json.loads(text) == json.loads(json.dumps(out))

def say(s): return (s.replace("The {bar}", "The menu bar and tray").replace("{c}", "computer").replace("{trash}", "Trash or Recycle Bin").replace("{bar}", "menu bar or tray").replace("{phone}", "phone"))
def where(e):
    on = e["on"]; names = []
    if "mac" in on and "win" in on: names.append("Mac, Windows")
    elif "mac" in on: names.append("Mac")
    elif "win" in on: names.append("Windows")
    if "ios" in on and "android" in on: names.append("iPhone, Android")
    elif "ios" in on: names.append("iPhone")
    elif "android" in on: names.append("Android")
    return ", ".join(names)
SITE = "https://triage.fyi/guide/"
def readme():
    L = ["<!-- Made from Tools/guide/guide.py by Tools/guide/make.py. Change it there. -->", "", f"{len(items)} things, in the same order as the guide inside the app (**?** on a computer, **Settings › Help** on a phone). Each name opens its place in the [guide](https://triage.fyi/guide/), which can open the app right there."]
    new = sorted((e for e in items if e.get("new")), key=lambda e: [-int(x) for x in e["new"].split(".")])
    L += ["", "### New lately", ""] + [f"- **[{say(e['title'])}]({SITE}#{e['id']})** ({e['new']}): {say(e['what'])}" for e in new if [int(x) for x in e["new"].split(".")] >= [1, 1, 20]]
    for s in G.SECTIONS:
        L += ["", f"### {say(s['title'])}", ""]
        for e in s["items"]:
            L.append(f"- **[{say(e['title'])}]({SITE}#{e['id']})**: {say(e['what'])}" + (f" *{where(e)}.*"))
            L += [f"  {n}. {say(h)}" for n, h in enumerate(e["how"], 1)] if len(e.get("how", [])) > 1 else [f"  {say(h)}" for h in e.get("how", [])]
    for k, name in (("mac", "Mac"), ("win", "Windows")):
        L += ["", f"### Keys on {'a ' if k == 'mac' else ''}{name}", "", " · ".join(f"**{a}** {b}" for a, b in G.KEYS[k])]
    return "\n".join(L) + "\n"
def put(path, new):
    same = path.exists() and path.read_text() == new
    if "--check" in sys.argv: assert same, f"{path.relative_to(root)} is out of date: run python3 Tools/guide/make.py"
    elif not same: path.write_text(new); print("wrote", path.relative_to(root))
put(root / "Themes/guide.json", text)
r = (root / "README.md").read_text(); a, b = "<!-- guide -->\n", "<!-- /guide -->\n"
assert a in r and b in r, "README.md needs its two guide marks"
put(root / "README.md", r[:r.index(a) + len(a)] + readme() + r[r.index(b):])
print(len(items), "entries,", sum("new" in e for e in items), "with a version")

# the website's page: python3 Tools/guide/make.py --site <a checkout of the site branch>, then node .github/stamp.mjs there
if "--site" in sys.argv:
    import html
    site = pathlib.Path(sys.argv[sys.argv.index("--site") + 1]); src = (site / "guides/index.html").read_text()
    h = lambda s: re.sub(r"`([^`]+)`", r"<code>\1</code>", html.escape(say(s), quote=False)).replace("'", "’")
    def item(e):
        how = e.get("how", []); steps = ("<ol>" + "".join(f"<li>{h(x)}</li>" for x in how) + "</ol>") if len(how) > 1 else "".join(f"<p>{h(x)}</p>" for x in how)
        on = " ".join(k for k, v in e["on"].items() if v); tag = f'<i>New in {e["new"]}</i>' if e.get("new") and [int(x) for x in e["new"].split(".")] >= [1, 1, 20] else ""
        go = f'<a class="go" href="triage://go/{e["id"]}" data-on="{on}">Open in Triage</a>' if on else ""
        return f'<li id="{e["id"]}"><h3><a href="#{e["id"]}">{h(e["title"])}</a>{tag}</h3><p>{h(e["what"])}</p>{steps}<div class="ft"><span>{where(e)}</span>{go}</div></li>'
    title, desc = "Everything Triage does", f"All {len(items)} things Triage does on Mac, Windows, iPhone, and Android, with a button that opens each one in the app."
    body = f'''<main id="page">
<article class="doc gd">
  <div class="wrap">
    <div class="kick">THE GUIDE</div>
    <h1>Everything it does</h1>
    <p class="lede">Find something, then press Open in Triage to go straight to it. The same list is in the app: the ? on a computer, or Settings › Help on a phone.</p>
    <input id="find" type="search" placeholder="Find a feature" aria-label="Find a feature" autocomplete="off">
    <p class="note" id="note" role="status" hidden>Nothing opened? Triage may not be on this device yet. <a href="../get/">Get it here</a>.</p>
''' + "\n".join(f'    <section><h2>{h(s["title"])}</h2>\n    <ul>\n      ' + "\n      ".join(item(e) for e in s["items"]) + "\n    </ul></section>" for s in G.SECTIONS) + f'''
    <section><h2>Keys</h2>
    <div class="keys">{"".join(f'<div><h3>{n}</h3><dl>' + "".join(f"<div><dt>{h(a)}</dt><dd>{h(b)}</dd></div>" for a, b in G.KEYS[k]) + "</dl></div>" for k, n in (("mac", "Mac"), ("win", "Windows")))}</div></section>
  </div>
</article>
</main>'''
    css = '''<style>
.gd .wrap{max-width:980px}
.gd #find{width:100%;max-width:420px;margin-top:26px;padding:12px 14px;border-radius:12px;border:1px solid var(--line);background:var(--card);color:var(--ink);font:500 16px var(--body,inherit)}
.gd #find:focus-visible{outline:2px solid var(--g);outline-offset:1px}
.gd .note{margin-top:14px;color:var(--mut)}
.gd h2{margin-top:52px}
.gd ul{list-style:none;padding:0;margin:14px 0 0;display:grid;grid-template-columns:repeat(auto-fill,minmax(min(100%,300px),1fr));gap:12px}
.gd ul>li{margin:0;padding:16px 18px;border:1px solid var(--line);border-radius:14px;background:var(--card);display:flex;flex-direction:column;scroll-margin-top:110px}
.gd ul>li:target{border-color:var(--g);box-shadow:0 0 0 1px var(--g)}
.gd ul h3{margin:0;font-size:18px;display:flex;gap:10px;align-items:baseline;flex-wrap:wrap}
.gd ul h3 a{color:var(--ink);text-decoration:none}.gd ul h3 a:hover{color:var(--g)}
.gd ul h3 i{font:500 12px var(--mono);color:var(--g)}
.gd ul p,.gd ul ol{margin:8px 0 0;font-size:15px;line-height:1.5;color:var(--mut)}
.gd ul ol{padding-left:20px}.gd ul code{font-size:13px;overflow-wrap:anywhere}
.gd .ft{margin-top:auto;padding-top:14px;display:flex;flex-direction:column;align-items:flex-start;gap:2px}
.gd .ft span{font:500 12px var(--mono);color:var(--mut)}
.gd .go{font-weight:600;font-size:14px;color:var(--g);padding:8px 0}
.gd .keys{display:grid;grid-template-columns:repeat(auto-fit,minmax(280px,1fr));gap:24px 48px;margin-top:14px}
.gd dl{margin:8px 0 0}.gd dl div{display:flex;justify-content:space-between;gap:16px;padding:7px 0;border-bottom:1px solid var(--line)}
.gd dt{font:500 14px var(--mono)}.gd dd{margin:0;color:var(--mut);text-align:right}
</style>
</head>'''
    js = '''<script>
(function () {
  var ua = navigator.userAgent, os = /Android/i.test(ua) ? 'android' : /iPhone|iPad|iPod/i.test(ua) || (/Macintosh/.test(ua) && navigator.maxTouchPoints > 1) ? 'ios' : /Windows/i.test(ua) ? 'win' : /Mac/i.test(ua) ? 'mac' : '';
  var note = document.getElementById('note'), find = document.getElementById('find');
  // only what this device can open
  document.querySelectorAll('.go').forEach(function (a) {
    if (a.dataset.on.split(' ').indexOf(os) < 0) { a.remove(); return; }
    a.addEventListener('click', function () { setTimeout(function () { if (!document.hidden && document.hasFocus()) { note.hidden = false; a.closest('li').querySelector('.ft').after(note); } }, 1800); });
  });
  find.addEventListener('input', function () {
    var w = find.value.toLowerCase().split(/\\s+/).filter(Boolean);
    document.querySelectorAll('.gd section').forEach(function (s) {
      var any = false, items = s.querySelectorAll('ul>li, dl>div');
      items.forEach(function (li) { var t = li.textContent.toLowerCase(), hit = w.every(function (x) { return t.indexOf(x) >= 0; }); li.style.display = hit ? '' : 'none'; any = any || hit; });
      s.style.display = any ? '' : 'none';
    });
  });
})();
</script>
</body>'''
    p = src[:src.index('<main id="page">')] + body + src[src.index("</main>") + 7:]
    p = re.sub(r'<script type="application/ld\+json">.*?</script>\n', "", p, count=1, flags=re.S)
    p = p.replace("https://triage.fyi/guides/", "https://triage.fyi/guide/").replace("</head>", css, 1).replace("</body>", js, 1)
    p = re.sub(r"<title>.*?</title>", f"<title>{title} · Triage</title>", p)
    p = re.sub(r'(<meta (?:property="og:title"|name="twitter:title") content=")[^"]*', lambda m: m[1] + title, p)
    p = re.sub(r'(<meta (?:name="description"|property="og:description"|name="twitter:description") content=")[^"]*', lambda m: m[1] + desc, p)
    (site / "guide").mkdir(exist_ok=True); (site / "guide/index.html").write_text(p); print("wrote guide/index.html")
