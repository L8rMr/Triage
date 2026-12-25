// triage.fyi/admin: Alen's dashboard. Behind Cloudflare Access (the "Triage beta tracker" app covers /admin*), and the
// Worker checks the Access JWT itself. The page (admin-ui.js) is static; everything it shows comes from /admin/api/*.
//
//   GET  /admin/api/overview?days    site traffic, funnel, sales, keys, beta, downloads in one call (the Overview)
//   GET  /admin/api/traffic?days     visits, page views, hours, sources, countries, devices, browsers, pages, live
//   GET  /admin/api/heatmap?days&path&w
//   GET  /admin/api/sales?days       Paddle orders (live from Paddle) + App Store purchases (from the ledger)
//   GET  /admin/api/keys             every key that has checked in: computers, phones, versions, revoked
//   GET  /admin/api/people           beta requests, the waitlist, and gift batches
//   GET  /admin/api/downloads        GitHub release downloads, and the App Store keyword ranks
//   GET  /admin/api/searches?days    Google searches (Search Console, google.js); GET /admin/google[/connect] is its sign-in
//   POST /admin/api/google {client_id, client_secret} | {off: true}
//   POST /admin/api/approve {email}  /gift {count, note}  /revoke {key | hash, on}  /delete {hash}  /mark {hash, used}
import { accessUser } from "./access.js";
import { statsStub, STEP_NAMES } from "./stats.js";
import { approveOne, listRecs, giftBatches, mintGifts, GIFT_MAX, betaCap, betaEnds, devices } from "./beta.js";
import { keyHash, computersOf, COMPUTERS } from "./seen.js";
import * as google from "./google.js";
import { adminPage } from "./admin-ui.js";

const SITE = "https://triage.fyi";
const REPO = "L8rMr/Triage";
const json = (o, status = 200) => new Response(JSON.stringify(o), { status, headers: { "content-type": "application/json", "cache-control": "no-store", "x-robots-tag": "noindex" } });
const DAY = 86400000;

