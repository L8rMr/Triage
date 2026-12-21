// node test-stats.mjs: the site-stats Durable Object and tracker tab, with node:sqlite standing in for DO SQLite
import { DatabaseSync } from "node:sqlite";
import assert from "node:assert/strict";
import { Stats, clean, collect, statsTab } from "./src/stats.js";

const db = new DatabaseSync(":memory:");
const sql = { exec: (q, ...a) => { const st = q.trim().split(/;\s*/).filter(Boolean);
  if (st.length > 1) { db.exec(q); return []; } const p = db.prepare(q); return /^\s*select/i.test(q) ? p.all(...a) : (p.run(...a), []); } };
const obj = new Stats({ storage: { sql } }, {});
const env = { SITE_ORIGIN: "https://triage.fyi", STATS: { idFromName: () => 1, get: () => ({ fetch: (u, o) => obj.fetch(new Request(u, o)) }) } };

assert.equal(clean({ p: "/x", w: "z", e: [{ t: "v" }] }), null);
assert.equal(clean({ p: "https://evil/", w: "d", e: [{ t: "v" }] }), null);
const c = clean({ p: "/", w: "d", e: [{ t: "v" }, { t: "s", s: "paid" }, { t: "s", s: "hack" }, { t: "c", x: 0.5, y: 0.25, l: "Buy <b>Pro</b>" }] });
assert.equal(c.e.length, 3); assert.equal(c.e[2].gx, 50); assert.equal(c.e[2].gy, 250); assert.equal(c.e[2].l, "Buy bPro/b");

const post = (body, origin = "https://triage.fyi") => collect(new Request("https://triage.fyi/api/stats", { method: "POST", headers: { origin }, body: JSON.stringify(body) }), env);
assert.equal((await post({ p: "/", w: "d", e: [{ t: "v" }, { t: "s", s: "visit" }, { t: "s", s: "pricing" }, { t: "c", x: .5, y: .1, l: "Download free" }] })).status, 204);
await post({ p: "/", w: "d", e: [{ t: "v" }, { t: "s", s: "visit" }, { t: "c", x: .5, y: .1, l: "Download free" }] });
await post({ p: "/buy/", w: "m", e: [{ t: "v" }, { t: "s", s: "buy" }, { t: "s", s: "checkout" }, { t: "s", s: "paid" }, { t: "s", s: "dl-mac" }] });
assert.equal((await post({ p: "/", w: "d", e: [{ t: "v" }] }, "https://evil.example")).status, 403);

const r = obj.report(7, "/", "d");
const s = Object.fromEntries(r.steps.map(x => [x.step, x.n]));
assert.deepEqual([s.visit, s.pricing, s.buy, s.paid, s["dl-mac"]], [2, 1, 1, 1, 1]);
assert.deepEqual(r.dots.map(d => ({ ...d })), [{ gx: 50, gy: 100, n: 2 }]);
assert.equal(r.pages.find(p => p.path === "/").n, 2);

const page = (t, b) => `<h1>${t}</h1>${b}`, html = (b, st = 200) => new Response(b, { status: st });
const tab = await (await statsTab(env, new URL("https://triage.fyi/api/beta/admin/stats?days=7"), page, html)).text();
assert.match(tab, /Path to checkout/); assert.match(tab, /Download free/); assert.match(tab, /Mac <b>1<\/b>/);
console.log("site stats ok: cleaning, origin check, counting, funnel, heat map, tracker tab");
