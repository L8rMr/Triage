// node test-beta.mjs — beta keys (format v2, plan 6) and POST /api/beta, with a throwaway key pair and fake email.
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import worker from "./src/index.js";
import { resetBetaLimits } from "./src/beta.js";
import { generate, importPublic, importPrivate, verify, sign, parse, format, describe, idHash, betaActive, wellFormed, BETA_ENDS } from "./src/license.js";

const { privateKey, publicKey } = await generate();
const pub = await importPublic(publicKey), priv = await importPrivate(privateKey);

// MARK: the key format

const bk = await sign(priv, { plan: "beta", issued: new Date("2026-12-07T00:00:00Z"), id: await idHash("beta:tester@example.com") });
const b = parse(bk);
assert.equal(b[0], 2, "beta keys are format version 2");
assert.equal(b[1], 6, "plan byte 6");
const d = await verify(pub, bk);
assert.equal(d.plan, "beta"); assert.equal(d.computers, 3); assert.equal(d.people, 1);
assert.equal(d.betaEnds, BETA_ENDS); assert.equal(d.betaEnds, "2027-03-31", "default end date");
assert.equal(d.updatesUntil, "2027-03-31", "the end date rides where updates-until does");
// Pro through the whole last day, then free
assert.equal(betaActive(d, new Date("2027-03-31T23:59:00Z")), true);
assert.equal(betaActive(d, new Date("2027-04-01T00:00:01Z")), false);
assert.equal(betaActive({ plan: "pro", updatesUntil: "2020-01-01" }, new Date("2030-01-01")), true, "only beta keys expire this way");
const custom = await verify(pub, await sign(priv, { plan: "beta", updatesUntil: new Date("2027-06-30T00:00:00Z"), id: await idHash("beta:x") }));
assert.equal(custom.betaEnds, "2027-06-30");

// builds from before betas: `b[0] !== 1` → refuse. That's the check every shipped verifier makes.
const oldVerify = async (k) => { const x = parse(k); if (!x || x[0] !== 1) return null; return (await crypto.subtle.verify({ name: "Ed25519" }, pub, x.slice(16), x.slice(0, 16))) ? describe(x) : null; };
assert.equal(await oldVerify(bk), null, "an old build turns a beta key down whole");
const pro = await sign(priv, { plan: "pro", issued: new Date("2026-12-07T00:00:00Z"), id: await idHash("a@b.c") });
assert.ok(await oldVerify(pro), "and still takes Pro keys");
assert.equal(parse(pro)[0], 1, "Pro stays version 1");

// a plan nobody knows, or a known plan in the wrong version, is refused even when the signature is good
const resign = async (mut) => {
  const p = parse(bk).slice(0, 16); mut(p);
  const sig = new Uint8Array(await crypto.subtle.sign({ name: "Ed25519" }, priv, p));
  const out = new Uint8Array(80); out.set(p); out.set(sig, 16); return format(out);
};
assert.equal(await verify(pub, await resign(p => { p[1] = 9; })), null, "unknown plan 9 refused");
assert.equal(await verify(pub, await resign(p => { p[0] = 1; })), null, "beta plan in a v1 key refused");
assert.equal(await verify(pub, await resign(p => { p[1] = 1; })), null, "Pro plan in a v2 key refused");
assert.equal(wellFormed(parse(bk)), true);
assert.equal(await verify(pub, bk.replace(/.$/, c => c === "A" ? "B" : "A")), null, "tampered signature refused");

// the cross-platform vector (Smoke, Android LicenseTest, the Mac's --license-check): print it when asked
if (process.env.PRINT_BETA_VECTOR) console.log(JSON.stringify({ publicKey, key: bk, ...d }));
console.log("beta key format ok:", JSON.stringify(d));

// MARK: mint-beta.mjs

