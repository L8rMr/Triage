// node test.mjs — the Worker end to end with a throwaway key pair, Paddle's signature scheme and fake email/Apple.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import worker, { paddleSignatureOK, jwsPayload } from "./src/index.js";
import { validEmail, allowedOrigin, csvCell, confirmText } from "./src/waitlist.js";
import { trust, APPLE_ROOT_G3 } from "./src/appstore.js";
import { generate, importPublic, verify } from "./src/license.js";

const { privateKey, publicKey } = await generate();
const secret = "pdl_ntfset_test";
const sent = [];
const realFetch = globalThis.fetch;
globalThis.fetch = async (url, init = {}) => {
  url = String(url);
  if (url.includes("/customers/ctm_1")) return Response.json({ data: { email: "Buyer@Example.com" } });
  if (url.includes("resend.com")) { sent.push(JSON.parse(init.body)); return Response.json({ id: "e1" }); }
  if (url.includes("/inApps/v1/transactions/2000")) {
    const enc = (o) => Buffer.from(JSON.stringify(o)).toString("base64url");
    return Response.json({ signedTransactionInfo: `${enc({ alg: "ES256" })}.${enc({ transactionId: "2000", originalTransactionId: "1999", bundleId: "com.alenlvovich.triage.ios", productId: "com.alenlvovich.triage.pro", purchaseDate: Date.UTC(2026, 11, 1) })}.sig` });
  }
  return new Response("not found", { status: 404 });
};

const env = { LICENSE_PRIVATE_KEY: privateKey, PADDLE_WEBHOOK_SECRET: secret, PADDLE_API_KEY: "k", EMAIL_API_KEY: "re_x", PADDLE_PRICE_FAMILY: "pri_family",
  APP_BUNDLE_ID: "com.alenlvovich.triage.ios", APP_PRO_PRODUCT: "com.alenlvovich.triage.pro" };

async function signed(body, ts = Math.floor(Date.now() / 1000)) {
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const mac = Buffer.from(await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(`${ts}:${body}`))).toString("hex");
  return `ts=${ts};h1=${mac}`;
}

const event = JSON.stringify({ event_type: "transaction.completed", occurred_at: "2026-12-05T10:00:00Z",
  data: { id: "txn_1", customer_id: "ctm_1", billed_at: "2026-12-05T10:00:00Z", items: [{ price: { id: "pri_pro" }, quantity: 1 }] } });

// bad signature
let r = await worker.fetch(new Request("https://x/api/license/paddle", { method: "POST", body: event, headers: { "Paddle-Signature": "ts=1;h1=00" } }), env);
assert.equal(r.status, 401);
assert.equal(await paddleSignatureOK(await signed(event, 1000), event, secret), false, "old timestamp refused");
assert.equal(await paddleSignatureOK(await signed(event, "x"), event, secret), false, "non-numeric timestamp refused");

// good one
r = await worker.fetch(new Request("https://x/api/license/paddle", { method: "POST", body: event, headers: { "Paddle-Signature": await signed(event) } }), env);
assert.equal(r.status, 200, await r.clone().text());
assert.equal(sent.length, 1);
assert.deepEqual(sent[0].to, ["Buyer@Example.com"]);
const key = sent[0].text.match(/TRIAGE-[A-Z2-7-]+/)[0];
const d = await verify(await importPublic(publicKey), key);
assert.equal(d.plan, "pro"); assert.equal(d.computers, 3); assert.equal(d.issued, "2026-12-05"); assert.equal(d.updatesUntil, "2027-12-05");
console.log("paddle → email ok:", key.slice(0, 24) + "…", JSON.stringify(d));

// the same webhook again mints the very same key
await worker.fetch(new Request("https://x/api/license/paddle", { method: "POST", body: event, headers: { "Paddle-Signature": await signed(event) } }), env);
assert.equal(sent[1].text.match(/TRIAGE-[A-Z2-7-]+/)[0], key);

// family
const fam = event.replace("pri_pro", "pri_family").replace("txn_1", "txn_2");
await worker.fetch(new Request("https://x/api/license/paddle", { method: "POST", body: fam, headers: { "Paddle-Signature": await signed(fam) } }), env);
const fd = await verify(await importPublic(publicKey), sent[2].text.match(/TRIAGE-[A-Z2-7-]+/)[0]);
assert.equal(fd.plan, "family"); assert.equal(fd.people, 5); assert.equal(fd.computers, 10);
console.log("family ok:", JSON.stringify(fd));

