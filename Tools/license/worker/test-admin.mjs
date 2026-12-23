// node --experimental-sqlite test-admin.mjs [fixtures-dir]: the dashboard's data (admin.js) over a seeded store, plus the
// page itself (admin-ui.js matches admin/admin.html; its script parses). With a directory, writes the API answers there.
import { DatabaseSync } from "node:sqlite";
import assert from "node:assert/strict";
import { readFileSync, writeFileSync, mkdirSync } from "node:fs";
import { Stats, collect, recordSale } from "./src/stats.js";
import { _test, admin, pageFor, deleteKey, markKey, inUse } from "./src/admin.js";
import { ADMIN_HTML } from "./src/admin-ui.js";
import { keyHash } from "./src/seen.js";

assert.equal(ADMIN_HTML, readFileSync(new URL("./admin/admin.html", import.meta.url), "utf8"), "run node build-admin.mjs");
new Function(ADMIN_HTML.split("<script>")[1].split("</script>")[0]);   // parses

const db = new DatabaseSync(":memory:");
const sql = { exec: (q, ...a) => { if (q.trim().split(/;\s*/).filter(Boolean).length > 1) { db.exec(q); return []; } const p = db.prepare(q); return /^\s*select/i.test(q) ? p.all(...a) : (p.run(...a), []); } };
const obj = new Stats({ storage: { sql } }, {});
const kv = () => { const m = new Map(), meta = new Map(); return { m, get: async (k, t) => { const v = m.get(k) ?? null; return t === "json" && v ? JSON.parse(v) : v; },
  put: async (k, v, o) => { m.set(k, v); if (o?.metadata) meta.set(k, o.metadata); }, delete: async (k) => { m.delete(k); meta.delete(k); },
  list: async ({ prefix = "" } = {}) => ({ keys: [...m.keys()].filter(k => k.startsWith(prefix)).map(name => ({ name, metadata: meta.get(name) })), list_complete: true }) }; };
const env = { SITE_ORIGIN: "https://triage.fyi", BETA: kv(), BETA_CAP: "500", STATS: { idFromName: () => 1, get: () => ({ fetch: (u, o) => obj.fetch(new Request(u, o)) }) } };
globalThis.caches = { default: { match: async () => null, put: async () => {} } };
const realFetch = globalThis.fetch;
globalThis.fetch = async (u, o) => {
  if (String(u).startsWith("https://api.github.com")) return Response.json([{ tag_name: "v1.1.5", published_at: "2026-12-20T00:00:00Z", assets: [{ name: "Triage-1.1.5.dmg", download_count: 41 }, { name: "Triage-Setup-1.1.5.exe", download_count: 17 }, { name: "Triage-1.1.5.apk", download_count: 6 }] }]);
  if (String(u).startsWith("https://raw.githubusercontent.com")) return new Response("date,country,keyword,rank\n2026-12-20,us,cpu monitor,160\n2026-12-21,us,cpu monitor,144\n2026-12-21,us,remote desktop,\n");
  return realFetch(u, o);
};

