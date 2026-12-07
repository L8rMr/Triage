// POST /api/beta  {"email": "…"}  → emails a free beta key (Pro until the beta ends, then free + 40% off Founder's Lifetime)
//
// Off unless BETA_OPEN = "true". At most BETA_CAP keys in all, one per email address, a few per IP an hour. No captcha:
// a hidden "website" field on the form catches bots that fill in everything (they get a polite 200 and no email).
// Needs the BETA KV namespace (counts sign-ups and remembers who already has a key). See ../README.md.
import { importPrivate, sign, idHash, parse, describe, activateURL, BETA_ENDS } from "./license.js";

const json = (o, status, cors) => new Response(JSON.stringify(o), { status, headers: { ...cors, "content-type": "application/json" } });
const hex = (buf) => [...new Uint8Array(buf)].map(b => b.toString(16).padStart(2, "0")).join("");
const esc = (s) => String(s).replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));

export const betaCap = (env) => Math.max(0, Number(env.BETA_CAP ?? 500) || 0);
export const betaEnds = (env) => /^\d{4}-\d{2}-\d{2}$/.test(env.BETA_ENDS ?? "") ? env.BETA_ENDS : BETA_ENDS;
export const OFFER_URL = "https://triage.fyi/beta/thanks/";
const GET_URL = "https://triage.fyi/get/";
const BUGS = "hello@triage.fyi";

// per-IP limit: the Workers rate-limit binding when there is one (BETA_LIMIT), else per isolate (best effort)
const counts = new Map();
async function limited(env, key, n, windowSec) {
  if (env.BETA_LIMIT?.limit) { try { return !(await env.BETA_LIMIT.limit({ key })).success; } catch { /* fall through */ } }
  const w = Math.floor(Date.now() / (windowSec * 1000)), k = `${key}#${w}`;
  const c = (counts.get(k) ?? 0) + 1;
  counts.set(k, c);
  if (counts.size > 5000) for (const old of counts.keys()) { if (!old.endsWith(`#${w}`)) counts.delete(old); }
  return c > n;
}
export function resetBetaLimits() { counts.clear(); }

const EMAIL = /^[^\s@<>()",;:]{1,64}@[^\s@<>()",;:]+\.[^\s@<>()",;:]{2,}$/;

export async function beta(request, env, sendMail) {
  const allowed = String(env.SITE_ORIGIN ?? "https://triage.fyi").split(",").map(s => s.trim()).filter(Boolean);
  const asked = request.headers.get("origin");
  const cors = { "access-control-allow-origin": allowed.includes(asked) ? asked : allowed[0], "access-control-allow-methods": "POST, OPTIONS",
    "access-control-allow-headers": "content-type", vary: "Origin" };
  if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: cors });
  if (request.method !== "POST") return json({ ok: false, error: "POST {\"email\": …}" }, 405, cors);
  if (env.BETA_OPEN !== "true") return json({ ok: false, closed: true, error: "The beta isn't taking sign-ups right now." }, 403, cors);
  if (!env.BETA) return json({ ok: false, error: "The beta isn't set up on this server yet." }, 503, cors);

  const raw = await request.text();
  if (raw.length > 2048) return json({ ok: false, error: "Too big" }, 413, cors);
  let o = {};
  try { o = (request.headers.get("content-type") ?? "").includes("application/x-www-form-urlencoded") ? Object.fromEntries(new URLSearchParams(raw)) : JSON.parse(raw); }
  catch { return json({ ok: false, error: "Send {\"email\": …}" }, 400, cors); }
  // the honeypot: people never see this field, so anything in it is a bot. Look like it worked; send nothing.
  if (String(o.website ?? "").trim()) return json({ ok: true, sent: true }, 200, cors);

  const ip = request.headers.get("cf-connecting-ip") ?? "local";
  if (await limited(env, `beta:${ip}`, 5, 3600)) return json({ ok: false, error: "That's a lot of sign-ups from here. Try again in an hour." }, 429, cors);

  const email = String(o.email ?? "").trim();
  if (email.length > 254 || !EMAIL.test(email)) return json({ ok: false, error: "That address doesn't look right." }, 400, cors);
  const who = "email:" + hex(await crypto.subtle.digest("SHA-256", new TextEncoder().encode("triage-beta-v1:" + email.toLowerCase())));
  if (await env.BETA.get(who)) return json({ ok: true, already: true }, 200, cors);   // one key per address; never a second email

  const cap = betaCap(env), taken = Number((await env.BETA.get("count")) ?? 0);
  if (taken >= cap) return json({ ok: false, full: true, error: "The beta is full. Thank you for wanting in." }, 410, cors);

  const ends = betaEnds(env);
  const key = await sign(await importPrivate(env.LICENSE_PRIVATE_KEY),
    { plan: "beta", issued: new Date(), updatesUntil: new Date(ends + "T00:00:00Z"), id: await idHash("beta:" + email) });
  await sendMail(env, email, "Your Triage beta key", betaText(key), betaHTML(key));
  await env.BETA.put(who, "1");
  await env.BETA.put("count", String(taken + 1));
  return json({ ok: true, sent: true, ends }, 200, cors);
}