// App Store exchange: only Apple-signed transactions; sandbox never mints a real key
const fx = JSON.parse(readFileSync(new URL("./test/appstore-fixtures.json", import.meta.url)));
trust.root = fx.root;                       // the fixtures' stand-in for Apple Root CA - G3
const ask = (jws, e = env) => worker.fetch(new Request("https://x/api/license/appstore", { method: "POST", body: JSON.stringify({ jws }) }), e);
r = await ask(fx.production);
let a = await r.json();
assert.equal(r.status, 200, JSON.stringify(a));
const ad = await verify(await importPublic(publicKey), a.key);
assert.equal(ad.plan, "appstore"); assert.equal(ad.issued, "2025-12-01");
console.log("app store ok:", JSON.stringify(ad));
// a forged transaction: right fields, no Apple signature
const forged = `${fx.production.split(".")[0]}.${Buffer.from(JSON.stringify({ ...jwsPayload(fx.production), originalTransactionId: "42" })).toString("base64url")}.${fx.production.split(".")[2]}`;
assert.equal((await ask(forged)).status, 400, "forged payload refused");
assert.equal((await ask(`x.${Buffer.from(JSON.stringify({ transactionId: "20001" })).toString("base64url")}.y`)).status, 400, "bare transaction id refused");
assert.equal((await ask(fx.rogue)).status, 400, "a developer cert chaining to the root refused");
// sandbox: off by default; on a staging Worker, a 14-day test key
r = await ask(fx.sandbox);
assert.equal(r.status, 403, "sandbox mints nothing by default");
r = await ask(fx.sandbox, { ...env, APPSTORE_ALLOW_SANDBOX: "true" });
a = await r.json();
const sd = await verify(await importPublic(publicKey), a.key);
assert.equal(sd.plan, "test"); assert.equal(sd.updatesUntil, "2025-12-15");
console.log("sandbox → test key:", JSON.stringify(sd));
trust.root = APPLE_ROOT_G3;
assert.equal((await ask(fx.production)).status, 400, "the real pinned root rejects the test chain");

// Paddle: a malformed timestamp doesn't skip the age check; an odd plan name still mints and emails
const fakeTs = async (ts) => {
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const mac = Buffer.from(await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(`${ts}:${event}`))).toString("hex");
  return `ts=${ts};h1=${mac}`;
};
assert.equal(await paddleSignatureOK(await fakeTs("x"), event, secret), false, "ts=x refused");
const odd = event.replace('{ "id": "pri_pro" }', "").replace('"price":{"id":"pri_pro"}', '"price":{"id":"pri_x","custom_data":{"plan":"Weird"}}').replace("txn_1", "txn_3");
const before = sent.length;
r = await worker.fetch(new Request("https://x/api/license/paddle", { method: "POST", body: odd, headers: { "Paddle-Signature": await signed(odd) } }), env);
assert.equal(r.status, 200, "an unknown plan name still mints");
assert.equal(sent.length, before + 1);

// Waitlist: CORS to the site only, honeypot, per-IP limit, idempotent, one confirmation email, CSV export behind a token
class FakeKV {
  m = new Map();
  async get(k) { const e = this.m.get(k); return e && (!e.exp || e.exp > Date.now()) ? e.value : null; }
  async put(k, value, o = {}) { this.m.set(k, { value, metadata: o.metadata, exp: o.expirationTtl ? Date.now() + o.expirationTtl * 1000 : 0 }); }
  async list({ cursor } = {}) {
    const all = [...this.m.keys()].sort(), from = Number(cursor ?? 0), keys = all.slice(from, from + 2);   // tiny pages, to walk the cursor
    return { keys: keys.map(name => ({ name, metadata: this.m.get(name).metadata })), list_complete: from + 2 >= all.length, cursor: String(from + 2) };
  }
}
const SITE = "https://triage.alenlvovich.com";
const wenv = { WAITLIST: new FakeKV(), WAITLIST_EXPORT_TOKEN: "tok_123", RESEND_API_KEY: "re_w", WAITLIST_FROM: "Triage <hi@alenlvovich.com>" };
const join = (body, { origin = SITE, ip = "1.1.1.1", path = "/waitlist", e = wenv } = {}) => worker.fetch(new Request(`https://triage-license.x.workers.dev${path}`,
  { method: "POST", body: typeof body === "string" ? body : JSON.stringify(body), headers: { "content-type": "application/json", "CF-Connecting-IP": ip, ...(origin ? { Origin: origin } : {}) } }), e);

assert.ok(validEmail("a.b+c@example.co.uk")); assert.ok(!validEmail("nope")); assert.ok(!validEmail("a@b")); assert.ok(!validEmail("a b@c.com"));
assert.ok(!validEmail("a@1.2.3.4")); assert.ok(!validEmail("<x>@y.com")); assert.ok(!validEmail(42)); assert.ok(!validEmail("a..b@c.com"));
assert.equal(allowedOrigin(SITE), SITE); assert.equal(allowedOrigin("http://localhost:8788"), "http://localhost:8788");
assert.equal(allowedOrigin("https://evil.example"), null); assert.equal(allowedOrigin("https://triage.alenlvovich.com.evil.example"), null);
assert.equal(csvCell('=HYPERLINK("x")'), `"'=HYPERLINK(""x"")"`); assert.equal(csvCell("a,b"), '"a,b"');

// preflight
r = await worker.fetch(new Request("https://x/waitlist", { method: "OPTIONS", headers: { Origin: SITE, "Access-Control-Request-Method": "POST" } }), wenv);
assert.equal(r.status, 204); assert.equal(r.headers.get("Access-Control-Allow-Origin"), SITE);
assert.match(r.headers.get("Access-Control-Allow-Methods"), /POST/);
r = await worker.fetch(new Request("https://x/waitlist", { method: "OPTIONS", headers: { Origin: "https://evil.example" } }), wenv);
assert.equal(r.status, 403); assert.equal(r.headers.get("Access-Control-Allow-Origin"), null);