// a month of visits
const UA = { mac: "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 Version/18.1 Safari/605.1.15", win: "Mozilla/5.0 (Windows NT 10.0; Win64; x64) Chrome/131.0 Safari/537.36", ios: "Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) Version/18.1 Mobile/15E148 Safari/604.1", bot: "Googlebot/2.1" };
const post = (b, ua = UA.mac, country = "US") => { const r = new Request("https://triage.fyi/api/stats", { method: "POST", headers: { origin: "https://triage.fyi", "user-agent": ua }, body: JSON.stringify(b) }); Object.defineProperty(r, "cf", { value: { country } }); return collect(r, env); };
const realNow = Date.now;
let rnd = 7; const R = () => (rnd = (rnd * 16807) % 2147483647) / 2147483647;
for (let d = 29; d >= 0; d--) {
  Date.now = () => realNow() - d * 86400000 - 3 * 3600000;
  const n = 20 + Math.floor(R() * 30) + (30 - d);
  for (let i = 0; i < n; i++) {
    const src = R() < .35 ? "news.ycombinator.com" : R() < .5 ? "x.com" : R() < .6 ? "google.com" : null, ua = R() < .55 ? UA.mac : R() < .7 ? UA.win : UA.ios;
    const w = ua === UA.ios ? "m" : "d", e = [{ t: "v" }, { t: "s", s: "visit" }];
    if (R() < .55) e.push({ t: "s", s: "pricing" });
    if (R() < .3) { e.push({ t: "s", s: "download" }, { t: "s", s: "dl-" + (ua === UA.win ? "win" : ua === UA.ios ? "ios" : "mac") }); e.push({ t: "c", x: .45 + R() * .1, y: .02 + R() * .02, l: "Download free" }); }
    if (R() < .12) { e.push({ t: "s", s: "buy" }); if (R() < .6) e.push({ t: "s", s: "checkout" }); }
    for (let c = 0; c < 3; c++) e.push({ t: "c", x: R(), y: R(), l: R() < .5 ? "Know when it's struggling" : "" });
    await post({ p: "/", w, r: src, u: R() < .05 ? "launch-tweet" : undefined, e }, ua, R() < .7 ? "US" : R() < .5 ? "GB" : R() < .5 ? "DE" : "MX");
  }
  if (R() < .5) { await recordSale(env, { id: "paddle:t" + d, at: new Date(Date.now()).toISOString(), source: "Paddle", plan: "pro", cents: 500, currency: "USD", country: "US" }); await post({ p: "/buy/", w: "d", e: [{ t: "s", s: "paid" }] }); }
}
Date.now = realNow;
await post({ p: "/", w: "d", e: [{ t: "v" }, { t: "s", s: "visit" }] }, UA.bot);   // bots don't count
await recordSale(env, { id: "appstore:1", at: new Date().toISOString(), source: "App Store", plan: "appstore", cents: 499, currency: "USD", country: "MX" });

// keys, beta, waitlist
const keys = ["TRIAGE-AAAA-BBBB-CCCC-DDDD", "TRIAGE-EEEE-FFFF-GGGG-HHHH", "TRIAGE-IIII-JJJJ-KKKK-LLLL"];
const today = new Date().toISOString().slice(0, 10);
await env.BETA.put(`seen:${await keyHash(keys[0])}`, JSON.stringify({ first: "2026-12-10", last: today, installs: { a1: { p: "mac", v: "1.1.5", first: "2026-12-10", last: today }, a2: { p: "iphone", v: "1.1.5", first: "2026-12-11", last: today } } }));
await env.BETA.put(`seen:${await keyHash(keys[1])}`, JSON.stringify({ first: "2026-12-12", last: "2026-12-15", installs: { b1: { p: "windows", v: "1.1.3", first: "2026-12-12", last: "2026-12-15" } } }));
await env.BETA.put(`revoked:${await keyHash(keys[1])}`, "{}");
const app = { email: "beta@example.com", computer: "mac", phone: "iphone", at: "2026-12-12T10:00:00Z", status: "approved", approvedAt: "2026-12-12T11:00:00Z", key: keys[0] };
await env.BETA.put("app:x1", JSON.stringify(app), { metadata: app });
const app2 = { email: "wait@example.com", computer: "windows", phone: "android", at: new Date().toISOString(), status: "pending" };
await env.BETA.put("app:x2", JSON.stringify(app2), { metadata: app2 });
await env.BETA.put("gift:abc", JSON.stringify({ id: "abc", at: "2026-12-14T00:00:00Z", by: "owner", note: "Press", keys: [{ n: 1, key: keys[2] }] }));
const wl = { email: "list@example.com", at: "2026-12-05T00:00:00Z", confirmed: true, sentAt: "2026-12-11T00:00:00Z" };
await env.BETA.put("wl:1", JSON.stringify(wl), { metadata: wl });

