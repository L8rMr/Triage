/* Triage screens drawn on canvas, one scene per thing the page describes.
   Each scene paints a full display at a moment t (seconds) of its loop. */
(function () {
  const G = '#3DDC97', AMB = '#F5B451', COR = '#FF7A6B', INK = '#F2F4F5', MUT = '#9AA3AB', BG = '#0d1013', CARD = '#151a1f', LINE = '#222a31';
  const DISP = '"Barlow Condensed", "Arial Narrow", sans-serif', TXT = '"Barlow", "Helvetica Neue", Arial, sans-serif', MONO = '"IBM Plex Mono", Menlo, monospace';
  const clamp = (x, a = 0, b = 1) => Math.max(a, Math.min(b, x));
  const lerp = (a, b, t) => a + (b - a) * t;
  const seg = (t, a, b) => clamp((t - a) / (b - a));
  const ease = t => t < .5 ? 4 * t * t * t : 1 - ((-2 * t + 2) ** 3) / 2;
  const back = t => { const c = 1.6; return 1 + (c + 1) * (t - 1) ** 3 + c * (t - 1) ** 2; };
  const gs = (t, c, w, a) => a * Math.exp(-(((t - c) / w) ** 2));
  const wave = t => gs(t, .16, .035, .12) + gs(t, .295, .009, -.12) + gs(t, .32, .011, 1) + gs(t, .345, .012, -.26) + gs(t, .56, .06, .28);
  const mix = (a, b, t) => { const p = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16)); const A = p(a), B = p(b); return `rgb(${A.map((v, i) => Math.round(v + (B[i] - v) * t)).join(',')})`; };

  const ecgCache = new Map();
  function kit(ctx) {
    const k = {
      rr(x, y, w, h, r, fill, stroke, lw = 2) { ctx.beginPath(); ctx.roundRect(x, y, w, h, r); if (fill) { ctx.fillStyle = fill; ctx.fill(); } if (stroke) { ctx.strokeStyle = stroke; ctx.lineWidth = lw; ctx.stroke(); } },
      tx(s, x, y, size, color = INK, { w = 500, f = TXT, a = 'left', b = 'alphabetic' } = {}) { ctx.font = `${w} ${size}px ${f}`; ctx.fillStyle = color; ctx.textAlign = a; ctx.textBaseline = b; ctx.fillText(s, x, y); return ctx.measureText(s).width; },
      ecg(x, y, w, h, t, bpm, color, amp = .8, win = 3.2) {
        // samples sit on a fixed time grid, so the trace slides rigidly instead of re-sampling (no flicker on the spike)
        const dt = win / w, B = typeof bpm === 'function' ? bpm : () => bpm;
        const i0 = Math.ceil((t - win) / dt), i1 = Math.floor(t / dt);
        let ph;
        if (typeof bpm === 'function') { ph = 0; const a = Math.min(0, i0); for (let i = a; i < i0; i++) ph += B(Math.max(0, i * dt)) / 60 * dt; if (a === i0 && i0 < 0) ph = i0 * dt * B(0) / 60; }
        else ph = i0 * dt * bpm / 60;
        if (typeof bpm === 'function' && i0 > 0) {
          const c = ecgCache.get(bpm); let from = 0; ph = 0;
          if (c && c.dt === dt && c.i <= i0) { from = c.i; ph = c.ph; }
          else if (c && c.dt === dt && c.i - i0 < 4000) { ph = c.ph; for (let i = i0; i < c.i; i++) ph -= B(i * dt) / 60 * dt; from = i0; }
          for (let i = from; i < i0; i++) ph += B(i * dt) / 60 * dt;
          ecgCache.set(bpm, { dt, i: i0, ph });
        }
        const px = [], py = [];
        for (let i = i0; i <= i1; i++) { const s = i * dt; px.push(x + (s - (t - win)) / win * w); py.push(y - wave(((ph % 1) + 1) % 1) * h * amp); ph += B(Math.max(0, s)) / 60 * dt; }
        ctx.save(); ctx.beginPath(); ctx.rect(x, y - h, w, h * 2); ctx.clip();
        ctx.lineJoin = 'round'; ctx.lineCap = 'round';
        ctx.beginPath(); for (let j = 0; j < px.length; j++) j ? ctx.lineTo(px[j], py[j]) : ctx.moveTo(px[j], py[j]);
        ctx.strokeStyle = color; ctx.globalAlpha = .22; ctx.lineWidth = 12; ctx.stroke();
        ctx.globalAlpha = 1; ctx.lineWidth = 4; ctx.stroke();
        const ly = py.length ? py[py.length - 1] : y; ctx.fillStyle = '#eafff4'; ctx.beginPath(); ctx.arc(px.length ? px[px.length - 1] : x + w, ly, 6, 0, 7); ctx.fill();
        ctx.restore();
      },
      finger(x, y, a, press = 0, r = 44) {
        if (a <= 0) return; ctx.save(); ctx.globalAlpha = a; const s = 1 - .22 * press;
        ctx.beginPath(); ctx.arc(x, y, r * s, 0, 7); ctx.fillStyle = 'rgba(255,255,255,.28)'; ctx.fill();
        ctx.beginPath(); ctx.arc(x, y, r * .55 * s, 0, 7); ctx.fillStyle = 'rgba(255,255,255,.9)'; ctx.fill();
        ctx.restore();
      },
      ripple(x, y, p, color = G) { if (p <= 0 || p >= 1) return; ctx.save(); ctx.globalAlpha = 1 - p; ctx.strokeStyle = color; ctx.lineWidth = 6; ctx.beginPath(); ctx.arc(x, y, 30 + p * 90, 0, 7); ctx.stroke(); ctx.restore(); },
      status(x0, x1, y = 62, island = true) {
        k.tx('9:41', x0, y, 30, INK, { w: 600 });
        k.tx('5G', x1 - 64, y, 26, INK, { w: 600, a: 'right' });
        k.rr(x1 - 54, y - 22, 44, 22, 6, null, INK, 2); k.rr(x1 - 50, y - 18, 30, 14, 3, INK);
        if (island) k.rr((x0 + x1) / 2 - 120, 22, 240, 62, 31, '#000');
      },
      icon(x, y, s, color, glyph) { k.rr(x, y, s, s, s * .28, color); if (glyph) k.tx(glyph, x + s / 2, y + s * .68, s * .5, '#0b0d10', { w: 700, a: 'center', f: MONO }); },
      check(x, y, on) { ctx.beginPath(); ctx.arc(x, y, 17, 0, 7); if (on > 0) { ctx.fillStyle = mix('#222a31', G, on); ctx.fill(); ctx.strokeStyle = '#06140d'; ctx.lineWidth = 4; ctx.beginPath(); ctx.moveTo(x - 8, y); ctx.lineTo(x - 2, y + 7); ctx.lineTo(x + 9, y - 7); ctx.globalAlpha = on; ctx.stroke(); ctx.globalAlpha = 1; } else { ctx.strokeStyle = '#4a5560'; ctx.lineWidth = 3; ctx.stroke(); } },
      bg(w, h, c = BG) { ctx.fillStyle = c; ctx.fillRect(0, 0, w, h); },
    };
    return k;
  }

  /* ---------- the closed phone: the app on the outer display ---------- */
  const PULSE_BPM = s => s < 2.8 ? 112 : s > 4.6 ? 72 : lerp(112, 72, ease(seg(s, 2.8, 4.6)));
  function outerPulse(ctx, W, H, tt, opt = {}) {
    const k = kit(ctx); k.bg(W, H);
    // the story (hog, quit, settling) runs on its own clock or on one supplied by the page (the scroll); the trace always moves in real time
    const t = Math.min(opt.story != null ? opt.story : tt, 6.4);
    k.status(70, W - 130, 62, false);  // the outer screen has a camera hole top-right, not an island: keep the icons clear of it
    k.tx('‹ Alen’s PC', 56, 150, 30, G, { w: 500 }); k.tx('live', W - 56, 150, 26, MUT, { f: MONO, a: 'right' });
    k.tx('Heart', 56, 232, 72, INK, { w: 700 });
    // the hog gets quit: 112 → 84 → 72
    const q = seg(t, 2.5, 3.2), calm = ease(seg(t, 2.8, 4.6));
    const bpm = Math.round(t < 2.8 ? 112 : lerp(112, 72, calm));
    const col = calm < .35 ? mix(AMB, G, calm / .35) : G;
    const state = t < 2.8 ? 'working hard' : bpm > 78 ? 'settling' : 'resting';
    k.rr(40, 270, W - 80, 360, 36, CARD);
    k.tx(String(bpm), 76, 430, 170, col, { w: 600, f: DISP });
    k.tx('bpm', 76 + ctx.measureText(String(bpm)).width + 14, 428, 30, col, { f: MONO });
    k.tx(state, W - 76, 428, 28, col, { f: MONO, a: 'right' });
    k.ecg(76, 560, W - 152, 70, tt, opt.bpm || PULSE_BPM, col);
    k.tx("WHAT'S RAISING IT", 56, 700, 26, MUT, { f: MONO });
    // list: the first row slides away once Quit is pressed
    const rows = [['Video exporter', '34% CPU · 2.1 GB', AMB, '▶'], ['Browser', '6% CPU', '#2b343d', '◎'], ['Cloud backup', '3% CPU', '#2b343d', '☁'], ['Music', '1% CPU', '#2b343d', '♪']];
    const gone = ease(q), lift = ease(seg(t, 3.0, 3.6));
    k.rr(40, 724, W - 80, 128 * 3, 30, CARD);
    ctx.save(); ctx.beginPath(); ctx.roundRect(40, 724, W - 80, 128 * 3, 30); ctx.clip();
    rows.forEach((r, i) => {
      let y = 724 + i * 128 - (i > 0 ? lift * 128 : 0); let x = 40;
      if (i === 0) { x -= gone * (W + 40); ctx.globalAlpha = 1 - gone; }
      if (i > 0 && i < 3) { ctx.strokeStyle = LINE; ctx.lineWidth = 2; ctx.beginPath(); ctx.moveTo(x + 30, y); ctx.lineTo(x + W - 110, y); ctx.stroke(); }
      k.icon(x + 30, y + 34, 60, r[2], null); k.tx(r[3], x + 60, y + 76, 26, i ? '#cfd6db' : '#0b0d10', { a: 'center' });
      k.tx(r[0], x + 112, y + 60, 34, INK, { w: 500 }); k.tx(r[1], x + 112, y + 100, 24, MUT, { f: MONO });
      if (i === 0) { const pr = t > 2.3 && t < 2.55 ? 1 : 0; const pw = 130 * (1 - pr * .1); k.rr(x + W - 210 + (130 - pw) / 2, y + 40, pw, 56, 28, pr ? '#5a2424' : '#3a1d1d'); k.tx('Quit', x + W - 145, y + 78, 28, COR, { w: 700, a: 'center' }); }
      else k.tx(r[1].split(' ')[0], x + W - 120, y + 78, 26, MUT, { f: MONO, a: 'right' });
      ctx.globalAlpha = 1;
    });
    ctx.restore();
    // a finger finds Quit and taps it
    const fa = seg(t, 1.4, 1.7) * (1 - seg(t, 2.9, 3.2)), fm = ease(seg(t, 1.4, 2.2));
    k.finger(lerp(W * .7, W - 145, fm), lerp(1060, 792, fm), fa, t > 2.3 && t < 2.55 ? 1 : 0);
    k.ripple(W - 145, 792, seg(t, 2.35, 2.95), COR);
    // quiet confirmation
    const ok = seg(t, 3.4, 3.8) * (1 - seg(t, 6.0, 6.3));  // confirmation shows, then clears
    if (ok > 0) { ctx.globalAlpha = ok; k.rr(70, 1010, W - 140, 72, 36, '#0f2a20'); k.tx('Quit Video exporter. Pulse settling.', W / 2, 1056, 26, G, { w: 600, a: 'center' }); ctx.globalAlpha = 1; }
  }
  outerPulse.len = 6.6;

  /* the closed phone, Phone section: the real iPhone app's Home (computer strip, greeting, Heart / Storage / Memory
     tiles, tab bar), then Remote is tapped */
  function tabIcon(ctx, kind, x, y, c) {
    ctx.save(); ctx.strokeStyle = c; ctx.fillStyle = c; ctx.lineWidth = 3.2; ctx.lineJoin = 'round'; ctx.lineCap = 'round';
    if (kind === 'home') { ctx.beginPath(); ctx.moveTo(x - 17, y - 1); ctx.lineTo(x, y - 16); ctx.lineTo(x + 17, y - 1); ctx.lineTo(x + 12, y - 1); ctx.lineTo(x + 12, y + 14); ctx.lineTo(x - 12, y + 14); ctx.lineTo(x - 12, y - 1); ctx.closePath(); ctx.fill(); }
    else if (kind === 'files') { ctx.beginPath(); ctx.moveTo(x - 18, y - 12); ctx.lineTo(x - 5, y - 12); ctx.lineTo(x - 1, y - 7); ctx.lineTo(x + 18, y - 7); ctx.lineTo(x + 18, y + 13); ctx.lineTo(x - 18, y + 13); ctx.closePath(); ctx.fill(); }
    else if (kind === 'remote') { ctx.beginPath(); ctx.roundRect(x - 19, y - 15, 38, 25, 4); ctx.stroke(); ctx.beginPath(); ctx.moveTo(x - 8, y + 16); ctx.lineTo(x + 8, y + 16); ctx.stroke(); }
    else if (kind === 'tools') { ctx.beginPath(); ctx.moveTo(x - 14, y + 14); ctx.lineTo(x + 8, y - 8); ctx.stroke(); ctx.beginPath(); ctx.arc(x + 11, y - 11, 7, 0, 7); ctx.stroke(); ctx.beginPath(); ctx.moveTo(x + 14, y + 14); ctx.lineTo(x - 8, y - 8); ctx.stroke(); }
    else if (kind === 'settings') { ctx.beginPath(); ctx.arc(x, y, 13, 0, 7); ctx.stroke(); ctx.beginPath(); ctx.arc(x, y, 5, 0, 7); ctx.fill(); for (let i = 0; i < 8; i++) { const a = i * Math.PI / 4; ctx.beginPath(); ctx.moveTo(x + Math.cos(a) * 13, y + Math.sin(a) * 13); ctx.lineTo(x + Math.cos(a) * 18, y + Math.sin(a) * 18); ctx.stroke(); } }
    ctx.restore();
  }
  function outerHome(ctx, W, H, t) {
    const k = kit(ctx); k.bg(W, H, '#0b0e11'); k.status(70, W - 130, 62, false);
    // more than one computer connected: their live pulses along the top, tap to switch
    const chip = (x, label, bpm, on) => { ctx.font = `${on ? 600 : 500} 24px ${TXT}`; const w = 46 + ctx.measureText(label).width + 52;
      k.rr(x, 104, w, 50, 25, on ? '#173a2b' : '#1a1f25', on ? '#3ddc97aa' : null, 2);
      k.rr(x + 16, 119, 20, 14, 3, null, on ? INK : MUT, 2.4); k.tx(label, x + 46, 137, 24, on ? INK : '#c9cfd4', { w: on ? 600 : 500 });
      k.tx(String(bpm), x + w - 18, 137, 23, G, { w: 700, f: MONO, a: 'right' }); return w; };
    const beat = Math.round(72 + Math.sin(t * 1.3) * 1.2);
    const w1 = chip(40, 'Alen’s MacBook Air', beat, true); chip(40 + w1 + 14, 'Alen’s PC', 76, false);
    // nav bar: computer menu on the left, "Home" in the middle
    k.rr(40, 178, 52, 52, 26, '#1a1f25'); k.rr(53, 194, 26, 17, 3, null, G, 2.6); ctx.fillStyle = G; ctx.fillRect(50, 213, 32, 3);
    k.tx('Home', W / 2, 214, 30, INK, { w: 600, a: 'center' });
    // greeting and status line, as the app words them
    const now = new Date(), hr = now.getHours();
    k.tx(now.toLocaleDateString('en-US', { weekday: 'long', month: 'long', day: 'numeric' }), 44, 282, 24, MUT);
    k.tx(`Good ${hr < 12 ? 'morning' : hr < 17 ? 'afternoon' : 'evening'}, Alen`, 42, 334, 50, INK, { w: 700 });
    k.tx('Alen’s MacBook Air is running easy.', 44, 378, 25, MUT); k.tx('Nothing needs you right now.', 44, 410, 25, MUT);
    // tiles
    const tile = (y, h, label, color, arrow) => { k.rr(32, y, W - 64, h, 30, CARD); k.tx(label, 92, y + 46, 22, color, { w: 700 }); if (arrow) k.tx('↗', W - 66, y + 46, 24, MUT, { a: 'right', w: 700 }); };
    tile(440, 236, 'HEART', G); ctx.fillStyle = G; ctx.beginPath(); const hx = 66, hy = 478; ctx.moveTo(hx, hy + 9); ctx.bezierCurveTo(hx - 13, hy - 1, hx - 6, hy - 13, hx, hy - 5); ctx.bezierCurveTo(hx + 6, hy - 13, hx + 13, hy - 1, hx, hy + 9); ctx.fill();
    const bw = k.tx(String(beat), 62, 560, 62, G, { w: 700, f: MONO }); k.tx('bpm', 70 + bw, 556, 22, MUT, { f: MONO }); k.tx('resting', W - 66, 556, 26, G, { w: 600, a: 'right' });
    k.ecg(62, 640, W - 124, 44, t, 72, G, .75);
    const bar = (y, f, c) => { k.rr(62, y, W - 124, 12, 6, '#222a31'); k.rr(62, y, (W - 124) * f, 12, 6, c); };
    tile(692, 172, 'STORAGE', AMB, true); k.tx('30.8 GB', 62, 790, 46, INK, { w: 700, f: MONO }); k.tx('free of 512 GB', 64, 824, 22, MUT); bar(842, .94, AMB);
    tile(880, 116, 'MEMORY', G); k.tx('3.6 GB', 62, 962, 40, INK, { w: 700, f: MONO }); k.tx('of 16 GB', 236, 960, 22, MUT); k.rr(400, 948, W - 462, 12, 6, '#222a31'); k.rr(400, 948, (W - 462) * .23, 12, 6, G);
    // tab bar, Remote gets tapped
    ctx.fillStyle = '#12161acc'; ctx.fillRect(0, 1010, W, H - 1010); ctx.fillStyle = LINE; ctx.fillRect(0, 1010, W, 2);
    const hit = seg(t, 2.1, 2.3) * (1 - seg(t, 3.4, 3.8));
    const tabs = [['home', 'Home'], ['files', 'Files'], ['remote', 'Remote'], ['tools', 'Tools'], ['settings', 'Settings']];
    tabs.forEach((tb, i) => { const x = W * (i + .5) / 5, on = i === 0 ? 1 - hit : i === 2 ? hit : 0; const c = mix('#8a939b', G, on);
      tabIcon(ctx, tb[0], x, 1046, c); k.tx(tb[1], x, 1090, 19, c, { w: 600, a: 'center' }); });
    const rx = W * 2.5 / 5, ry = 1056;
    const fa = seg(t, 1.2, 1.5) * (1 - seg(t, 2.6, 2.9)), fm = ease(seg(t, 1.2, 2.0));
    k.finger(lerp(W * .78, rx, fm), lerp(760, ry, fm), fa, t > 2.05 && t < 2.3 ? 1 : 0);
    k.ripple(rx, ry, seg(t, 2.1, 2.7));
  }
  outerHome.len = 4.2;

  /* ---------- the open phone: split view, sidebar on the left half ---------- */
  function sidebar(k, ctx, t, sel) {
    k.status(56, 760, 62, false);
    k.tx('Triage', 56, 150, 52, INK, { w: 700 });
    k.rr(48, 186, 704, 72, 36, '#14191e'); k.rr(54, 192, 344, 60, 30, '#0f1f19');
    k.tx('Alen’s PC', 226, 232, 28, G, { w: 600, a: 'center' }); k.tx('Alen’s MacBook Air', 574, 232, 28, MUT, { w: 600, a: 'center' });
    k.rr(48, 284, 704, 250, 32, CARD);
    k.tx('72', 84, 410, 120, G, { w: 600, f: DISP }); k.tx('bpm · resting', 210, 404, 26, G, { f: MONO });
    k.ecg(84, 500, 632, 54, t, 72, G);
    [['Heart', G], ['Free Up Space', AMB], ['Screen', '#8fc7ff'], ['Files', '#c9a2ff']].forEach((r, i) => {
      const y = 566 + i * 92; const on = r[0] === sel;
      if (on) k.rr(48, y, 704, 80, 24, '#1b2a24');
      k.icon(76, y + 18, 44, r[1], null); k.tx(r[0], 142, y + 52, 32, on ? G : '#cfd6db', { w: on ? 600 : 500 });
    });
    k.tx('● 38 ms · encrypted', 56, 1076, 24, MUT, { f: MONO });
    // no divider at the fold: the two panes read as one screen, like the real split view
  }

  /* 02 · Space back, safely */
  function innerSpace(ctx, W, H, t) {
    const k = kit(ctx); k.bg(W, H); sidebar(k, ctx, t, 'Free Up Space');
    const X = 840, R = 1560;
    k.tx('Free Up Space', X, 150, 62, INK, { w: 700 }); k.tx('Trash first, with Undo', R, 150, 24, MUT, { f: MONO, a: 'right' });
    const cleared = ease(seg(t, 3.0, 4.2));
    const free = lerp(42.1, 60.5, cleared);
    k.rr(X, 186, R - X, 230, 32, CARD);
    const cx = X + 120, cy = 301; ctx.lineWidth = 26; ctx.lineCap = 'round';
    ctx.strokeStyle = '#1d2329'; ctx.beginPath(); ctx.arc(cx, cy, 78, 0, 7); ctx.stroke();
    ctx.strokeStyle = mix(AMB, G, cleared); ctx.beginPath(); ctx.arc(cx, cy, 78, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * (free / 256)); ctx.stroke();
    k.tx(free.toFixed(1) + ' GB', X + 240, 300, 72, INK, { w: 600, f: DISP }); k.tx('free of 256 GB', X + 240, 346, 26, MUT);
    const rows = [['Developer caches', 'Come back on their own', '9.2 GB'], ['Old installers', 'The apps are already installed', '6.8 GB'], ['Temp files', 'Safe to clear', '2.4 GB']];
    k.rr(X, 440, R - X, 3 * 120, 30, CARD);
    rows.forEach((r, i) => {
      const y = 440 + i * 120; const on = ease(seg(t, .8 + i * .45, 1.1 + i * .45));
      if (i) { ctx.fillStyle = LINE; ctx.fillRect(X + 30, y, R - X - 60, 2); }
      k.check(X + 52, y + 60, on); k.tx(r[0], X + 96, y + 54, 32, INK); k.tx(r[1], X + 96, y + 90, 22, MUT, { f: MONO }); k.tx(r[2], R - 32, y + 70, 28, MUT, { f: MONO, a: 'right' });
    });
    const pr = t > 2.55 && t < 2.8;
    k.rr(X, 830, R - X, 96, 28, cleared > .02 ? '#1b2229' : (pr ? '#2fb07a' : G));
    k.tx(cleared > .02 ? 'Cleared' : 'Clear 18.4 GB', (X + R) / 2, 892, 34, cleared > .02 ? MUT : '#06140d', { w: 700, a: 'center' });
    const fa = seg(t, .5, .7) * (1 - seg(t, 2.9, 3.1));
    const fp = t < 2.0 ? [X + 52, 500 + Math.min(2, Math.floor(seg(t, .6, 2.0) * 3)) * 120] : [lerp(X + 52, (X + R) / 2, ease(seg(t, 2.0, 2.5))), lerp(740, 878, ease(seg(t, 2.0, 2.5)))];
    const tapNow = [0, 1, 2].some(i => t > .9 + i * .45 && t < 1.05 + i * .45) || pr;
    k.finger(fp[0], fp[1], fa, tapNow ? 1 : 0);
    k.ripple((X + R) / 2, 878, seg(t, 2.6, 3.2));
    const toast = back(seg(t, 3.3, 3.8)) * (1 - seg(t, 6.6, 6.9));
    if (toast > 0) { const y = lerp(1125, 970, toast); k.rr(X, y, R - X, 96, 30, '#24292e'); k.tx('Moved 18.4 GB to the Trash', X + 36, y + 60, 30, INK); k.tx('Undo', R - 36, y + 60, 30, G, { w: 700, a: 'right' }); }
  }
  innerSpace.len = 7.2;

  /* the Mac's screen as the phone shows it: wallpaper, menu bar, a Finder window, the real Triage window, the Dock */
  const IMG = {}; ['img/t-vitalos.webp?v=1796333877', 'img/icon.png'].forEach(src => { const im = new Image(); im.src = src; IMG[src] = im; });
  const ready = im => im && im.complete && im.naturalWidth;
  function macDesk(k, ctx, x, y, w, h, t, { typed = '', field = false, result = 0 } = {}) {
    const u = w / 1600; // scale: everything is laid out for a 1600-wide screen
    const g = ctx.createLinearGradient(x, y, x + w, y + h);
    g.addColorStop(0, '#1b2a4a'); g.addColorStop(.45, '#2f2a5a'); g.addColorStop(.75, '#1d4a4a'); g.addColorStop(1, '#0e2b2a');
    ctx.fillStyle = g; ctx.fillRect(x, y, w, h);
    const glow = ctx.createRadialGradient(x + w * .78, y + h * .2, 0, x + w * .78, y + h * .2, w * .5); glow.addColorStop(0, 'rgba(120,160,255,.25)'); glow.addColorStop(1, 'rgba(0,0,0,0)'); ctx.fillStyle = glow; ctx.fillRect(x, y, w, h);
    // menu bar
    const mb = 34 * u; ctx.fillStyle = 'rgba(28,30,36,.72)'; ctx.fillRect(x, y, w, mb);
    let mx = x + 22 * u; ['Triage', 'File', 'Edit', 'View', 'Go', 'Window', 'Help'].forEach((m, i) => { mx += k.tx(m, mx, y + 23 * u, 17 * u, '#f0f2f4', { w: i ? 500 : 700 }) + 22 * u; });
    let rx = x + w - 20 * u; const right = ['Thu Dec 3  9:41 AM']; rx -= k.tx(right[0], rx, y + 23 * u, 17 * u, '#f0f2f4', { a: 'right' }) + 22 * u;
    // battery, Wi-Fi and Triage's own heartbeat in the menu bar
    k.rr(rx - 30 * u, y + 11 * u, 26 * u, 13 * u, 3 * u, null, '#f0f2f4', 1.5 * u); k.rr(rx - 28 * u, y + 13 * u, 18 * u, 9 * u, 2 * u, '#f0f2f4'); rx -= 50 * u;
    ctx.strokeStyle = '#f0f2f4'; ctx.lineWidth = 2 * u; for (let a = 0; a < 3; a++) { ctx.beginPath(); ctx.arc(rx, y + 25 * u, (5 + a * 5) * u, -Math.PI * .75, -Math.PI * .25); ctx.stroke(); } rx -= 34 * u;
    k.tx('♥ 72', rx, y + 23 * u, 16 * u, G, { f: MONO, a: 'right' });
    // Finder window behind
    const fx = x + 70 * u, fy = y + 110 * u, fw = 620 * u, fh = 470 * u;
    ctx.save(); ctx.shadowColor = 'rgba(0,0,0,.45)'; ctx.shadowBlur = 40 * u; ctx.shadowOffsetY = 14 * u; k.rr(fx, fy, fw, fh, 14 * u, '#1e1f23'); ctx.restore();
    k.rr(fx, fy, 170 * u, fh, [14 * u, 0, 0, 14 * u], '#26272c');
    ['#ff6159', '#ffbd2e', '#28c941'].forEach((c, i) => { ctx.fillStyle = c; ctx.beginPath(); ctx.arc(fx + 22 * u + i * 20 * u, fy + 22 * u, 6.5 * u, 0, 7); ctx.fill(); });
    k.tx('Favorites', fx + 18 * u, fy + 66 * u, 13 * u, '#7d8086', { w: 600 });
    ['Recents', 'Applications', 'Desktop', 'Documents', 'Downloads'].forEach((f, i) => { if (i === 3) k.rr(fx + 8 * u, fy + 76 * u + i * 30 * u, 154 * u, 26 * u, 6 * u, '#3a3b42'); k.tx(f, fx + 22 * u, fy + 94 * u + i * 30 * u, 15 * u, '#e3e4e8'); });
    k.tx('Documents', fx + 196 * u, fy + 30 * u, 17 * u, '#e3e4e8', { w: 700 });
    [['Budget draft', '#8fc7ff'], ['Q3 slides', AMB], ['Trip photos', '#c9a2ff'], ['Invoice 0412', G], ['Notes', '#cfd6db'], ['Taxes 2026', '#8fc7ff']].forEach((f, i) => {
      const cx = fx + 230 * u + (i % 3) * 130 * u, cy = fy + 80 * u + Math.floor(i / 3) * 150 * u;
      ctx.fillStyle = '#e9edf2'; ctx.beginPath(); ctx.moveTo(cx, cy); ctx.lineTo(cx + 52 * u, cy); ctx.lineTo(cx + 70 * u, cy + 18 * u); ctx.lineTo(cx + 70 * u, cy + 86 * u); ctx.lineTo(cx, cy + 86 * u); ctx.closePath(); ctx.fill();
      k.rr(cx + 10 * u, cy + 50 * u, 50 * u, 18 * u, 4 * u, f[1]); k.tx(f[0], cx + 35 * u, cy + 112 * u, 14 * u, '#e3e4e8', { a: 'center' });
    });
    // the real Triage window
    const im = IMG['img/t-vitalos.webp?v=1796333877'];
    const tx = x + 520 * u, ty = y + 70 * u, tw = 990 * u, th = tw * 779 / 1320;
    ctx.save(); ctx.shadowColor = 'rgba(0,0,0,.55)'; ctx.shadowBlur = 50 * u; ctx.shadowOffsetY = 18 * u; k.rr(tx, ty, tw, th, 12 * u, '#0b0d10'); ctx.restore();
    if (ready(im)) { ctx.save(); ctx.beginPath(); ctx.roundRect(tx, ty, tw, th, 12 * u); ctx.clip(); ctx.drawImage(im, tx, ty, tw, th);
      if (field || typed) { // the app's own search field, typed into from the phone
        const sx = tx + tw * .156, sy = ty + th * .045, sw = tw * .5, sh = th * .05;
        k.rr(sx, sy, sw, sh, 8 * u, '#0b0e11', G, 2 * u); k.tx(typed, sx + 16 * u, sy + sh * .68, 18 * u, INK, { f: MONO });
        if (Math.floor(t * 2) % 2 === 0) { ctx.fillStyle = G; ctx.fillRect(sx + 18 * u + ctx.measureText(typed).width, sy + sh * .2, 2 * u, sh * .6); }
      }
      if (result > 0) { ctx.globalAlpha = result; const rx2 = tx + tw * .156, ry2 = ty + th * .105; k.rr(rx2, ry2, tw * .5, 92 * u, 10 * u, '#14191e', G, 2 * u); k.tx('Free Up Space', rx2 + 18 * u, ry2 + 36 * u, 20 * u, INK, { w: 700 }); k.tx('922 MB comes back on its own · Clear', rx2 + 18 * u, ry2 + 70 * u, 16 * u, G, { f: MONO }); ctx.globalAlpha = 1; }
      ctx.restore(); }
    // Dock
    const n = 10, s = 62 * u, gap = 12 * u, dw = n * s + (n - 1) * gap, dx = x + (w - dw) / 2, dy = y + h - s - 20 * u;
    k.rr(dx - 14 * u, dy - 10 * u, dw + 28 * u, s + 20 * u, 22 * u, 'rgba(255,255,255,.16)', 'rgba(255,255,255,.22)', 1);
    const cols = [['#3b8cf0', '#7dc0ff'], ['#f5f5f7', '#d0d0d6'], ['#ff9f43', '#ffcd73'], ['#34c759', '#7be495'], ['#5e5ce6', '#9e9cf8'], ['#ff375f', '#ff8aa1'], ['#64d2ff', '#a8e6ff'], ['#ffd60a', '#ffe76a'], ['#8e8e93', '#c7c7cc']];
    for (let i = 0; i < n; i++) { const ix = dx + i * (s + gap);
      if (i === 4 && ready(IMG['img/icon.png'])) { ctx.save(); ctx.beginPath(); ctx.roundRect(ix, dy, s, s, 14 * u); ctx.clip(); ctx.drawImage(IMG['img/icon.png'], ix, dy, s, s); ctx.restore(); ctx.fillStyle = '#f0f2f4'; ctx.beginPath(); ctx.arc(ix + s / 2, dy + s + 6 * u, 2.5 * u, 0, 7); ctx.fill(); continue; }
      const c = cols[i > 4 ? i - 1 : i]; const gg = ctx.createLinearGradient(ix, dy, ix, dy + s); gg.addColorStop(0, c[1]); gg.addColorStop(1, c[0]); k.rr(ix, dy, s, s, 14 * u, gg); }
  }

  /* 03 · Run it by touch */
  function innerTouch(ctx, W, H, t) {
    const k = kit(ctx); k.bg(W, H, '#0b0e11');
    k.tx('‹ Alen’s MacBook Air', 40, 64, 28, G, { w: 500 });
    k.tx('● 38 ms · encrypted', 800, 62, 24, MUT, { f: MONO, a: 'center' });
    k.rr(1180, 26, 260, 54, 27, '#161b21'); k.rr(1184, 30, 124, 46, 23, '#0f1f19'); k.tx('Touch', 1246, 62, 22, G, { w: 600, a: 'center' }); k.tx('Trackpad', 1374, 62, 22, MUT, { w: 600, a: 'center' });
    k.rr(1470, 28, 96, 50, 12, null, '#2a333c'); k.tx('⌨', 1518, 64, 30, '#cfd6db', { a: 'center' });
    const dx = 0, dy = 100, dw = W, dh = H - 100;
    // pinch: zoom in around the Triage window, then back out
    const z = 1 + .38 * ease(seg(t, 2.6, 3.3)) * (1 - ease(seg(t, 4.0, 4.6)));
    const typing = seg(t, 5.0, 5.4);
    const typed = 'free up space'.slice(0, Math.max(0, Math.floor((t - 5.6) / .16)));
    ctx.save(); ctx.beginPath(); ctx.rect(dx, dy, dw, dh); ctx.clip();
    ctx.translate(1015, dy + 350); ctx.scale(z, z); ctx.translate(-1015, -(dy + 350));
    macDesk(k, ctx, dx, dy, dw, dh, t, { typed, field: typing > 0 });
    ctx.restore();
    // keyboard slides up and types
    const kb = ease(typing) * (1 - ease(seg(t, 7.6, 8.0)));
    if (kb > 0) {
      const ky = lerp(H, H - 380, kb); ctx.fillStyle = '#1c2024'; ctx.fillRect(0, ky, W, 380);
      const rows = ['qwertyuiop', 'asdfghjkl', 'zxcvbnm'];
      const cur = typed.length ? typed[typed.length - 1] : '';
      const fresh = typed.length && (t - 5.6) % .16 < .11;
      rows.forEach((r, ri) => {
        const kw = 132, gap = 14, rw = r.length * (kw + gap) - gap, x0 = (W - rw) / 2;
        r.split('').forEach((c, ci) => {
          const x = x0 + ci * (kw + gap), y = ky + 24 + ri * 82;
          const dn = fresh && c === cur;
          k.rr(x, y - (dn ? 6 : 0), kw, 68, 12, dn ? G : '#4a5056'); k.tx(c, x + kw / 2, y + 46 - (dn ? 6 : 0), 32, dn ? '#06140d' : INK, { a: 'center', w: dn ? 700 : 500 });
          if (dn) { k.rr(x - 10, y - 110, kw + 20, 96, 20, G); k.tx(c, x + kw / 2, y - 44, 56, '#06140d', { a: 'center', w: 700 }); }
        });
      });
      const sp = typed.endsWith(' ') && fresh; k.rr(W / 2 - 360, ky + 24 + 3 * 82, 720, 64, 12, sp ? G : '#4a5056'); k.tx('space', W / 2, ky + 24 + 3 * 82 + 42, 26, sp ? '#06140d' : INK, { a: 'center' });
    }
    // touches: tap a row, pinch out and back
    const tapA = seg(t, .5, .8) * (1 - seg(t, 1.6, 1.8)), tm = ease(seg(t, .5, 1.1));
    const tx0 = 520 + 990 * .32, ty0 = dy + 70 + 990 * 779 / 1320 * .38;
    k.finger(lerp(W * .7, tx0, tm), lerp(H * .9, ty0, tm), tapA, t > 1.1 && t < 1.3 ? 1 : 0);
    k.ripple(tx0, ty0, seg(t, 1.15, 1.75));
    const pa = seg(t, 2.2, 2.45) * (1 - seg(t, 4.6, 4.9)), sp = ease(seg(t, 2.6, 3.3)) * (1 - ease(seg(t, 4.0, 4.6)));
    const pcx = 520 + 990 * .5, pcy = dy + 70 + 280;
    k.finger(pcx - 60 - 150 * sp, pcy - 30 - 80 * sp, pa); k.finger(pcx + 60 + 150 * sp, pcy + 30 + 80 * sp, pa);
  }
  innerTouch.len = 8.2;

  /* 04 · Files, and a hand for your AI */
  function innerFiles(ctx, W, H, t) {
    const k = kit(ctx); k.bg(W, H); sidebar(k, ctx, t, 'Files');
    const X = 840, R = 1560;
    const phase2 = seg(t, 5.0, 5.5);
    // --- part one: convert a document, saved on the computer
    ctx.save(); ctx.globalAlpha = 1 - phase2;
    k.tx('Files', X, 150, 62, INK, { w: 700 }); k.tx('Alen’s PC › Documents', X, 196, 24, MUT, { f: MONO });
    const conv = seg(t, 2.6, 4.0), done = t > 4.0;
    const files = [[done ? 'Budget draft.pdf' : 'Budget draft.docx', done ? 'Saved to Alen’s PC › Documents' : (conv > 0 ? 'Converting to PDF…' : '48 KB · Tuesday'), done ? G : '#8fc7ff', done ? 'P' : 'W'], ['Q3 slides.key', '48 MB · Monday', AMB, 'K'], ['Trip photos.zip', '1.2 GB · last week', '#c9a2ff', 'Z'], ['Invoice 0412.pdf', '180 KB · April', G, 'P']];
    k.rr(X, 230, R - X, 4 * 120, 30, CARD);
    const press = t > .9 && t < 1.6;
    files.forEach((f, i) => {
      const y = 230 + i * 120; if (i) { ctx.fillStyle = LINE; ctx.fillRect(X + 30, y, R - X - 60, 2); }
      if (i === 0 && press) k.rr(X + 8, y + 8, R - X - 16, 104, 24, '#1d2630');
      k.icon(X + 30, y + 30, 60, f[2], f[3]); k.tx(f[0], X + 112, y + 56, 32, INK); k.tx(f[1], X + 112, y + 92, 22, i === 0 && done ? G : MUT, { f: MONO });
      if (i === 0 && conv > 0 && !done) { k.rr(X + 112, y + 100, 520, 8, 4, '#222a31'); k.rr(X + 112, y + 100, 520 * conv, 8, 4, G); }
    });
    // the long-press menu
    const menu = back(seg(t, 1.5, 1.85)) * (1 - seg(t, 2.5, 2.7));
    if (menu > 0) {
      ctx.save(); ctx.globalAlpha *= Math.min(1, menu); ctx.translate(X + 40, 360); ctx.scale(menu, menu);
      k.rr(0, 0, 440, 4 * 76, 26, '#2a3036');
      ['Convert to PDF', 'Download to iPhone', 'Share', 'Move to Trash'].forEach((m, i) => { if (i === 0 && t > 2.2) k.rr(6, 6, 428, 66, 20, '#3a434c'); if (i) { ctx.fillStyle = '#3a434c'; ctx.fillRect(20, i * 76, 400, 2); } k.tx(m, 28, i * 76 + 48, 28, i === 3 ? COR : INK); });
      ctx.restore();
    }
    const f1 = seg(t, .4, .7) * (1 - seg(t, 2.5, 2.7)); const fm = ease(seg(t, .4, .9)), fm2 = ease(seg(t, 1.8, 2.2));
    k.finger(lerp(lerp(1400, X + 300, fm), X + 200, fm2), lerp(lerp(1000, 290, fm), 398, fm2), f1, (t > .9 && t < 1.6) || (t > 2.2 && t < 2.4) ? 1 : 0);
    ctx.restore();
    // --- part two: the AI on the computer waits at checkout; you do that part
    if (phase2 > 0) {
      ctx.save(); ctx.globalAlpha = phase2;
      k.tx('Alen’s PC · screen', X, 140, 28, MUT, { f: MONO });
      k.rr(X, 170, R - X, 330, 26, '#14191e', '#2a333c');
      k.tx('AI chat', X + 30, 214, 22, G, { f: MONO });
      k.rr(X + 30, 236, R - X - 60, 110, 18, '#1e2a33'); k.tx('Book the cheapest nonstop to Miami on the 14th.', X + 54, 302, 24, INK);
      k.rr(X + 30, 362, R - X - 60, 116, 18, '#1c160c', '#5a4219'); k.tx('Waiting for you', X + 54, 398, 20, AMB, { f: MONO }); k.tx("Checkout needs your password and card. Over to you.", X + 54, 446, 24, '#f7dcb1');
      k.tx('SkyFare · Miami, Dec 14 · $142', X, 556, 30, INK, { w: 600 });
      k.tx('Your password', X, 600, 22, MUT, { f: MONO });
      const n = Math.max(0, Math.min(10, Math.floor((t - 6.0) / .14)));
      k.rr(X, 616, R - X, 72, 18, '#0a0d10', n > 0 && n < 10 ? G : '#2a333c'); k.tx('•'.repeat(n), X + 28, 664, 36, INK, { f: MONO });
      const paid = t > 8.0, pp = t > 7.7 && t < 8.0;
      k.rr(X, 720, R - X, 92, 24, paid ? '#0f2a20' : (n >= 10 ? (pp ? '#2fb07a' : G) : '#1b2229'));
      k.tx(paid ? 'Paid. The AI is finishing the booking.' : 'Pay $142', (X + R) / 2, 778, 32, paid ? G : (n >= 10 ? '#06140d' : MUT), { w: 700, a: 'center' });
      const fa = seg(t, 5.7, 5.9) * (1 - seg(t, 8.2, 8.4));
      k.finger(t < 7.4 ? X + 200 + (n % 4) * 120 : lerp(X + 600, (X + R) / 2, ease(seg(t, 7.4, 7.7))), t < 7.4 ? 652 : lerp(652, 766, ease(seg(t, 7.4, 7.7))), fa, (t < 7.4 && (t - 6.0) % .14 < .07) || pp ? 1 : 0);
      k.ripple((X + R) / 2, 766, seg(t, 7.8, 8.4));
      ctx.restore();
    }
  }
  innerFiles.len = 10;

  /* Phone section, open: the Mac's screen by touch */
  function innerMac(ctx, W, H, t) {
    const k = kit(ctx); k.bg(W, H, '#0b0e11');
    k.tx('‹ Alen’s MacBook Air', 40, 64, 28, G); k.tx('● 38 ms · encrypted', 800, 62, 24, MUT, { f: MONO, a: 'center' });
    macDesk(k, ctx, 0, 100, W, H - 100, t, {});
    const fa = seg(t, .6, .9) * (1 - seg(t, 2.4, 2.7)), fm = ease(seg(t, .6, 1.2));
    const tx0 = 520 + 990 * .32, ty0 = 100 + 70 + 990 * 779 / 1320 * .38;
    k.finger(lerp(W * .7, tx0, fm), lerp(H * .9, ty0, fm), fa, t > 1.2 && t < 1.4 ? 1 : 0); k.ripple(tx0, ty0, seg(t, 1.25, 1.85));
  }
  innerMac.len = 4;

  /* Phone section, laptop mode: connecting to the Mac on the top half, keyboard on the bottom half.
     `top` is the half of the inner canvas that stands up. */
  function laptop(ctx, W, H, t, { typing = false } = {}) {
    const k = kit(ctx); k.bg(W, H, '#0b0e11');
    const half = W / 2;
    // measured on the model: in the laptop pose the right half stands up, the left half lies flat;
    // on both, the screen's "up" runs along +x away from the fold and its "right" along +y
    const draw = (which, fn) => { ctx.save(); const x0 = which === 'right' ? half : 0; ctx.beginPath(); ctx.rect(x0, 0, half, H); ctx.clip();
      ctx.translate(x0 + half, 0); ctx.rotate(Math.PI / 2); fn(H, half); ctx.restore(); };
    const screenHalf = 'right', keysHalf = 'left';
    draw(screenHalf, (w, h) => {
      const c = seg(t, 0, 1.4), reach = seg(t, 1.4, 2.0), desk = seg(t, 2.0, 2.6);
      if (desk < 1) {
        ctx.save(); ctx.globalAlpha = 1 - desk;
        k.tx('Alen’s MacBook Air', w / 2, h * .34, 54, INK, { w: 700, a: 'center' });
        const steps = [['Wi-Fi at home', c > .2], ['Reaching it', c > .6], ['38 ms · encrypted', reach > .5]];
        steps.forEach((s, i) => { const y = h * .48 + i * 54; k.tx((s[1] ? '✓ ' : '· ') + s[0], w / 2, y, 28, s[1] ? G : MUT, { f: MONO, a: 'center' }); });
        k.rr(w * .3, h * .82, w * .4, 10, 5, '#222a31'); k.rr(w * .3, h * .82, w * .4 * Math.min(1, c * .7 + reach * .3), 10, 5, G);
        ctx.restore();
      }
      if (desk > 0) {
        ctx.save(); ctx.globalAlpha = desk;
        const typed = typing ? 'free up space'.slice(0, Math.max(0, Math.floor((t - 3.0) / .17))) : '';
        macDesk(k, ctx, 0, 0, w, h, t, { typed, field: typing, result: typing ? ease(seg(t, 5.6, 6.0)) : 0 });
        ctx.restore();
      }
    });
    draw(keysHalf, (w, h) => {
      // the Mac keyboard from the Triage iPhone app's laptop mode, key for key, with a plain trackpad under it
      const TEXT = 'free up space', DT = .17, T0 = 3.0;
      const n = typing ? Math.max(0, Math.min(TEXT.length, Math.floor((t - T0) / DT))) : 0;
      const live = typing && n > 0 && t < T0 + TEXT.length * DT + .12;        // only while keys are going in
      const cur = live ? TEXT[n - 1] : null, down = live && (t - T0) % DT < .12;
      const F = 'F', S = 's';  // small label keys
      const rows = [
        [['esc', 1.4, S], ...Array.from({ length: 12 }, (_, i) => ['F' + (i + 1), 1, F])],
        [...'`1234567890-='.split('').map(c => [c, 1]), ['delete', 1.5, S]],
        [['tab', 1.5, S], ...'qwertyuiop[]\\'.split('').map(c => [c, 1])],
        [['caps lock', 1.8, S], ...'asdfghjkl;\''.split('').map(c => [c, 1]), ['return', 1.8, S]],
        [['shift', 2.3, S], ...'zxcvbnm,./'.split('').map(c => [c, 1]), ['shift', 2.3, S]],
        [['fn', 1, S], ['control', 1, S], ['option', 1, S], ['command', 1.25, S], [' ', 5], ['command', 1.25, S], ['option', 1, S], ['ARROWS', 3]],
      ];
      const u = (w - 56) / 14.6, gap = u * .1, kh = u * .86, top = 22;
      let y = top;
      rows.forEach((r, ri) => {
        const rh = ri === 0 ? kh * .62 : kh;
        const tot = r.reduce((a, k2) => a + k2[1], 0), scale = 14.6 / tot;
        let x = 28;
        r.forEach(([lab, kw, kind]) => {
          const ww = kw * u * scale - gap;
          if (lab === 'ARROWS') {   // inverted T
            const aw = (ww - gap * 2) / 3, ah = (rh - gap) / 2;
            [['▲', 1, 0], ['◀', 0, 1], ['▼', 1, 1], ['▶', 2, 1]].forEach(([g, cx, cy]) => { k.rr(x + cx * (aw + gap), y + cy * (ah + gap), aw, ah, 6, '#262c32'); k.tx(g, x + cx * (aw + gap) + aw / 2, y + cy * (ah + gap) + ah * .68, ah * .42, '#aeb6bd', { a: 'center' }); });
          } else {
            const hit = down && (lab === cur || (cur === ' ' && lab === ' '));
            k.rr(x, y - (hit ? 3 : 0), ww, rh, 8, hit ? G : '#262c32');
            ctx.fillStyle = '#ffffff0a'; ctx.fillRect(x + 6, y + 2 - (hit ? 3 : 0), ww - 12, 1.5);
            if (lab !== ' ') {
              const small = kind === S || kind === F;
              k.tx(lab, small ? x + 9 : x + ww / 2, small ? y + rh - 10 : y + rh * .62, small ? rh * (ri === 0 ? .34 : .22) : rh * .38, hit ? '#06140d' : (small ? '#9aa3ab' : '#e3e7ea'), { a: small ? 'left' : 'center', w: small ? 500 : 500 });
            }
            if (hit && lab.length === 1 && lab !== ' ') { k.rr(x - 10, y - rh * 1.25, ww + 20, rh * 1.1, 16, G); k.tx(lab, x + ww / 2, y - rh * .5, rh * .62, '#06140d', { a: 'center', w: 700 }); }
          }
          x += ww + gap;
        });
        y += rh + gap;
      });
      // trackpad: plain glass, like the real one
      const tw = w * .44, th = h - y - 26, tx = (w - tw) / 2, ty = y + 12;
      k.rr(tx, ty, tw, th, 22, '#171b20', '#2a3036', 2);
      ctx.fillStyle = '#ffffff08'; ctx.fillRect(tx + 18, ty + 3, tw - 36, 2);
    });
  }
  laptop.len = 7;

  window.TriageScenes = { PULSE_BPM, outerPulse, outerHome, innerSpace, innerTouch, innerFiles, innerMac, laptop };
})();
