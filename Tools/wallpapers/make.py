#!/usr/bin/env python3
"""Draws Triage's own wallpapers: python3 Tools/wallpapers/make.py   (needs rsvg-convert, numpy, contourpy, and Pillow)

Each one is a mask, not a picture: red says how much of the theme's ink goes there, green how much of its accent. The app mixes
them into the page's color, so one drawing suits every theme, light or dark, and any background color. Wide for computers and
tablets, tall for phones. All of it is our own."""
import math, random, subprocess, sys, pathlib
import numpy as np, contourpy
from PIL import Image

OUT = pathlib.Path(__file__).resolve().parents[2] / "Themes" / "wallpapers"
SIZES = {"wide": (2400, 1500), "tall": (1080, 2340)}

def ink(a): return f"rgb({round(255*a)},0,0)"
def acc(a): return f"rgb(0,{round(255*a)},0)"
def path(pts, close=False): return "M" + "L".join(f"{x:.1f} {y:.1f}" for x, y in pts) + ("Z" if close else "")
def line(d, c, w, extra=""): return f'<path d="{d}" fill="none" stroke="{c}" stroke-width="{w:.1f}" stroke-linejoin="round" stroke-linecap="round" {extra}/>'
def rect(x, y, w, h, fill="none", stroke=None, sw=0, r=0): return f'<rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{h:.1f}" rx="{r:.1f}" fill="{fill}"' + (f' stroke="{stroke}" stroke-width="{sw:.1f}"' if stroke else "") + "/>"
def circ(x, y, r, fill="none", stroke=None, sw=0): return f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r:.1f}" fill="{fill}"' + (f' stroke="{stroke}" stroke-width="{sw:.1f}"' if stroke else "") + "/>"
def text(x, y, s, size, c, anchor="middle", weight=600): return f'<text x="{x:.1f}" y="{y:.1f}" font-family="Space Grotesk" font-weight="{weight}" font-size="{size:.1f}" text-anchor="{anchor}" fill="{c}">{s}</text>'

# ---- Long Line: one line that never leaves the paper. It's a pulse, then the city at night, then a pulse again.