const rep = await _test.report(env, 30);
assert.ok(rep.steps.visit > 600, "visits counted");
assert.ok(rep.sources.find(s => s.key === "news.ycombinator.com"), "referrers");
assert.ok(rep.sources.find(s => s.key === "campaign: launch-tweet"), "campaigns");
assert.ok(rep.countries.find(s => s.key === "GB") && rep.os.find(s => s.key === "Windows") && rep.browsers.find(s => s.key === "Safari"), "country, os, browser");
assert.ok(rep.sales.length >= 10 && rep.salesDaily.length > 0, "sales");
assert.ok(rep.daily.length >= 25 && rep.hours.length > 0, "days and hours");
const k = await _test.keys(env);
assert.equal(k.rows.length, 2); assert.equal(k.rows.find(r => r.kind === "Beta").who, "beta@example.com");
assert.equal(k.rows.find(r => r.revoked).platforms[0], "windows"); assert.equal(k.unused.length, 1); assert.equal(k.installs.mac, 1);
const ppl = await _test.people(env);
assert.equal(ppl.beta.length, 2); assert.equal(ppl.waitlist[0].confirmed, true); assert.equal(ppl.gifts[0].keys.length, 1);
assert.equal(typeof ppl.gifts[0].keys[0].used, "boolean"); assert.equal(ppl.gifts[0].keys[0].revoked, false);
const ov = await _test.overview(env, 30);
assert.ok(ov.sales.orders.length > 0 && ov.downloads.totals.mac === 41 && ov.people.pending === 1);

// the page: /admin/ is the page (no redirect loop), /admin goes there once
const pg = pageFor(new URL("https://triage.fyi/admin/"), { email: "owner@example.com" });
assert.equal(pg.status, 200); assert.match(await pg.text(), /owner@example\.com/);
const bare = pageFor(new URL("https://triage.fyi/admin"), {});
assert.equal(bare.status, 302); assert.equal(bare.headers.get("location"), "https://triage.fyi/admin/");
assert.equal(pageFor(new URL("https://triage.fyi/admin/anything"), {}).status, 200);

// no Access, no dashboard
const deny = await admin(new Request("https://triage.fyi/admin/"), { ...env, ACCESS_TEAM_DOMAIN: "x.cloudflareaccess.com", ACCESS_AUD: "aud" }, new URL("https://triage.fyi/admin/"));
assert.equal(deny.status, 403);

