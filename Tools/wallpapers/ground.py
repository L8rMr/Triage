#!/usr/bin/env python3
"""The color rules behind "your own background" in all four apps, and the cases each app's copy is tested with.
python3 Tools/wallpapers/ground.py writes Themes/ground.json.  The copies: Sources/Triage/GroundMath.swift (Mac and iPhone),
Windows/Triage.Core/Core/GroundMath.cs, and Android core/GroundMath.kt."""
import json, math, pathlib
ROOT = pathlib.Path(__file__).resolve().parents[2]
hx = lambda s: tuple(int(s.lstrip("#")[i:i+2], 16) for i in (0, 2, 4))
st = lambda c: "#%02X%02X%02X" % tuple(c)
lin = lambda v: v/255/12.92 if v/255 <= .04045 else ((v/255+.055)/1.055)**2.4
def enc(v): v = min(1, max(0, v)); return int(math.floor((v*12.92 if v <= .0031308 else 1.055*v**(1/2.4)-.055)*255 + .5))
lum = lambda c: .2126*lin(c[0]) + .7152*lin(c[1]) + .0722*lin(c[2])
def contrast(a, b): x, y = lum(a), lum(b); return (max(x, y)+.05)/(min(x, y)+.05)
cb = lambda v: math.copysign(abs(v)**(1/3), v)
def lab(c):
    r, g, b = map(lin, c); l, m, s = cb(.4122214708*r+.5363325363*g+.0514459929*b), cb(.2119034982*r+.6806995451*g+.1073969566*b), cb(.0883024619*r+.2817188376*g+.6299787005*b)
    return (.2104542553*l+.7936177850*m-.0040720468*s, 1.9779984951*l-2.4285922050*m+.4505937099*s, .0259040371*l+.7827717662*m-.8086757660*s)
def rgb(p):
    L, a, b = p; l, m, s = (L+.3963377774*a+.2158037573*b)**3, (L-.1055613458*a-.0638541728*b)**3, (L-.0894841775*a-1.2914855480*b)**3
    return (enc(4.0767416621*l-3.3077115913*m+.2309699292*s), enc(-1.2684380046*l+2.6097574011*m-.3413193965*s), enc(-.0041960863*l-.7034186147*m+1.7076147010*s))
def walk(c, up, ok):
    """c, made lighter (or darker) a hundredth at a time until ok."""
    if ok(c): return c
    L, a, b = lab(c)
    for i in range(1, 101):
        n = L + (.01*i if up else -.01*i)
        if n >= 1 or n <= 0: break
        k = min(1, (1-n)/(1-L) if up and L < 1 else n/L if L > 0 else 1); d = rgb((n, a*k, b*k))
        if ok(d): return d
    return (255, 255, 255) if up else (0, 0, 0)
def readable(c, ink, dim, bg):
    """The nearest shade of c that this theme's words can be read on."""
    i, d = min(7, contrast(ink, bg)), min(4.5, contrast(dim, bg))
    return walk(c, lum(ink) < lum(bg), lambda x: contrast(x, ink) >= i - .005 and contrast(x, dim) >= d - .005)
def moved(a, b): return abs(lab(a)[0] - lab(b)[0])
def darker(c, light, dark):
    """A theme that comes in both: the one that has to change your color least. light, dark: (ink, dim, bg)."""
    return moved(c, readable(c, *dark)) < moved(c, readable(c, *light))
def shift(role, ink, dim, bg, ground):
    """A surface near the page's own color keeps its distance from it, as far as words on it can still be read. Anything further away is left alone."""
    r, b, g = lab(role), lab(bg), lab(ground)
    if abs(r[0]-b[0]) > .24 or math.hypot(r[1]-b[1], r[2]-b[2]) > .06: return role
    t, d = min(6, contrast(ink, role)), min(3.8, contrast(dim, role))
    return walk(rgb(tuple(g[i] + r[i] - b[i] for i in range(3))), lum(ink) < lum(bg), lambda x: contrast(x, ink) >= t - .005 and contrast(x, dim) >= d - .005)
def legible(c, bg, ground):
    """An accent that could be told from the theme's page can still be told from yours."""
    t = min(3, contrast(c, bg)); return walk(c, lum(ground) < .18, lambda x: contrast(x, ground) >= t - .005)
def target(dim, bg, s): o = contrast(dim, bg); return o if o <= 3 else o + (3-o)*s
def reach(mix, ground, dim, t, most):
    """How much of `mix` can go over the page before the faintest words are hard to read."""
    at = lambda a: tuple(ground[i] + (mix[i]-ground[i])*a for i in range(3))
    if contrast(at(most), dim) >= t: return most
    lo, hi = 0, most
    for _ in range(20):
        m = (lo+hi)/2
        if contrast(at(m), dim) >= t: lo = m
        else: hi = m
    return lo
def photo(c, dim, light, t):
    """One pixel of your own picture, squeezed into the range words can be read on."""
    if light: lo = min(.95, max(0, t*(lum(dim)+.05)-.05)); return tuple(enc(lo + (1-lo)*lin(v)) for v in c)
    hi = min(1, max(.004, (lum(dim)+.05)/t-.05)); return tuple(enc(hi*lin(v)**.6) for v in c)
def swap(c):
    """Light and dark change places and hues stay: a turned-over color, turned halfway round the wheel. Twice is where you started, or near it."""
    r, g, b = (255-v for v in c); q = lambda v: int(math.floor(min(255, max(0, v)) + .5))
    return (q(-.574*r+1.430*g+.144*b), q(.426*r+.430*g+.144*b), q(.426*r+1.430*g-.856*b))

if __name__ == "__main__":
    T = {}
    for f in sorted((ROOT/"Themes").glob("*/theme.json")):
        d = json.loads(f.read_text())
        for m in ("light", "dark"):
            if m in d: T[f"{d['id']} {m}"] = {k: d[m][k][:7] for k in ("bg", "ink", "dim", "surface", "sidebar", "accent", "warn", "line")}
    picks = ["#FF0000", "#0A2A6B", "#FFD60A", "#808080", "#F7C6D9", "#104020", "#FFFFFF", "#000000"]; out = []
    worst = 99
    for name, t in T.items():
        for p in picks:
            bg, ink, dim = hx(t["bg"]), hx(t["ink"]), hx(t["dim"]); g = readable(hx(p), ink, dim, bg); tt = target(dim, g, .7); light = lum(ink) < lum(bg)
            out.append({"theme": name, "pick": p, "bg": t["bg"], "ink": t["ink"], "dim": t["dim"], "ground": st(g), "surface": [t["surface"], st(shift(hx(t["surface"]), ink, dim, bg, g))], "line": [t["line"], st(shift(hx(t["line"]), ink, dim, bg, g))],
                        "accent": [t["accent"], st(legible(hx(t["accent"]), bg, g))], "inkReach": round(reach(ink, g, dim, tt, .9), 4), "photo": [st(photo(hx(c), dim, light, tt)) for c in ("#000000", "#3060C0", "#FFFFFF")], "swap": st(swap(hx(p)))})
            worst = min(worst, contrast(g, dim), *(contrast(hx(x), dim) for x in out[-1]["photo"]))
    (ROOT/"Themes"/"ground.json").write_text(json.dumps(out, separators=(",", ":")).replace("},{", "},\n{") + "\n")
    print(len(out), "cases; the faintest words on the worst of them:", round(worst, 2), "to 1")
    for n in ("vitalos light", "vitalos dark", "win95 light", "rig dark"): print(n, [(o["pick"], o["ground"], o["surface"][1], o["inkReach"]) for o in out if o["theme"] == n])
