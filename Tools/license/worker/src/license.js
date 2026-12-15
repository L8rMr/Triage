// Triage license keys: one format for the Mac app, the Windows app, the CLI and the Worker.
//
// A key is 80 bytes, written in base32 (A–Z, 2–7) in groups of 8 after "TRIAGE-":
//
//   payload (16 bytes)                                   signature (64 bytes)
//   ┌────┬──────┬───────────┬────────┬────────┬─────────┬────────────────────────────────┐
//   │ v1 │ plan │ computers │ people │ issued │ updates │ id (8)  │ Ed25519(payload)          │
//   └────┴──────┴───────────┴────────┴────────┴─────────┴─────────┴──────────────────────────┘
//   issued / updates: days since 2024-01-01 (UTC), big-endian uint16
//   id: first 8 bytes of SHA-256("triage-license-v1:" + lowercased email), or of "...:appstore:" + original transaction id
//
// Beta keys (plan 6) are format version 2: byte 0 is 2, and bytes 6–7 are the day the beta ends instead of an
// updates-until date. Builds from before betas existed only take version 1, so they turn a beta key down whole
// (they would otherwise read an unknown plan as Pro). Newer builds refuse any plan byte they don't know.
//
// The apps hold only the public key and check keys offline. Nothing ever phones home to check one.
// Uses WebCrypto only, so the same file runs in a Cloudflare Worker and in Node 20+.

export const PLANS = { pro: 1, family: 2, appstore: 3, test: 4, lifetime: 5, beta: 6 };
export const PLAN_NAMES = { 1: "pro", 2: "family", 3: "appstore", 4: "test", 5: "lifetime", 6: "beta" };
/// Seats per plan: one person and up to 3 computers; Family is 5 people and 10 computers. Phones are unlimited.
/// test: a sandbox (TestFlight) purchase on a staging Worker; the apps only honor it until its updates-until date.
/// lifetime: Founder's Lifetime ($59, the first 1,000 buyers): Pro's seats, every update forever. Its updates-until is
/// NEVER (0xFFFF), and the last 2 bytes of its id carry the founder number (1…1000).
/// beta: a free tester key. Pro's seats until the beta ends (bytes 6–7, default BETA_ENDS), then the apps go free and
/// offer 40% off Founder's Lifetime. Version 2 only, so builds that don't know betas refuse it.
export const SEATS = { pro: [3, 1], family: [10, 5], appstore: [3, 1], test: [3, 1], lifetime: [3, 1], beta: [3, 1] };
export const BETA_ENDS = "2027-03-31";
/// The format version a plan's keys carry.
export const versionOf = (plan) => plan === "beta" || plan === PLANS.beta ? 2 : 1;
export const NEVER = 0xffff;
export const EPOCH = Date.UTC(2024, 0, 1);
const DAY = 86400000;
const ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";

export function toDays(date) { return Math.max(0, Math.min(0xffff, Math.floor((date.getTime() - EPOCH) / DAY))); }
export function fromDays(n) { return new Date(EPOCH + n * DAY); }

export function base32(bytes) {
  let out = "", bits = 0, value = 0;
  for (const b of bytes) {
    value = (value << 8) | b; bits += 8;
    while (bits >= 5) { out += ALPHABET[(value >>> (bits - 5)) & 31]; bits -= 5; }
  }
  if (bits > 0) out += ALPHABET[(value << (5 - bits)) & 31];
  return out;
}

export function unbase32(s) {
  const out = []; let bits = 0, value = 0;
  for (const c of s) {
    const i = ALPHABET.indexOf(c);
    if (i < 0) return null;
    value = (value << 5) | i; bits += 5;
    if (bits >= 8) { out.push((value >>> (bits - 8)) & 0xff); bits -= 8; }
  }
  return new Uint8Array(out);
}

/// "TRIAGE-ABCDEFGH-…": easy to read aloud, easy to paste with or without the dashes.
export function format(bytes) {
  return "TRIAGE-" + base32(bytes).match(/.{1,8}/g).join("-");
}

/// Forgiving: any case, spaces, dashes, the prefix or not, and 0/1/8 typed for O/I/B.
export function parse(text) {
  let s = String(text).toUpperCase().replace(/[^A-Z0-9]/g, "").replace(/0/g, "O").replace(/1/g, "I").replace(/8/g, "B");
  if (s.length === 134 && s.startsWith("TRIAGE")) s = s.slice(6);
  if (s.length !== 128) return null;
  const b = unbase32(s);
  return b && b.length === 80 ? b : null;
}

/// The one-tap link in the receipt email. The key rides in the fragment (after #), which browsers never send to a
/// server, so it stays out of every log. The page there hands it to the app (triage://license?key=…), or shows it to copy.
export const ACTIVATE_URL = "https://triage.fyi/activate";
export function activateURL(key) { return `${ACTIVATE_URL}#${key}`; }

export async function idHash(who) {
  const d = new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode("triage-license-v1:" + String(who).trim().toLowerCase())));
  return d.slice(0, 8);
}

