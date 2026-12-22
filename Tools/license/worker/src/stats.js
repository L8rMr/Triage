// Site stats and the sales ledger for triage.fyi, read by the admin dashboard (admin.js). Counts only.
//
//   POST /api/stats   {p: "/buy/", w: "d"|"t"|"m", r?: "news.ycombinator.com", u?: "x", e: [{t:"v"} | {t:"s", s} | {t:"c", x, y, l}]}
//                     from site.js with sendBeacon. No cookies, no IDs, no IP kept. A step counts once per browser tab
//                     (the tab keeps that note in sessionStorage, never sent). The referring site (r) and campaign (u)
//                     come only with the tab's first page view. Country comes from Cloudflare (request.cf), browser and
//                     device family from the User-Agent; neither is stored with anything else.
//   sales             recorded when the Worker mints a key for a Paddle order or an App Store purchase (index.js).
//
// One SQLite Durable Object (Stats). Day tables are trimmed after KEEP_DAYS; the minute table after an hour.
export const STEPS = ["visit", "pricing", "buy", "checkout", "paid", "download", "beta"];
export const STEP_NAMES = { visit: "Visited", pricing: "Saw the price", buy: "Clicked Buy", checkout: "Opened checkout",
  paid: "Paid", download: "Downloaded", beta: "Opened the beta form" };
const KEEP_DAYS = 120;   // the privacy page promises 120 days; sales are kept (no name or email in them)
const MAX_EVENTS = 40;
const HOST = /^[a-z0-9.-]{1,80}$/;

// Only what the site can send, cleaned up. Anything else is dropped.
export function clean(body) {
  if (!body || typeof body !== "object") return null;
  const p = typeof body.p === "string" && /^\/[a-z0-9\-/]{0,60}$/.test(body.p) ? body.p : null;
  const w = ["d", "t", "m"].includes(body.w) ? body.w : null;
  if (!p || !w || !Array.isArray(body.e)) return null;
  const r = typeof body.r === "string" && HOST.test(body.r) ? body.r.replace(/^www\./, "").replace(/^(m|l|lm|out)\./, "") : null;
  const u = typeof body.u === "string" && /^[a-z0-9_.\-]{1,40}$/i.test(body.u) ? body.u.toLowerCase() : null;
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
  return e.length ? { p, w, r, u, e } : null;
}

/// Browser, operating system, and device family from a User-Agent: three coarse words, nothing more.
export function family(ua = "") {
  const os = /iPhone|iPod/.test(ua) ? "iOS" : /iPad/.test(ua) ? "iPadOS" : /Android/.test(ua) ? "Android" : /Mac OS X|Macintosh/.test(ua) ? "macOS"
    : /Windows/.test(ua) ? "Windows" : /CrOS/.test(ua) ? "ChromeOS" : /Linux/.test(ua) ? "Linux" : "Other";
  const browser = /Edg\//.test(ua) ? "Edge" : /OPR\/|Opera/.test(ua) ? "Opera" : /SamsungBrowser/.test(ua) ? "Samsung" : /Firefox\/|FxiOS/.test(ua) ? "Firefox"
    : /CriOS|Chrome\//.test(ua) ? "Chrome" : /Safari\//.test(ua) ? "Safari" : "Other";
  const bot = /bot|crawl|spider|slurp|preview|headless|lighthouse|facebookexternalhit|embedly/i.test(ua);
  return { os, browser, bot };
}

// New York days and hours (Eastern Standard; close enough for a dashboard)
export const day = (now = Date.now()) => new Date(now - 5 * 3600000).toISOString().slice(0, 10);
const hour = (now = Date.now()) => new Date(now - 5 * 3600000).toISOString().slice(0, 13);
const minute = (now = Date.now()) => Math.floor(now / 60000);