def longline(w, h):
    u = min(w, h) / 30; base = h * (0.66 if w > h else 0.60); o = []
    def beat(x, k=1.0): return [(x, 0), (x+.5*u, 0), (x+.95*u, .55*u*k), (x+1.4*u, 0), (x+1.9*u, 0), (x+2.15*u, -.45*u*k), (x+2.5*u, 5.2*u*k), (x+2.95*u, -1.35*u*k), (x+3.25*u, 0), (x+4.1*u, 0), (x+4.9*u, .95*u*k), (x+5.6*u, 0)]
    def block(x, bw, bh): return [(x, 0), (x, bh), (x+bw, bh), (x+bw, 0)]
    def gable(x, bw, bh, t): return [(x, 0), (x, bh), (x+bw/2, bh+t), (x+bw, bh), (x+bw, 0)]
    def tower(x):                                       # a water tower, legs and all, without lifting the pen
        return [(x, 0), (x, 5.2*u), (x+.5*u, 5.2*u), (x+.3*u, 7*u), (x+.1*u, 7*u), (x+.1*u, 9*u), (x+1.3*u, 10.1*u), (x+2.5*u, 9*u), (x+2.5*u, 7*u), (x+2.3*u, 7*u), (x+2.1*u, 5.2*u), (x+3.4*u, 5.2*u), (x+3.4*u, 0)]
    def spire(x): return [(x, 0), (x, 8*u), (x+.7*u, 8*u), (x+.7*u, 10.6*u), (x+1.3*u, 10.6*u), (x+1.3*u, 12*u), (x+1.55*u, 12*u), (x+1.7*u, 15*u), (x+1.85*u, 12*u), (x+2.1*u, 12*u), (x+2.1*u, 10.6*u), (x+2.7*u, 10.6*u), (x+2.7*u, 8*u), (x+3.4*u, 8*u), (x+3.4*u, 0)]
    def bridge(x):
        p = [(x, 0), (x, .9*u)]; span = 9*u
        for a, b in ((0, 1),):
            p += [(x + .2*u, 7.5*u), (x + .8*u, 7.5*u), (x + 1*u, .9*u)]
            p += [(x + .8*u, 7.4*u)] + [(x + .8*u + span*t, .9*u + 1.3*u + 5.2*u*(2*t-1)**2) for t in np.linspace(0, 1, 30)]
            p += [(x + span + .8*u, 7.5*u), (x + span + 1.4*u, 7.5*u), (x + span + 1.6*u, .9*u), (x + span + 1.6*u, 0)]
        return p
    city = []; x = 0
    for make, width, gap in (((lambda x: block(x, 2.4*u, 3.2*u)), 2.4, 0), (lambda x: block(x, 1.8*u, 6.4*u), 1.8, .5), (lambda x: gable(x, 2.6*u, 3.6*u, 1.6*u), 2.6, 0), (tower, 3.4, .4),
                             (spire, 3.4, .2), (lambda x: block(x, 2.2*u, 5*u), 2.2, 0), (lambda x: block(x, 1.5*u, 7.6*u), 1.5, .8), (bridge, 10.6, .6)):
        city += make(x); x += (width + gap) * u
    cw = x
    if w < h: city = [p for p in city if p[0] < 16.69*u or p == (16.7*u, 0)]
    cw = city[-1][0]
    start = (w - cw) * (.56 if w > h else .5)
    left = []; x = start - 1.5*u
    while x > -8*u: x -= 7.4*u; left = beat(x) + left
    right = []; x = start + cw + 1.2*u
    while x < w + 2*u: right += beat(x); x += 7.4*u
    lo = max(p[0] for p in left)
    up = lambda ps: [(px, base - py) for px, py in ps]
    o.append(circ(w*(.2 if w > h else .74), h*(.24 if w > h else .24), 2.5*u, acc(.5)))
    rnd = random.Random(7)
    for _ in range(90 if w > h else 60): o.append(circ(rnd.uniform(0, w), rnd.uniform(0, base - 13*u if w > h else base*.72), rnd.choice((1.6, 2.2, 3)), ink(rnd.uniform(.25, .7))))
    c2 = [(px + start, py) for px, py in city]
    # the river: the same line, upside down and broken by the water
    for i in range(26):
        y0 = base + (.55 + i*.42)*u; a = .5*(1 - i/26)
        o.append(f'<clipPath id="r{i}"><rect x="0" y="{y0:.1f}" width="{w}" height="{.2*u:.1f}"/></clipPath><g clip-path="url(#r{i})"><g transform="translate({math.sin(i*1.3)*.22*u:.1f} 0)">' +
                 line(path([(px, base + py*.72) for px, py in left + [(lo, 0)] + c2 + right]), ink(a), .34*u) + "</g></g>")
    o.append(line(path(up(c2)), ink(.95), .19*u)); o.append(line(path(up(left + [(start, 0)])), acc(1), .19*u)); o.append(line(path(up([(start + cw, 0)] + right)), acc(1), .19*u))
    # lit windows
    for bx, bw, bh in ((0, 2.4, 3.2), (2.4, 1.8, 6.4), (14.5, 2.2, 5)):
        for r in range(int(bh/.95)):
            for k in range(int(bw/.75)):
                if rnd.random() < .4: o.append(rect(start + (bx+.42+k*.75)*u, base - (bh-.55-r*.95)*u, .3*u, .42*u, acc(.75)))
    return o

# ---- Waiting Room: everybody in it is a little unwell.

