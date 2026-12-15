// node test-renew.mjs — the $19 renewal: it needs an existing key this Worker signed, and re-mints that same license.
import assert from "node:assert/strict";
import worker from "./src/index.js";
import { generate, importPublic, importPrivate, verify, sign, idHash, parse, describe } from "./src/license.js";

const { privateKey, publicKey } = await generate();
const other = await generate();
const pub = await importPublic(publicKey), priv = await importPrivate(privateKey);
const secret = "pdl_ntfset_renew";
const sent = [];
const realFetch = globalThis.fetch;
globalThis.fetch = async (url, init = {}) => {
  if (String(url).includes("resend.com")) { sent.push(JSON.parse(init.body)); return Response.json({ id: "e" }); }
  return new Response("nope", { status: 404 });
};
const kv = () => { const m = new Map(); return { get: async (k) => m.get(k) ?? null, put: async (k, v) => { m.set(k, v); } }; };
const env = { LICENSE_PRIVATE_KEY: privateKey, PADDLE_WEBHOOK_SECRET: secret, EMAIL_API_KEY: "re", PADDLE_PRICE_FAMILY: "pri_family",
  PADDLE_PRICE_LIFETIME: "pri_life", PADDLE_PRICE_RENEW: "pri_renew", ALERT_EMAIL: "alen@example.com", SENT: kv(), FOUNDERS: kv() };
const signed = async (body) => {
  const ts = Math.floor(Date.now() / 1000);
  const k = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  return `ts=${ts};h1=${Buffer.from(await crypto.subtle.sign("HMAC", k, new TextEncoder().encode(`${ts}:${body}`))).toString("hex")}`;
};
let n = 0;
const buy = async (custom, price = "pri_renew", billed = "2027-11-01T10:00:00Z", txn = `txn_r${++n}`) => {
  const body = JSON.stringify({ event_type: "transaction.completed", data: { id: txn, billed_at: billed, custom_data: { email: "Buyer@Example.com", ...custom },
    items: [{ price: { id: price }, quantity: 1 }] } });
  return worker.fetch(new Request("https://x/api/license/paddle", { method: "POST", body, headers: { "Paddle-Signature": await signed(body) } }), env);
};
const lastKey = () => sent.at(-1).text.match(/TRIAGE-[A-Z2-7-]+/)[0];
const id = await idHash("buyer@example.com");
const pro = await sign(priv, { plan: "pro", issued: new Date("2026-12-05T00:00:00Z"), id });
const dpro = describe(parse(pro));
assert.equal(dpro.updatesUntil, "2027-12-05");

// a real Pro key, renewed before it ran out: same license, 12 months after the old date
let r = await buy({ plan: "renew", key: pro, renew_of: dpro.id });
assert.equal(r.status, 200, await r.clone().text());
const k1 = lastKey(), d1 = await verify(pub, k1);
assert.deepEqual({ ...d1, updatesUntil: undefined }, { ...dpro, updatesUntil: undefined }, "same id, plan, seats, and issue date");
assert.equal(d1.updatesUntil, "2028-12-04");
assert.match(sent.at(-1).text, /Thanks for renewing Triage/);
assert.deepEqual(sent.at(-1).to, ["Buyer@Example.com"]);
// renewed after it ran out: 12 months from the purchase
r = await buy({ plan: "renew", key: pro }, "pri_renew", "2028-06-01T00:00:00Z");
assert.equal((await verify(pub, lastKey())).updatesUntil, "2029-06-01");
// the same webhook twice: one email, the same key
const before = sent.length;
r = await buy({ plan: "renew", key: pro }, "pri_renew", "2027-11-01T10:00:00Z", "txn_twice");
const kt = lastKey();
r = await buy({ plan: "renew", key: pro }, "pri_renew", "2027-11-01T10:00:00Z", "txn_twice");
assert.equal((await r.json()).duplicate, "txn_twice"); assert.equal(sent.length, before + 1); assert.equal(kt, k1);
// Family stays Family (5 people, 10 computers)
const fam = await sign(priv, { plan: "family", issued: new Date("2026-12-05T00:00:00Z"), id });
r = await buy({ plan: "renew", key: fam });
const df = await verify(pub, lastKey());
assert.equal(df.plan, "family"); assert.equal(df.people, 5); assert.equal(df.computers, 10); assert.equal(df.updatesUntil, "2028-12-04");

// refused: no key, a forged key, someone else's signature, lifetime, beta, a mismatched renew_of — no key, Alen told once
const refuse = async (custom, why) => {
  const s0 = sent.length, txn = `txn_bad${++n}`;
  let res = await buy(custom, "pri_renew", "2027-11-01T10:00:00Z", txn);
  assert.equal(res.status, 409, why);
  assert.equal(sent.length, s0 + 1, why + ": one alert"); assert.deepEqual(sent.at(-1).to, ["alen@example.com"]); assert.match(sent.at(-1).subject, /Refund needed/);
  assert.ok(!/TRIAGE-[A-Z2-7]{8}-/.test(sent.at(-1).text), why + ": no key in the alert");
  res = await buy(custom, "pri_renew", "2027-11-01T10:00:00Z", txn);
  assert.equal(res.status, 409); assert.equal(sent.length, s0 + 1, why + ": the alert goes out once");
};
await refuse({ plan: "renew" }, "renew without a key");
await refuse({}, "the renewal price with no custom data");
const forged = pro.replace(/^TRIAGE-AEAQ/, "TRIAGE-AEBA");   // plan byte flipped to family, signature left alone
await refuse({ plan: "renew", key: forged }, "a forged key");
await refuse({ plan: "renew", key: await sign(await importPrivate(other.privateKey), { plan: "pro", id }) }, "a key from another signer");
await refuse({ plan: "renew", key: await sign(priv, { plan: "lifetime", id, serial: 7 }) }, "lifetime renew");
await refuse({ plan: "renew", key: await sign(priv, { plan: "beta", id }) }, "beta renew");
await refuse({ plan: "renew", key: await sign(priv, { plan: "test", id }) }, "a sandbox test key");
await refuse({ plan: "renew", key: pro, renew_of: "0000000000000000" }, "renew_of for another license");
await refuse({ plan: "renew", key: "TRIAGE-NOPE" }, "garbage");

// the buyer's checkout can't pick a plan: custom_data plan "family" or "lifetime" on the Pro price mints Pro
r = await buy({ plan: "family" }, "pri_pro");
assert.equal((await verify(pub, lastKey())).plan, "pro");
r = await buy({ plan: "lifetime" }, "pri_pro");
assert.equal((await verify(pub, lastKey())).plan, "pro");

globalThis.fetch = realFetch;
console.log("renewals ok:", JSON.stringify(d1));