export async function admin(request, env, url, sendMail) {
  if (!env.ACCESS_TEAM_DOMAIN || !env.ACCESS_AUD) return new Response("The dashboard is off: ACCESS_TEAM_DOMAIN and ACCESS_AUD aren't set.", { status: 503 });
  const who = await accessUser(request, env).catch(() => null);
  if (!who) return new Response("Sign in through Cloudflare Access first: open triage.fyi/admin.", { status: 403 });
  const path = url.pathname.replace(/\/+$/, "");
  if (request.method === "GET" && path === "/admin/google/connect") return google.connect(env);
  if (request.method === "GET" && path === "/admin/google") return google.callback(request, env, url);
  if (!path.startsWith("/admin/api/")) return pageFor(url, who);
  if (request.method === "POST") {
    // actions only from the dashboard itself (Access's cookie would ride along on a cross-site post)
    if (request.headers.get("origin") !== SITE) return json({ ok: false, error: "Not from the dashboard" }, 403);
    let o = {}; try { o = await request.json(); } catch {}
    if (path === "/admin/api/approve") { const r = await approveOne(env, String(o.email ?? "").trim(), sendMail); return json({ ok: r.status === 200, ...r, text: strip(r.text) }, r.status); }
    if (path === "/admin/api/google") {
      if (o.off) { await google.disconnect(env); return json({ ok: true }); }
      const bad = await google.saveClient(env, o);
      return bad ? json({ ok: false, error: bad }, 400) : json({ ok: true });
    }
    if (path === "/admin/api/gift") {
      const n = Math.floor(Number(o.count));
      if (!(n >= 1 && n <= GIFT_MAX)) return json({ ok: false, error: `Pick between 1 and ${GIFT_MAX} keys.` }, 400);
      if (!env.LICENSE_PRIVATE_KEY) return json({ ok: false, error: "LICENSE_PRIVATE_KEY isn't set on the Worker." }, 503);
      return json({ ok: true, batch: await mintGifts(env, n, o.note, who) });
    }
    if (path === "/admin/api/revoke") {
      const on = o.on !== false;
      let h = /^[0-9a-f]{64}$/.test(o.hash ?? "") ? o.hash : null;
      if (!h && /^TRIAGE-[A-Z0-9-]{10,}$/i.test(String(o.key ?? "").trim())) h = await keyHash(o.key);
      if (!h) return json({ ok: false, error: "That isn't a Triage key." }, 400);
      if (on) await env.BETA.put(`revoked:${h}`, JSON.stringify({ at: new Date().toISOString(), reason: "dashboard" })); else await env.BETA.delete(`revoked:${h}`);
      return json({ ok: true, hash: h, revoked: on });
    }
    if (path === "/admin/api/mark") { const r = await markKey(env, String(o.hash ?? ""), o.used === true); return json(r, r.ok ? 200 : r.status); }
    if (path === "/admin/api/delete") { const r = await deleteKey(env, String(o.hash ?? "")); return json(r, r.ok ? 200 : r.status); }
    return json({ ok: false, error: "Not found" }, 404);
  }
  const days = Math.max(1, Math.min(365, Number(url.searchParams.get("days")) || 30));
  try {
    if (path === "/admin/api/overview") return json(await overview(env, days));
    if (path === "/admin/api/traffic") return json(await report(env, days));
    if (path === "/admin/api/heatmap") {
      const p = /^\/[a-z0-9\-/]{0,60}$/.test(url.searchParams.get("path") ?? "") ? url.searchParams.get("path") : "/";
      const w = ["d", "t", "m"].includes(url.searchParams.get("w")) ? url.searchParams.get("w") : "d";
      return json(await (await statsStub(env).fetch("https://stats/heatmap?" + new URLSearchParams({ days, path: p, w }))).json());
    }
    if (path === "/admin/api/sales") return json(await sales(env, days));
    if (path === "/admin/api/searches") return json(await google.searches(env, days));
    if (path === "/admin/api/keys") return json(await keys(env));
    if (path === "/admin/api/people") return json(await people(env));
    if (path === "/admin/api/downloads") return json({ downloads: await downloads(), ranks: await ranks() });
  } catch (e) {
    console.error("admin:", e);
    return json({ ok: false, error: String(e.message ?? e) }, 500);
  }
  return json({ ok: false, error: "Not found" }, 404);
}

/// The dashboard page itself: "/admin" goes to "/admin/"; every other non-API path under /admin/ is the page (hash routing).
export function pageFor(url, who) {
  if (url.pathname === "/admin") return Response.redirect(SITE + "/admin/", 302);
  return new Response(adminPage(who?.email ?? ""), { headers: { "content-type": "text/html; charset=utf-8", "cache-control": "no-store", "x-robots-tag": "noindex",
    "x-frame-options": "DENY", "referrer-policy": "no-referrer",
    "content-security-policy": "default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; frame-src 'self'; connect-src 'self'; frame-ancestors 'none'" } });
}

const strip = (s) => String(s ?? "").replace(/<[^>]+>/g, "");

async function report(env, days) {
  if (!env.STATS) return { empty: true, steps: {}, prevSteps: {}, daily: [], hours: [], sources: [], countries: [], os: [], browsers: [], screens: [], pages: [], landing: [], sales: [], prevSales: [], salesDaily: [] };
  return await (await statsStub(env).fetch("https://stats/report?days=" + days)).json();
}

// MARK: sales