const here = dirname(fileURLToPath(import.meta.url));
const dir = mkdtempSync(join(tmpdir(), "beta-"));
writeFileSync(join(dir, "emails.txt"), "# friends\none@example.com\nTwo@Example.com\n\n");
const run = (...a) => execFileSync(process.execPath, [join(here, "../mint-beta.mjs"), ...a], { env: { ...process.env, LICENSE_PRIVATE_KEY: privateKey }, encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] });
const rows = run("--count", "3", "--label", "test", "--out", "-").trim().split("\n");
assert.equal(rows[0], "n,email,key,link,ends,id");
assert.equal(rows.length, 4);
const keys = rows.slice(1).map(r => r.split(",")[2]);
assert.equal(new Set(keys).size, 3, "three different keys");
for (const k of keys) assert.equal((await verify(pub, k)).plan, "beta");
assert.equal(rows[1].split(",")[3], "https://triage.fyi/activate#" + keys[0]);
assert.equal(run("--count", "3", "--label", "test", "--out", "-").trim().split("\n")[1].split(",")[2].slice(0, 30), keys[0].slice(0, 30), "same label, same key payload");
run("--emails", join(dir, "emails.txt"), "--ends", "2027-05-01", "--out", join(dir, "out.csv"));
const er = readFileSync(join(dir, "out.csv"), "utf8").trim().split("\n");
assert.equal(er.length, 3); assert.equal(er[1].split(",")[1], "one@example.com");
assert.equal((await verify(pub, er[2].split(",")[2])).betaEnds, "2027-05-01");
assert.throws(() => execFileSync(process.execPath, [join(here, "../mint-beta.mjs"), "--count", "1"], { env: { PATH: process.env.PATH }, stdio: "pipe" }), "no private key, no keys");
console.log("mint-beta.mjs ok:", keys[0].slice(0, 24) + "…");

// MARK: beta requests, approve links, the tracker behind Access, the waitlist with double opt-in, launch day, the summary