// Google searches: setup, sign-in, reports, saved copies, and what goes wrong
{
  const g = await import("./src/google.js"), genv = { BETA: kv() }, f0 = globalThis.fetch, rq = (u, c) => new Request(u, c ? { headers: { cookie: c } } : {});
  let mode = "ok", calls = 0;
  const row = (k, c, i, p) => ({ keys: k, clicks: c, impressions: i, ctr: 0, position: p });
  globalThis.fetch = async (u, o) => {
    u = String(u); calls++;
    if (u.endsWith("/token")) { if (mode === "dead") return Response.json({ error: "invalid_grant" }, { status: 400 }); return Response.json({ access_token: "at", refresh_token: "rt", scope: mode === "noscope" ? "x" : "https://www.googleapis.com/auth/webmasters.readonly" }); }
    if (u.endsWith("/revoke")) return new Response("{}");
    if (u.endsWith("/sites")) return mode === "noapi" ? new Response("{}", { status: 403 }) : Response.json({ siteEntry: [{ siteUrl: "sc-domain:other.com", permissionLevel: "siteOwner" }, ...(mode === "nosite" ? [] : [{ siteUrl: "sc-domain:triage.fyi", permissionLevel: "siteOwner" }])] });
    assert.ok(u.includes("/sites/sc-domain%3Atriage.fyi/searchAnalytics/query"), u); assert.equal(o.headers.authorization, "Bearer at");
    if (mode === "down") return new Response("", { status: 500 });
    const q = JSON.parse(o.body), d = q.dimensions?.[0], now = q.endDate === g.period(30).end;
    if (!d) return Response.json({ rows: [row(undefined, now ? 60 : 40, now ? 2100 : 1500, now ? 9.1 : 11.4)] });
    if (d === "date") return Response.json({ rows: [row([q.startDate], 3, 40, 9), row([q.endDate], 5, 90, 8)] });
    if (d === "page") return Response.json({ rows: [row(["https://triage.fyi/"], 30, 900, 5), row(["https://triage.fyi/#faq"], 2, 100, 1), row(["https://triage.fyi/vs/istat-menus"], 9, 400, 8)] });
    return Response.json({ rows: now ? [row(["mac activity monitor app"], 21, 640, 6.2), row(["istat menus alternative"], 14, 510, 9.4), row(["<img src=x onerror=alert(1)>"], 1, 30, 12), row(["control mac from iphone"], 6, 420, 14.8)] : [row(["istat menus alternative"], 6, 300, 12.1)] });
  };
  assert.equal((await g.searches(genv, 30)).connected, false);
  assert.match(await g.saveClient(genv, { client_id: "x", client_secret: "GOCSPX-abcdefghij" }), /client ID/);
  assert.match(await g.saveClient(genv, { client_id: "1-a.apps.googleusercontent.com" }), /secret/);
  assert.equal(await g.saveClient(genv, { client_id: "1-a.apps.googleusercontent.com", client_secret: "GOCSPX-abcdefghij" }), null);
  assert.ok(!JSON.stringify(await g.searches(genv, 30)).includes("GOCSPX"), "secret stays on the Worker");
  const go = async () => { const r = await g.connect(genv), to = new URL(r.headers.get("location")); assert.equal(to.host, "accounts.google.com"); assert.equal(to.searchParams.get("scope"), "https://www.googleapis.com/auth/webmasters.readonly"); assert.match(r.headers.get("set-cookie"), /HttpOnly; Secure; SameSite=Lax/); return to.searchParams.get("state"); };
  const ret = async (st, ck, q = "&code=c") => { const u = `https://triage.fyi/admin/google?state=${st}${q}`; return (await g.callback(rq(u, ck), genv, new URL(u))).headers.get("location").split("?")[1]; };
  let st = await go();
  assert.equal(await ret(st, null), "expired"); assert.equal(await ret("f".repeat(32), "gstate=" + st), "expired"); assert.equal(await ret(st, "gstate=" + st, "&error=access_denied"), "declined");
  for (const [m, want] of [["dead", "failed"], ["noscope", "noscope"], ["noapi", "noapi"], ["nosite", "nosite"]]) { mode = m; assert.equal(await ret(st, "a=b; gstate=" + st), want); }
  mode = "ok"; assert.equal(await ret(st, "gstate=" + st), "connected");
  const s = await g.searches(genv, 30);
  assert.equal(s.now.clicks, 60); assert.equal(s.words[1].was, 12.1); assert.equal(s.words[0].was, null); assert.equal(s.pages.length, 2);
  assert.deepEqual(s.pages[0], { path: "/", clicks: 32, shown: 1000, pos: 4.6 }); assert.equal(s.pages[1].path, "/vs/istat-menus/"); assert.ok(!JSON.stringify(s).includes('"rt"'));
  const n = calls; await g.searches(genv, 30); assert.equal(calls, n, "kept for 6 hours");
  const key = "gsc:r:sc-domain:triage.fyi:30", o = JSON.parse(await genv.BETA.get(key)); o.at -= 7 * 3600000; await genv.BETA.put(key, JSON.stringify(o));
  mode = "down"; let x = await g.searches(genv, 30); assert.equal(x.problem, "down"); assert.equal(x.now.clicks, 60);
  mode = "dead"; x = await g.searches(genv, 30); assert.equal(x.problem, "reconnect"); assert.equal(x.now.clicks, 60);
  assert.equal(g.period(1).start < g.period(1).end, true);
  if (process.argv[2]) { mkdirSync(process.argv[2], { recursive: true }); writeFileSync(process.argv[2] + "/searches.json", JSON.stringify(s)); writeFileSync(process.argv[2] + "/searches-setup.json", JSON.stringify(g.publicCfg({}))); }
  mode = "ok"; await g.disconnect(genv); assert.equal((await g.searches(genv, 30)).connected, false); assert.equal((await genv.BETA.list({ prefix: "gsc:r:" })).keys.length, 0);
  const d1 = await admin(new Request("https://triage.fyi/admin/google/connect"), { ...env, ACCESS_TEAM_DOMAIN: "x.cloudflareaccess.com", ACCESS_AUD: "aud" }, new URL("https://triage.fyi/admin/google/connect")); assert.equal(d1.status, 403);
  globalThis.fetch = f0;
}