def waiting(w, h):
    o = []; wide = w > h; u = (w/58) if wide else (w/25); floor = h*(.84 if wide else .76); rnd = random.Random(3)
    K = "rgb(0,0,0)"; L = .17*u
    def box(x, y, bw, bh, f=.16, r=.5, c=None, s=.9): return rect(x*u, floor - (y+bh)*u, bw*u, bh*u, c or ink(f), ink(s), L, r*u)
    def ln(pts, c=.9, sw=1.0): return line(path([(x*u, floor - y*u) for x, y in pts]), ink(c) if isinstance(c, float) else c, L*sw)
    def eye(x, y, kind, s=.42):
        if kind == "x": return ln([(x-s, y-s), (x+s, y+s)]) + ln([(x-s, y+s), (x+s, y-s)])
        if kind == "shut": return ln([(x-s, y), (x-s*.4, y-s*.5), (x+s*.4, y-s*.5), (x+s, y)])
        if kind == "swirl": return line("M" + "L".join(f"{(x+math.cos(t)*s*1.25*t/12)*u:.1f} {floor-(y+math.sin(t)*s*1.25*t/12)*u:.1f}" for t in np.linspace(0, 12.6, 40)), ink(.9), L*.8)
        return circ(x*u, floor - y*u, s*.45*u, ink(.95))
    # the wall: a dado rail and the floor
    o += [rect(0, floor + .9*u, w, h, ink(.07)), line(f"M0 {floor+.9*u:.1f}H{w}", ink(.55), L*.8), line(f"M0 {floor-15.2*u if wide else floor-16*u:.1f}H{w}", ink(.18), L*.7)]
    n = 7 if wide else 3; pitch = 6.6; x0 = ((w/u) - n*pitch)/2 + (2.6 if wide else .5)
    for i in range(n):                                   # chairs on one beam
        x = x0 + i*pitch
        o += [box(x+.2, 4.0, 5.2, 5.0, .10, .9), box(x-.05, 3.1, 5.7, 1.0, .22, .5)]
    o += [box(x0-.6, 2.5, n*pitch+.1, .5, .3, .2)]
    for i in range(n+1):
        if i % 2 == 0 or not wide: o += [ln([(x0+i*pitch-.45 if i else x0+.1, 2.5), (x0+i*pitch-.45 if i else x0+.1, .0)]), ln([(x0+i*pitch-1.5 if i else x0-1, 0), (x0+i*pitch+.7 if i else x0+1.2, 0)])]
    def solid(x, y, bw, bh, **k): return rect(x*u, floor-(y+bh)*u, bw*u, bh*u, K, None, 0, k.get("r", .5)*u) + box(x, y, bw, bh, **k)
    def laptop(x):                                       # a fever
        s = solid(x+.3, 5.0, 5, 3.9, f=.3, r=.35) + solid(x-.1, 4.1, 5.8, .8, f=.45, r=.3)
        s += eye(x+1.75, 7.35, "swirl") + eye(x+3.85, 7.35, "swirl") + ln([(x+2.2, 5.95), (x+2.8, 6.25), (x+3.4, 5.95)])
        s += line(path([((x+3.1)*u, floor-6.1*u), ((x+5.6)*u, floor-7.1*u)]), ink(.95), L*3.4) + line(path([((x+3.1)*u, floor-6.1*u), ((x+4.9)*u, floor-6.82*u)]), acc(1), L*1.6)
        for k in (0, 1, 2): s += line(f"M{(x+1.3+k*1.5)*u:.1f} {floor-9.6*u:.1f}c{-.6*u:.1f} {-.7*u:.1f} {.6*u:.1f} {-1.1*u:.1f} 0 {-1.9*u:.1f}", acc(.8), L*.9)
        return s
    def tube(x):                                         # a bump on the head
        s = solid(x+.1, 4.1, 5.4, 5.0, f=.3, r=.8) + solid(x+.75, 5.1, 4.1, 3.3, f=.12, r=.7) + eye(x+2, 7.1, "x") + eye(x+3.6, 7.1, "dot") + ln([(x+2.3, 5.9), (x+3.3, 5.9)])
        s += f'<g transform="rotate(-24 {(x+4.6)*u:.1f} {floor-8.9*u:.1f})">' + rect((x+3.4)*u, floor-9.4*u, 2.6*u, .95*u, K, None, 0, .45*u) + rect((x+3.4)*u, floor-9.4*u, 2.6*u, .95*u, acc(.6), acc(1), L*.7, .45*u) + "</g>"
        s += ln([(x+1.6, 9.1), (x+.7, 11.0)]) + ln([(x+2.6, 9.1), (x+3.9, 10.6)]); return s
    def floppy(x):                                       # forgot why it came
        s = solid(x+.6, 4.1, 4.4, 4.5, f=.34, r=.3) + solid(x+1.5, 7.0, 2.5, 1.6, f=.14, r=.1) + solid(x+1.15, 4.4, 3.3, 2.1, f=.1, r=.1) + eye(x+2.1, 5.75, "dot", .5) + eye(x+3.5, 5.75, "dot", .5) + ln([(x+2.5, 5.0), (x+3.1, 5.0)])
        s += text((x+5.1)*u, floor-9.5*u, "?", 2.1*u, acc(1)); return s
    def phone(x):                                        # dropped
        s = solid(x+1.4, 4.1, 2.9, 5.4, f=.3, r=.55) + solid(x+1.75, 4.7, 2.2, 4.3, f=.1, r=.25) + eye(x+2.35, 7.2, "shut", .36) + eye(x+3.35, 7.2, "shut", .36) + ln([(x+2.5, 6.1), (x+2.85, 6.35), (x+3.2, 6.1)])
        s += line(path([((x+a)*u, floor-b*u) for a, b in ((3.95, 8.7), (3.2, 8.2), (3.5, 7.9), (2.5, 7.95), (1.75, 7.7))]), acc(1), L*.9) + line(path([((x+a)*u, floor-b*u) for a, b in ((3.2, 8.2), (2.7, 9.0))]), acc(1), L*.8); return s
    def printer(x):                                      # can't keep anything down
        s = solid(x+1, 7.0, 3.6, 2.2, f=.1, r=.1) + solid(x, 4.1, 5.6, 3.2, f=.32, r=.45) + eye(x+1.9, 6.2, "x", .36) + eye(x+3.7, 6.2, "x", .36)
        s += rect((x+1.2)*u, floor-5.1*u, 3.2*u, .5*u, K, ink(.9), L, .2*u); px = [(x+1.4, 4.9), (x+1.4, 3.2), (x+1.1, 2.0), (x+1.3, .7), (x+3.9, .9), (x+4.2, 2.2), (x+4.2, 4.9)]
        s += f'<path d="{path([(a*u, floor-b*u) for a, b in px], True)}" fill="{ink(.2)}" stroke="{ink(.9)}" stroke-width="{L:.1f}" stroke-linejoin="round"/>'
        s += line(path([((x+a)*u, floor-b*u) for a, b in ((1.7, 3.3), (2.3, 3.3), (2.5, 3.9), (2.8, 2.5), (3.05, 3.3), (3.9, 3.3))]), acc(1), L); return s
    who = [laptop, None, tube, floppy, None, printer, phone] if wide else [laptop, floppy, tube]
    for i, f in enumerate(who):
        if f: o.append(f(x0 + i*pitch - .0))
    if wide:                                             # somebody's hat, kept on a chair
        x = x0 + 4*pitch; o += [solid(x+.7, 4.15, 4.0, .5, f=.4, r=.2), solid(x+1.4, 4.6, 2.6, 1.7, f=.4, r=.6), rect((x+1.45)*u, floor-5.25*u, 2.5*u, .5*u, acc(.9))]
    # a plant, doing better than anybody
    px = x0 - 2.6 if wide else 21.6; py = 0
    if wide:
        for a in (-62, -40, -18, 4, 27, 50, 70):
            t = math.radians(a); tip = (px + math.sin(t)*5.6, 4.4 + math.cos(t)*6.6); mid = (px + math.sin(t)*2.2 - math.cos(t)*1.2, 4 + math.cos(t)*4.2); mi2 = (px + math.sin(t)*2.2 + math.cos(t)*1.2, 4 + math.cos(t)*4.2)
            o.append(f'<path d="M{px*u:.1f} {floor-3.6*u:.1f}Q{mid[0]*u:.1f} {floor-mid[1]*u:.1f} {tip[0]*u:.1f} {floor-tip[1]*u:.1f}Q{mi2[0]*u:.1f} {floor-mi2[1]*u:.1f} {px*u:.1f} {floor-3.6*u:.1f}Z" fill="{acc(.34)}" stroke="{acc(.95)}" stroke-width="{L*.8:.1f}"/>')
        o.append(f'<path d="{path([((px-1.9)*u, floor-3.9*u), ((px+1.9)*u, floor-3.9*u), ((px+1.4)*u, floor), ((px-1.4)*u, floor)], True)}" fill="{K}"/><path d="{path([((px-1.9)*u, floor-3.9*u), ((px+1.9)*u, floor-3.9*u), ((px+1.4)*u, floor), ((px-1.4)*u, floor)], True)}" fill="{ink(.3)}" stroke="{ink(.9)}" stroke-width="{L:.1f}" stroke-linejoin="round"/>')
    # the sign: a calm heart rate, and the clock that never moves
    sx, sy = (w/u/2, 21.5) if wide else (w/u/2, 23.2)
    o += [ln([(sx-3.4, sy+2.6), (sx-3.4, sy+ (40 if not wide else 30))], .5, .7), ln([(sx+3.4, sy+2.6), (sx+3.4, sy+(40 if not wide else 30))], .5, .7), box(sx-5.2, sy-2.9, 10.4, 5.6, .14, .6), text(sx*u, floor-(sy+.85)*u, "NOW SERVING", .98*u, ink(.85), weight=600), text(sx*u, floor-(sy-1.95)*u, "72", 2.9*u, acc(1), weight=700)]
    cx, cy = (x0 + n*pitch - 2.6, 20.6) if wide else (4.6, 31.5)
    o += [circ(cx*u, floor-cy*u, 2.1*u, ink(.1), ink(.85), L), ln([(cx, cy), (cx, cy+1.45)]), ln([(cx, cy), (cx+1.0, cy-.5)])] + [ln([(cx+math.sin(t)*1.62, cy+math.cos(t)*1.62), (cx+math.sin(t)*1.82, cy+math.cos(t)*1.82)], .7, .8) for t in np.linspace(0, 2*math.pi, 13)[:-1]]
    fx, fy = (x0 + .6, 18.2) if wide else (17.2, 29.6)   # an eye chart for computers
    o.append(box(fx, fy, 4.6, 6.0, .1, .2))
    for s, yy, sz in (("0", 4.05, 1.75), ("1 0", 2.75, 1.2), ("0 1 1", 1.75, .85), ("1 0 0 1", 1.0, .58), ("0 1 1 0 1", .45, .4)): o.append(text((fx+2.3)*u, floor-(fy+yy)*u, s, sz*u, ink(.9)))
    return o

