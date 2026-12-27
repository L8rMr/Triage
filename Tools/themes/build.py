#!/usr/bin/env python3
"""Draws Themes/<id>/icons/*.png from Tools/themes/svg/<id>/*.svg, and art/ from svg/<id>/art/, and checks the kit.

  python3 Tools/themes/build.py              every theme
  python3 Tools/themes/build.py win95 xp     only these
  python3 Tools/themes/build.py --check      only check
  python3 Tools/themes/build.py --sheets DIR also save a contact sheet per theme

Needs rsvg-convert (librsvg) and Pillow. With the pyoxipng package the files come out a little smaller. Names: Themes/names.json. A name plus "-s" is the small drawing of a pixel theme,
plus "-on" the chosen look, plus "-dark" the drawing for dark mode. In a one-color theme the picture is black with alpha."""
import io, json, pathlib, re, subprocess, sys
from PIL import Image, ImageChops, ImageDraw
try: import oxipng
except ImportError: oxipng = None

ROOT = pathlib.Path(__file__).resolve().parents[2]
THEMES, SVG = ROOT/'Themes', ROOT/'Tools/themes/svg'
IDS = 'vitalos apple aqua win95 xp win11 mac1bit gnome phosphor braun rpg rig daybook flip classic slumber'.split()
NAMES = json.loads((THEMES/'names.json').read_text())
COLORS = 'bg surface sidebar ink dim line accent accentInk good busy warn selection selectionInk field button buttonInk'.split()
KEYS = dict(fonts='body bold title mono number', sizes='body small title h1 h2 number', metrics='row button field tab radius border pad gap sidebar', pulse='width color grid glow gap old')

def base(stem): return re.sub(r'(-(s|on|dark))+$', '', stem)

def on(im, bg): return Image.alpha_composite(Image.new('RGBA', im.size, bg), im).convert('RGB')

def shrink(im):
    """The smallest PNG nobody could tell from the original: gray with alpha, a palette, or full color."""
    forms = [im]
    if all(hi == 0 for _, hi in im.convert('RGB').getextrema()): forms.append(im.convert('LA'))
    q = im.quantize(256, method=Image.Quantize.FASTOCTREE, dither=Image.Dither.NONE)
    if all(hi <= 10 for bg in ('#000', '#FFF') for _, hi in ImageChops.difference(on(im, bg), on(q.convert('RGBA'), bg)).getextrema()): forms.append(q)
    out = []
    for f in forms:
        b = io.BytesIO(); f.save(b, 'PNG', optimize=True); out.append(b.getvalue())
    best = min(out, key=len)
    return bytes(oxipng.optimize_from_memory(best, level=4)) if oxipng else best

