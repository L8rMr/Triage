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

// MARK: POST /api/beta (approve mode), approve links, the tracker, the waitlist, launch day, the daily summary

const sent = [];
const realFetch = globalThis.fetch;
globalThis.fetch = async (url, init = {}) => {
  if (String(url).includes("resend.com")) { sent.push(JSON.parse(init.body)); return Response.json({ id: "e1" }); }
  return new Response("not found", { status: 404 });
};
const kv = () => { const m = new Map(), meta = new Map(); return { m,
  get: async (k) => m.get(k) ?? null,
  put: async (k, v, o) => { m.set(k, v); if (o?.metadata) meta.set(k, o.metadata); },
  list: async ({ prefix = "" } = {}) => ({ keys: [...m.keys()].filter(k => k.startsWith(prefix)).map(name => ({ name, metadata: meta.get(name) })), list_complete: true }) }; };
const SECRET = "s3cret-for-tests";
const env = { LICENSE_PRIVATE_KEY: privateKey, EMAIL_API_KEY: "re_x", BETA_OPEN: "true", BETA_MODE: "approve", BETA_CAP: "2", BETA: kv(),
  SITE_ORIGIN: "https://triage.fyi", ALERT_EMAIL: "alen@example.com", BETA_ADMIN_SECRET: SECRET };
let ip = 0;
const call = (path, init = {}, e = env) => worker.fetch(new Request("https://triage.fyi" + path, init), e);
const ask = (body, e = env, headers = {}) => call("/api/beta", { method: "POST",
  headers: { "content-type": "application/json", "cf-connecting-ip": `10.0.0.${++ip}`, origin: "https://triage.fyi", ...headers },
  body: typeof body === "string" ? body : JSON.stringify(body) }, e);
const form = (o) => ({ method: "POST", headers: { "content-type": "application/x-www-form-urlencoded" }, body: new URLSearchParams(o).toString() });
const mac = (k, m) => crypto.subtle.importKey("raw", new TextEncoder().encode(k), { name: "HMAC", hash: "SHA-256" }, false, ["sign"])
  .then(key => crypto.subtle.sign("HMAC", key, new TextEncoder().encode(m))).then(b => Buffer.from(b).toString("hex"));
const adminSig = await mac(SECRET, "admin");

let r = await ask({ email: "a@example.com", computer: "mac", phone: "iphone" }, { ...env, BETA_OPEN: "false" });
assert.equal(r.status, 403, "closed unless BETA_OPEN"); assert.equal(sent.length, 0);
r = await ask({ email: "a@example.com", computer: "mac", phone: "iphone" }, { ...env, BETA: undefined });
assert.equal(r.status, 503, "no KV, no sign-ups");
assert.equal((await ask({ email: "a@example.com", phone: "iphone" })).status, 400, "computer is required");
assert.equal((await ask({ email: "a@example.com", computer: "mac", phone: "blackberry" })).status, 400, "phone must be one of three");

// a request: stored as pending, Alen gets one email with an Approve link, the applicant gets nothing
r = await ask({ email: "Tester@Example.com", computer: "mac", phone: "iphone" });
assert.equal(r.status, 200, await r.clone().text());
assert.deepEqual(await r.json(), { ok: true, pending: true });
assert.equal(r.headers.get("access-control-allow-origin"), "https://triage.fyi");
assert.equal(sent.length, 1, "only the alert");
assert.deepEqual(sent[0].to, ["alen@example.com"]);
assert.equal(sent[0].subject, "Beta request: Tester@Example.com — Mac + iPhone");
const approveURL = sent[0].text.match(/https:\/\/triage\.fyi\/api\/beta\/approve\?\S+/)[0];
assert.equal(approveURL, `https://triage.fyi/api/beta/approve?e=Tester%40Example.com&sig=${await mac(SECRET, "tester@example.com")}`);
assert.match(sent[0].html, />Approve<\/a>/);
assert.ok(sent[0].html.includes(`/api/beta/admin?sig=${adminSig}`), "the footer links the tracker");
assert.equal(env.BETA.m.get("approved"), undefined, "a request isn't a key");

r = await ask({ email: "tester@example.com", computer: "windows", phone: "none" });   // same address, any case
assert.deepEqual(await r.json(), { ok: true, already: true, status: "pending" }); assert.equal(sent.length, 1);
r = await ask({ email: "bot@example.com", computer: "mac", phone: "none", website: "http://spam" });   // honeypot
assert.equal(r.status, 200); assert.equal(sent.length, 1);
assert.equal([...env.BETA.m.keys()].filter(k => k.startsWith("app:")).length, 1, "the bot left nothing behind");
for (const bad of ["", "nope", "a@b", "<a@b.co>", "x".repeat(250) + "@example.com"]) assert.equal((await ask({ email: bad, computer: "mac", phone: "none" })).status, 400);
assert.equal((await ask("{not json")).status, 400);