# ---- Platter: a hard disk with its lid off, drawn from what's on it.

def platter(w, h):
    o = []; wide = w > h; cx, cy = (w*.60, h*1.02) if wide else (w*.30, h*.72); R = (h*1.18) if wide else h*.56; r0 = R*.20; rnd = random.Random(11)
    def arc(r, a, b): return f"M{cx+math.cos(a)*r:.1f} {cy+math.sin(a)*r:.1f}A{r:.1f} {r:.1f} 0 {1 if b-a > math.pi else 0} 1 {cx+math.cos(b)*r:.1f} {cy+math.sin(b)*r:.1f}"
    step = R/74; r = r0 + step*2
    while r < R - step:
        o.append(line(arc(r, 0, math.pi) + arc(r, math.pi, 2*math.pi), ink(.13), step*.16))
        a0 = a = rnd.uniform(0, 2*math.pi); full = rnd.random() < .32      # every track starts somewhere else
        while a < a0 + 2*math.pi - .03:
            ln = rnd.expovariate(1)*(.6 if full else .2)*(R/r)**.4 + .012; gap = rnd.expovariate(1)*(.05 if full else .35) + .012; b = min(a+ln, a0 + 2*math.pi - .02)
            t = rnd.random(); o.append(f'<path d="{arc(r, a, b)}" fill="none" stroke="{acc(.9) if t < .11 else ink(.55) if t < .5 else ink(.3)}" stroke-width="{step*.56:.1f}"/>')
            a = b + gap
        r += step
    o += [circ(cx, cy, R, "none", ink(.8), step*.3), circ(cx, cy, r0, "rgb(0,0,0)", ink(.8), step*.3), circ(cx, cy, r0*.68, ink(.14), ink(.5), step*.2)]
    for k in range(6): t = k*math.pi/3 + .3; o.append(circ(cx+math.cos(t)*r0*.48, cy+math.sin(t)*r0*.48, r0*.07, "rgb(0,0,0)", ink(.8), step*.2))
    # the arm, parked over today
    px, py = (w*.94, h*.10) if wide else (w*.90, h*.10); t = math.radians(214 if wide else 262); tip = (cx+math.cos(t)*R*.64, cy+math.sin(t)*R*.64); d = math.atan2(tip[1]-py, tip[0]-px); n = (-math.sin(d), math.cos(d)); hw = R*.055; L = math.hypot(tip[0]-px, tip[1]-py)
    p = lambda f, k: (px+math.cos(d)*L*f+n[0]*hw*k, py+math.sin(d)*L*f+n[1]*hw*k)
    body = path([p(-.05, 1), p(.55, .62), p(.93, .2), p(1, .17), p(1, -.17), p(.93, -.2), p(.55, -.62), p(-.05, -1)], True)
    o += [f'<path d="{body}" fill="rgb(0,0,0)"/><path d="{body}" fill="{ink(.3)}" stroke="{ink(.95)}" stroke-width="{step*.34:.1f}" stroke-linejoin="round"/>', f'<path d="{path([p(.2, .42), p(.5, .3), p(.5, -.3), p(.2, -.42)], True)}" fill="rgb(0,0,0)" stroke="{ink(.8)}" stroke-width="{step*.25:.1f}" stroke-linejoin="round"/>',
          circ(px, py, hw*1.9, "rgb(0,0,0)"), circ(px, py, hw*1.9, ink(.3), ink(.95), step*.34), circ(px, py, hw*.85, "rgb(0,0,0)", ink(.9), step*.25), circ(*p(1, 0), hw*.3, acc(1))]
    return o