def draw(svg, px, tint, own):
    raw = svg.read_text()
    if tint and not own: raw = raw.replace('currentColor', '#000')
    png = subprocess.run(['rsvg-convert', '-w', str(px), '-h', str(px), '-a'], input=raw.encode(), capture_output=True, check=True).stdout
    im = Image.open(io.BytesIO(png)).convert('RGBA')
    if im.size != (px, px):
        full = Image.new('RGBA', (px, px)); full.paste(im, ((px-im.width)//2, (px-im.height)//2)); im = full
    if tint and not own:
        a = im.getchannel('A'); im = Image.merge('RGBA', [Image.new('L', im.size, 0)]*3+[a])
    return im

def build(id):
    t = json.loads((THEMES/id/'theme.json').read_text()); out = THEMES/id/'icons'; out.mkdir(parents=True, exist_ok=True)
    want = set()
    for f in sorted((SVG/id).glob('*.svg')):
        box = float(re.search(r'viewBox="[\d.\s-]*?([\d.]+)"', f.read_text()).group(1))
        own = base(f.stem) in NAMES['ownColors']
        px = int(box) if t['pixel'] else 96
        im = draw(f, px, t['tint'], own); want.add(f.stem+'.png')
        if t['pixel'] and any(im.getchannel('A').histogram()[1:255]): print(f'  {id}/{f.stem}: soft edges')
        (out/(f.stem+'.png')).write_bytes(shrink(im))
    for p in out.glob('*.png'):
        if p.name not in want: p.unlink()

def art(id):
    src = SVG/id/'art'
    if not src.is_dir(): return
    out = THEMES/id/'art'; out.mkdir(exist_ok=True); pixel = json.loads((THEMES/id/'theme.json').read_text())['pixel']; want = set()
    for f in sorted(src.iterdir()):
        if f.suffix == '.png': im = Image.open(f).convert('RGBA')
        else:
            w, h = map(float, re.search(r'viewBox="[\d.-]+ [\d.-]+ ([\d.]+) ([\d.]+)"', f.read_text()).groups())
            k = 1 if pixel else (96 if f.stem.startswith(('kind-', 'phone-')) else 216)/max(w, h)
            im = Image.open(io.BytesIO(subprocess.run(['rsvg-convert', '-w', str(round(w*k)), '-h', str(round(h*k)), f], capture_output=True, check=True).stdout)).convert('RGBA')
        (out/(f.stem+'.png')).write_bytes(shrink(im)); want.add(f.stem+'.png')
    for p in out.glob('*.png'):
        if p.name not in want: p.unlink()

def check(id):
    bad = []; t = json.loads((THEMES/id/'theme.json').read_text()); have = {p.stem for p in (THEMES/id/'icons').glob('*.png')}
    bad += [f'no icon {n}' for n in NAMES['names'] if n not in have]
    if t['pixel']: bad += [f'no small icon {n}' for n in NAMES['names'] if n+'-s' not in have]
    bad += [f'unknown icon {n}' for n in have if base(n) not in NAMES['names']]
    bad += [f'no {k}' for k in 'id name era about scheme tint pixel fonts sizes metrics pulse phone more'.split() if k not in t]
    for part, ks in KEYS.items(): bad += [f'no {part}.{k}' for k in ks.split() if k not in t[part]]
    hexy = re.compile(r'#[0-9A-F]{6}([0-9A-F]{2})?$')
    for m in {'both': ('light', 'dark')}.get(t['scheme'], (t['scheme'],)):
        bad += [f'no {m}.{k}' for k in COLORS if k not in t.get(m, {})]
        bad += [f'{m}.{k} is {v}' for k, v in t.get(m, {}).items() if not hexy.match(v)]
        for k, v in [(k, t['pulse'][k]) for k in ('color', 'grid')]+list(t['more'].get('pulseStates', {'missing': 'pulseStates'}).items()):
            if v and not hexy.match(v) and v not in t[m] and v not in t['more'].get(m, {}): bad.append(f'pulse.{k} {v} is no color of {m}')
    known = {f['family'] for f in json.loads((THEMES/'fonts/fonts.json').read_text()).values()} | {'system', 'system-mono'}
    bad += [f'no font {f}' for f in t['fonts'].values() if f not in known]
    return bad

def sheet(id, to):
    t = json.loads((THEMES/id/'theme.json').read_text()); names = list(NAMES['names']); cell, cols = 104, 14; rows = -(-len(names)//cols)
    modes = ['light', 'dark'] if t['scheme'] == 'both' else [t['scheme']]*2
    im = Image.new('RGB', (cols*cell, rows*cell*2+8), '#888'); d = ImageDraw.Draw(im)
    for k, m in enumerate(modes):
        c = t[m]; y0 = k*(rows*cell+8); bg = c['bg'] if k == 0 or len(set(modes)) == 2 else c['surface']; d.rectangle([0, y0, im.width, y0+rows*cell-1], fill=bg[:7])
        for i, n in enumerate(names):
            x, y = i % cols*cell, y0+i//cols*cell; p = THEMES/id/'icons'
            for f, s, dx in ((n, 64 if t['pixel'] else 56, 4), (n+'-s' if t['pixel'] else n, 32 if t['pixel'] else 24, 70)):
                q = p/(f+'-dark.png') if m == 'dark' and (p/(f+'-dark.png')).exists() else p/(f+'.png')
                if not q.exists(): continue
                g = Image.open(q).convert('RGBA'); g = g.resize((s, s) if not t['pixel'] else (g.width*2, g.height*2), Image.NEAREST if t['pixel'] else Image.LANCZOS)
                if t['tint'] and n not in NAMES['ownColors']: g = Image.merge('RGBA', [Image.new('L', g.size, int(c['ink'][j:j+2], 16)) for j in (1, 3, 5)]+[g.getchannel('A')])
                im.paste(g, (x+dx, y+8), g)
            d.text((x+4, y+82), n, fill=c['ink'][:7])
    im.save(pathlib.Path(to)/f'{id}.png')

if __name__ == '__main__':
    a = sys.argv[1:]; to = None
    if '--sheets' in a: i = a.index('--sheets'); to = a[i+1]; del a[i:i+2]
    only = '--check' in a; ids = [x for x in a if x != '--check'] or [x for x in IDS if (THEMES/x/'theme.json').exists()]; fail = False
    for id in ids:
        if not only: build(id); art(id)
        if to: sheet(id, to)
        b = check(id); fail |= bool(b); print(id, 'ok' if not b else '; '.join(b))
    print(f"{sum(p.stat().st_size for p in THEMES.rglob('*') if p.is_file())/1e6:.2f} MB in Themes/"); sys.exit(fail)
