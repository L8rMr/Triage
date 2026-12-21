// Site stats for triage.fyi: page views, a click heat map, and the path to checkout. Counts only.
//
//   POST /api/stats        {p: "/buy/", w: "d"|"t"|"m", e: [{t:"v"} | {t:"s", s:"pricing"} | {t:"c", x, y, l}]}
//                          sent by the site (site.js) with sendBeacon. No cookies, no IDs, no IP kept: a step is
//                          counted once per browser tab (the site remembers it in sessionStorage, which is never sent).
//   tracker                /api/beta/admin/stats (beta.js routes it, behind Cloudflare Access)
//
// Everything lives in one SQLite Durable Object (Stats), day by day, and days older than KEEP_DAYS are dropped.

export const STEPS = ["visit", "pricing", "buy", "checkout", "paid", "download", "beta"];
export const STEP_NAMES = { visit: "Visited", pricing: "Saw the price", buy: "Clicked Buy", checkout: "Opened checkout",
  paid: "Paid", download: "Downloaded", beta: "Opened the beta form" };
const KEEP_DAYS = 120;
const MAX_EVENTS = 40;

// Only what the site can send, cleaned up. Anything else is dropped.
export function clean(body) {
  if (!body || typeof body !== "object") return null;
  const p = typeof body.p === "string" && /^\/[a-z0-9\-/]{0,60}$/.test(body.p) ? body.p : null;
  const w = ["d", "t", "m"].includes(body.w) ? body.w : null;
  if (!p || !w || !Array.isArray(body.e)) return null;
  const e = [];
  for (const x of body.e.slice(0, MAX_EVENTS)) {
    if (!x || typeof x !== "object") continue;
    if (x.t === "v") e.push({ t: "v" });
    else if (x.t === "s" && (STEPS.includes(x.s) || /^dl-(mac|win|ios|android)$/.test(x.s))) e.push({ t: "s", s: x.s });
    else if (x.t === "c" && Number.isFinite(x.x) && Number.isFinite(x.y)) {
      const gx = Math.max(0, Math.min(99, Math.floor(x.x * 100)));       // 1% of the page width
      const gy = Math.max(0, Math.min(999, Math.floor(x.y * 1000)));     // 0.1% of the page height
      const l = typeof x.l === "string" ? x.l.replace(/[^\p{L}\p{N} .,'’&:+\-/?!]/gu, "").trim().slice(0, 40) : "";
      e.push({ t: "c", gx, gy, l });
    }
  }
  return e.length ? { p, w, e } : null;
}

const day = (now = Date.now()) => new Date(now - 5 * 3600000).toISOString().slice(0, 10);   // New York-ish days

export class Stats {
  constructor(ctx, env) {
    this.sql = ctx.storage.sql;
    this.sql.exec(`CREATE TABLE IF NOT EXISTS views(day TEXT, path TEXT, w TEXT, n INTEGER, PRIMARY KEY(day, path, w));
      CREATE TABLE IF NOT EXISTS steps(day TEXT, step TEXT, n INTEGER, PRIMARY KEY(day, step));
      CREATE TABLE IF NOT EXISTS clicks(day TEXT, path TEXT, w TEXT, gx INTEGER, gy INTEGER, label TEXT, n INTEGER, PRIMARY KEY(day, path, w, gx, gy, label));`);
  }
  add(batch, now = Date.now()) {
    const d = day(now);
    for (const x of batch.e) {
      if (x.t === "v") this.sql.exec("INSERT INTO views VALUES(?,?,?,1) ON CONFLICT DO UPDATE SET n = n + 1", d, batch.p, batch.w);
      else if (x.t === "s") this.sql.exec("INSERT INTO steps VALUES(?,?,1) ON CONFLICT DO UPDATE SET n = n + 1", d, x.s);
      else this.sql.exec("INSERT INTO clicks VALUES(?,?,?,?,?,?,1) ON CONFLICT DO UPDATE SET n = n + 1", d, batch.p, batch.w, x.gx, x.gy, x.l);
    }
    const old = day(now - KEEP_DAYS * 86400000);
    if (Math.random() < 0.01) for (const t of ["views", "steps", "clicks"]) this.sql.exec(`DELETE FROM ${t} WHERE day < ?`, old);
    return true;
  }
  // the Worker talks to it over fetch: POST /add {batch}, GET /report?days&path&w
  async fetch(request) {
    const u = new URL(request.url);
    if (u.pathname === "/add") { this.add(await request.json()); return new Response(null, { status: 204 }); }
    return Response.json(this.report(+u.searchParams.get("days"), u.searchParams.get("path"), u.searchParams.get("w")));
  }
  report(days, path, w, now = Date.now()) {
    const from = day(now - (days - 1) * 86400000);
    const rows = (q, ...a) => [...this.sql.exec(q, ...a)];
    return {
      from,
      steps: rows("SELECT step, SUM(n) AS n FROM steps WHERE day >= ? GROUP BY step", from),
      daily: rows("SELECT day, step, n FROM steps WHERE day >= ? ORDER BY day", from),
      pages: rows("SELECT path, SUM(n) AS n FROM views WHERE day >= ? GROUP BY path ORDER BY n DESC LIMIT 30", from),
      widths: rows("SELECT w, SUM(n) AS n FROM views WHERE day >= ? GROUP BY w", from),
      labels: rows("SELECT label, SUM(n) AS n FROM clicks WHERE day >= ? AND path = ? AND label != '' GROUP BY label ORDER BY n DESC LIMIT 25", from, path),
      dots: rows("SELECT gx, gy, SUM(n) AS n FROM clicks WHERE day >= ? AND path = ? AND w = ? GROUP BY gx, gy", from, path, w),
    };
  }
}

const stub = (env) => env.STATS.get(env.STATS.idFromName("triage.fyi"));

// POST /api/stats from the site
export async function collect(request, env) {
  const cors = { "access-control-allow-origin": env.SITE_ORIGIN ?? "https://triage.fyi", "vary": "origin" };
  if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: { ...cors, "access-control-allow-methods": "POST", "access-control-allow-headers": "content-type" } });
  if (request.method !== "POST") return new Response("", { status: 405, headers: cors });
  const origin = request.headers.get("origin") ?? "";
  if (origin && origin !== (env.SITE_ORIGIN ?? "https://triage.fyi")) return new Response("", { status: 403, headers: cors });
  if (!env.STATS) return new Response(null, { status: 204, headers: cors });
  const text = await request.text();
  if (text.length > 8000) return new Response("", { status: 413, headers: cors });
  let batch; try { batch = clean(JSON.parse(text)); } catch { batch = null; }
  if (batch) await stub(env).fetch("https://stats/add", { method: "POST", body: JSON.stringify(batch) });
  return new Response(null, { status: 204, headers: cors });
}

