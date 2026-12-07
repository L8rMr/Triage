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

// MARK: POST /api/beta

const sent = [];
const realFetch = globalThis.fetch;
globalThis.fetch = async (url, init = {}) => {
  if (String(url).includes("resend.com")) { sent.push(JSON.parse(init.body)); return Response.json({ id: "e1" }); }
  return new Response("not found", { status: 404 });
};
const kv = () => { const m = new Map(); return { m, get: async (k) => m.get(k) ?? null, put: async (k, v) => { m.set(k, v); } }; };
const env = { LICENSE_PRIVATE_KEY: privateKey, EMAIL_API_KEY: "re_x", BETA_OPEN: "true", BETA_CAP: "2", BETA: kv(), SITE_ORIGIN: "https://triage.fyi" };
let ip = 0;
const ask = (body, e = env, headers = {}) => worker.fetch(new Request("https://triage.fyi/api/beta", { method: "POST",
  headers: { "content-type": "application/json", "cf-connecting-ip": `10.0.0.${++ip}`, origin: "https://triage.fyi", ...headers },
  body: typeof body === "string" ? body : JSON.stringify(body) }), e);

let r = await ask({ email: "a@example.com" }, { ...env, BETA_OPEN: "false" });
assert.equal(r.status, 403, "closed unless BETA_OPEN"); assert.equal(sent.length, 0);
r = await ask({ email: "a@example.com" }, { ...env, BETA: undefined });
assert.equal(r.status, 503, "no KV, no sign-ups");

r = await ask({ email: "Tester@Example.com" });
assert.equal(r.status, 200, await r.clone().text());
assert.equal(r.headers.get("access-control-allow-origin"), "https://triage.fyi");
assert.equal(sent.length, 1); assert.deepEqual(sent[0].to, ["Tester@Example.com"]); assert.match(sent[0].subject, /beta/i);
const mk = sent[0].text.match(/TRIAGE-[A-Z2-7-]+/)[0];
const md = await verify(pub, mk);
assert.equal(md.plan, "beta"); assert.equal(md.betaEnds, "2027-03-31");
assert.ok(sent[0].text.includes("https://triage.fyi/activate#" + mk), "one-tap unlock link");
assert.ok(sent[0].text.includes("hello@triage.fyi"), "where to send bugs");
assert.ok(sent[0].text.includes("https://triage.fyi/get/"), "where to get the apps");
assert.match(sent[0].html, /Unlock Triage<\/a>/);
assert.ok(!/\?key=/.test(sent[0].html + sent[0].text), "the key never rides in a query string");
assert.equal(md.id, d.id, "the id is a hash of the address, any case");

r = await ask({ email: "tester@example.com" });                       // same address, any case: no second email
assert.equal(r.status, 200); assert.equal((await r.json()).already, true); assert.equal(sent.length, 1);

r = await ask({ email: "bot@example.com", website: "http://spam" });  // the honeypot: looks fine, sends nothing
assert.equal(r.status, 200); assert.equal(sent.length, 1);
assert.equal(env.BETA.m.get("count"), "1", "the honeypot doesn't use up a place");

for (const bad of ["", "nope", "a@b", "<a@b.co>", "x".repeat(250) + "@example.com"]) {
  r = await ask({ email: bad });
  assert.equal(r.status, 400, `"${bad.slice(0, 20)}" refused`);
}
assert.equal((await ask("{not json")).status, 400);
r = await ask("email=form%40example.com", env, { "content-type": "application/x-www-form-urlencoded" });
assert.equal(r.status, 200, "a plain HTML form post works too"); assert.equal(sent.length, 2);

r = await ask({ email: "third@example.com" });                        // cap of 2 reached
assert.equal(r.status, 410); assert.equal((await r.json()).full, true); assert.equal(sent.length, 2);

// a short custom end date, and the per-IP limit
resetBetaLimits();
const e2 = { ...env, BETA: kv(), BETA_CAP: "100", BETA_ENDS: "2027-01-31" };
r = await ask({ email: "short@example.com" }, e2);
assert.equal((await verify(pub, sent.at(-1).text.match(/TRIAGE-[A-Z2-7-]+/)[0])).betaEnds, "2027-01-31");
const same = { "cf-connecting-ip": "10.9.9.9" };
const codes = [];
for (let i = 0; i < 7; i++) codes.push((await worker.fetch(new Request("https://triage.fyi/api/beta", { method: "POST", headers: { "content-type": "application/json", ...same },
  body: JSON.stringify({ email: `n${i}@example.com` }) }), e2)).status);
assert.deepEqual(codes, [200, 200, 200, 200, 200, 429, 429], "5 an hour per IP");

// CORS preflight, GET refused, and the /api/license/beta spelling
r = await worker.fetch(new Request("https://triage.fyi/api/beta", { method: "OPTIONS", headers: { origin: "https://triage.fyi" } }), env);
assert.equal(r.status, 204); assert.match(r.headers.get("access-control-allow-methods"), /POST/);
assert.equal((await worker.fetch(new Request("https://triage.fyi/api/beta"), env)).status, 405);
r = await worker.fetch(new Request("https://triage.fyi/api/license/beta", { method: "POST", headers: { "content-type": "application/json", "cf-connecting-ip": "10.8.8.8" }, body: JSON.stringify({ email: "alias@example.com" }) }), e2);
assert.equal(r.status, 200);

globalThis.fetch = realFetch;
console.log("POST /api/beta ok:", JSON.stringify(md));