const { betaDigest, launchTick, approveLink, confirmLink, signedLink, LAUNCH_PER_TICK } = await import("./src/beta.js");
const { resetAccessCache } = await import("./src/access.js");
const sent = [];
let mailFails = 0, turnstileCalls = 0;
// Cloudflare Access: a throwaway RSA key the fake team publishes
const rsa = await crypto.subtle.generateKey({ name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" }, true, ["sign", "verify"]);
const jwk = { ...(await crypto.subtle.exportKey("jwk", rsa.publicKey)), kid: "k1" };
const TEAM = "triage.cloudflareaccess.com", AUD = "aud-123";
const b64u = (x) => Buffer.from(typeof x === "string" ? x : JSON.stringify(x)).toString("base64url");
async function jwt(claims, key = rsa.privateKey, kid = "k1") {
  const h = b64u({ alg: "RS256", kid, typ: "JWT" }), b = b64u({ iss: `https://${TEAM}`, aud: [AUD], email: "hello@triage.fyi", sub: "u1", exp: Math.floor(Date.now() / 1000) + 600, ...claims });
  const sig = Buffer.from(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(h + "." + b))).toString("base64url");
  return `${h}.${b}.${sig}`;
}
const realFetch = globalThis.fetch;
globalThis.fetch = async (url, init = {}) => {
  url = String(url);
  if (url.includes("resend.com")) {
    if (mailFails > 0) { mailFails--; return new Response("slow down", { status: 429 }); }
    sent.push(JSON.parse(init.body)); return Response.json({ id: "e1" });
  }
  if (url === `https://${TEAM}/cdn-cgi/access/certs`) return Response.json({ keys: [jwk] });
  if (url.includes("challenges.cloudflare.com/turnstile")) { turnstileCalls++; return Response.json({ success: init.body.get("response") === "good-token" }); }
  return new Response("not found", { status: 404 });
};
const kv = () => { const m = new Map(), meta = new Map(); return { m,
  get: async (k) => m.get(k) ?? null,
  put: async (k, v, o) => { m.set(k, v); if (o?.metadata) meta.set(k, o.metadata); },
  delete: async (k) => { m.delete(k); meta.delete(k); },
  list: async ({ prefix = "" } = {}) => ({ keys: [...m.keys()].filter(k => k.startsWith(prefix)).map(name => ({ name, metadata: meta.get(name) })), list_complete: true }) }; };
const SECRET = "s3cret-for-tests";
const env = { LICENSE_PRIVATE_KEY: privateKey, EMAIL_API_KEY: "re_x", BETA_OPEN: "true", BETA_CAP: "2", BETA: kv(), SITE_ORIGIN: "https://triage.fyi",
  ALERT_EMAIL: "alen@example.com", BETA_ADMIN_SECRET: SECRET, TURNSTILE_SECRET: "ts", ACCESS_TEAM_DOMAIN: TEAM, ACCESS_AUD: AUD };
let ip = 0;
const call = (path, init = {}, e = env) => worker.fetch(new Request("https://triage.fyi" + path, init), e);
const ask = (body, e = env, headers = {}) => call("/api/beta", { method: "POST",
  headers: { "content-type": "application/json", "cf-connecting-ip": `10.0.0.${++ip}`, origin: "https://triage.fyi", ...headers },
  body: typeof body === "string" ? body : JSON.stringify({ turnstile: "good-token", ...body }) }, e);
const form = (o, h = {}) => ({ method: "POST", headers: { "content-type": "application/x-www-form-urlencoded", ...h }, body: new URLSearchParams(o).toString() });
const mac = (k, m) => crypto.subtle.importKey("raw", new TextEncoder().encode(k), { name: "HMAC", hash: "SHA-256" }, false, ["sign"])
  .then(key => crypto.subtle.sign("HMAC", key, new TextEncoder().encode(m))).then(b => Buffer.from(b).toString("hex"));
const qs = (u) => Object.fromEntries(new URL(u).searchParams);

let r = await ask({ email: "a@example.com", computer: "mac", phone: "iphone" }, { ...env, BETA_OPEN: "false" });
assert.equal(r.status, 403, "closed unless BETA_OPEN"); assert.equal(sent.length, 0);
r = await ask({ email: "a@example.com", computer: "mac", phone: "iphone" }, { ...env, BETA: undefined });
assert.equal(r.status, 503, "no KV, no sign-ups");
r = await ask({ email: "a@example.com", computer: "mac", phone: "iphone" }, { ...env, TURNSTILE_SECRET: undefined });
assert.equal(r.status, 503, "no Turnstile secret: no new requests at all");
r = await ask({ email: "a@example.com", computer: "mac", phone: "iphone", turnstile: "bad" });
assert.equal(r.status, 400); assert.equal((await r.json()).robot, true, "a failed robot check is refused");
assert.equal((await ask({ email: "a@example.com", phone: "iphone" })).status, 400, "computer is required");
assert.equal((await ask({ email: "a@example.com", computer: "mac", phone: "blackberry" })).status, 400, "phone must be one of three");
assert.equal((await ask({ email: "a@example.com", computer: "mac", phone: "iphone", mode: "open" }, { ...env, BETA_MODE: "open" })).status, 200);
assert.equal(sent.length, 1); assert.deepEqual(sent[0].to, ["alen@example.com"], "BETA_MODE open does nothing: there's no open mode, just a request");
sent.length = 0; env.BETA = kv();

// a request: stored as pending, Alen gets one email with an Approve link that expires, the applicant gets nothing
r = await ask({ email: "Tester@Example.com", computer: "mac", phone: "iphone" });
assert.equal(r.status, 200, await r.clone().text());
assert.deepEqual(await r.json(), { ok: true, pending: true });
assert.equal(sent.length, 1, "only the alert"); assert.deepEqual(sent[0].to, ["alen@example.com"]);
assert.equal(sent[0].subject, "Beta request: Tester@Example.com — Mac + iPhone");
const approveURL = sent[0].text.match(/https:\/\/triage\.fyi\/api\/beta\/approve\?\S+/)[0];
const aq = qs(approveURL);
assert.equal(aq.e, "Tester@Example.com");
assert.ok(Number(aq.exp) > Date.now() / 1000 + 13 * 86400 && Number(aq.exp) < Date.now() / 1000 + 15 * 86400, "14 days");
assert.equal(aq.sig, await mac(SECRET, `approve:tester@example.com:${aq.exp}`));
assert.match(sent[0].html, />Approve<\/a>/);
assert.ok(sent[0].html.includes("https://triage.fyi/api/beta/admin") && !/admin\?sig/.test(sent[0].html + sent[0].text), "the tracker link carries no token");

r = await ask({ email: "tester@example.com", computer: "windows", phone: "none" });   // same address, any case
assert.deepEqual(await r.json(), { ok: true, already: true, status: "pending" }); assert.equal(sent.length, 1);
const tc = turnstileCalls;
r = await ask({ email: "bot@example.com", computer: "mac", phone: "none", website: "http://spam" });   // honeypot
assert.equal(r.status, 200); assert.equal(sent.length, 1); assert.equal(turnstileCalls, tc, "the honeypot answers before any check");
assert.equal([...env.BETA.m.keys()].filter(k => k.startsWith("app:")).length, 1, "the bot left nothing behind");
for (const bad of ["", "nope", "a@b", "<a@b.co>", "x".repeat(250) + "@example.com"]) assert.equal((await ask({ email: bad, computer: "mac", phone: "none" })).status, 400);
assert.equal((await ask("{not json")).status, 400);

// GET only shows a confirm page (a mail scanner prefetching the link approves nothing)
r = await worker.fetch(new Request(approveURL), env);
assert.equal(r.status, 200); let page = await r.text();
assert.match(page, /Approve and send the key/); assert.match(page, /Mac \+ iPhone/);
assert.equal(r.headers.get("referrer-policy"), "no-referrer"); assert.equal(r.headers.get("x-frame-options"), "DENY");
assert.equal(sent.length, 1, "GET sends nothing");
// bad, tampered, moved and expired links
assert.equal((await worker.fetch(new Request(approveURL.replace(/sig=(..)/, (_, x) => "sig=" + (x === "00" ? "11" : "00"))), env)).status, 403);
assert.equal((await worker.fetch(new Request(approveURL.replace(/exp=\d+/, `exp=${Number(aq.exp) + 86400}`)), env)).status, 403, "a longer expiry breaks the signature");
assert.equal((await call(`/api/beta/approve?e=other%40example.com&exp=${aq.exp}&sig=${aq.sig}`)).status, 403, "a sig is for one address");
const old = await approveLink(env, "Tester@Example.com", Date.now() - 15 * 86400000);
assert.equal((await worker.fetch(new Request(old), env)).status, 410, "an expired link");
assert.equal((await call("/api/beta/approve", form(qs(old)))).status, 410, "an expired link can't POST either");
const nobody = qs(await approveLink(env, "nobody@example.com"));
assert.equal((await call("/api/beta/approve", form(nobody))).status, 404);
assert.equal((await worker.fetch(new Request(approveURL), { ...env, BETA_ADMIN_SECRET: undefined })).status, 503, "no secret, no approving");
// POST approves: key minted, welcome email, status approved
r = await call("/api/beta/approve", form(aq));
assert.equal(r.status, 200); assert.match(await r.text(), /on its way/);
assert.equal(sent.length, 2); assert.deepEqual(sent[1].to, ["Tester@Example.com"]); assert.match(sent[1].subject, /beta key/);
const mk = sent[1].text.match(/TRIAGE-[A-Z2-7-]+/)[0];
const md = await verify(pub, mk);
assert.equal(md.plan, "beta"); assert.equal(md.betaEnds, "2027-03-31"); assert.equal(md.id, d.id, "the id is a hash of the address, any case");
assert.ok(sent[1].text.includes("https://triage.fyi/activate#" + mk) && sent[1].text.includes("hello@triage.fyi") && sent[1].text.includes("https://triage.fyi/get/"));
assert.ok(!/\?key=/.test(sent[1].html + sent[1].text), "the key never rides in a query string");
assert.equal(env.BETA.m.get("approved"), "1");
// single use: again (POST or GET) sends nothing and says so
r = await call("/api/beta/approve", form(aq));
assert.match(await r.text(), /Already approved/); assert.equal(sent.length, 2);
assert.match(await (await worker.fetch(new Request(approveURL), env)).text(), /Already approved/);
assert.deepEqual(await (await ask({ email: "tester@example.com", computer: "mac", phone: "iphone" })).json(), { ok: true, already: true, status: "approved" });

// the tracker: Cloudflare Access only (and the Worker checks the JWT itself)
const adminGet = async (q = "", hdr = {}) => call("/api/beta/admin" + q, { headers: { "cf-access-jwt-assertion": await jwt({}), ...hdr } });
await ask({ email: "two@example.com", computer: "windows", phone: "android" });
await ask({ email: "three@example.com", computer: "both", phone: "none" });
assert.equal(sent.at(-1).subject, "Beta request: three@example.com — Mac + Windows, no phone");
assert.equal((await call("/api/beta/admin")).status, 403, "no Access JWT");
assert.equal((await call("/api/beta/admin?sig=" + await mac(SECRET, "admin"))).status, 403, "the old URL token is no key");
assert.equal((await call("/api/beta/admin", {}, { ...env, ACCESS_AUD: "" })).status, 503, "Access not configured: off");
const other = await crypto.subtle.generateKey({ name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" }, true, ["sign"]);
for (const [why, tok] of [["another signer", await jwt({}, other.privateKey)], ["another app", await jwt({ aud: ["someone-else"] })],
  ["another team", await jwt({ iss: "https://evil.cloudflareaccess.com" })], ["expired", await jwt({ exp: Math.floor(Date.now() / 1000) - 5 })],
  ["unknown key id", await jwt({}, rsa.privateKey, "k9")], ["junk", "a.b.c"]]) {
  assert.equal((await call("/api/beta/admin", { headers: { "cf-access-jwt-assertion": tok } })).status, 403, why);
}
resetAccessCache();
r = await adminGet(); page = await r.text();
assert.equal(r.status, 200, page.slice(0, 200));
assert.match(page, /Tester@Example\.com/); assert.match(page, /three@example\.com/); assert.match(page, /Download CSV/);
assert.equal((page.match(/>Approve<\/button>/g) ?? []).length, 2, "an Approve button for each pending one");
assert.ok(!(await (await adminGet("?show=approved")).text()).includes("three@example.com"), "filtered to approved");
assert.ok((await (await adminGet("?show=pending")).text()).includes("three@example.com"));
r = await adminGet("?format=csv");
assert.match(r.headers.get("content-type"), /text\/csv/); const csv = await r.text();
assert.equal(csv.split("\n")[0], "email,computer,phone,applied,status,approved"); assert.equal(csv.trim().split("\n").length, 4);
// approving from the tracker: Access + same-origin POST only; the cap counts approved keys
// a form post from a no-referrer page arrives as Origin: null; same-origin by Sec-Fetch-Site passes, cross-site doesn't
assert.notEqual((await call("/api/beta/admin/gift", form({ count: "0" }, { "cf-access-jwt-assertion": await jwt({}), origin: "null", "sec-fetch-site": "same-origin" }))).status, 403, "null origin, same-origin fetch");
assert.equal((await call("/api/beta/admin/gift", form({ count: "1" }, { "cf-access-jwt-assertion": await jwt({}), origin: "null", "sec-fetch-site": "cross-site" }))).status, 403, "null origin, cross-site");
assert.equal((await call("/api/beta/admin/gift", form({ count: "1" }, { "cf-access-jwt-assertion": await jwt({}), origin: "null" }))).status, 403, "null origin, no fetch metadata");
const adminPost = async (path, o, origin = "https://triage.fyi") => call(path, form(o, { "cf-access-jwt-assertion": await jwt({}), origin }));
assert.equal((await adminPost("/api/beta/admin/approve", { e: "two@example.com" }, "https://evil.example")).status, 403, "a cross-site post");
assert.equal((await call("/api/beta/admin/approve", form({ e: "two@example.com" }, { origin: "https://triage.fyi" }))).status, 403, "no Access");
r = await adminPost("/api/beta/admin/approve", { e: "two@example.com" });
assert.equal(r.status, 303); assert.equal(r.headers.get("location"), "https://triage.fyi/api/beta/admin");
const before = sent.length;
r = await adminPost("/api/beta/admin/approve", { e: "three@example.com" });
assert.equal(r.status, 409, "over BETA_CAP"); assert.equal(sent.length, before);
// an odd but valid address is escaped in the tracker
r = await ask({ email: "x'onmouseover=alert&a@ex.com", computer: "mac", phone: "none" });
assert.equal(r.status, 200);
page = await (await adminGet()).text();
assert.ok(!page.includes("x'onmouseover") && page.includes("x&#39;onmouseover=alert&amp;a@ex.com"), "escaped in the tracker");

// the waitlist: Turnstile, a confirm email, only confirmed addresses count
const wl = (body, h = {}) => call("/api/waitlist", { method: "POST", headers: { "content-type": "application/json", "cf-connecting-ip": `10.1.0.${++ip}`, ...h },
  body: JSON.stringify({ turnstile: "good-token", ...body }) });
let s0 = sent.length;
assert.deepEqual(await (await wl({ email: "fan@example.com" })).json(), { ok: true, confirm: true });
assert.equal(sent.length, s0 + 1); assert.deepEqual(sent.at(-1).to, ["fan@example.com"]); assert.match(sent.at(-1).subject, /Confirm/);
const cURL = sent.at(-1).text.match(/https:\/\/triage\.fyi\/api\/waitlist\/confirm\?\S+/)[0];
assert.deepEqual(await (await wl({ email: "FAN@example.com" })).json(), { ok: true, confirm: true }); assert.equal(sent.length, s0 + 1, "no second confirm email the same day");
assert.equal((await wl({ email: "spam@example.com", website: "x" })).status, 200);
assert.equal((await wl({ email: "nope" })).status, 400);
assert.equal((await wl({ email: "x@example.com", turnstile: "bad" })).status, 400);
assert.equal((await wl({ email: "x@example.com" }, {}) , await call("/api/waitlist", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ email: "y@example.com", turnstile: "good-token" }) }, { ...env, TURNSTILE_SECRET: "" })).status, 503, "no Turnstile secret: no sign-ups");
await wl({ email: "fan2@example.com" });
const c2 = sent.at(-1).text.match(/https:\/\/triage\.fyi\/api\/waitlist\/confirm\?\S+/)[0];
// confirm: GET shows a button, POST confirms; fan2 never confirms
r = await worker.fetch(new Request(cURL), env); assert.match(await r.text(), /Yes, tell me when it's out/);
assert.equal((await call("/api/waitlist/confirm", form({ ...qs(cURL), sig: "00" }))).status, 403);
r = await call("/api/waitlist/confirm", form(qs(cURL)));
assert.match(await r.text(), /on the list/);
assert.deepEqual(await (await wl({ email: "fan@example.com" })).json(), { ok: true, already: true });
const expired = await signedLink(env, "/api/waitlist/confirm", "wl", "fan2@example.com", 7, Date.now() - 8 * 86400000);
assert.equal((await call("/api/waitlist/confirm", form(qs(expired)))).status, 410);
page = await (await adminGet("?tab=waitlist")).text();
assert.match(page, /fan@example\.com/); assert.match(page, /fan2@example\.com/); assert.match(page, /Send the launch email to 1</, "only confirmed addresses count");
assert.equal((await (await adminGet("?tab=waitlist&format=csv")).text()).split("\n")[0], "email,joined,confirmed,launch_email_sent");
assert.equal((await call("/api/waitlist", { method: "OPTIONS", headers: { origin: "https://triage.fyi" } })).status, 204);
// daily ceilings, all IPs together
const capped = { ...env, BETA: kv(), WAITLIST_DAILY_CAP: "1", BETA_DAILY_CAP: "1" };
assert.equal((await wl({ email: "d1@example.com" }, {}).then(() => call("/api/waitlist", { method: "POST", headers: { "content-type": "application/json", "cf-connecting-ip": "10.3.3.3" }, body: JSON.stringify({ email: "d2@example.com", turnstile: "good-token" }) }, capped)).then(async () =>
  call("/api/waitlist", { method: "POST", headers: { "content-type": "application/json", "cf-connecting-ip": "10.3.3.4" }, body: JSON.stringify({ email: "d3@example.com", turnstile: "good-token" }) }, capped))).status, 429, "waitlist daily cap");
assert.equal((await ask({ email: "e1@example.com", computer: "mac", phone: "none" }, capped)).status, 200);
assert.equal((await ask({ email: "e2@example.com", computer: "mac", phone: "none" }, capped)).status, 429, "beta daily cap");

// launch day: Access + typed SEND, started once; the cron sends to confirmed addresses only, ≤2 a second, retrying
const pauses = [];
const pause = async (ms) => { pauses.push(ms); };
assert.equal(await launchTick(env, null, pause), null, "nothing started, nothing sent");
assert.equal((await adminPost("/api/beta/admin/launch", { confirm: "nah" })).status, 400);
assert.equal((await call("/api/beta/admin/launch", form({ confirm: "SEND" }, { origin: "https://triage.fyi" }))).status, 403, "no Access");
assert.equal((await adminPost("/api/beta/admin/launch", { confirm: "SEND" })).status, 200);
assert.equal((await adminPost("/api/beta/admin/launch", { confirm: "SEND" })).status, 409, "only ever once");
assert.match(await (await adminGet("?tab=waitlist")).text(), /Sending in the background/);
const mail = async (e, to, subject, text, html) => { if (mailFails > 0) { mailFails--; throw new Error("429"); } sent.push({ to: [to], subject, text, html }); };
s0 = sent.length; mailFails = 1;
assert.equal(await launchTick(env, mail, pause), 1, "fan@ (confirmed); fan2@ never confirmed");
assert.equal(sent.length, s0 + 1); assert.equal(sent.at(-1).subject, "Triage is out"); assert.deepEqual(sent.at(-1).to, ["fan@example.com"]);
assert.ok(pauses.includes(1000), "backed off after the busy signal"); assert.ok(pauses.includes(500), "≤2 a second");
assert.equal(await launchTick(env, mail, pause), 0, "done"); assert.equal(await launchTick(env, mail, pause), null, "and stays done");
assert.equal(sent.length, s0 + 1, "nobody gets it twice");
assert.match(await (await adminGet("?tab=waitlist")).text(), /Sent\. Started/);
assert.ok(LAUNCH_PER_TICK * 0.5 <= 30, "a tick's pauses fit well inside a minute");

// gift keys: their own pool (Pro, updates forever), minted from the tracker (Access + same-origin POST); founder numbers untouched
{
  const genv = { ...env, FOUNDERS: kv(), BETA: kv() };
  await genv.FOUNDERS.put("sold", "3");                            // three founders bought already
  const gpost = async (o, origin = "https://triage.fyi") => call("/api/beta/admin/gift", form(o, { "cf-access-jwt-assertion": await jwt({}), origin }), genv);
  const gget = async (q) => call("/api/beta/admin?tab=gifts" + q, { headers: { "cf-access-jwt-assertion": await jwt({}) } }, genv);
  assert.equal((await call("/api/beta/admin/gift", form({ count: "2" }, { origin: "https://triage.fyi" }), genv)).status, 403, "gift: no Access");
  assert.equal((await gpost({ count: "2" }, "https://evil.example")).status, 403, "gift: cross-site post");
  assert.equal((await gpost({ count: "0" })).status, 400, "gift: at least one");
  assert.equal((await gpost({ count: "51" })).status, 400, "gift: at most 50");
  r = await gpost({ count: "20", note: "Friends <b>" });
  assert.equal(r.status, 200);
  { const made = await r.text(); assert.ok(made.includes("20 gift keys made") && made.includes("for Friends &lt;b&gt;"), "made page names the batch, escaped");
    assert.equal([...made.matchAll(/<code class="key"[^>]*>TRIAGE-/g)].length, 20, "made page shows every new key");
    const csvLink = made.match(/batch=([0-9a-f]+)&amp;format=csv/); assert.ok(csvLink, "made page links its CSV"); }
  assert.equal(await genv.FOUNDERS.get("sold"), "3", "gift keys never take a founder number");
  r = await gpost({ count: "3", note: "Press" });
  const gpage = await (await gget("")).text();
  assert.ok(gpage.includes("Friends &lt;b&gt; · 20") && gpage.includes("Press · 3") && gpage.includes("Gift #21–23"), "both batches listed, escaped, numbered on");
  const gkeys = [...gpage.matchAll(/<code class="key"[^>]*>(TRIAGE-[^<]+)<\/code>/g)].map(m => m[1]);
  assert.equal(gkeys.length, 23); assert.equal(new Set(gkeys).size, 23, "every key different");
  for (const k of gkeys) { const d = await verify(pub, k); assert.equal(d.plan, "pro"); assert.equal(d.updatesUntil, "never"); assert.equal(d.founder, undefined); assert.equal(d.computers, 3); }
  const batch = gpage.match(/batch=([0-9a-f]{12})/)[1];
  const csv = await (await gget(`&batch=${batch}&format=csv`)).text();
  assert.equal(csv.split("\n")[0], "gift,key,one_tap_link,for"); assert.ok([4, 21].includes(csv.trim().split("\n").length), "a CSV row per key");
  assert.equal((await gget("&batch=nope&format=csv")).status, 404);
  // key check-ins: the apps send a hash of the key and a random install id; the tracker shows use and can revoke
  {
    const { keyHash } = await import("./src/seen.js");
    const senv = { ...genv, BETA_LIMIT: undefined };
    const checkin = (o, at) => worker.fetch(new Request("https://triage.fyi/api/license/seen", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(o) }), senv);
    const h = await keyHash(gkeys[0]);
    assert.equal(h, await keyHash("  " + gkeys[0].toLowerCase() + " "), "the hash ignores case and spaces, as the apps send it");
    assert.equal((await checkin({ k: gkeys[0], i: "abcdefgh", p: "windows" })).status, 400, "never the key itself");
    assert.equal((await checkin({ k: h, i: "x", p: "windows" })).status, 400, "an install id of 8+ characters");
    assert.equal((await checkin({ k: h, i: "abcdefgh", p: "toaster" })).status, 400, "a known platform");
    assert.ok((await (await gget("")).text()).includes("Unused"), "before any check-in: Unused");
    let o = await (await checkin({ k: h, i: "pc-one-1234", p: "windows", v: "1.0.2" })).json();
    assert.deepEqual(o, { ok: true, revoked: false, computers: 1 });
    await checkin({ k: h, i: "pc-one-1234", p: "windows", v: "1.0.2" });
    for (const [i, p] of [["mac-two-123", "mac"], ["phone-a-123", "iphone"], ["phone-b-123", "android"], ["pc-three-12", "windows"]]) o = await (await checkin({ k: h, i, p })).json();
    assert.equal(o.computers, 3, "phones don't count, the same install twice is one");
    o = await (await checkin({ k: h, i: "pc-four-123", p: "windows" })).json();
    assert.equal(o.computers, 4, "a fourth computer is counted (the app shows a note; nothing blocks it)");
    let g = await (await gget("")).text();
    assert.ok(/Redeemed [A-Z][a-z]{2} \d+, \d{4}/.test(g) && g.includes('<span class="over">4 computers</span> · 2 phones') && g.includes("<b>1</b> redeemed"), "tracker: redeemed, over the limit, phones apart");
    // revoke from the tracker: Access + same-origin only, then the next check-in says so; Restore undoes it
    const rpost = async (o2, origin = "https://triage.fyi") => call("/api/beta/admin/revoke", form(o2, { "cf-access-jwt-assertion": await jwt({}), origin }), genv);
    assert.equal((await rpost({ key: gkeys[0], on: "1" }, "https://evil.example")).status, 403, "revoke: cross-site post");
    assert.equal((await rpost({ key: "nonsense", on: "1" })).status, 400, "revoke: a real key");
    assert.equal((await rpost({ key: gkeys[0], on: "1", back: "gifts" })).status, 303);
    assert.equal((await (await checkin({ k: h, i: "pc-one-1234", p: "windows" })).json()).revoked, true, "the apps hear it");
    g = await (await gget("")).text();
    assert.ok(g.includes('<span class="st revoked">revoked</span>') && g.includes(">Restore</button>"), "tracker: shown revoked, with Restore");
    await rpost({ key: gkeys[0], on: "0" });
    assert.equal((await (await checkin({ k: h, i: "pc-one-1234", p: "windows" })).json()).revoked, false, "restored");
  }
  const { renewal } = await import("./src/index.js");
  assert.equal((await renewal(priv, { key: gkeys[0] }, new Date())).error, "this key already has every update", "no $19 renewal of a gift key");
}