async function paddleOrders(env, sinceISO) {
  if (!env.PADDLE_API_KEY) return { error: "PADDLE_API_KEY isn't set", orders: [] };
  const host = env.PADDLE_ENV === "sandbox" ? "https://sandbox-api.paddle.com" : "https://api.paddle.com";
  // refunds and countries only come when asked for, and each needs its own read permission on the key: without them, ask for less
  const ask = (include, after) => fetch(after ?? `${host}/transactions?${new URLSearchParams({ status: "completed,past_due", per_page: "100", order_by: "billed_at[DESC]", include, "billed_at[GTE]": sinceISO })}`,
    { headers: { Authorization: `Bearer ${env.PADDLE_API_KEY}` } });
  let note = null, r = await ask("customer,address,adjustments");
  if (r.status === 403) { note = "Refunds and countries are missing: the Paddle API key can't read adjustments or addresses"; r = await ask("customer"); }
  if (!r.ok) return { error: `Paddle said ${r.status}`, orders: [] };
  const d = await r.json();
  for (let page = 1, m = d.meta?.pagination; m?.has_more && m.next && new URL(m.next).origin === host && page < 10; page++) {
    const nx = await ask("", m.next); if (!nx.ok) break;
    const e = await nx.json(); d.data.push(...(e.data ?? [])); m = e.meta?.pagination;
  }
  return { error: note, orders: (d.data ?? []).map(t => ({
    id: "paddle:" + t.id, at: t.billed_at ?? t.created_at, source: "Paddle",
    plan: (t.items?.[0]?.price?.description ?? t.items?.[0]?.price?.name ?? "Full version").replace(/^Triage\s*/i, "").replace(/^Pro$/i, "Full version") || "Full version",
    cents: Number(t.details?.totals?.grand_total ?? 0), net: Number(t.details?.payout_totals?.earnings ?? t.details?.totals?.earnings ?? 0),
    currency: t.currency_code, country: t.address?.country_code ?? "",
    email: t.customer?.email ?? "", refunded: (t.adjustments ?? []).some(a => a.action === "refund" && a.status === "approved") ? 1 : 0,
    discount: t.discount_id ? true : false,
  })) };
}

async function sales(env, days) {
  const since = new Date(Date.now() - days * DAY).toISOString();
  const [p, rep] = await Promise.all([paddleOrders(env, since).catch(e => ({ error: e.message, orders: [] })), report(env, days)]);
  const ledger = (rep.sales ?? []);
  const seen = new Set(p.orders.map(o => o.id));
  const orders = [...p.orders, ...ledger.filter(s => !seen.has(s.id))].sort((a, b) => String(b.at).localeCompare(String(a.at)));
  return { orders, paddleError: p.error ?? null, days };
}

// MARK: keys

/// Status set by hand: "in use" for a key given to someone who hasn't entered it, "not used yet" to clear one that was only
/// tried out. Only a note on the dashboard: it doesn't change what the key does. Saying what the check-ins already say
/// clears the note, and a device checking in on a later day outranks "not used yet".
export async function markKey(env, hash, used) {
  if (!/^[0-9a-f]{64}$/.test(hash)) return { ok: false, status: 400, error: "That isn't a Triage key." };
  const auto = (await env.BETA.get(`seen:${hash}`)) != null;
  if (auto === used) await env.BETA.delete(`mark:${hash}`);
  else { const m = { used, at: new Date().toISOString().slice(0, 10) }; await env.BETA.put(`mark:${hash}`, JSON.stringify(m), { metadata: m }); }
  return { ok: true, hash, used };
}
async function marks(env) {
  const out = new Map(); let cursor;
  do { const r = await env.BETA.list({ prefix: "mark:", cursor }); r.keys.forEach(k => k.metadata && out.set(k.name.slice(5), k.metadata)); cursor = r.list_complete ? undefined : r.cursor; } while (cursor);
  return out;
}
/// last: the day the key last checked in, or null if it never has
export const inUse = (mark, last) => !mark ? last != null : mark.used || (last != null && last > mark.at);

/// Delete a key for good: it stops working (a key is checked offline, so taking it off the list alone wouldn't stop it) and
/// leaves every list. The hash stays under revoked: and deleted: so a computer still holding it is told, and it doesn't
/// come back when that computer checks in. A bought key has to be revoked first: someone paid for it.
export async function deleteKey(env, hash) {
  if (!/^[0-9a-f]{64}$/.test(hash)) return { ok: false, status: 400, error: "That isn't a Triage key." };
  let batch = null, beta = false;
  for (const b of await giftBatches(env)) for (const k of b.keys) if (await keyHash(k.key) === hash) batch = b;
  if (!batch) for (const r of await listRecs(env, "app:")) if (r.key && await keyHash(r.key) === hash) beta = true;
  if (!batch && !beta && (await env.BETA.get(`revoked:${hash}`)) == null)
    return { ok: false, status: 409, error: "This key was bought. Revoke it first, then delete it." };
  const at = new Date().toISOString();
  await env.BETA.put(`revoked:${hash}`, JSON.stringify({ at, reason: "deleted" }));      // off first: if a later step fails, it's still off
  await env.BETA.put(`deleted:${hash}`, at);
  if (batch) {
    const left = [];
    for (const k of batch.keys) if (await keyHash(k.key) !== hash) left.push(k);
    if (left.length) await env.BETA.put(`gift:${batch.id}`, JSON.stringify({ ...batch, keys: left })); else await env.BETA.delete(`gift:${batch.id}`);
  }
  await env.BETA.delete(`seen:${hash}`);
  await env.BETA.delete(`mark:${hash}`);
  return { ok: true, hash };
}