export function payload({ plan = "pro", computers, people, issued = new Date(), updatesUntil, id, serial }) {
  const p = PLANS[plan];
  if (!p) throw new Error("plan must be one of " + Object.keys(PLANS).join(", "));
  const [c, n] = SEATS[plan];
  const until = updatesUntil ?? (plan === "beta" ? new Date(BETA_ENDS + "T00:00:00Z") : new Date(issued.getTime() + 365 * DAY));
  const b = new Uint8Array(16);
  b[0] = versionOf(plan); b[1] = p; b[2] = computers ?? c; b[3] = people ?? n;
  const i = toDays(issued), u = plan === "lifetime" ? NEVER : toDays(until);
  b[4] = i >> 8; b[5] = i & 255; b[6] = u >> 8; b[7] = u & 255;
  b.set(id, 8);
  if (plan === "lifetime") {
    if (!(serial >= 1 && serial <= 0xffff)) throw new Error("a lifetime key needs its founder number (serial)");
    b[14] = serial >> 8; b[15] = serial & 255;
  }
  return b;
}

export function describe(bytes) {
  const b = bytes.slice(0, 16);
  return {
    version: b[0], plan: PLAN_NAMES[b[1]] ?? "unknown", computers: b[2], people: b[3],
    issued: fromDays((b[4] << 8) | b[5]).toISOString().slice(0, 10),
    updatesUntil: ((b[6] << 8) | b[7]) === NEVER ? "never" : fromDays((b[6] << 8) | b[7]).toISOString().slice(0, 10),
    id: [...b.slice(8, 16)].map(x => x.toString(16).padStart(2, "0")).join(""),
    ...(b[1] === PLANS.lifetime ? { founder: (b[14] << 8) | b[15] } : {}),
    ...(b[1] === PLANS.beta ? { betaEnds: fromDays((b[6] << 8) | b[7]).toISOString().slice(0, 10) } : {}),
  };
}

/// The shape every app accepts: a plan it knows, in the format version that plan is minted with.
export function wellFormed(b) { return !!b && b.length === 80 && !!PLAN_NAMES[b[1]] && b[0] === versionOf(b[1]); }

/// Is a beta key still on? Pro through the whole of its last day (UTC), then free.
export function betaActive(d, now = new Date()) { return d.plan !== "beta" || now.getTime() < Date.parse(d.updatesUntil + "T00:00:00Z") + DAY; }

// Ed25519 keys travel as base64 of the raw 32 bytes (private = the seed).
const PKCS8_PREFIX = Uint8Array.from([0x30, 0x2e, 0x02, 0x01, 0x00, 0x30, 0x05, 0x06, 0x03, 0x2b, 0x65, 0x70, 0x04, 0x22, 0x04, 0x20]);
export const b64 = (u8) => btoa(String.fromCharCode(...u8));
export const unb64 = (s) => Uint8Array.from(atob(s.trim()), c => c.charCodeAt(0));

export async function importPrivate(seedB64) {
  const seed = unb64(seedB64);
  if (seed.length !== 32) throw new Error("The private key should be 32 bytes, base64");
  const der = new Uint8Array(48); der.set(PKCS8_PREFIX); der.set(seed, 16);
  return crypto.subtle.importKey("pkcs8", der, { name: "Ed25519" }, false, ["sign"]);
}

export async function importPublic(pubB64) {
  return crypto.subtle.importKey("raw", unb64(pubB64), { name: "Ed25519" }, false, ["verify"]);
}

export async function sign(privateKey, fields) {
  const p = payload(fields);
  const sig = new Uint8Array(await crypto.subtle.sign({ name: "Ed25519" }, privateKey, p));
  const out = new Uint8Array(80); out.set(p); out.set(sig, 16);
  return format(out);
}

/// Sign an exact 16-byte payload (renewals copy an old key's payload and move its updates-until).
export async function signPayload(privateKey, p) {
  const sig = new Uint8Array(await crypto.subtle.sign({ name: "Ed25519" }, privateKey, p));
  const out = new Uint8Array(80); out.set(p); out.set(sig, 16);
  return format(out);
}

/// Did this private key sign that key? Ed25519 signatures are deterministic, so re-signing the payload gives back the
/// very same signature only if it's ours. (The Worker holds the private key, not the public one.)
export async function signedBy(privateKey, text) {
  const b = parse(text);
  if (!wellFormed(b)) return null;
  const sig = new Uint8Array(await crypto.subtle.sign({ name: "Ed25519" }, privateKey, b.slice(0, 16)));
  let d = 0; for (let i = 0; i < 64; i++) d |= sig[i] ^ b[16 + i];
  return d === 0 ? b : null;
}

export async function verify(publicKey, text) {
  const b = parse(text);
  if (!wellFormed(b)) return null;
  const ok = await crypto.subtle.verify({ name: "Ed25519" }, publicKey, b.slice(16), b.slice(0, 16));
  return ok ? describe(b) : null;
}

export async function generate() {
  const k = await crypto.subtle.generateKey({ name: "Ed25519" }, true, ["sign", "verify"]);
  const pkcs8 = new Uint8Array(await crypto.subtle.exportKey("pkcs8", k.privateKey));
  const raw = new Uint8Array(await crypto.subtle.exportKey("raw", k.publicKey));
  return { privateKey: b64(pkcs8.slice(16)), publicKey: b64(raw) };
}