export class Stats {
  constructor(ctx, env) {
    this.sql = ctx.storage.sql;
    this.sql.exec(`CREATE TABLE IF NOT EXISTS views(day TEXT, path TEXT, w TEXT, n INTEGER, PRIMARY KEY(day, path, w));
      CREATE TABLE IF NOT EXISTS steps(day TEXT, step TEXT, n INTEGER, PRIMARY KEY(day, step));
      CREATE TABLE IF NOT EXISTS clicks(day TEXT, path TEXT, w TEXT, gx INTEGER, gy INTEGER, label TEXT, n INTEGER, PRIMARY KEY(day, path, w, gx, gy, label));
      CREATE TABLE IF NOT EXISTS facets(day TEXT, kind TEXT, key TEXT, n INTEGER, PRIMARY KEY(day, kind, key));
      CREATE TABLE IF NOT EXISTS hours(hour TEXT PRIMARY KEY, n INTEGER);
      CREATE TABLE IF NOT EXISTS live(m INTEGER PRIMARY KEY, n INTEGER);
      CREATE TABLE IF NOT EXISTS sales(id TEXT PRIMARY KEY, at TEXT, day TEXT, source TEXT, plan TEXT, cents INTEGER, currency TEXT, country TEXT, refunded INTEGER DEFAULT 0);`);
  }
  facet(d, kind, key) { if (key) this.sql.exec("INSERT INTO facets VALUES(?,?,?,1) ON CONFLICT DO UPDATE SET n = n + 1", d, kind, String(key).slice(0, 80)); }
  add(batch, meta = {}, now = Date.now()) {
    const d = day(now);
    for (const x of batch.e) {
      if (x.t === "v") {
        this.sql.exec("INSERT INTO views VALUES(?,?,?,1) ON CONFLICT DO UPDATE SET n = n + 1", d, batch.p, batch.w);
        this.sql.exec("INSERT INTO hours VALUES(?,1) ON CONFLICT DO UPDATE SET n = n + 1", hour(now));
        this.sql.exec("INSERT INTO live VALUES(?,1) ON CONFLICT DO UPDATE SET n = n + 1", minute(now));
      } else if (x.t === "s") {
        this.sql.exec("INSERT INTO steps VALUES(?,?,1) ON CONFLICT DO UPDATE SET n = n + 1", d, x.s);
        if (x.s === "visit") {   // one per tab: where it came from, and what it is
          this.facet(d, "source", batch.u ? "campaign: " + batch.u : batch.r ?? "Direct");
          this.facet(d, "landing", batch.p);
          this.facet(d, "country", meta.country);
          this.facet(d, "os", meta.os); this.facet(d, "browser", meta.browser);
          this.facet(d, "screen", { d: "Desktop", t: "Tablet", m: "Phone" }[batch.w]);
        }
      } else this.sql.exec("INSERT INTO clicks VALUES(?,?,?,?,?,?,1) ON CONFLICT DO UPDATE SET n = n + 1", d, batch.p, batch.w, x.gx, x.gy, x.l);
    }
    this.sql.exec("DELETE FROM live WHERE m < ?", minute(now) - 60);
    if (Math.random() < 0.01) {
      const old = day(now - KEEP_DAYS * 86400000);
      for (const t of ["views", "steps", "clicks", "facets"]) this.sql.exec(`DELETE FROM ${t} WHERE day < ?`, old);
      this.sql.exec("DELETE FROM hours WHERE hour < ?", old);
    }
  }
  sale(s) {
    this.sql.exec("INSERT INTO sales(id, at, day, source, plan, cents, currency, country) VALUES(?,?,?,?,?,?,?,?) ON CONFLICT DO NOTHING",
      s.id, s.at, day(Date.parse(s.at) || Date.now()), s.source, s.plan, Math.round(s.cents ?? 0), s.currency ?? "USD", s.country ?? "");
  }
  refund(id) { this.sql.exec("UPDATE sales SET refunded = 1 WHERE id = ?", id); }
  async fetch(request) {
    const u = new URL(request.url);
    if (u.pathname === "/add") { const o = await request.json(); this.add(o.batch, o.meta); return new Response(null, { status: 204 }); }
    if (u.pathname === "/sale") { this.sale(await request.json()); return new Response(null, { status: 204 }); }
    if (u.pathname === "/refund") { this.refund((await request.json()).id); return new Response(null, { status: 204 }); }
    const days = Math.max(1, Math.min(400, +u.searchParams.get("days") || 7));
    if (u.pathname === "/heatmap") return Response.json(this.heatmap(days, u.searchParams.get("path") ?? "/", u.searchParams.get("w") ?? "d"));
    return Response.json(this.report(days));
  }
  rows(q, ...a) { return [...this.sql.exec(q, ...a)].map(r => ({ ...r })); }
  report(days, now = Date.now()) {
    const from = day(now - (days - 1) * 86400000), prevFrom = day(now - (2 * days - 1) * 86400000);
    const sumSteps = (a, b) => Object.fromEntries(this.rows("SELECT step, SUM(n) AS n FROM steps WHERE day >= ? AND day < ? GROUP BY step", a, b).map(r => [r.step, r.n]));
    const tomorrow = day(now + 86400000);
    const facet = (kind) => this.rows("SELECT key, SUM(n) AS n FROM facets WHERE day >= ? AND kind = ? GROUP BY key ORDER BY n DESC LIMIT 25", from, kind);
    const sales = this.rows("SELECT * FROM sales WHERE day >= ? ORDER BY at DESC", from);
    const prevSales = this.rows("SELECT * FROM sales WHERE day >= ? AND day < ?", prevFrom, from);
    return {
      from, days,
      steps: sumSteps(from, tomorrow), prevSteps: sumSteps(prevFrom, from),
      views: this.rows("SELECT SUM(n) AS n FROM views WHERE day >= ?", from)[0]?.n ?? 0,
      prevViews: this.rows("SELECT SUM(n) AS n FROM views WHERE day >= ? AND day < ?", prevFrom, from)[0]?.n ?? 0,
      daily: this.rows(`SELECT day, SUM(CASE WHEN step='visit' THEN n END) AS visits, SUM(CASE WHEN step='download' THEN n END) AS downloads,
        SUM(CASE WHEN step='paid' THEN n END) AS paid FROM steps WHERE day >= ? GROUP BY day ORDER BY day`, from),
      dailyViews: this.rows("SELECT day, SUM(n) AS n FROM views WHERE day >= ? GROUP BY day ORDER BY day", from),
      hours: this.rows("SELECT hour, n FROM hours WHERE hour >= ? ORDER BY hour", hour(now - 47 * 3600000)),
      live: this.rows("SELECT SUM(n) AS n FROM live WHERE m >= ?", minute(now) - 5)[0]?.n ?? 0,
      pages: this.rows("SELECT path, SUM(n) AS n FROM views WHERE day >= ? GROUP BY path ORDER BY n DESC LIMIT 40", from),
      sources: facet("source"), landing: facet("landing"), countries: facet("country"), os: facet("os"), browsers: facet("browser"), screens: facet("screen"),
      sales, prevSales,
      salesDaily: this.rows("SELECT day, COUNT(*) AS orders, SUM(CASE WHEN refunded=0 THEN cents END) AS cents FROM sales WHERE day >= ? GROUP BY day ORDER BY day", from),
    };
  }
  heatmap(days, path, w, now = Date.now()) {
    const from = day(now - (days - 1) * 86400000);
    return {
      labels: this.rows("SELECT label, SUM(n) AS n FROM clicks WHERE day >= ? AND path = ? AND label != '' GROUP BY label ORDER BY n DESC LIMIT 30", from, path),
      dots: this.rows("SELECT gx, gy, SUM(n) AS n FROM clicks WHERE day >= ? AND path = ? AND w = ? GROUP BY gx, gy", from, path, w),
      total: this.rows("SELECT SUM(n) AS n FROM clicks WHERE day >= ? AND path = ? AND w = ?", from, path, w)[0]?.n ?? 0,
      pages: this.rows("SELECT DISTINCT path FROM clicks WHERE day >= ? ORDER BY path", from).map(r => r.path),
    };
  }
}