// GET only shows a confirm page (a mail scanner prefetching the link approves nothing)
r = await worker.fetch(new Request(approveURL), env);
assert.equal(r.status, 200); let page = await r.text();
assert.match(page, /Approve and send the key/); assert.match(page, /Mac \+ iPhone/);
assert.equal(r.headers.get("referrer-policy"), "no-referrer");
assert.equal(sent.length, 1, "GET sends nothing");
// a bad or missing signature
assert.equal((await worker.fetch(new Request(approveURL.replace(/sig=../, "sig=00")), env)).status, 403);
assert.equal((await call(`/api/beta/approve?e=other%40example.com&sig=${await mac(SECRET, "tester@example.com")}`)).status, 403, "a sig is for one address");
assert.equal((await call("/api/beta/approve", form({ e: "nobody@example.com", sig: await mac(SECRET, "nobody@example.com") }))).status, 404);
assert.equal((await worker.fetch(new Request(approveURL), { ...env, BETA_ADMIN_SECRET: undefined })).status, 503, "no secret, no approving");
// POST approves: key minted, welcome email, status approved
r = await call("/api/beta/approve", form({ e: "Tester@Example.com", sig: await mac(SECRET, "tester@example.com") }));
assert.equal(r.status, 200); assert.match(await r.text(), /on its way/);
assert.equal(sent.length, 2); assert.deepEqual(sent[1].to, ["Tester@Example.com"]); assert.match(sent[1].subject, /beta key/);
const mk = sent[1].text.match(/TRIAGE-[A-Z2-7-]+/)[0];
const md = await verify(pub, mk);
assert.equal(md.plan, "beta"); assert.equal(md.betaEnds, "2027-03-31"); assert.equal(md.id, d.id, "the id is a hash of the address, any case");
assert.ok(sent[1].text.includes("https://triage.fyi/activate#" + mk) && sent[1].text.includes("hello@triage.fyi") && sent[1].text.includes("https://triage.fyi/get/"));
assert.ok(!/\?key=/.test(sent[1].html + sent[1].text), "the key never rides in a query string");
assert.equal(env.BETA.m.get("approved"), "1");
// idempotent: again (POST or GET) sends nothing and says so
r = await call("/api/beta/approve", form({ e: "tester@example.com", sig: await mac(SECRET, "tester@example.com") }));
assert.match(await r.text(), /Already approved/); assert.equal(sent.length, 2);
assert.match(await (await worker.fetch(new Request(approveURL), env)).text(), /Already approved/);
assert.deepEqual(await (await ask({ email: "tester@example.com", computer: "mac", phone: "iphone" })).json(), { ok: true, already: true, status: "approved" });

// the cap counts approved keys: requests still come in, approving past it is refused
await ask({ email: "two@example.com", computer: "windows", phone: "android" });
await ask({ email: "three@example.com", computer: "both", phone: "none" });
assert.equal(sent.at(-1).subject, "Beta request: three@example.com — Mac + Windows, no phone");
r = await call("/api/beta/approve", form({ e: "two@example.com", sig: await mac(SECRET, "two@example.com"), back: "1" }));
assert.equal(r.status, 303, "from the tracker: straight back to it"); assert.equal(r.headers.get("location"), `https://triage.fyi/api/beta/admin?sig=${adminSig}`);
const before = sent.length;
r = await call("/api/beta/approve", form({ e: "three@example.com", sig: await mac(SECRET, "three@example.com") }));
assert.equal(r.status, 409, "over BETA_CAP"); assert.equal(sent.length, before);

// the waitlist: stored, one per address, honeypot, no email
const wl = (body, h = {}) => call("/api/waitlist", { method: "POST", headers: { "content-type": "application/json", "cf-connecting-ip": `10.1.0.${++ip}`, ...h }, body: JSON.stringify(body) });
const sentBefore = sent.length;
assert.deepEqual(await (await wl({ email: "fan@example.com" })).json(), { ok: true });
assert.deepEqual(await (await wl({ email: "FAN@example.com" })).json(), { ok: true, already: true });
assert.equal((await wl({ email: "spam@example.com", website: "x" })).status, 200);
assert.equal((await wl({ email: "nope" })).status, 400);
await wl({ email: "fan2@example.com" });
assert.equal([...env.BETA.m.keys()].filter(k => k.startsWith("wl:")).length, 2); assert.equal(sent.length, sentBefore, "joining sends nothing");
assert.equal((await call("/api/waitlist", { method: "OPTIONS", headers: { origin: "https://triage.fyi" } })).status, 204);

