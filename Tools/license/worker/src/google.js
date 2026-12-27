// Google searches for the dashboard: what people typed into Google before they saw or clicked triage.fyi, from Search
// Console. Read-only, server to server. Nothing from Google loads on the site or in the apps, and no visitor is involved:
// Google counts its own results pages.
//
// Alen signs in with his own Google account (service accounts can't be added to Search Console since April 2026).
// BETA KV: "gsc:cfg" {client_id, client_secret, refresh, site, since, broken}; "gsc:r:<site>:<days>" the last reports.
const SCOPE = "https://www.googleapis.com/auth/webmasters.readonly";
const SITE = "https://triage.fyi", HOST = "triage.fyi";
export const REDIRECT = SITE + "/admin/google";
const TOKEN = "https://oauth2.googleapis.com/token", API = "https://www.googleapis.com/webmasters/v3/";
const FRESH = 6 * 3600000;

export async function cfg(env) { try { return JSON.parse(await env.BETA.get("gsc:cfg")) ?? {}; } catch { return {}; } }
const save = (env, c) => env.BETA.put("gsc:cfg", JSON.stringify(c));
const form = (o) => ({ method: "POST", headers: { "content-type": "application/x-www-form-urlencoded" }, body: new URLSearchParams(o).toString() });
const body = async (r) => { try { return await r.json(); } catch { return {}; } };

/// What the page may know: never the secret or the token.
export const publicCfg = (c) => ({ id: c.client_id ?? "", secret: !!c.client_secret, connected: !!(c.refresh && c.site), site: (c.site ?? "").replace(/^sc-domain:/, ""), redirect: REDIRECT });

export async function saveClient(env, o) {
  const id = String(o.client_id ?? "").trim(), sec = String(o.client_secret ?? "").trim();
  if (!/^[\w.-]+\.apps\.googleusercontent\.com$/.test(id)) return "That client ID doesn't look right. It ends in .apps.googleusercontent.com.";
  let c = await cfg(env);
  if (sec ? !/^[\x21-\x7e]{10,200}$/.test(sec) : c.client_id !== id || !c.client_secret) return "Paste the client secret too.";
  if (c.client_id !== id) c = {};
  c.client_id = id; if (sec) c.client_secret = sec;
  await save(env, c);
  return null;
}

export async function disconnect(env) {
  const c = await cfg(env);
  if (c.refresh) await fetch("https://oauth2.googleapis.com/revoke", form({ token: c.refresh })).catch(() => {});
  delete c.refresh; delete c.site; delete c.broken;
  await save(env, c);
  for (const k of (await env.BETA.list({ prefix: "gsc:r:" })).keys) await env.BETA.delete(k.name);
}

const back = (code, clear = true) => new Response(null, { status: 302, headers: { location: `${SITE}/admin/#searches?${code}`, "cache-control": "no-store", "referrer-policy": "no-referrer",
  ...(clear ? { "set-cookie": "gstate=; Path=/admin; Max-Age=0; HttpOnly; Secure; SameSite=Lax" } : {}) } });

/// GET /admin/google/connect: off to Google, with a one-time state in a cookie.
export async function connect(env) {
  const c = await cfg(env);
  if (!c.client_id || !c.client_secret) return back("noclient");
  const state = [...crypto.getRandomValues(new Uint8Array(16))].map(b => b.toString(16).padStart(2, "0")).join("");
  const to = "https://accounts.google.com/o/oauth2/v2/auth?" + new URLSearchParams({ client_id: c.client_id, redirect_uri: REDIRECT, response_type: "code", scope: SCOPE, access_type: "offline", prompt: "consent", state });
  return new Response(null, { status: 302, headers: { location: to, "cache-control": "no-store", "set-cookie": `gstate=${state}; Path=/admin; Max-Age=900; HttpOnly; Secure; SameSite=Lax` } });
}

/// GET /admin/google: Google sent Alen back.
export async function callback(request, env, url) {
  const want = /(?:^|;\s*)gstate=([0-9a-f]{32})(?:;|$)/.exec(request.headers.get("cookie") ?? "")?.[1];
  if (!want || url.searchParams.get("state") !== want) return back("expired");
  const code = url.searchParams.get("code");
  if (!code) return back("declined");
  const c = await cfg(env);
  if (!c.client_id || !c.client_secret) return back("noclient");
  const r = await fetch(TOKEN, form({ code, client_id: c.client_id, client_secret: c.client_secret, redirect_uri: REDIRECT, grant_type: "authorization_code" }));
  const j = await body(r);
  if (!r.ok || !j.access_token) { console.error("Google sign-in:", r.status, j.error); return back(j.error === "invalid_client" ? "badclient" : "failed"); }
  if (!String(j.scope ?? "").includes(SCOPE)) return back("noscope");
  if (!j.refresh_token) return back("failed");
  const l = await fetch(API + "sites", { headers: { authorization: "Bearer " + j.access_token } });
  if (l.status === 403) return back("noapi");
  if (!l.ok) return back("failed");
  const have = ((await body(l)).siteEntry ?? []).filter(s => s.permissionLevel !== "siteUnverifiedUser").map(s => s.siteUrl);
  const site = [`sc-domain:${HOST}`, `https://${HOST}/`, `https://www.${HOST}/`].find(s => have.includes(s));
  if (!site) return back("nosite");
  delete c.broken;
  await save(env, { ...c, refresh: j.refresh_token, site, since: new Date().toISOString() });
  return back("connected");
}

