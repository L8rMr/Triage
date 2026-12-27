#!/usr/bin/env python3
"""Store visual assets for the MSIX, every scale, from Resources/AppIcon-1024.png.

    python Windows/Store/make-assets.py <out-dir>        (needs Pillow)

Writes <out-dir>/Assets/*.png with MRT qualifiers (scale-100…400, targetsize-16…256, altform-unplated);
makepri then folds them into resources.pri so Windows picks the right one.
"""
import os
import sys
from PIL import Image, ImageDraw

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "Resources", "AppIcon-1024.png")
BG = (245, 246, 248, 255)       # the website's light grey: wide tiles and the splash screen sit on it
SCALES = (100, 125, 150, 200, 400)
LIMIT = 200 * 1024

icon = Image.open(SRC).convert("RGBA")
small = Image.open(SRC.replace("AppIcon-1024", "AppIcon-small-1024")).convert("RGBA")     # simpler drawing for 24px and under


def rounded(img, radius_frac=0.2):
    """The icon with soft corners on transparent, for the small taskbar/Start icon (a full-bleed square reads as a block)."""
    s = img.size[0]
    mask = Image.new("L", (s * 4, s * 4), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, s * 4 - 1, s * 4 - 1), radius=int(s * 4 * radius_frac), fill=255)
    out = img.copy()
    out.putalpha(mask.resize((s, s), Image.LANCZOS))
    return out


ROUND = rounded(icon)
SMALL = rounded(small)


def square(size, src=icon):
    return src.resize((size, size), Image.LANCZOS)


def banner(w, h):
    """The icon centered on light grey, sized to the shorter side with some air around it."""
    canvas = Image.new("RGBA", (w, h), BG)
    s = int(min(w, h) * 0.8)
    canvas.alpha_composite(square(s, ROUND), ((w - s) // 2, (h - s) // 2))
    return canvas


def main(out):
    d = os.path.join(out, "Assets")
    os.makedirs(d, exist_ok=True)

    def save(img, name):
        path = os.path.join(d, name)
        img.save(path, optimize=True)
        # the Store's certification kit refuses any image of 200 KB or more: big ones go to a 256-color palette
        if os.path.getsize(path) >= LIMIT:
            img.quantize(colors=256, method=Image.Quantize.FASTOCTREE, dither=Image.Dither.FLOYDSTEINBERG).save(path, optimize=True)
        if os.path.getsize(path) >= LIMIT:
            raise SystemExit(f"{name} is still {os.path.getsize(path)} bytes")

    for sc in SCALES:
        f = sc / 100
        save(square(round(44 * f), ROUND), f"Square44x44Logo.scale-{sc}.png")
        save(square(round(71 * f)), f"Square71x71Logo.scale-{sc}.png")
        save(square(round(150 * f)), f"Square150x150Logo.scale-{sc}.png")
        save(square(round(310 * f)), f"Square310x310Logo.scale-{sc}.png")
        save(square(round(50 * f)), f"StoreLogo.scale-{sc}.png")
        save(banner(round(310 * f), round(150 * f)), f"Wide310x150Logo.scale-{sc}.png")
        save(banner(round(620 * f), round(300 * f)), f"SplashScreen.scale-{sc}.png")
    for t in (16, 20, 24, 30, 32, 36, 40, 48, 60, 64, 72, 80, 96, 256):
        img = square(t, SMALL if t <= 24 else ROUND)
        save(img, f"Square44x44Logo.targetsize-{t}.png")
        save(img, f"Square44x44Logo.targetsize-{t}_altform-unplated.png")
        save(img, f"Square44x44Logo.targetsize-{t}_altform-lightunplated.png")
    print(f"{len(os.listdir(d))} assets in {d}")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "msix-assets")