const out = process.argv[2];
if (out) {
  mkdirSync(out, { recursive: true });
  const hm = await (await env.STATS.get().fetch("https://stats/heatmap?days=30&path=/&w=d")).json();
  for (const d of [1, 7, 30, 90, 365]) {
    writeFileSync(`${out}/overview-${d}.json`, JSON.stringify(await _test.overview(env, d)));
    writeFileSync(`${out}/traffic-${d}.json`, JSON.stringify(await _test.report(env, d)));
    writeFileSync(`${out}/sales-${d}.json`, JSON.stringify(await _test.sales(env, d)));
  }
  writeFileSync(`${out}/heatmap.json`, JSON.stringify(hm));
  writeFileSync(`${out}/keys.json`, JSON.stringify(k));
  writeFileSync(`${out}/people.json`, JSON.stringify(ppl));
  writeFileSync(`${out}/downloads.json`, JSON.stringify({ downloads: ov.downloads, ranks: { rows: [{ date: "2026-12-20", country: "us", keyword: "cpu monitor", rank: 160 }, { date: "2026-12-21", country: "us", keyword: "cpu monitor", rank: 144 }, { date: "2026-12-21", country: "us", keyword: "remote desktop", rank: null }] } }));
  writeFileSync(`${out}/admin.html`, ADMIN_HTML.replace("__EMAIL__", "owner@example.com"));
}
// status set by hand
{
  const g = await keyHash(keys[2]), b = await keyHash(keys[0]);
  const gift = async () => (await _test.people(env)).gifts.flatMap(x => x.keys).find(x => x.hash === g);
  assert.equal((await gift()).used, false);
  await markKey(env, g, true); assert.deepEqual([(await gift()).used, (await gift()).marked], [true, true]);
  assert.equal((await _test.keys(env)).unused.find(x => x.hash === g).used, true, "same on Keys");
  await markKey(env, g, false); assert.deepEqual([(await gift()).used, (await gift()).marked], [false, false], "back to what the check-ins say: no note kept");
  await markKey(env, b, false); assert.equal((await _test.keys(env)).rows.find(x => x.hash === b).used, false, "a checked-in key can be set to not used");
  assert.equal(inUse({ used: false, at: "2026-12-20" }, "2026-12-21"), true, "a later check-in wins");
  await markKey(env, b, true); assert.equal((await env.BETA.get(`mark:${b}`)), null);
  assert.equal((await markKey(env, "x", true)).status, 400);
}
// delete: off, out of every list, and it stays out when a computer still holding it checks in
{
  const { seen } = await import("./src/seen.js");
  const h = await keyHash(keys[2]), bought = "e".repeat(64);
  assert.equal((await deleteKey(env, "nope")).status, 400);
  await env.BETA.put(`seen:${bought}`, JSON.stringify({ first: today, last: today, installs: { c1: { p: "mac", v: "1", first: today, last: today } } }));
  assert.equal((await deleteKey(env, bought)).status, 409, "a bought key has to be revoked first");
  assert.ok(await env.BETA.get(`seen:${bought}`));
  await env.BETA.put("gift:two", JSON.stringify({ id: "two", at: "2026-12-15T00:00:00Z", by: "o", note: "Family", keys: [{ n: 2, key: "TRIAGE-AAAA-2" }, { n: 3, key: "TRIAGE-AAAA-3" }] }));
  assert.equal((await deleteKey(env, await keyHash("TRIAGE-AAAA-2"))).ok, true);
  assert.deepEqual(JSON.parse(await env.BETA.get("gift:two")).keys.map(x => x.n), [3], "the rest of the batch stays");
  assert.equal((await deleteKey(env, h)).ok, true);
  assert.equal(await env.BETA.get("gift:abc"), null, "an empty batch goes too");
  const r = await (await seen(new Request("https://triage.fyi/api/license/seen", { method: "POST", body: JSON.stringify({ k: h, i: "install-0001", p: "mac", v: "1.1.13" }) }), env)).json();
  assert.equal(r.revoked, true, "the app is told"); assert.equal(await env.BETA.get(`seen:${h}`), null);
  const beta = await keyHash(keys[0]); assert.equal((await deleteKey(env, beta)).ok, true);
  const k2 = await _test.keys(env), p2 = await _test.people(env);
  assert.ok(![...k2.rows, ...k2.unused].some(x => x.hash === h || x.hash === beta), "not on Keys");
  assert.ok(!p2.gifts.flatMap(b => b.keys).some(x => x.hash === h), "not on Gift keys");
}
console.log("admin ok: traffic, sources, countries, devices, sales, keys, beta, waitlist, gifts, downloads, ranks, Google searches, Access gate");