async function keys(env) {
  const names = [];
  let cursor;
  do { const r = await env.BETA.list({ prefix: "seen:", cursor }); names.push(...r.keys.map(k => k.name)); cursor = r.list_complete ? undefined : r.cursor; } while (cursor && names.length < 2000);
  const [revoked, gone, mark] = await Promise.all([kvNames(env, "revoked:"), kvNames(env, "deleted:"), marks(env)]);
  // who each key belongs to, where we know: gift batches and approved beta requests keep their keys
  const label = new Map();
  for (const b of await giftBatches(env)) for (const k of b.keys) label.set(await keyHash(k.key), { kind: "Gift", who: `Gift #${k.n ?? k.founder}${b.note ? " · " + b.note : ""}`, key: k.key });
  for (const r of await listRecs(env, "app:")) if (r.key) label.set(await keyHash(r.key), { kind: "Beta", who: r.email, key: r.key });
  const recs = await Promise.all(names.filter(n => !gone.has(n.slice(5))).slice(0, 1000).map(async n => { try { return [n.slice(5), JSON.parse(await env.BETA.get(n))]; } catch { return null; } }));
  const now = Date.now();
  const rows = recs.filter(Boolean).map(([h, rec]) => {
    const ins = Object.values(rec.installs ?? {});
    const l = label.get(h);
    return { hash: h, kind: l?.kind ?? "Purchased", who: l?.who ?? "", key: l?.key ?? "", first: rec.first, last: rec.last, revoked: revoked.has(h), used: inUse(mark.get(h), rec.last ?? ""), marked: mark.has(h),
      computers: computersOf(rec, now), phones: ins.filter(x => !COMPUTERS.includes(x.p)).length,
      platforms: [...new Set(ins.map(x => x.p))], versions: [...new Set(ins.map(x => x.v).filter(Boolean))].sort().reverse(),
      active: now - Date.parse((rec.last ?? "1970-01-01") + "T00:00:00Z") <= 7 * DAY };
  }).sort((a, b) => String(b.last).localeCompare(String(a.last)));
  // installs by platform and version, from every key (90 days)
  const installs = {}, versions = {};
  for (const [, rec] of recs.filter(Boolean)) for (const x of Object.values(rec.installs ?? {})) {
    if (now - Date.parse(x.last + "T00:00:00Z") > 90 * DAY) continue;
    installs[x.p] = (installs[x.p] ?? 0) + 1;
    versions[x.v || "?"] = (versions[x.v || "?"] ?? 0) + 1;
  }
  // the keys we made that haven't checked in yet
  const unused = [...label.entries()].filter(([h]) => !gone.has(h) && !names.includes("seen:" + h)).map(([h, l]) => ({ hash: h, ...l, revoked: revoked.has(h), used: inUse(mark.get(h), null), marked: mark.has(h) }));
  return { rows, unused, installs, versions, revokedCount: [...revoked].filter(h => !gone.has(h)).length };
}

// MARK: beta, waitlist, gifts

// the hashes under a KV prefix, all pages
async function kvNames(env, prefix) {
  const out = new Set(); let cursor;
  do { const r = await env.BETA.list({ prefix, cursor }); r.keys.forEach(k => out.add(k.name.slice(prefix.length))); cursor = r.list_complete ? undefined : r.cursor; } while (cursor);
  return out;
}