# ---- Night Shift: the machines are on, and somebody's keeping them company.

def night(w, h):
    o = []; wide = w > h; vx, vy = w*(.5 if wide else .5), h*(.50 if wide else .46); rnd = random.Random(5); K = "rgb(0,0,0)"
    half, ceil, flr = (w*.5, vy*1.5, (h-vy)*1.45) if wide else (w*.66, vy*1.15, (h-vy)*1.02)
    P = lambda x, y, z: (vx + x/z, vy + y/z)             # x, y at z = 1
    depths = [1.0]; 
    while depths[-1] < 9: depths.append(depths[-1]*1.27)
    for i in range(-6, 7): o.append(line(path([P(half*i/6, flr, 1), P(half*i/6, flr, 9)]), ink(.16), 2))
    for z in depths: o.append(line(path([P(-half, flr, z), P(half, flr, z)]), ink(.2), 2))
    for z, z2 in list(zip(depths, depths[1:]))[::-1]:     # lamps
        a, b = z*1.06, z*1.16; q = [P(-half*.16, -ceil, a), P(half*.16, -ceil, a), P(half*.16, -ceil, b), P(-half*.16, -ceil, b)]
        o.append(f'<path d="{path(q, True)}" fill="{ink(.75)}"/>')
    for side in (-1, 1):
        for z, z2 in list(zip(depths, depths[1:]))[::-1]:
            X = side*half; zb = z2*.985; top, bot = -ceil*.82, flr*.97; fade = max(.25, 1 - (z-1)/8)
            o.append(f'<path d="{path([P(X, top, z), P(X, top, zb), P(X, bot, zb), P(X, bot, z)], True)}" fill="{K}"/><path d="{path([P(X, top, z), P(X, top, zb), P(X, bot, zb), P(X, bot, z)], True)}" fill="{ink(.10)}" stroke="{ink(.75*fade+.1)}" stroke-width="{max(1.5, 5/z):.1f}" stroke-linejoin="round"/>')
            rows = 15
            for r in range(rows):
                y0 = top + (bot-top)*(r+.4)/(rows+.2); y1 = y0 + (bot-top)/(rows+.2)*.74; za, zc = z + (zb-z)*.07, z + (zb-z)*.93
                o.append(f'<path d="{path([P(X, y0, za), P(X, y0, zc), P(X, y1, zc), P(X, y1, za)], True)}" fill="{ink(.13 + .12*rnd.random())}" stroke="{ink(.36*fade)}" stroke-width="{max(1, 2.4/z):.1f}"/>')
                for k in range(5):
                    if rnd.random() < .6:
                        zl = za + (zc-za)*(.10 + k*.085); c = P(X, (y0+y1)/2, zl); o.append(circ(c[0], c[1], max(1.4, 7.5/zl), acc(1) if rnd.random() < .72 else ink(.95)))
    e = [P(-half*.98, -ceil*.5, 9), P(half*.98, -ceil*.5, 9), P(half*.98, flr, 9), P(-half*.98, flr, 9)]
    o.append(f'<path d="{path(e, True)}" fill="{ink(.5)}"/>')
    # the cat
    z = 2.7 if wide else 2.5; s = (min(w, h)*.30)/z; x, y = P(half*(.13 if wide else .1), flr, z); C = lambda a, b: f"{x+a*s:.1f} {y+b*s:.1f}"
    cat = f"M{C(-.34,0)}C{C(-.46,-.28)} {C(-.30,-.55)} {C(-.19,-.66)}C{C(-.27,-.74)} {C(-.27,-.86)} {C(-.25,-.92)}L{C(-.23,-1.12)}L{C(-.09,-1.0)}C{C(-.03,-1.02)} {C(.05,-1.02)} {C(.10,-1.0)}L{C(.24,-1.12)}L{C(.26,-.92)}C{C(.28,-.84)} {C(.28,-.74)} {C(.19,-.66)}C{C(.32,-.52)} {C(.44,-.28)} {C(.34,0)}Z"
    tail = f"M{C(.30,-.05)}C{C(.62,.04)} {C(.86,-.06)} {C(.74,-.30)}C{C(.70,-.38)} {C(.60,-.36)} {C(.61,-.28)}"
    o += [f'<ellipse cx="{x+s*.08:.1f}" cy="{y:.1f}" rx="{s*.62:.1f}" ry="{s*.07:.1f}" fill="{ink(.3)}"/>', line(tail, K, s*.2), line(tail, ink(.9), s*.12), f'<path d="{cat}" fill="{K}" stroke="{K}" stroke-width="{s*.09:.1f}"/><path d="{cat}" fill="{ink(.9)}"/>',
          circ(x-s*.095, y-s*.83, s*.042, acc(1)), circ(x+s*.105, y-s*.83, s*.042, acc(1)), line(f"M{C(-.13,0)}L{C(-.11,-.26)}M{C(.13,0)}L{C(.11,-.26)}", K, s*.022)]
    return o

