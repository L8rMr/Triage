// node test-relay.mjs — the relay end to end: register, signed mailbox, push through a fake FCM, invites, limits.
import assert from "node:assert/strict";
import { webcrypto as wc, createHash, createHmac } from "node:crypto";
import worker from "./src/index.js";
import { relayID, signature, resetFcmCache } from "./src/relay.js";

const kv = () => { const m = new Map(); return { m, get: async (k) => m.get(k) ?? null, put: async (k, v) => { m.set(k, v); }, delete: async (k) => { m.delete(k); } }; };
const RELAY = kv();
const env = { RELAY };
const base = "https://triage.alenlvovich.com/api/relay";
const call = (path, init = {}, e = env) => worker.fetch(new Request(base + path, init), e);

// The vector every app checks too (Android RelayTest, Windows Smoke): pairing secret 0x10…0x2f
const S = Buffer.from("101112131415161718191a1b1c1d1e1f202122232425262728292a2b2c2d2e2f", "hex");
const hkdf = async (ikm, info, n = 32) => Buffer.from(await wc.subtle.deriveBits({ name: "HKDF", hash: "SHA-256", salt: new Uint8Array(), info: new TextEncoder().encode(info) },
  await wc.subtle.importKey("raw", ikm, "HKDF", false, ["deriveBits"]), n * 8));
const auth = await hkdf(S, "triage-relay-auth-v1");
assert.equal(auth.toString("hex"), "59334a0dc520797ea5d3423cd20d77753aff7fe5954c1395463582f57501d920");
const id = await relayID(auth);
assert.equal(id, "debed4677823fcc9c712c3b0966d0acd");
assert.equal((await hkdf(S, "triage-relay-key-v1")).toString("hex"), "ac62b063d26f194200263f371458d3a4428034c38312456dccc061c3d0d280aa");
assert.equal(await signature(auth, "POST", "/api/relay/push", "1765000000", '{"x":1}'), "ccf8f9dfbb850df4165fc8a6eb08ccd1aec8a390dcf214c638613a3530c377bd");
console.log("relay keys match the vector:", id);

// no KV bound: dormant, says so
let r = await call("/register", { method: "POST", body: "{}" }, {});
assert.equal(r.status, 503);

// register: self-certifying (id must be H(auth))
r = await call("/register", { method: "POST", body: JSON.stringify({ id, auth: auth.toString("base64") }) });
assert.equal(r.status, 200, await r.clone().text());
r = await call("/register", { method: "POST", body: JSON.stringify({ id: "0".repeat(32), auth: auth.toString("base64") }) });
assert.equal(r.status, 400, "someone else's id refused");

const signed = (method, path, body = "", t = Math.floor(Date.now() / 1000), key = auth) => {
  const h = createHash("sha256").update(body).digest("hex");
  const sig = createHmac("sha256", key).update(`${method}\n/api/relay${path}\n${t}\n${h}`).digest("hex");
  return { method, body: method === "GET" || method === "DELETE" ? undefined : body, headers: { "x-triage-relay": id, "x-triage-time": String(t), "x-triage-sig": sig } };
};
const envelope = Buffer.alloc(80, 7).toString("base64");

// the mailbox: only the pairing can write or read it
r = await call("/box/card", signed("PUT", "/box/card", JSON.stringify({ env: envelope })));
assert.equal(r.status, 200, await r.clone().text());
r = await call("/box/card", signed("GET", "/box/card"));
assert.equal((await r.json()).env, envelope);
r = await call("/box/card", signed("GET", "/box/card", "", undefined, Buffer.alloc(32, 1)));
assert.equal(r.status, 401, "wrong key refused");
r = await call("/box/card", signed("GET", "/box/card", "", Math.floor(Date.now() / 1000) - 3600));
assert.equal(r.status, 401, "an old signature (replay) refused");
r = await call("/box/card", { method: "GET" });
assert.equal(r.status, 401, "unsigned refused");
r = await call("/box/secrets", signed("PUT", "/box/secrets", JSON.stringify({ env: envelope })));
assert.equal(r.status, 404, "only known slots");
r = await call("/box/knock", signed("PUT", "/box/knock", JSON.stringify({ env: "not base64 at all!" })));
assert.equal(r.status, 400, "only envelopes");
r = await call("/box/card", signed("DELETE", "/box/card"));
assert.equal(r.status, 200);
assert.equal((await call("/box/card", signed("GET", "/box/card"))).status, 404);
console.log("mailbox ok: signed, slot-limited, replay-proof");

// push: not set up yet → 503, the computer falls back to queueing
const token = "fcm-token-" + "x".repeat(40);
r = await call("/push", signed("POST", "/push", JSON.stringify({ token, env: envelope })));
assert.equal(r.status, 503);

