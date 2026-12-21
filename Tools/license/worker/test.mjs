// node test.mjs — the Worker end to end with a throwaway key pair, Paddle's signature scheme and fake email/Apple.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import worker, { paddleSignatureOK, jwsPayload } from "./src/index.js";
import { trust, APPLE_ROOT_G3 } from "./src/appstore.js";
import { generate, importPublic, verify, parse, activateURL } from "./src/license.js";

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
assert.equal(d.plan, "pro"); assert.equal(d.computers, 3); assert.equal(d.issued, "2026-12-05"); assert.equal(d.updatesUntil, "never");   // one price for life
console.log("paddle → email ok:", key.slice(0, 24) + "…", JSON.stringify(d));

// one tap: the email carries https://triage.fyi/activate#<key> as a big button, and the raw key to paste
const unlocks = (m, k) => {
  const link = activateURL(k);
  assert.equal(link, "https://triage.fyi/activate#" + k);
  assert.ok(m.text.includes(link), "plain text has the link");
  assert.ok(m.text.includes("\n" + k + "\n"), "plain text has the raw key on its own line");
  assert.ok(m.html, "an HTML body is sent");
  assert.match(m.html, new RegExp(`<a href="${link.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}"[^>]*>Unlock Triage</a>`), "the button links to the activation page");
  assert.ok(m.html.includes(`>${k}</td>`), "the HTML shows the raw key too");
  assert.ok(!/\?key=|activate\?/.test(m.html + m.text), "the key never rides in a query string (servers log those)");
  const frag = new URL(link).hash.slice(1);
  assert.ok(parse(frag), "the fragment parses back to the key");
};
unlocks(sent[0], key);
console.log("email has the Unlock Triage button:", activateURL(key).slice(0, 56) + "…");

// the same webhook again mints the very same key
await worker.fetch(new Request("https://x/api/license/paddle", { method: "POST", body: event, headers: { "Paddle-Signature": await signed(event) } }), env);
assert.equal(sent[1].text.match(/TRIAGE-[A-Z2-7-]+/)[0], key);

// family
const fam = event.replace("pri_pro", "pri_family").replace("txn_1", "txn_2");
await worker.fetch(new Request("https://x/api/license/paddle", { method: "POST", body: fam, headers: { "Paddle-Signature": await signed(fam) } }), env);
const fd = await verify(await importPublic(publicKey), sent[2].text.match(/TRIAGE-[A-Z2-7-]+/)[0]);
assert.equal(fd.plan, "family"); assert.equal(fd.people, 5); assert.equal(fd.computers, 10);
unlocks(sent[2], sent[2].text.match(/TRIAGE-[A-Z2-7-]+/)[0]);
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
assert.equal(a.link, activateURL(a.key), "the phone gets the same one-tap link");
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

// Founder's Lifetime: its own price id, updates forever, numbered, capped (here at 2), counted on /founders
const kv = () => { const m = new Map(); return { get: async (k) => m.get(k) ?? null, put: async (k, v) => { m.set(k, v); } }; };
const fenv = { ...env, PADDLE_PRICE_LIFETIME: "pri_life", FOUNDERS_CAP: "2", ALERT_EMAIL: "alen@example.com", FOUNDERS: kv() };
const life = (txn) => event.replace("pri_pro", "pri_life").replace("txn_1", txn);
const post = async (body, e = fenv) => worker.fetch(new Request("https://x/api/license/paddle", { method: "POST", body, headers: { "Paddle-Signature": await signed(body) } }), e);
const lastKey = () => sent.at(-1).text.match(/TRIAGE-[A-Z2-7-]+/)[0];
r = await post(life("txn_L1"));
assert.equal(r.status, 200, await r.clone().text());
const l1 = await verify(await importPublic(publicKey), lastKey());
assert.equal(l1.plan, "lifetime"); assert.equal(l1.updatesUntil, "never"); assert.equal(l1.founder, 1); assert.equal(l1.computers, 3); assert.equal(l1.people, 1);
assert.match(sent.at(-1).text, /Founder #1 of 1,000/); assert.match(sent.at(-1).text, /forever/);
unlocks(sent.at(-1), lastKey());
assert.match(sent.at(-1).html, /Founder #1 of 1,000/);
const k1 = lastKey();
await post(life("txn_L1"));                                   // Paddle retries: same number, same key
assert.equal(lastKey(), k1);
await post(life("txn_L2"));
assert.equal((await verify(await importPublic(publicKey), lastKey())).founder, 2);
const sentBefore = sent.length;
r = await post(life("txn_L3"));                               // #3 with a cap of 2: no key, Alen told once
assert.equal(r.status, 409);
assert.equal(sent.length, sentBefore + 1); assert.deepEqual(sent.at(-1).to, ["alen@example.com"]); assert.match(sent.at(-1).subject, /Refund needed/);
assert.equal(sent.at(-1).html, undefined, "Alen's refund alert stays plain text");
r = await post(life("txn_L3"));
assert.equal(r.status, 409); assert.equal(sent.length, sentBefore + 1, "the refund alert goes out once");
// a "lifetime" plan name on some other price is just Pro
const sneaky = event.replace('"id":"pri_pro"', '"id":"pri_other","custom_data":{"plan":"lifetime"}').replace("txn_1", "txn_S");
await post(sneaky);
assert.equal((await verify(await importPublic(publicKey), lastKey())).plan, "pro");
// the site's counter
r = await worker.fetch(new Request("https://x/api/license/founders"), fenv);
assert.deepEqual(await r.json(), { cap: 2, sold: 2, left: 0 });
assert.equal(r.headers.get("access-control-allow-origin"), "https://triage.fyi");
r = await worker.fetch(new Request("https://x/api/license/founders", { headers: { origin: "https://triage.alenlvovich.com" } }), fenv);
assert.equal(r.headers.get("access-control-allow-origin"), "https://triage.fyi", "the old host is gone from CORS");
r = await worker.fetch(new Request("https://x/api/license/founders", { headers: { origin: "https://evil.example" } }), fenv);
assert.equal(r.headers.get("access-control-allow-origin"), "https://triage.fyi");
r = await worker.fetch(new Request("https://x/api/license/founders", { method: "OPTIONS" }), fenv);
assert.equal(r.status, 204);
// no counter bound: lifetime refuses to mint rather than mint uncounted
r = await post(life("txn_L9"), { ...fenv, FOUNDERS: undefined });
assert.equal(r.status, 500);
console.log("founder's lifetime ok:", JSON.stringify(l1));

globalThis.fetch = realFetch;
console.log("all good");

// renewals: only an existing key, re-minted with 12 more months
await import("./test-renew.mjs");

// beta keys and POST /api/beta
await import("./test-beta.mjs");

// the relay for Android (push, mailbox, invites)
await import("./test-relay.mjs");