# ---- Hot Spots: a board, mapped like mountains. The peaks are where the heat is.

def hot(w, h):
    o = []; wide = w > h; u = min(w, h)/30; rnd = random.Random(21)
    pk = [(.30, .44, 1.0, 5.4, "71°"), (.63, .66, .78, 4.6, "58°"), (.80, .24, .52, 4.0, "44°"), (.10, .86, .42, 3.8, "39°"), (.47, .12, .38, 3.4, "37°"), (.95, .88, .46, 4.2, "41°")] if wide else \
         [(.40, .30, 1.0, 5.6, "71°"), (.70, .58, .78, 5.0, "58°"), (.16, .72, .52, 4.2, "44°"), (.82, .88, .44, 4.0, "40°"), (.86, .10, .40, 4.0, "38°")]
    nx, ny = 260, round(260*h/w); X, Y = np.meshgrid(np.linspace(0, w, nx), np.linspace(0, h, ny)); Z = np.zeros_like(X)
    for fx, fy, a, s, _ in pk:
        dx, dy = X-fx*w, Y-fy*h; t = np.arctan2(dy, dx); d = np.hypot(dx, dy*1.12)/(s*u); Z += a*np.exp(-(d*(1 + .10*np.sin(3*t+fx*9) + .06*np.sin(5*t+fy*7)))**1.25)
    for k in range(14): cx, cy, s = rnd.uniform(0, w), rnd.uniform(0, h), rnd.uniform(3, 8)*u; Z += rnd.uniform(-.06, .07)*np.exp(-((X-cx)**2+(Y-cy)**2)/(s*s))
    # the board under it: traces that only ever turn at 45 degrees
    for _ in range(54 if wide else 46):
        x, y = rnd.uniform(0, w), rnd.uniform(0, h); pts = [(x, y)]; d = rnd.randrange(8)
        for _ in range(rnd.randrange(2, 5)):
            L = rnd.uniform(1.5, 7)*u; a = d*math.pi/4; x += math.cos(a)*L; y += math.sin(a)*L; pts.append((x, y)); d = (d + rnd.choice((-1, 1))) % 8
        o += [line(path(pts), ink(.17), .11*u), circ(*pts[0], .2*u, "rgb(0,0,0)", ink(.3), .1*u), circ(*pts[-1], .2*u, "rgb(0,0,0)", ink(.3), .1*u)]
    g = contourpy.contour_generator(X, Y, Z); levels = np.arange(.06, 1.3, .058)
    for i, lv in enumerate(levels):
        hotness = min(1, lv/.85); big = i % 4 == 0
        for c in g.lines(lv):
            if len(c) < 8: continue
            closed = np.allclose(c[0], c[-1]); d = path(c[::2] if len(c) > 30 else c, closed)
            o.append(line(d, acc(.35+.65*hotness) if hotness > .42 else ink(.30 + .5*hotness + (.14 if big else 0)), (.13 if big else .075)*u))
    for fx, fy, a, s, t in pk:                            # what's under each peak, and how hot it is
        k = (1.5 + 1.3*a)*u; x, y = fx*w, fy*h
        for j in range(5):
            q = (j-2)*k*.34
            for v in ((q, -k, q, -k*1.28), (q, k, q, k*1.28), (-k, q, -k*1.28, q), (k, q, k*1.28, q)): o.append(line(f"M{x+v[0]:.1f} {y+v[1]:.1f}L{x+v[2]:.1f} {y+v[3]:.1f}", ink(.85), .12*u))
        o += [rect(x-k, y-k, 2*k, 2*k, "rgb(0,0,0)", ink(.9), .13*u, .28*u), text(x, y+k*.3, t, k*.86, acc(1) if a > .6 else ink(.9))]
    return o

ALL = {"longline": longline, "waiting": waiting, "platter": platter, "night": night, "hot": hot}

if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    for name, f in ALL.items():
        if sys.argv[1:] and name not in sys.argv[1:]: continue
        for kind, (w, h) in SIZES.items():
            svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}"><rect width="{w}" height="{h}" fill="#000"/>' + "".join(f(w, h)) + "</svg>"
            p = subprocess.run(["rsvg-convert", "-f", "png"], input=svg.encode(), capture_output=True, check=True).stdout
            import io
            im = Image.open(io.BytesIO(p)).convert("RGB").quantize(128, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
            im.save(OUT / f"{name}-{kind}.png", optimize=True)
            print(name, kind, (OUT / f"{name}-{kind}.png").stat().st_size // 1024, "KB")