// the daily summary: 8:00 New York only, once a day, only when someone waits
s0 = sent.length;
assert.equal(await betaDigest(env, mail, new Date("2026-12-08T12:00:00Z")), null, "7am in December: not yet");
assert.equal(await betaDigest(env, mail, new Date("2026-12-08T13:01:00Z")), null, "8:01: not the minute");
assert.equal(await betaDigest(env, mail, new Date("2026-12-08T13:00:00Z")), 2, "8:00 EST: three@ and the odd one");
assert.equal(sent.at(-1).subject, "Triage beta: 2 waiting"); assert.ok(sent.at(-1).text.includes("https://triage.fyi/api/beta/admin?show=pending"));
assert.equal(await betaDigest(env, mail, new Date("2026-12-08T13:00:30Z")), null, "once a day");
assert.equal(await betaDigest(env, mail, new Date("2026-07-08T12:00:00Z")), 2, "8:00 EDT in summer");
assert.equal(await betaDigest({ ...env, BETA: kv() }, mail, new Date("2026-12-09T13:00:00Z")), null, "nobody waiting: no email");

// per-IP limit; the scheduled handler is wired; the /api/license/beta spelling
resetBetaLimits();
const e2 = { ...env, BETA: kv() };
const codes = [];
for (let i = 0; i < 7; i++) codes.push((await call("/api/beta", { method: "POST", headers: { "content-type": "application/json", "cf-connecting-ip": "10.9.9.9" },
  body: JSON.stringify({ email: `n${i}@example.com`, computer: "mac", phone: "none", turnstile: "good-token" }) }, e2)).status);
assert.deepEqual(codes, [200, 200, 200, 200, 200, 429, 429], "5 an hour per IP");
let lim = 0; const e3 = { ...env, BETA: kv(), BETA_LIMIT: { limit: async () => ({ success: ++lim <= 1 }) } };
resetBetaLimits();
assert.equal((await ask({ email: "r1@example.com", computer: "mac", phone: "none" }, e3)).status, 200);
assert.equal((await ask({ email: "r2@example.com", computer: "mac", phone: "none" }, e3)).status, 429, "the rate-limit binding is honoured");
let waited; await worker.scheduled({ scheduledTime: Date.parse("2026-12-08T13:00:00Z") }, { ...env, BETA: kv() }, { waitUntil: (p) => { waited = p; } }); await waited;
r = await call("/api/license/beta", { method: "POST", headers: { "content-type": "application/json", "cf-connecting-ip": "10.8.8.8" }, body: JSON.stringify({ email: "alias@example.com", computer: "mac", phone: "none", turnstile: "good-token" }) });
assert.equal(r.status, 200, "the /api/license/beta spelling");

globalThis.fetch = realFetch;
console.log("beta requests, approve links, Access tracker, waitlist opt-in, launch, digest ok:", JSON.stringify(md));