export const statsStub = (env) => env.STATS.get(env.STATS.idFromName("triage.fyi"));

// POST /api/stats from the site
export async function collect(request, env) {
  const cors = { "access-control-allow-origin": env.SITE_ORIGIN ?? "https://triage.fyi", "vary": "origin" };
  if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: { ...cors, "access-control-allow-methods": "POST", "access-control-allow-headers": "content-type" } });
  if (request.method !== "POST") return new Response(null, { status: 405, headers: cors });
  const origin = request.headers.get("origin") ?? "";
  if (origin && origin !== (env.SITE_ORIGIN ?? "https://triage.fyi")) return new Response(null, { status: 403, headers: cors });
  if (!env.STATS) return new Response(null, { status: 204, headers: cors });
  const text = await request.text();
  if (text.length > 8000) return new Response(null, { status: 413, headers: cors });
  let batch; try { batch = clean(JSON.parse(text)); } catch { batch = null; }
  const f = family(request.headers.get("user-agent") ?? "");
  if (batch && !f.bot) {
    const country = /^[A-Z]{2}$/.test(request.cf?.country ?? "") ? request.cf.country : "";
    await statsStub(env).fetch("https://stats/add", { method: "POST", body: JSON.stringify({ batch, meta: { country, os: f.os, browser: f.browser } }) });
  }
  return new Response(null, { status: 204, headers: cors });
}

/// A sale, for the dashboard. Never throws: minting the key matters more than counting it.
export async function recordSale(env, s) {
  if (!env.STATS) return;
  try { await statsStub(env).fetch("https://stats/sale", { method: "POST", body: JSON.stringify(s) }); } catch (e) { console.error("sale not counted:", e); }
}