const esc = (s) => String(s ?? "").replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
const pct = (a, b) => b ? Math.round(a / b * 1000) / 10 + "%" : "–";

// The tracker's Site stats tab
export async function statsTab(env, url, page, html) {
  if (!env.STATS) return html(page("Site stats", "<p>The STATS Durable Object isn't bound on this Worker yet.</p>"), 503);
  const days = [1, 7, 30, 90].includes(+url.searchParams.get("days")) ? +url.searchParams.get("days") : 7;
  const path = /^\/[a-z0-9\-/]{0,60}$/.test(url.searchParams.get("path") ?? "") ? url.searchParams.get("path") : "/";
  const w = ["d", "t", "m"].includes(url.searchParams.get("w")) ? url.searchParams.get("w") : "d";
  const r = await (await stub(env).fetch("https://stats/report?" + new URLSearchParams({ days, path, w }))).json();
  const s = Object.fromEntries(r.steps.map(x => [x.step, x.n]));
  const base = "/api/beta/admin";
  const q = (o) => base + "/stats?" + new URLSearchParams({ days, path, w, ...o });
  const visits = s.visit ?? 0;
  const funnel = ["visit", "pricing", "buy", "checkout", "paid"].map((k, i, a) => {
    const n = s[k] ?? 0, prev = i ? (s[a[i - 1]] ?? 0) : n;
    return `<tr><td>${STEP_NAMES[k]}</td><td><b>${n}</b></td><td>${pct(n, visits)}</td><td>${i ? pct(n, prev) : ""}</td>
      <td style="width:40%"><div style="height:10px;border-radius:5px;background:var(--g);width:${visits ? Math.max(1, n / visits * 100) : 0}%"></div></td></tr>`;
  }).join("");
  const dl = ["mac", "win", "ios", "android"].map(o => `${{ mac: "Mac", win: "Windows", ios: "iPhone", android: "Android" }[o]} <b>${s["dl-" + o] ?? 0}</b>`).join(" · ");
  const pages = r.pages.map(p => `<tr><td><a href="${esc(q({ path: p.path }))}">${esc(p.path)}</a></td><td>${p.n}</td></tr>`).join("") || `<tr><td colspan="2" class="mut">No visits yet.</td></tr>`;
  const labels = r.labels.map(l => `<tr><td>${esc(l.label)}</td><td>${l.n}</td></tr>`).join("") || `<tr><td colspan="2" class="mut">No clicks on this page yet.</td></tr>`;
  const width = { d: 1440, t: 1024, m: 390 }[w];
  const widths = Object.fromEntries(r.widths.map(x => [x.w, x.n]));
  const filt = (key, opts) => `<div class="filt">${opts.map(([v, t]) => `<a class="${String(v) === String({ days, w }[key]) ? "on" : ""}" href="${esc(q({ [key]: v }))}">${t}</a>`).join("")}</div>`;
  const body = `
<nav class="tabs"><a href="${base}">Beta requests</a><a href="${base}?tab=waitlist">Waitlist</a><a href="${base}?tab=gifts">Gift keys</a><a class="on" href="${base}/stats">Site stats</a></nav>
<p class="mut">Counts only: no cookies, no IDs, no IP addresses. A step counts once per browser tab. Since ${esc(r.from)}.</p>
${filt("days", [[1, "Today"], [7, "7 days"], [30, "30 days"], [90, "90 days"]])}
<h2 style="margin-top:22px">Path to checkout</h2>
<div class="tw"><table><tr><th>Step</th><th>Visits</th><th>Of all</th><th>From last step</th><th></th></tr>${funnel}</table></div>
<p class="stats">Downloads: ${dl} · Beta form opened <b>${s.beta ?? 0}</b> · Screens: desktop <b>${widths.d ?? 0}</b>, tablet <b>${widths.t ?? 0}</b>, phone <b>${widths.m ?? 0}</b></p>
<h2 style="margin-top:28px">Heat map: ${esc(path)}</h2>
${filt("w", [["d", "Desktop"], ["t", "Tablet"], ["m", "Phone"]])}
<div style="display:grid;grid-template-columns:minmax(0,1fr) 260px;gap:16px;margin-top:12px;align-items:start">
  <div id="hm" style="position:relative;border:1px solid var(--line);border-radius:14px;overflow:hidden;background:#fff">
    <iframe id="pg" src="${esc("https://triage.fyi" + path + "?nostats=1")}" style="display:block;width:${width}px;border:0;transform-origin:0 0" scrolling="no" title="The page"></iframe>
    <canvas id="cv" style="position:absolute;left:0;top:0;pointer-events:none"></canvas>
  </div>
  <div><div class="tw"><table><tr><th>Clicked</th><th>Clicks</th></tr>${labels}</table></div>
  <h2 style="margin-top:20px;font-size:22px">Pages</h2><div class="tw"><table><tr><th>Page</th><th>Views</th></tr>${pages}</table></div></div>
</div>
<script>
(() => {
  const dots = ${JSON.stringify(r.dots.map(d => [d.gx, d.gy, d.n]))}, W = ${width};
  const box = document.getElementById("hm"), f = document.getElementById("pg"), cv = document.getElementById("cv");
  function draw(h) {
    const s = box.clientWidth / W; f.style.height = h + "px"; f.style.transform = "scale(" + s + ")";
    box.style.height = h * s + "px"; cv.width = box.clientWidth; cv.height = h * s;
    const g = cv.getContext("2d"), max = Math.max(1, ...dots.map(d => d[2]));
    g.globalCompositeOperation = "lighter";
    for (const [x, y, n] of dots) {
      const px = (x + .5) / 100 * cv.width, py = (y + .5) / 1000 * cv.height, r = 14 + 26 * Math.sqrt(n / max);
      const gr = g.createRadialGradient(px, py, 0, px, py, r);
      gr.addColorStop(0, "rgba(255,60,40," + (.35 + .5 * n / max) + ")"); gr.addColorStop(1, "rgba(255,160,0,0)");
      g.fillStyle = gr; g.beginPath(); g.arc(px, py, r, 0, 7); g.fill();
    }
  }
  f.addEventListener("load", () => { let h = 4000; try { h = f.contentDocument.documentElement.scrollHeight; } catch {} draw(h); });
})();
</script>`;
  return html(page("Site stats", body, true));
}