async function people(env) {
  const [apps, wl, gifts, seen, revoked, mark] = await Promise.all([listRecs(env, "app:"), listRecs(env, "wl:"), giftBatches(env), kvNames(env, "seen:"), kvNames(env, "revoked:"), marks(env)]);
  // when a key last checked in: only read where a hand-set "not used yet" has to be weighed against it
  const last = async (h) => !seen.has(h) ? null : mark.get(h)?.used === false ? (JSON.parse(await env.BETA.get(`seen:${h}`) ?? "{}").last ?? "") : "";
  return {
    beta: apps.map(r => ({ email: r.email, devices: devices(r), at: r.at, status: r.status, approvedAt: r.approvedAt ?? null })),
    betaCap: betaCap(env), betaEnds: betaEnds(env),
    waitlist: wl.map(r => ({ email: r.email, at: r.at, confirmed: !!r.confirmed, sent: !!r.sentAt })),
    gifts: await Promise.all(gifts.map(async b => ({ id: b.id, at: b.at, by: b.by, note: b.note,
      keys: await Promise.all(b.keys.map(async k => { const h = await keyHash(k.key); return { n: k.n ?? k.founder, key: k.key, hash: h, used: inUse(mark.get(h), await last(h)), marked: mark.has(h), revoked: revoked.has(h) }; })) }))),
    giftMax: GIFT_MAX,
  };
}

// MARK: downloads and ranks (public data, cached 10 minutes)

async function cached(key, ttl, make) {
  const c = caches.default, req = new Request("https://cache.triage.fyi/" + key);
  const hit = await c.match(req);
  if (hit) return hit.json();
  const v = await make();
  await c.put(req, new Response(JSON.stringify(v), { headers: { "cache-control": `max-age=${ttl}`, "content-type": "application/json" } }));
  return v;
}

async function downloads() {
  return cached("downloads-v1", 600, async () => {
    const r = await fetch(`https://api.github.com/repos/${REPO}/releases?per_page=60`, { headers: { "user-agent": "triage-admin", accept: "application/vnd.github+json" } });
    if (!r.ok) return { error: `GitHub said ${r.status}`, releases: [] };
    const rel = await r.json();
    const kind = (n) => /\.dmg$/i.test(n) ? "mac" : /\.(exe|msix|msixbundle|zip)$/i.test(n) && /win|setup|triage/i.test(n) ? "win" : /\.apk$/i.test(n) ? "android" : null;
    const totals = { mac: 0, win: 0, android: 0 };
    const releases = rel.map(x => {
      const by = { mac: 0, win: 0, android: 0 };
      for (const a of x.assets ?? []) { const k = kind(a.name); if (k) { by[k] += a.download_count; totals[k] += a.download_count; } }
      return { tag: x.tag_name, at: x.published_at, ...by };
    }).filter(x => x.mac + x.win + x.android > 0);
    return { totals, releases };
  });
}

async function ranks() {
  return cached("ranks-v1", 600, async () => {
    const r = await fetch(`https://raw.githubusercontent.com/${REPO}/aso-ranks/ranks.csv`);
    if (!r.ok) return { rows: [] };
    const lines = (await r.text()).trim().split("\n").slice(1).map(l => l.split(","));
    return { rows: lines.map(([date, country, keyword, rank]) => ({ date, country, keyword, rank: rank === "" || rank === "error" ? null : Number(rank) })) };
  });
}

// MARK: overview: everything the first screen needs, in one call

async function overview(env, days) {
  const [rep, k, ppl, dl, s] = await Promise.all([
    report(env, days), keys(env).catch(() => null), people(env).catch(() => null), downloads().catch(() => null), sales(env, days).catch(() => null)]);
  return { report: rep, keys: k && { installs: k.installs, versions: k.versions, total: k.rows.length, active: k.rows.filter(r => r.active).length, revoked: k.revokedCount },
    people: ppl && { pending: ppl.beta.filter(r => r.status === "pending").length, approved: ppl.beta.filter(r => r.status === "approved").length, waitlist: ppl.waitlist.length, betaCap: ppl.betaCap },
    downloads: dl, sales: s, steps: STEP_NAMES };
}
export const _test = { overview, report, keys, people, sales };
