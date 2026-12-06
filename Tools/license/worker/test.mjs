// node test.mjs — the Worker end to end with a throwaway key pair, Paddle's signature scheme and fake email/Apple.
import assert from "node:assert/strict";
import worker, { paddleSignatureOK, jwsPayload } from "./src/index.js";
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

// App Store exchange: not configured → 503; configured → a key from Apple's answer
const jws = `x.${Buffer.from(JSON.stringify({ transactionId: "2000" })).toString("base64url")}.y`;
r = await worker.fetch(new Request("https://x/api/license/appstore", { method: "POST", body: JSON.stringify({ jws }) }), env);
assert.equal(r.status, 503);
const { privateKey: ecPem } = await (async () => {
  const k = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign"]);
  const der = Buffer.from(await crypto.subtle.exportKey("pkcs8", k.privateKey)).toString("base64");
  return { privateKey: `-----BEGIN PRIVATE KEY-----\n${der}\n-----END PRIVATE KEY-----` };
})();
const env2 = { ...env, APPSTORE_PRIVATE_KEY: ecPem, APPSTORE_KEY_ID: "K", APPSTORE_ISSUER_ID: "I" };
r = await worker.fetch(new Request("https://x/api/license/appstore", { method: "POST", body: JSON.stringify({ jws }) }), env2);
const a = await r.json();
assert.equal(r.status, 200, JSON.stringify(a));
const ad = await verify(await importPublic(publicKey), a.key);
assert.equal(ad.plan, "appstore"); assert.equal(ad.issued, "2026-12-01");
console.log("app store ok:", JSON.stringify(ad));
assert.equal(jwsPayload(jws).transactionId, "2000");

globalThis.fetch = realFetch;
console.log("all good");