const iso = (t) => new Date(t).toISOString().slice(0, 10);
/// The period: Google runs about two days behind, and less than a week says little.
export function period(days, now = Date.now()) {
  const n = Math.max(7, days), D = 86400000, end = Date.parse(iso(now - 5 * 3600000) + "T00:00:00Z") - 2 * D, start = end - (n - 1) * D;
  return { start: iso(start), end: iso(end), pstart: iso(start - n * D), pend: iso(start - D) };
}

/// Section links (/#faq) and a missing last slash are the same page: add them up, position weighted by times shown.
export function mergePages(rows) {
  const by = new Map();
  for (const r of rows) {
    let p; try { p = new URL(r.keys[0]).pathname; } catch { continue; }
    if (!p.endsWith("/") && !p.split("/").pop().includes(".")) p += "/";
    const x = by.get(p) ?? { path: p, clicks: 0, shown: 0, w: 0 };
    x.clicks += r.clicks; x.shown += r.impressions; x.w += r.position * r.impressions; by.set(p, x);
  }
  return [...by.values()].map(({ w, ...x }) => ({ ...x, pos: x.shown ? w / x.shown : 0 })).sort((a, b) => b.clicks - a.clicks || b.shown - a.shown);
}

export async function searches(env, days) {
  const c = await cfg(env), pub = publicCfg(c);
  if (!pub.connected) return pub;
  const key = `gsc:r:${c.site}:${days}`;
  let old = null; try { old = JSON.parse(await env.BETA.get(key)); } catch {}
  if (old && Date.now() - old.at < FRESH) return { ...pub, ...old };
  const stale = (problem) => ({ ...pub, ...(old ?? {}), problem });
  try {
    const t = await fetch(TOKEN, form({ client_id: c.client_id, client_secret: c.client_secret, refresh_token: c.refresh, grant_type: "refresh_token" })), j = await body(t);
    if (!t.ok || !j.access_token) return stale(["invalid_grant", "invalid_client", "unauthorized_client"].includes(j.error) ? "reconnect" : "down");
    const p = period(days), now = { startDate: p.start, endDate: p.end }, was = { startDate: p.pstart, endDate: p.pend };
    const q = async (o) => {
      const r = await fetch(`${API}sites/${encodeURIComponent(c.site)}/searchAnalytics/query`, { method: "POST", headers: { authorization: "Bearer " + j.access_token, "content-type": "application/json" }, body: JSON.stringify({ dataState: "all", ...o }) });
      if (!r.ok) { const e = new Error(`Search Console said ${r.status}`); e.auth = r.status === 401 || r.status === 403; throw e; }
      return (await r.json()).rows ?? [];
    };
    const [sum, psum, day, qs, pqs, pages] = await Promise.all([q(now), q(was), q({ ...now, dimensions: ["date"], rowLimit: 400 }), q({ ...now, dimensions: ["query"], rowLimit: 1000 }), q({ ...was, dimensions: ["query"], rowLimit: 5000 }), q({ ...now, dimensions: ["page"], rowLimit: 500 })]);
    const tot = (r) => ({ clicks: r?.clicks ?? 0, shown: r?.impressions ?? 0, pos: r?.position ?? 0 }), before = new Map(pqs.map(r => [r.keys[0], r.position]));
    const out = { at: Date.now(), start: p.start, end: p.end, now: tot(sum[0]), prev: tot(psum[0]),
      daily: day.map(r => ({ day: r.keys[0], clicks: r.clicks, shown: r.impressions })),
      words: qs.map(r => ({ q: r.keys[0], clicks: r.clicks, shown: r.impressions, pos: r.position, was: before.get(r.keys[0]) ?? null })), pages: mergePages(pages) };
    await env.BETA.put(key, JSON.stringify(out), { expirationTtl: 14 * 86400 });
    return { ...pub, ...out };
  } catch (e) { console.error("searches:", e.message); return stale(e.auth ? "reconnect" : "down"); }
}
