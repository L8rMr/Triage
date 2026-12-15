#!/usr/bin/env python3
"""Store screenshots (1920x1080) from the Windows CI page shots (the "shots" branch, windows/*.png).

    git show origin/shots:windows/00-home.png > shots/00-home.png   (or download the Triage-Windows-screenshots artifact)
    python Windows/Store/make-screenshots.py shots Store/screenshots

Each window shot goes, scaled to fit, on the icon's navy with a soft shadow. Order = the Store's order.
"""
import os
import sys
from PIL import Image, ImageDraw, ImageFilter

PICKS = [  # (shot, store file name)
    ("00-home", "01-home"),
    ("01-heart", "02-heart"),
    ("03-files", "03-files"),
    ("04-clean", "04-free-up-space"),
    ("08-settings-iphone", "05-iphone"),
    ("16-tool-diskmap", "06-disk-map"),
    ("21-tool-startup", "07-startup-items"),
    ("12-tool-pdf", "08-pdf-editor"),
    ("35-theme-win95-home", "09-theme-win95"),
    ("29-theme-apple-dark-home", "10-theme-dark"),
]
W, H = 1920, 1080
TOP, BOTTOM = (22, 28, 78), (8, 10, 36)


def backdrop():
    bg = Image.new("RGB", (W, H))
    d = ImageDraw.Draw(bg)
    for y in range(H):
        t = y / (H - 1)
        d.line([(0, y), (W, y)], fill=tuple(round(a + (b - a) * t) for a, b in zip(TOP, BOTTOM)))
    return bg.convert("RGBA")


def compose(path):
    shot = Image.open(path).convert("RGBA")
    k = min((W - 160) / shot.width, (H - 100) / shot.height)
    shot = shot.resize((round(shot.width * k), round(shot.height * k)), Image.LANCZOS)
    x, y = (W - shot.width) // 2, (H - shot.height) // 2
    img = backdrop()
    shadow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rectangle((x + 6, y + 14, x + shot.width + 6, y + shot.height + 14), fill=(0, 0, 0, 150))
    img.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(22)))
    img.alpha_composite(shot, (x, y))
    return img.convert("RGB")


def main(src, out):
    os.makedirs(out, exist_ok=True)
    for shot, name in PICKS:
        p = os.path.join(src, shot + ".png")
        if not os.path.exists(p):
            print("missing", p)
            continue
        compose(p).save(os.path.join(out, name + ".png"), optimize=True)
        print("wrote", name)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "shots", sys.argv[2] if len(sys.argv) > 2 else "Store/screenshots")