// push with a service account: the Worker signs a JWT, gets a Google token, sends an FCM v1 data message
const keys = await wc.subtle.generateKey({ name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" }, true, ["sign", "verify"]);
const pkcs8 = Buffer.from(await wc.subtle.exportKey("pkcs8", keys.privateKey)).toString("base64");
const sa = { type: "service_account", project_id: "triage-test", client_email: "push@triage-test.iam.gserviceaccount.com",
  private_key: `-----BEGIN PRIVATE KEY-----\n${pkcs8.match(/.{1,64}/g).join("\n")}\n-----END PRIVATE KEY-----\n`, token_uri: "https://oauth2.googleapis.com/token" };
const penv = { ...env, FCM_SERVICE_ACCOUNT_JSON: JSON.stringify(sa) };
const seen = [];
const realFetch = globalThis.fetch;
globalThis.fetch = async (url, init = {}) => {
  url = String(url);
  seen.push({ url, init });
  if (url === "https://oauth2.googleapis.com/token") {
    const p = new URLSearchParams(init.body);
    assert.equal(p.get("grant_type"), "urn:ietf:params:oauth:grant-type:jwt-bearer");
    const [h, b, s] = p.get("assertion").split(".");
    const ok = await wc.subtle.verify("RSASSA-PKCS1-v1_5", keys.publicKey, Buffer.from(s, "base64url"), new TextEncoder().encode(`${h}.${b}`));
    assert.ok(ok, "the JWT is signed with the service account's key");
    const claims = JSON.parse(Buffer.from(b, "base64url"));
    assert.equal(claims.iss, sa.client_email); assert.equal(claims.scope, "https://www.googleapis.com/auth/firebase.messaging");
    return Response.json({ access_token: "ya29.test", expires_in: 3600 });
  }
  if (url === "https://fcm.googleapis.com/v1/projects/triage-test/messages:send") {
    assert.equal(init.headers.authorization, "Bearer ya29.test");
    const m = JSON.parse(init.body).message;
    if (m.token === "gone-" + "y".repeat(40)) return new Response(JSON.stringify({ error: { status: "NOT_FOUND", details: [{ errorCode: "UNREGISTERED" }] } }), { status: 404 });
    return Response.json({ name: "projects/triage-test/messages/1" });
  }
  return new Response("nope", { status: 404 });
};
resetFcmCache();
r = await call("/push", signed("POST", "/push", JSON.stringify({ token, env: envelope })), penv);
assert.equal(r.status, 200, await r.clone().text());
const sent = JSON.parse(seen.find(s => s.url.includes("fcm.googleapis.com")).init.body).message;
assert.equal(sent.token, token);
assert.deepEqual(sent.data, { t: "alert", rid: id, env: envelope }, "only ciphertext and the mailbox id go to Google");
assert.equal(sent.android.priority, "HIGH");
const before = seen.length;
await call("/push", signed("POST", "/push", JSON.stringify({ token, env: envelope })), penv);
assert.equal(seen.slice(before).filter(s => s.url.includes("oauth2")).length, 0, "the Google token is reused");
r = await call("/push", signed("POST", "/push", JSON.stringify({ token: "gone-" + "y".repeat(40), env: envelope })), penv);
assert.equal(r.status, 410, "an uninstalled phone: the computer forgets its token");
assert.equal((await r.json()).gone, true);
r = await call("/push", { ...signed("POST", "/push", JSON.stringify({ token, env: envelope })), headers: { ...signed("POST", "/push", JSON.stringify({ token, env: envelope })).headers, "x-triage-relay": "f".repeat(32) } }, penv);
assert.equal(r.status, 401, "an unregistered id can't push");
// 30 pushes per 10 minutes per pairing
let last;
for (let i = 0; i < 30; i++) last = await call("/push", signed("POST", "/push", JSON.stringify({ token, env: envelope })), penv);
assert.equal(last.status, 429, "rate limited");
globalThis.fetch = realFetch;
console.log("push ok: JWT-signed FCM v1 data message, token reuse, gone tokens, rate limit");

// invites: a computer leaves its sealed card for 10 minutes under an id only the code's holder can compute
const iid = "f707ef0fcc9cea885a500c6c96ff4714";
r = await call(`/invite/${iid}`, { method: "PUT", body: JSON.stringify({ env: envelope }) });
assert.equal(r.status, 200);
r = await call(`/invite/${iid}`, { method: "GET" });
assert.equal((await r.json()).env, envelope);
assert.equal((await call(`/invite/${"0".repeat(32)}`, { method: "GET" })).status, 404);
assert.equal((await call(`/invite/short`, { method: "GET" })).status, 401, "not an invite id: treated as unsigned");
// guessing codes gets cut off
let g;
for (let i = 0; i < 40; i++) g = await call(`/invite/${i.toString(16).padStart(32, "0")}`, { method: "GET", headers: { "cf-connecting-ip": "203.0.113.9" } });
assert.equal(g.status, 429, "invite guessing is rate limited");
console.log("invites ok");
console.log("relay: all good");