// the tracker: signed link only; both tabs; filters; CSV
assert.equal((await call("/api/beta/admin?sig=nope")).status, 403);
assert.equal((await call("/api/beta/admin")).status, 403);
assert.equal((await call(`/api/beta/admin?sig=${adminSig}`, {}, { ...env, BETA_ADMIN_SECRET: undefined })).status, 503);
assert.equal((await call(`/api/beta/admin?sig=${await mac("another-secret", "admin")}`)).status, 403, "a sig from another secret");
page = await (await call(`/api/beta/admin?sig=${adminSig}`)).text();
assert.match(page, /tester@example\.com|Tester@Example\.com/); assert.match(page, /three@example\.com/); assert.match(page, /Download CSV/);
assert.equal((page.match(/>Approve<\/button>/g) ?? []).length, 1, "an Approve button for each pending one");
assert.ok(!(await (await call(`/api/beta/admin?sig=${adminSig}&show=approved`)).text()).includes("three@example.com"), "filtered to approved");
assert.ok((await (await call(`/api/beta/admin?sig=${adminSig}&show=pending`)).text()).includes("three@example.com"));
r = await call(`/api/beta/admin?sig=${adminSig}&format=csv`);
assert.match(r.headers.get("content-type"), /text\/csv/); const csv = await r.text();
assert.equal(csv.split("\n")[0], "email,computer,phone,applied,status,approved"); assert.equal(csv.trim().split("\n").length, 4);
page = await (await call(`/api/beta/admin?sig=${adminSig}&tab=waitlist`)).text();
assert.match(page, /fan@example\.com/); assert.match(page, /Send the launch email to 2/);
assert.equal((await (await call(`/api/beta/admin?sig=${adminSig}&tab=waitlist&format=csv`)).text()).split("\n")[0], "email,joined,launch_email_sent");
// a sneaky address is escaped in the tracker
r = await ask({ email: "x'onmouseover=alert&a@ex.com", computer: "mac", phone: "none" });
assert.equal(r.status, 200, "an odd but valid address is accepted");
page = await (await call(`/api/beta/admin?sig=${adminSig}`)).text();
assert.ok(!page.includes("x'onmouseover") && page.includes("x&#39;onmouseover=alert&amp;a@ex.com"), "and escaped in the tracker");

// launch day: confirm required, signed, once per address
const launchURL = `/api/beta/admin/launch?sig=${adminSig}`;
assert.equal((await call(launchURL, form({ confirm: "nah" }))).status, 400);
assert.equal((await call(`/api/beta/admin/launch?sig=bad`, form({ confirm: "SEND" }))).status, 403);
let n = sent.length;
r = await call(launchURL, form({ confirm: "SEND" }));
assert.match(await r.text(), /<b>2<\/b> sent/); assert.equal(sent.length, n + 2);
assert.equal(sent.at(-1).subject, "Triage is out"); assert.ok(sent.at(-1).text.includes("https://triage.fyi/get/"));
n = sent.length;
r = await call(launchURL, form({ confirm: "SEND" }));
assert.match(await r.text(), /<b>0<\/b> sent/); assert.equal(sent.length, n, "nobody gets it twice");

// the daily summary: 8am New York only, only when someone waits
const { betaDigest } = await import("./src/beta.js");
const mail = async (e, to, subject, text, html) => sent.push({ to: [to], subject, text, html });
n = sent.length;
assert.equal(await betaDigest(env, mail, new Date("2026-12-08T12:00:00Z")), null, "7am in December: not yet");
assert.equal(await betaDigest(env, mail, new Date("2026-12-08T13:00:00Z")), 2, "8am EST: three@ and the sneaky one");
assert.equal(sent.at(-1).subject, "Triage beta: 2 waiting"); assert.ok(sent.at(-1).text.includes(`sig=${adminSig}`));
assert.equal(await betaDigest(env, mail, new Date("2026-07-08T12:00:00Z")), 2, "8am EDT in summer");
const quiet = { ...env, BETA: kv() };
assert.equal(await betaDigest(quiet, mail, new Date("2026-12-08T13:00:00Z")), null, "nobody waiting: no email");

// open mode still mints at once (and counts toward the cap)
resetBetaLimits();
const e2 = { ...env, BETA: kv(), BETA_MODE: "open", BETA_CAP: "100", BETA_ENDS: "2027-01-31" };
n = sent.length;
r = await ask({ email: "short@example.com" }, e2);
assert.equal(r.status, 200); assert.equal(sent.length, n + 1);
assert.equal((await verify(pub, sent.at(-1).text.match(/TRIAGE-[A-Z2-7-]+/)[0])).betaEnds, "2027-01-31");
// per-IP limit
const codes = [];
for (let i = 0; i < 7; i++) codes.push((await call("/api/beta", { method: "POST", headers: { "content-type": "application/json", "cf-connecting-ip": "10.9.9.9" },
  body: JSON.stringify({ email: `n${i}@example.com`, computer: "mac", phone: "none" }) })).status);
assert.deepEqual(codes, [200, 200, 200, 200, 200, 429, 429], "5 an hour per IP");
// the scheduled handler is wired
let waited; await worker.scheduled({ scheduledTime: Date.parse("2026-12-08T13:00:00Z") }, env, { waitUntil: (p) => { waited = p; } }); await waited;
r = await call("/api/license/beta", { method: "POST", headers: { "content-type": "application/json", "cf-connecting-ip": "10.8.8.8" }, body: JSON.stringify({ email: "alias@example.com", computer: "mac", phone: "none" }) });
assert.equal(r.status, 200, "the /api/license/beta spelling");

globalThis.fetch = realFetch;
console.log("beta requests, approve, tracker, waitlist, launch, digest ok:", JSON.stringify(md));