// join, once
let mails = sent.length;
r = await join({ email: "  Fan@Example.com ", source: "hero" });
assert.equal(r.status, 200); assert.deepEqual(await r.json(), { ok: true });
assert.equal(r.headers.get("Access-Control-Allow-Origin"), SITE);
const stored = JSON.parse(await wenv.WAITLIST.get("fan@example.com"));
assert.equal(stored.email, "Fan@Example.com"); assert.equal(stored.source, "hero"); assert.ok(Date.parse(stored.at));
assert.equal(sent.length, mails + 1); assert.deepEqual(sent.at(-1).to, ["Fan@Example.com"]);
assert.equal(sent.at(-1).text, confirmText); assert.equal(sent.at(-1).from, "Triage <hi@alenlvovich.com>");
// again (any case): still ok, same entry, no second email
r = await join({ email: "FAN@example.com" }, { ip: "2.2.2.2" });
assert.equal(r.status, 200); assert.equal(sent.length, mails + 1);
assert.equal(JSON.parse(await wenv.WAITLIST.get("fan@example.com")).at, stored.at);
// also works under the custom-domain route
r = await join({ email: "route@example.com" }, { path: "/api/license/waitlist", ip: "3.3.3.3" });
assert.equal(r.status, 200); assert.ok(await wenv.WAITLIST.get("route@example.com"));

// bad input, other sites, bots
assert.equal((await join({ email: "not-an-email" }, { ip: "4.4.4.4" })).status, 400);
assert.equal((await join("{nope", { ip: "4.4.4.4" })).status, 400);
assert.equal((await join({ email: "x@example.com" }, { origin: "https://evil.example", ip: "4.4.4.4" })).status, 403);
r = await join({ email: "bot@example.com", website: "http://spam" }, { ip: "5.5.5.5" });
assert.equal(r.status, 200); assert.equal(await wenv.WAITLIST.get("bot@example.com"), null, "honeypot keeps nothing");
assert.equal((await worker.fetch(new Request("https://x/waitlist"), wenv)).status, 405);
assert.equal((await join({ email: "a@example.com" }, { e: { ...wenv, WAITLIST: undefined } })).status, 503);
// no Resend key: stored, no email
mails = sent.length;
assert.equal((await join({ email: "quiet@example.com" }, { ip: "6.6.6.6", e: { ...wenv, RESEND_API_KEY: "" } })).status, 200);
assert.equal(sent.length, mails); assert.ok(await wenv.WAITLIST.get("quiet@example.com"));
// the email is sent after answering when there's a ctx
const later = [];
await worker.fetch(new Request("https://x/waitlist", { method: "POST", body: JSON.stringify({ email: "ctx@example.com" }), headers: { Origin: SITE, "CF-Connecting-IP": "7.7.7.7" } }), wenv, { waitUntil: p => later.push(p) });
assert.equal(later.length, 1); await Promise.all(later);

// rate limit: 5 a minute per IP (KV fallback), then 429; another IP is fine
for (let i = 0; i < 5; i++) assert.equal((await join({ email: `burst${i}@example.com` }, { ip: "9.9.9.9" })).status, 200);
r = await join({ email: "burst5@example.com" }, { ip: "9.9.9.9" });
assert.equal(r.status, 429); assert.equal(r.headers.get("Retry-After"), "60");
assert.equal((await join({ email: "burst5@example.com" }, { ip: "9.9.9.8" })).status, 200);
// …or the Workers rate-limit binding when bound
r = await join({ email: "lim@example.com" }, { ip: "8.8.8.8", e: { ...wenv, WAITLIST_LIMITER: { limit: async ({ key }) => ({ success: key !== "8.8.8.8" }) } } });
assert.equal(r.status, 429);

// export
const exp = (auth, e = wenv) => worker.fetch(new Request("https://x/waitlist/export", { headers: auth ? { Authorization: auth } : {} }), e);
assert.equal((await exp()).status, 401);
assert.equal((await exp("Bearer wrong")).status, 401);
assert.equal((await exp("Bearer tok_123", { ...wenv, WAITLIST_EXPORT_TOKEN: undefined })).status, 401, "no token set: closed");
r = await exp("Bearer tok_123");
assert.equal(r.status, 200); assert.match(r.headers.get("content-type"), /text\/csv/);
const csv = await r.text(), lines = csv.trim().split("\r\n");
assert.equal(lines[0], "email,at,source");
assert.ok(lines.some(l => l.startsWith("Fan@Example.com,") && l.endsWith(",hero")));
assert.ok(!csv.includes("rl:"), "rate-limit counters aren't exported");
assert.ok(!csv.includes("bot@example.com"));
assert.equal(lines.length - 1, [...wenv.WAITLIST.m.keys()].filter(k => !k.startsWith("rl:")).length);
console.log(`waitlist ok: ${lines.length - 1} on the list`);

globalThis.fetch = realFetch;
console.log("all good");