const pretty = (iso) => new Date(iso + "T00:00:00Z").toLocaleDateString("en-US", { month: "long", day: "numeric", year: "numeric", timeZone: "UTC" });

export function betaText(key) {
  const d = describe(parse(key)), ends = pretty(d.betaEnds);
  return [
    "Welcome to the Triage beta.",
    "",
    `Your key turns on everything in Triage Pro, on up to ${d.computers} computers and all your phones, until ${ends}.`,
    "",
    "1. Get the apps (Mac, Windows, iPhone, Android): " + GET_URL,
    "2. Unlock Triage (one tap, on the computer or phone that has Triage):",
    activateURL(key),
    "",
    "Or paste the key in Triage › Settings › License:",
    key,
    "",
    `What we ask: when something breaks, looks wrong or confuses you, tell us. Reply to this email or write to ${BUGS}. A screenshot helps.`,
    "",
    `After ${ends}, Triage keeps working on the free plan, and you'll get 40% off Founder's Lifetime as a thank-you.`,
  ].join("\n");
}

export function betaHTML(key) {
  const d = describe(parse(key)), ends = pretty(d.betaEnds), link = activateURL(key);
  const font = "font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Helvetica,Arial,sans-serif";
  const p = (t, extra = "") => `<tr><td style="padding:14px 0 0;${font};font-size:15px;line-height:1.5;color:#33404a;${extra}">${t}</td></tr>`;
  return `<!DOCTYPE html><html><body style="margin:0;padding:0;background:#ffffff">
<table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0"><tr><td align="center" style="padding:28px 16px">
<table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0" style="max-width:560px">
<tr><td style="${font};font-size:26px;font-weight:700;color:#0c1d3e">Welcome to the Triage beta.</td></tr>
${p(`Your key turns on everything in Triage Pro, on up to ${d.computers} computers and all your phones, until <b>${esc(ends)}</b>.`)}
${p(`First, get the apps: <a href="${GET_URL}" style="color:#007a69">triage.fyi/get</a> (Mac, Windows, iPhone, Android).`)}
<tr><td style="padding:18px 0 6px">
  <table role="presentation" cellspacing="0" cellpadding="0" border="0"><tr>
    <td style="border-radius:12px;background:#00b49b">
      <a href="${esc(link)}" style="display:inline-block;padding:16px 34px;${font};font-size:19px;font-weight:700;color:#06163a;text-decoration:none;border-radius:12px">Unlock Triage</a>
    </td></tr></table>
  <p style="margin:10px 0 0;${font};font-size:13px;color:#5b6670">Open this email on the computer or phone that has Triage, then tap the button.</p>
</td></tr>
<tr><td style="padding:10px 0 6px;${font};font-size:13px;color:#5b6670">Or paste the key yourself (Triage › Settings › License):</td></tr>
<tr><td style="padding:12px 14px;background:#f2f4f5;border-radius:8px;font-family:Menlo,Consolas,monospace;font-size:13px;line-height:1.6;color:#0c1d3e;word-break:break-all">${esc(key)}</td></tr>
${p(`<b>What we ask:</b> when something breaks, looks wrong or confuses you, tell us. Reply to this email or write to <a href="mailto:${BUGS}" style="color:#007a69">${BUGS}</a>. A screenshot helps.`, "padding-top:24px")}
${p(`After ${esc(ends)}, Triage keeps working on the free plan, and you'll get 40% off Founder's Lifetime as a thank-you.`, "color:#5b6670;font-size:13px")}
</table></td></tr></table></body></html>`;
}

