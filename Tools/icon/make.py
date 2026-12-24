#!/usr/bin/env python3
"""Every app icon, from the SVG masters beside this file.

    python Tools/icon/make.py [site checkout]        (needs Pillow, Playwright, and Chrome at $CHROME)

icon.svg is the icon; icon-dark and icon-tinted are the iPhone's Dark Mode and tinted looks; icon-small is the
simplified one for 24px and under; icon-android has the same drawing inside Android's safe middle.
"""
import io, os, sys
from PIL import Image, ImageDraw
from playwright.sync_api import sync_playwright

HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
L = Image.LANCZOS


def draw(names):
    out = {}
    with sync_playwright() as p:
        b = p.chromium.launch(executable_path=os.environ.get("CHROME", "/usr/bin/google-chrome"))
        g = b.new_page(viewport={"width": 1024, "height": 1024}, device_scale_factor=2)
        for n in names:
            g.set_content(f"<body style='margin:0'>{open(os.path.join(HERE, n + '.svg')).read()}")
            out[n] = Image.open(io.BytesIO(g.screenshot())).convert("RGB").resize((1024, 1024), L)
        b.close()
    return out


def rounded(img, frac=0.2237, margin=0):
    s = img.width; m = Image.new("L", (s * 4, s * 4), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, s * 4 - 1, s * 4 - 1), radius=int(s * 4 * frac), fill=255)
    r = img.convert("RGBA"); r.putalpha(m.resize((s, s), L))
    if margin:
        c = Image.new("RGBA", (s, s), (0, 0, 0, 0)); k = s - 2 * margin
        c.alpha_composite(r.resize((k, k), L), (margin, margin)); r = c
    return r


def ico(path, big, small, sizes):
    fr = [(small if s <= 24 else big).resize((s, s), L) for s in sizes]
    fr[-1].save(path, format="ICO", sizes=[(s, s) for s in sizes], append_images=fr[:-1])


I = draw(["icon", "icon-dark", "icon-tinted", "icon-small", "icon-android"])
at = lambda p: os.path.join(ROOT, p)
S = "iOS/Triage/Assets.xcassets/AppIcon.appiconset/"
I["icon"].save(at(S + "AppIcon-1024.png")); I["icon-dark"].save(at(S + "AppIcon-dark-1024.png")); I["icon-tinted"].convert("L").convert("RGB").save(at(S + "AppIcon-tinted-1024.png"))
I["icon"].convert("RGBA").save(at("Resources/AppIcon-1024.png")); I["icon-small"].convert("RGBA").save(at("Resources/AppIcon-small-1024.png"))
rounded(I["icon"], margin=36).save(at("Windows/Triage.App/Assets/AppIcon-1024.png"))
ico(at("Windows/Triage.App/Assets/Triage.ico"), rounded(I["icon"]), rounded(I["icon-small"]), [16, 20, 24, 32, 40, 48, 64, 96, 128, 256])
I["icon-android"].resize((432, 432), L).save(at("Android/app/src/main/res/drawable-nodpi/ic_launcher_art.png"))

if len(sys.argv) > 1:
    site = lambda p: os.path.join(sys.argv[1], p); full = I["icon"]; R = rounded(full); RS = rounded(I["icon-small"])
    full.resize((180, 180), L).save(site("apple-touch-icon.png")); RS.resize((32, 32), L).save(site("favicon-32.png"))
    ico(site("favicon.ico"), R, RS, [16, 24, 32, 48])
    for f, s in (("icon-96.png", 96), ("icon-192.png", 192), ("icon.png", 512), ("img/icon.png", 256)): full.resize((s, s), L).save(site(f))
    full.resize((36, 36), L).save(site("img/n/icon-36.webp"), quality=95)
