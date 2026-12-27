// Beta requests and the launch waitlist, with Alen's tracker. All of it lives in the BETA KV namespace.
//
//   POST /api/beta                   {email, computer: mac|windows|both, phone: iphone|android|none, turnstile}
//                                    stores a pending request; ALERT_EMAIL gets "Beta request: …" with an Approve button.
//                                    The applicant gets nothing until approved. (There is no open mode.)
//   GET  /api/beta/approve?e&exp&sig a confirm page with one button (mail scanners that follow links approve nothing)
//   POST /api/beta/approve           mints the key, sends the welcome email, marks it approved. Single use.
//   POST /api/waitlist               {email, turnstile}: the homepage's "Tell me when it's out". Stored unconfirmed, and a
//                                    confirm link goes out; only confirmed addresses get the launch email.
//   GET/POST /api/waitlist/confirm   the same one-button pattern for that link
//   /api/beta/admin*                 the tracker, approving from it, and the launch email. Behind Cloudflare Access, and
//                                    the Worker checks the Access JWT itself (access.js). No tokens in URLs.
//   cron (every minute)              sends the launch email in the background, ≤2 a second with retries, resumable;
//                                    at 8am New York, "N waiting for the beta" to ALERT_EMAIL if anyone is.
//
// Links are signed with BETA_ADMIN_SECRET: approve = HMAC("approve:" + email + ":" + exp), 14 days; waitlist confirm =
// HMAC("wl:" + email + ":" + exp), 7 days. New requests and sign-ups need a Turnstile token (TURNSTILE_SECRET; unset =
// refused), pass a hidden "website" honeypot, a per-IP limit (BETA_LIMIT) and a daily cap (BETA_DAILY_CAP,
// WAITLIST_DAILY_CAP). BETA_OPEN = "false" stops beta requests. BETA_CAP counts approved keys.
import { keyStatus, setRevoked } from "./seen.js";
import { importPrivate, sign, idHash, parse, describe, activateURL, BETA_ENDS, NEVER, fromDays } from "./license.js";
import { accessUser } from "./access.js";

const SITE = "https://triage.fyi";
const DAY = 86400000;
export const betaCap = (env) => Math.max(0, Number(env.BETA_CAP ?? 500) || 0);
export const betaEnds = (env) => /^\d{4}-\d{2}-\d{2}$/.test(env.BETA_ENDS ?? "") ? env.BETA_ENDS : BETA_ENDS;
export const OFFER_URL = SITE + "/beta/thanks/";
export const TRACKER = SITE + "/api/beta/admin";
const GET_URL = SITE + "/get/";
const BUGS = "hello@triage.fyi";
const COMPUTERS = { mac: "Mac", windows: "Windows", both: "Mac + Windows" };
const PHONES = { iphone: "iPhone", android: "Android", none: "no phone" };
export const devices = (r) => `${COMPUTERS[r.computer] ?? "?"} + ${PHONES[r.phone] ?? "?"}`.replace(" + no phone", ", no phone");

const enc = new TextEncoder();
const hex = (buf) => [...new Uint8Array(buf)].map(b => b.toString(16).padStart(2, "0")).join("");
const esc = (s) => String(s ?? "").replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
const sha = async (s) => hex(await crypto.subtle.digest("SHA-256", enc.encode(s)));

export async function hmac(secret, msg) {
  const k = await crypto.subtle.importKey("raw", enc.encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  return hex(await crypto.subtle.sign("HMAC", k, enc.encode(msg)));
}
function same(a, b) { a = String(a ?? ""); b = String(b ?? ""); if (a.length !== b.length || !a.length) return false; let d = 0; for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i); return d === 0; }

/// A link that expires: ?e=<email>&exp=<unix seconds>&sig=HMAC(kind:email:exp)
export async function signedLink(env, path, kind, email, days, now = Date.now()) {
  const exp = Math.floor(now / 1000) + days * 86400;
  return `${SITE}${path}?e=${encodeURIComponent(email)}&exp=${exp}&sig=${await hmac(env.BETA_ADMIN_SECRET, `${kind}:${email.toLowerCase()}:${exp}`)}`;
}
async function linkOK(env, kind, e, exp, sig, now = Date.now()) {
  if (!env.BETA_ADMIN_SECRET || !e || !/^\d{9,11}$/.test(String(exp ?? ""))) return "bad";
  if (!same(await hmac(env.BETA_ADMIN_SECRET, `${kind}:${String(e).toLowerCase()}:${exp}`), sig)) return "bad";
  return Number(exp) * 1000 < now ? "expired" : "ok";
}
export const approveLink = (env, email, now) => signedLink(env, "/api/beta/approve", "approve", email, 14, now);
export const confirmLink = (env, email, now) => signedLink(env, "/api/waitlist/confirm", "wl", email, 7, now);

// per-IP limit: the Workers rate-limit binding (BETA_LIMIT, a few a minute) and an hourly count per isolate (best effort)
const counts = new Map();
async function limited(env, key, n, windowSec) {
  if (env.BETA_LIMIT?.limit) { try { if (!(await env.BETA_LIMIT.limit({ key })).success) return true; } catch { /* fall through */ } }
  const w = Math.floor(Date.now() / (windowSec * 1000)), k = `${key}#${w}`;
  const c = (counts.get(k) ?? 0) + 1;
  counts.set(k, c);
  if (counts.size > 5000) for (const old of counts.keys()) { if (!old.endsWith(`#${w}`)) counts.delete(old); }
  return c > n;
}
export function resetBetaLimits() { counts.clear(); }

/// A global daily ceiling, counted in KV (eventually consistent, so it's a fence, not an exact count).
export async function overDaily(kv, name, cap, now = Date.now()) {
  const k = `day:${name}:${new Date(now).toISOString().slice(0, 10)}`;
  const n = Number((await kv.get(k)) ?? 0);
  if (n >= cap) return true;
  await kv.put(k, String(n + 1), { expirationTtl: 3 * 86400 });
  return false;
}

/// Cloudflare Turnstile. No secret set means no new sign-ups at all (rather than sign-ups with no bot check).
async function turnstileOK(env, token, ip) {
  if (!env.TURNSTILE_SECRET || !token) return false;
  const body = new FormData();
  body.append("secret", env.TURNSTILE_SECRET); body.append("response", String(token).slice(0, 2048));
  if (ip && ip !== "local") body.append("remoteip", ip);
  try {
    const r = await fetch("https://challenges.cloudflare.com/turnstile/v0/siteverify", { method: "POST", body });
    const o = await r.json();
    return o.success === true;
  } catch { return false; }
}

const EMAIL = /^[^\s@<>()",;:]{1,64}@[^\s@<>()",;:]+\.[^\s@<>()",;:]{2,}$/;
const goodEmail = (e) => e.length <= 254 && EMAIL.test(e);

// MARK: storage

const appKey = async (email) => "app:" + await sha("triage-beta-v1:" + email.toLowerCase());
const wlKey = async (email) => "wl:" + await sha("triage-waitlist-v1:" + email.toLowerCase());
async function getRec(env, key) { const v = await env.BETA.get(key); try { return v ? JSON.parse(v) : null; } catch { return null; } }
async function putRec(env, key, rec) { await env.BETA.put(key, JSON.stringify(rec), { metadata: rec }); }
export async function listRecs(env, prefix) {
  const out = []; let cursor;
  do {
    const r = await env.BETA.list({ prefix, cursor });
    for (const k of r.keys) out.push(k.metadata ?? await getRec(env, k.name));
    cursor = r.list_complete ? undefined : r.cursor;
  } while (cursor);
  return out.filter(Boolean).sort((a, b) => String(b.at).localeCompare(String(a.at)));
}
const approvedCount = async (env) => Number((await env.BETA.get("approved")) ?? 0);

// MARK: routing

export async function signups(request, env, url, sendMail) {
  const path = url.pathname.replace(/\/+$/, "").replace(/^\/api\/license\//, "/api/");
  const cors = corsFor(request, env);
  if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: cors });
  if (!env.BETA) return json({ ok: false, error: "Sign-ups aren't set up on this server yet." }, 503, cors);
  if (path === "/api/waitlist") return waitlist(request, env, cors, sendMail);
  if (path === "/api/beta") return apply(request, env, cors, sendMail);
  if (path.startsWith("/api/beta/admin")) {
    if (!env.ACCESS_TEAM_DOMAIN || !env.ACCESS_AUD) return html(page("Not set up", "<p>ACCESS_TEAM_DOMAIN and ACCESS_AUD aren't set on the Worker, so the tracker is off.</p>"), 503);
    const who = await accessUser(request, env).catch(() => null);
    if (!who) return html(page("Sign in first", "<p>The tracker is behind Cloudflare Access. Open it at triage.fyi/api/beta/admin and sign in.</p>"), 403);
    // admin POSTs only from the tracker itself (Access's cookie would ride along on a cross-site form post)
    if (request.method === "POST" && !fromTracker(request)) return html(page("Not allowed", "<p>That came from somewhere other than the tracker.</p>"), 403);
    if (path === "/api/beta/admin") return admin(request, env, url);
    if (path === "/api/beta/admin/stats") return redirect(SITE + "/admin/#traffic");
    if (path === "/api/beta/admin/approve" && request.method === "POST") return adminApprove(request, env, sendMail);
    if (path === "/api/beta/admin/launch" && request.method === "POST") return launch(request, env, who);
    if (path === "/api/beta/admin/gift" && request.method === "POST") return gift(request, env, who);
    if (path === "/api/beta/admin/revoke" && request.method === "POST") return revoke(request, env);
    return html(page("Not found", "<p>Nothing here.</p>"), 404);
  }
  if (!env.BETA_ADMIN_SECRET) return html(page("Not set up", "<p>BETA_ADMIN_SECRET isn't set on the Worker, so these links are off.</p>"), 503);
  if (path === "/api/beta/approve") return approve(request, env, url, sendMail);
  if (path === "/api/waitlist/confirm") return confirmWaitlist(request, env, url);
  return json({ ok: false, error: "Not found" }, 404, cors);
}

// The tracker's own form posts. Browsers send Origin: https://triage.fyi, or "null" when the page's referrer policy says so
// (the tracker sends no-referrer so signed links never leak); then Sec-Fetch-Site, which a page can't fake, has to say same-origin.
function fromTracker(request) {
  const origin = request.headers.get("origin");
  if (origin === SITE) return true;
  return origin === "null" && request.headers.get("sec-fetch-site") === "same-origin";
}

function corsFor(request, env) {
  const allowed = String(env.SITE_ORIGIN ?? SITE).split(",").map(s => s.trim()).filter(Boolean);
  const asked = request.headers.get("origin");
  return { "access-control-allow-origin": allowed.includes(asked) ? asked : allowed[0], "access-control-allow-methods": "POST, OPTIONS",
    "access-control-allow-headers": "content-type", vary: "Origin" };
}
const json = (o, status, cors = {}) => new Response(JSON.stringify(o), { status, headers: { ...cors, "content-type": "application/json" } });
const html = (body, status = 200) => new Response(body, { status, headers: { "content-type": "text/html; charset=utf-8", "cache-control": "no-store",
  "referrer-policy": "no-referrer", "x-robots-tag": "noindex", "x-frame-options": "DENY", "content-security-policy": "frame-ancestors 'none'" } });
const redirect = (to) => new Response(null, { status: 303, headers: { location: to, "cache-control": "no-store" } });

async function readBody(request) {
  const raw = await request.text();
  if (raw.length > 8192) return null;
  try { return (request.headers.get("content-type") ?? "").includes("application/x-www-form-urlencoded") ? Object.fromEntries(new URLSearchParams(raw)) : JSON.parse(raw); }
  catch { return null; }
}

/// What every public sign-up goes through: honeypot, Turnstile, the per-IP limit, a good address. null = carry on.
async function gate(request, env, cors, o, kind) {
  if (String(o.website ?? "").trim()) return json({ ok: true, pending: true }, 200, cors);      // a bot: look fine, keep nothing
  const ip = request.headers.get("cf-connecting-ip") ?? "local";
  if (!env.TURNSTILE_SECRET) return json({ ok: false, closed: true, error: "Sign-ups are paused for a moment. Try again later." }, 503, cors);
  if (await limited(env, `${kind}:${ip}`, 5, 3600)) return json({ ok: false, error: "That's a lot of sign-ups from here. Try again in an hour." }, 429, cors);
  if (!(await turnstileOK(env, o.turnstile ?? o["cf-turnstile-response"], ip))) return json({ ok: false, robot: true, error: "The robot check didn't pass. Reload the page and try again." }, 400, cors);
  return null;
}

// MARK: POST /api/beta

async function apply(request, env, cors, sendMail) {
  if (request.method !== "POST") return json({ ok: false, error: "POST {\"email\": …}" }, 405, cors);
  if (env.BETA_OPEN !== "true") return json({ ok: false, closed: true, error: "The beta isn't taking requests right now." }, 403, cors);
  const o = await readBody(request);
  if (!o) return json({ ok: false, error: "Send {\"email\": …}" }, 400, cors);
  const stop = await gate(request, env, cors, o, "beta");
  if (stop) return stop;
  const email = String(o.email ?? "").trim();
  if (!goodEmail(email)) return json({ ok: false, error: "That address doesn't look right." }, 400, cors);
  const computer = String(o.computer ?? "").toLowerCase(), phone = String(o.phone ?? "").toLowerCase();
  if (!COMPUTERS[computer]) return json({ ok: false, error: "Pick which computer: Mac, Windows, or both." }, 400, cors);
  if (!PHONES[phone]) return json({ ok: false, error: "Pick which phone: iPhone, Android, or none." }, 400, cors);

  const key = await appKey(email);
  const had = await getRec(env, key);
  if (had) return json({ ok: true, already: true, status: had.status }, 200, cors);   // one per address; never a second email
  if (await overDaily(env.BETA, "beta", Number(env.BETA_DAILY_CAP ?? 100))) return json({ ok: false, error: "Lots of requests today. Try again tomorrow." }, 429, cors);
  const rec = { email, computer, phone, at: new Date().toISOString(), status: "pending" };
  await putRec(env, key, rec);
  if (env.ALERT_EMAIL) {
    try { await sendMail(env, env.ALERT_EMAIL, `Beta request: ${email} — ${devices(rec)}`, await requestText(env, rec), await requestHTML(env, rec)); }
    catch (e) { console.error("beta request alert:", e); }    // stored either way; the tracker and the daily summary show it
  }
  return json({ ok: true, pending: true }, 200, cors);
}

async function mintAndSend(env, rec, sendMail) {
  const ends = betaEnds(env);
  const key = await sign(await importPrivate(env.LICENSE_PRIVATE_KEY),
    { plan: "beta", issued: new Date(), updatesUntil: new Date(ends + "T00:00:00Z"), id: await idHash("beta:" + rec.email) });
  await sendMail(env, rec.email, "Your Triage beta key", betaText(key), betaHTML(key));
  rec.status = "approved"; rec.approvedAt = new Date().toISOString(); rec.ends = ends;
  rec.key = key;      // kept so the tracker can show whether it's in use, and revoke it
  await env.BETA.put("approved", String((await approvedCount(env)) + 1));
}

/// Approve one request (from the email's confirm page or the tracker). Single use: an approved one is left alone.
export async function approveOne(env, email, sendMail) {
  const key = await appKey(email), rec = await getRec(env, key);
  if (!rec) return { status: 404, title: "No such request", text: `There's no beta request from <b>${esc(email)}</b>.` };
  if (rec.status === "approved") return { status: 200, title: "Already approved", text: `<b>${esc(rec.email)}</b> was approved ${esc(fmt(rec.approvedAt))}. Nothing new was sent.` };
  if ((await approvedCount(env)) >= betaCap(env)) return { status: 409, title: "The beta is full", text: `${betaCap(env)} keys are out (BETA_CAP). Raise it in wrangler.toml to approve more.` };
  await mintAndSend(env, rec, sendMail);
  await putRec(env, key, rec);
  return { status: 200, title: "Approved", text: `A beta key is on its way to <b>${esc(rec.email)}</b>.` };
}

// MARK: the approve link

async function approve(request, env, url, sendMail) {
  let e, exp, sig;
  if (request.method === "POST") { const o = await readBody(request) ?? {}; ({ e, exp, sig } = o); }
  else if (request.method === "GET") { e = url.searchParams.get("e"); exp = url.searchParams.get("exp"); sig = url.searchParams.get("sig"); }
  else return html(page("No", "<p>GET or POST only.</p>"), 405);
  e = String(e ?? "").trim();
  const check = await linkOK(env, "approve", e, exp, sig);
  if (check === "expired") return html(page("That link has expired", `<p>Approve links last 14 days. Approve this one from the <a href="${TRACKER}">tracker</a>.</p>`), 410);
  if (check !== "ok") return html(page("That link doesn't check out", `<p>The approve link is incomplete or was changed. Use the <a href="${TRACKER}">tracker</a>.</p>`), 403);
  const rec = await getRec(env, await appKey(e));
  if (!rec) return html(page("No such request", `<p>There's no beta request from <b>${esc(e)}</b>.</p>`), 404);
  if (request.method === "GET" && rec.status !== "approved") {
    return html(page("Approve this beta request?", `
<dl class="facts"><dt>Email</dt><dd>${esc(rec.email)}</dd><dt>Devices</dt><dd>${esc(devices(rec))}</dd><dt>Asked</dt><dd>${esc(fmt(rec.at))}</dd></dl>
<form method="post" action="/api/beta/approve"><input type="hidden" name="e" value="${esc(rec.email)}"><input type="hidden" name="exp" value="${esc(exp)}"><input type="hidden" name="sig" value="${esc(sig)}">
<button class="btn pri big" type="submit">Approve and send the key</button></form>
<p class="mut">Sends one beta key (the full version until ${esc(pretty(betaEnds(env)))}) and the welcome email to ${esc(rec.email)}.</p>`));
  }
  const r = await approveOne(env, e, sendMail);
  return html(page(r.title, `<p>${r.text}</p><p class="row"><a class="btn" href="${TRACKER}">Open the tracker</a></p>`), r.status);
}

async function adminApprove(request, env, sendMail) {
  const o = await readBody(request) ?? {};
  const r = await approveOne(env, String(o.e ?? "").trim(), sendMail);
  return r.status === 200 ? redirect(TRACKER) : html(page(r.title, `<p>${r.text}</p><p class="row"><a class="btn" href="${TRACKER}">Back</a></p>`), r.status);
}

// MARK: the waitlist (double opt-in)

async function waitlist(request, env, cors, sendMail) {
  if (request.method !== "POST") return json({ ok: false, error: "POST {\"email\": …}" }, 405, cors);
  const o = await readBody(request);
  if (!o) return json({ ok: false, error: "Send {\"email\": …}" }, 400, cors);
  const stop = await gate(request, env, cors, o, "wl");
  if (stop) return stop;
  const email = String(o.email ?? "").trim();
  if (!goodEmail(email)) return json({ ok: false, error: "That address doesn't look right." }, 400, cors);
  if (!env.BETA_ADMIN_SECRET) return json({ ok: false, closed: true, error: "The list is paused for a moment. Try again later." }, 503, cors);
  const key = await wlKey(email);
  const had = await getRec(env, key);
  if (had?.confirmed) return json({ ok: true, already: true }, 200, cors);
  if (had && Date.now() - Date.parse(had.askedAt ?? had.at) < DAY) return json({ ok: true, confirm: true }, 200, cors);   // one confirm email a day at most
  if (!had && await overDaily(env.BETA, "wl", Number(env.WAITLIST_DAILY_CAP ?? 1000))) return json({ ok: false, error: "Lots of sign-ups today. Try again tomorrow." }, 429, cors);
  const rec = { email, at: had?.at ?? new Date().toISOString(), askedAt: new Date().toISOString(), confirmed: false };
  await sendMail(env, email, "Confirm: tell me when Triage is out", await confirmText(env, email), await confirmHTML(env, email));
  await putRec(env, key, rec);
  return json({ ok: true, confirm: true }, 200, cors);
}

async function confirmWaitlist(request, env, url) {
  let e, exp, sig;
  if (request.method === "POST") { const o = await readBody(request) ?? {}; ({ e, exp, sig } = o); }
  else { e = url.searchParams.get("e"); exp = url.searchParams.get("exp"); sig = url.searchParams.get("sig"); }
  e = String(e ?? "").trim();
  const check = await linkOK(env, "wl", e, exp, sig);
  if (check === "expired") return html(page("That link has expired", `<p>Sign up again on <a href="${SITE}/">triage.fyi</a> and we'll send a fresh one.</p>`), 410);
  if (check !== "ok") return html(page("That link doesn't check out", `<p>Copy the whole link from the email, or sign up again on <a href="${SITE}/">triage.fyi</a>.</p>`), 403);
  const key = await wlKey(e), rec = await getRec(env, key);
  if (!rec) return html(page("Not on the list", `<p>Sign up again on <a href="${SITE}/">triage.fyi</a>.</p>`), 404);
  if (rec.confirmed) return html(page("You're on the list", "<p>One email on launch day, then quiet.</p>"));
  if (request.method !== "POST") {
    return html(page("Confirm your address", `<p>Tap below and we'll email <b>${esc(rec.email)}</b> once, when Triage is out. Nothing else.</p>
<form method="post" action="/api/waitlist/confirm"><input type="hidden" name="e" value="${esc(rec.email)}"><input type="hidden" name="exp" value="${esc(exp)}"><input type="hidden" name="sig" value="${esc(sig)}">
<button class="btn pri big" type="submit">Yes, tell me when it's out</button></form>`));
  }
  rec.confirmed = true; rec.confirmedAt = new Date().toISOString();
  await putRec(env, key, rec);
  return html(page("You're on the list", "<p>One email on launch day, then quiet. Thanks.</p>"));
}

// MARK: the tracker (behind Cloudflare Access)

async function admin(request, env, url) {
  const tab = ["waitlist", "gifts"].includes(url.searchParams.get("tab")) ? url.searchParams.get("tab") : "beta";
  const show = ["pending", "approved"].includes(url.searchParams.get("show")) ? url.searchParams.get("show") : "all";
  const apps = await listRecs(env, "app:"), wl = await listRecs(env, "wl:");
  const base = "/api/beta/admin";

  if (tab === "gifts") return giftsTab(env, url);

  if (url.searchParams.get("format") === "csv") {
    const c = (v) => { let s = String(v ?? ""); if (/^[=+\-@]/.test(s)) s = "'" + s; return /[",\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s; };
    const rows = tab === "waitlist"
      ? [["email", "joined", "confirmed", "launch_email_sent"], ...wl.map(r => [r.email, r.at, r.confirmedAt ?? "", r.sentAt ?? ""])]
      : [["email", "computer", "phone", "applied", "status", "approved"], ...apps.filter(r => show === "all" || r.status === show).map(r => [r.email, r.computer, r.phone, r.at, r.status, r.approvedAt ?? ""])];
    return new Response(rows.map(r => r.map(c).join(",")).join("\n") + "\n", { headers: { "content-type": "text/csv; charset=utf-8", "cache-control": "no-store",
      "content-disposition": `attachment; filename="triage-${tab}-${new Date().toISOString().slice(0, 10)}.csv"` } });
  }

  const pending = apps.filter(r => r.status === "pending").length, approved = apps.length - pending;
  const tabs = `<nav class="tabs"><a href="${base}" class="${tab === "beta" ? "on" : ""}">Beta requests <span>${apps.length}</span></a><a href="${base}?tab=waitlist" class="${tab === "waitlist" ? "on" : ""}">Waitlist <span>${wl.length}</span></a><a href="${base}?tab=gifts">Gift keys</a><a href="/admin/">Dashboard</a></nav>`;
  let body;
  if (tab === "beta") {
    const list = apps.filter(r => show === "all" || r.status === show);
    // approved keys kept since key check-ins began: whether each is in use (older approvals didn't keep their key)
    const st = new Map();
    await Promise.all(list.filter(r => r.key).map(async r => st.set(r.email, await keyStatus(env, r.key).catch(() => null))));
    const rows = list.map(r => `<tr><td>${esc(r.email)}</td><td>${esc(devices(r))}</td><td>${esc(fmt(r.at))}</td>
<td><span class="st ${r.status === "approved" ? "approved" : "pending"}">${esc(r.status)}</span></td><td>${esc(fmt(r.approvedAt))}</td>
<td>${r.key ? useCell(st.get(r.email)) : r.status === "approved" ? `<span class="mut">not tracked</span>` : ""}</td><td>${r.status === "pending"
      ? `<form method="post" action="/api/beta/admin/approve"><input type="hidden" name="e" value="${esc(r.email)}"><button class="btn pri sm" type="submit">Approve</button></form>`
      : r.key && st.get(r.email) ? revokeForm(r.key, st.get(r.email), "beta") : ""}</td></tr>`);
    const f = (k, label) => `<a href="${base}${k === "all" ? "" : "?show=" + k}" class="${show === k ? "on" : ""}">${label}</a>`;
    body = `${tabs}
<p class="stats"><b>${pending}</b> waiting · <b>${approved}</b> approved of ${betaCap(env)} · keys run to ${esc(pretty(betaEnds(env)))}</p>
<div class="bar"><nav class="filt">${f("all", "All")}${f("pending", "Pending")}${f("approved", "Approved")}</nav><a class="btn sm" href="${base}?format=csv${show === "all" ? "" : "&amp;show=" + show}">Download CSV</a></div>
<div class="tw"><table><thead><tr><th>Email</th><th>Devices</th><th>Applied</th><th>Status</th><th>Approved</th><th>In use</th><th></th></tr></thead>
<tbody>${rows.join("") || `<tr><td colspan="7" class="mut">Nothing here yet.</td></tr>`}</tbody></table></div>`;
  } else {
    const confirmed = wl.filter(r => r.confirmed), unsent = confirmed.filter(r => !r.sentAt).length;
    const run = await getRec(env, "launch");
    const rows = wl.map(r => `<tr><td>${esc(r.email)}</td><td>${esc(fmt(r.at))}</td><td>${r.confirmed ? esc(fmt(r.confirmedAt)) : `<span class="mut">not yet</span>`}</td><td>${r.sentAt ? esc(fmt(r.sentAt)) : `<span class="mut">—</span>`}</td></tr>`);
    const launchBox = run
      ? `<p>${run.doneAt ? `Sent. Started ${esc(fmt(run.startedAt))}, finished ${esc(fmt(run.doneAt))}.` : `Sending in the background since ${esc(fmt(run.startedAt))}, about 20 a minute. <b>${unsent}</b> to go. Reload to watch.`} It goes out once: the button is gone for good.</p>`
      : `<p>Sends “Triage is out” from hello@ to the <b>${unsent}</b> confirmed addresses, once each, in the background (about 20 a minute, retried if the mail service is busy). It can only be started once.</p>
<form method="post" action="/api/beta/admin/launch" onsubmit="return confirm('Email ${unsent} people that Triage is out? This can\\'t be undone.')">
<label>Type SEND to confirm <input name="confirm" autocomplete="off" required pattern="SEND"></label>
<button class="btn pri" type="submit" ${unsent ? "" : "disabled"}>Send the launch email to ${unsent}</button></form>`;
    body = `${tabs}
<p class="stats"><b>${wl.length}</b> signed up · <b>${confirmed.length}</b> confirmed · <b>${unsent}</b> haven't had the launch email</p>
<div class="bar"><span></span><a class="btn sm" href="${base}?tab=waitlist&amp;format=csv">Download CSV</a></div>
<div class="tw"><table><thead><tr><th>Email</th><th>Joined</th><th>Confirmed</th><th>Launch email</th></tr></thead>
<tbody>${rows.join("") || `<tr><td colspan="4" class="mut">Nobody yet.</td></tr>`}</tbody></table></div>
<section class="launch"><h2>Launch day</h2>${launchBox}</section>`;
  }
  return html(page("Beta tracker", body, true));
}

// MARK: gift keys for friends, family, and press: Pro with updates forever (updates-until "never"), minted here with
// the Worker's own signing key. Their own pool, numbered Gift #1, #2, …: they never use one of the 1,000 founder numbers.

export const GIFT_MAX = 50;

// one row per key, each with its own Copy buttons (the page's script copies data-copy and says "Copied")
const giftRow = (k, st, back) => { const link = activateURL(k.key);
  return `<tr><td>#${k.n ?? k.founder}</td><td><code class="key" title="${esc(k.key)}">${esc(k.key)}</code> <button class="btn sm copy" type="button" data-copy="${esc(k.key)}">Copy key</button></td>` +
    `<td><a href="${esc(link)}">link</a> <button class="btn sm copy" type="button" data-copy="${esc(link)}">Copy link</button></td>` +
    (st ? `<td>${useCell(st)}</td><td>${revokeForm(k.key, st, back)}</td>` : "") + `</tr>`; };

const day = (d) => d ? new Date(d + "T12:00:00Z").toLocaleDateString("en-US", { month: "short", day: "numeric", year: "numeric", timeZone: "UTC" }) : "";

/// "Unused", or "Redeemed Dec 14 · 2 computers · last seen Dec 20"; over 3 computers and revoked stand out.
export function useCell(st) {
  if (!st) return "";
  const bits = [];
  if (st.revoked) bits.push(`<span class="st revoked">revoked</span>`);
  if (!st.used) bits.push(`<span class="mut">Unused</span>`);
  else {
    bits.push(`Redeemed ${esc(day(st.first))}`);
    bits.push(`<span class="${st.computers > 3 ? "over" : ""}">${st.computers} computer${st.computers === 1 ? "" : "s"}</span>` + (st.phones ? ` · ${st.phones} phone${st.phones === 1 ? "" : "s"}` : ""));
    if (st.last && st.last !== st.first) bits.push(`<span class="mut">last seen ${esc(day(st.last))}</span>`);
  }
  return bits.join(" · ");
}

const revokeForm = (key, st, back) => `<form method="post" action="/api/beta/admin/revoke"${st.revoked ? "" : ` onsubmit="return confirm('Revoke this key? Triage drops to Free on every computer using it, the next time each one checks in.')"`}>` +
  `<input type="hidden" name="key" value="${esc(key)}"><input type="hidden" name="back" value="${esc(back)}"><input type="hidden" name="on" value="${st.revoked ? "0" : "1"}">` +
  `<button class="btn sm${st.revoked ? "" : " warn"}" type="submit">${st.revoked ? "Restore" : "Revoke"}</button></form>`;

/// Revoke (or restore) one key from the tracker: the apps drop to Free at their next check-in, or come back.
async function revoke(request, env) {
  const o = await readBody(request) ?? {};
  const key = String(o.key ?? "").trim();
  if (!/^TRIAGE-[A-Z0-9-]{10,}$/i.test(key)) return html(page("No key", "<p>That isn't a Triage key.</p>"), 400);
  const on = String(o.on ?? "1") === "1";
  await setRevoked(env, key, on, "tracker");
  const back = ["gifts", "beta"].includes(String(o.back)) ? String(o.back) : "gifts";
  return redirect(`${TRACKER}?tab=${back}`);
}
// "Gift #3: KEY  LINK" per line, ready to paste into a message or a note
const copyAll = (keys) => keys.map(k => `Gift #${k.n ?? k.founder}: ${k.key}  ${activateURL(k.key)}`).join("\n");

export async function giftBatches(env) {
  return (await listRecs(env, "gift:")).sort((a, b) => String(b.at).localeCompare(String(a.at)));
}

async function giftsTab(env, url) {
  const base = "/api/beta/admin";
  const batches = await giftBatches(env);
  const one = url.searchParams.get("batch");
  if (one && url.searchParams.get("format") === "csv") {
    // read the batch itself: a KV list can take a minute to include one just made
    const b = batches.find(x => x.id === one) ?? await env.BETA.get(`gift:${one.replace(/[^0-9a-f]/g, "")}`, "json").catch(() => null);
    if (!b) return html(page("Not found", "<p>No batch with that id.</p>"), 404);
    const c = (v) => { const t = String(v ?? ""); return /[",\n]/.test(t) ? `"${t.replace(/"/g, '""')}"` : t; };
    const rows = [["gift", "key", "one_tap_link", "for"], ...b.keys.map(k => [k.n, k.key, activateURL(k.key), b.note ?? ""])];
    return new Response(rows.map(r => r.map(c).join(",")).join("\n") + "\n", { headers: { "content-type": "text/csv; charset=utf-8", "cache-control": "no-store",
      "content-disposition": `attachment; filename="triage-gift-keys-${b.at.slice(0, 10)}-${b.id}.csv"` } });
  }
  const total = batches.reduce((n, b) => n + b.keys.length, 0);
  // whether each key is in use, from the apps' check-ins (two KV reads a key)
  const status = new Map();
  await Promise.all(batches.flatMap(b => b.keys).map(async k => status.set(k.key, await keyStatus(env, k.key).catch(() => null))));
  const usedCount = [...status.values()].filter(s => s?.used).length;
  const tabs = `<nav class="tabs"><a href="${base}">Beta requests</a><a href="${base}?tab=waitlist">Waitlist</a><a href="${base}?tab=gifts" class="on">Gift keys <span>${total}</span></a><a href="/admin/">Dashboard</a></nav>`;
  const list = batches.map(b => `<section class="launch"><h2>${esc(b.note || "Gift keys")} · ${b.keys.length}</h2>
<p class="stats">Made ${esc(fmt(b.at))}${b.by ? ` by ${esc(b.by)}` : ""} · Gift #${b.keys[0]?.n ?? b.keys[0]?.founder}–${b.keys[b.keys.length - 1]?.n ?? b.keys[b.keys.length - 1]?.founder} · <a href="${base}?tab=gifts&amp;batch=${esc(b.id)}&amp;format=csv">Download CSV</a> <button class="btn sm copy" type="button" data-copy="${esc(copyAll(b.keys))}">Copy all</button></p>
<div class="tw"><table><thead><tr><th>Gift</th><th>Key</th><th>One-tap link</th><th>In use</th><th></th></tr></thead><tbody>${b.keys.map(k =>
    giftRow(k, status.get(k.key) ?? { used: false, revoked: false, computers: 0, phones: 0 }, "gifts")).join("")}</tbody></table></div></section>`).join("");
  const body = `${tabs}
<p class="stats"><b>${total}</b> gift keys made · <b>${usedCount}</b> redeemed · separate from the ${Number(env.FOUNDERS_CAP ?? 1000).toLocaleString("en-US")} Founder's Lifetime spots, which stay for buyers</p>
<section class="launch"><h2>Make gift keys</h2>
<p>For friends, family, and press. Each key is the full version with every update forever, on up to 3 computers plus all their phones. They don't use founder numbers or show on the site's counter, and every batch stays listed here.</p>
<form method="post" action="/api/beta/admin/gift">
<label>How many <input name="count" type="number" min="1" max="${GIFT_MAX}" value="20" required></label>
<label>For <input name="note" maxlength="80" placeholder="Friends and family, Press"></label>
<button class="btn pri" type="submit">Make the keys</button></form></section>
${list || `<p class="mut">No gift keys yet.</p>`}`;
  return html(page("Gift keys", body, true));
}

/// Make a batch of gift keys (Pro, every update forever) and keep it listed. count is already checked (1…GIFT_MAX).
export async function mintGifts(env, count, note, who) {
  const id = Array.from(crypto.getRandomValues(new Uint8Array(6)), x => x.toString(16).padStart(2, "0")).join("");
  const priv = await importPrivate(env.LICENSE_PRIVATE_KEY), issued = new Date(), forever = fromDays(NEVER);
  const first = Number((await env.BETA.get("giftCount")) ?? 0) + 1;
  await env.BETA.put("giftCount", String(first + count - 1));
  const keys = [];
  for (let i = 0; i < count; i++)
    keys.push({ n: first + i, key: await sign(priv, { plan: "pro", issued, updatesUntil: forever, id: await idHash(`gift:${id}#${i}`) }) });
  // no KV metadata here (it caps at 1 KB and a batch is bigger): listRecs reads the value instead
  const batch = { id, at: issued.toISOString(), by: who?.email ?? who?.sub ?? "", note: String(note ?? "").trim().slice(0, 80), keys };
  await env.BETA.put(`gift:${id}`, JSON.stringify(batch));
  return batch;
}

async function gift(request, env, who) {
  const back = `<p class="row"><a class="btn" href="${TRACKER}?tab=gifts">Back to gift keys</a></p>`;
  const o = await readBody(request) ?? {};
  const count = Math.floor(Number(o.count));
  if (!(count >= 1 && count <= GIFT_MAX)) return html(page("Not made", `<p>Pick between 1 and ${GIFT_MAX} keys.</p>${back}`), 400);
  if (!env.LICENSE_PRIVATE_KEY) return html(page("Not set up", `<p>LICENSE_PRIVATE_KEY isn't set on the Worker.</p>${back}`), 503);
  const batch = await mintGifts(env, count, o.note, who), { id, keys } = batch;
  // show the keys right here: the tab's list comes from a KV list, which can take a minute to include this batch
  const rows = keys.map(giftRow).join("");
  return html(page(`${count} gift key${count === 1 ? "" : "s"} made`, `<p>The full version with every update forever${batch.note ? `, for ${esc(batch.note)}` : ""}. Send each person one key or its one-tap link.</p>
<p class="row"><button class="btn pri copy" type="button" data-copy="${esc(copyAll(keys))}">Copy all</button> <a class="btn" href="${TRACKER}?tab=gifts&amp;batch=${id}&amp;format=csv">Download CSV</a> <a class="btn" href="${TRACKER}?tab=gifts">Back to gift keys</a></p>
<div class="tw"><table><thead><tr><th>Gift</th><th>Key</th><th>One-tap link</th></tr></thead><tbody>${rows}</tbody></table></div>`, true));
}

// MARK: launch day: started once from the tracker, sent by the cron, ≤2 a second, resumable

export const LAUNCH_PER_TICK = 20;

async function launch(request, env, who) {
  const o = await readBody(request) ?? {};
  const back = `<p class="row"><a class="btn" href="${TRACKER}?tab=waitlist">Back to the waitlist</a></p>`;
  if (o.confirm !== "SEND") return html(page("Not started", `<p>Type SEND to confirm. Nothing went out.</p>${back}`), 400);
  if (await getRec(env, "launch")) return html(page("Already started", `<p>The launch email has already been started. It only ever goes out once.</p>${back}`), 409);
  await putRec(env, "launch", { startedAt: new Date().toISOString(), by: who.email ?? who.sub });
  return html(page("Launch email started", `<p>It goes out in the background, about 20 a minute, to confirmed addresses only. The waitlist tab shows progress.</p>${back}`));
}

/// One cron tick of the launch email. `pause` is injectable for tests.
export async function launchTick(env, sendMail, pause = (ms) => new Promise(r => setTimeout(r, ms))) {
  if (!env.BETA) return null;
  const run = await getRec(env, "launch");
  if (!run || run.doneAt) return null;
  const todo = (await listRecs(env, "wl:")).filter(r => r.confirmed && !r.sentAt);
  if (!todo.length) { run.doneAt = new Date().toISOString(); await putRec(env, "launch", run); return 0; }
  let sent = 0;
  for (const r of todo.slice(0, LAUNCH_PER_TICK)) {
    for (let attempt = 0; attempt < 3; attempt++) {
      try {
        await sendMail(env, r.email, "Triage is out", launchText(), launchHTML());
        r.sentAt = new Date().toISOString();
        await putRec(env, await wlKey(r.email), r);
        sent++;
        break;
      } catch (e) {
        console.error("launch email (try " + (attempt + 1) + "):", e.message);
        await pause(1000 * (attempt + 1));          // the mail service said slow down (or hiccuped): back off, then retry
      }
    }
    await pause(500);                               // ≤2 a second
  }
  return sent;
}

export function launchText() {
  return ["Triage is out.", "", "You asked us to tell you, so here it is: Triage for Mac, Windows, iPhone, and Android.", "",
    "Get it on every device: " + GET_URL, "", "Every computer gets 14 days of the full version, free. After that the free parts stay free.", "",
    "That's the one email we promised. You're off the list now."].join("\n");
}
export function launchHTML() {
  const font = "font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Helvetica,Arial,sans-serif";
  return `<!DOCTYPE html><html><head><meta name="color-scheme" content="light only"><meta name="supported-color-schemes" content="light only"><style>:root{color-scheme:light only}</style></head><body style="margin:0;padding:0;background:#ffffff"><table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0"><tr><td align="center" style="padding:28px 16px">
<table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0" style="max-width:560px">
<tr><td style="${font};font-size:28px;font-weight:700;color:#0c1d3e">Triage is out.</td></tr>
<tr><td style="padding:14px 0 0;${font};font-size:15px;line-height:1.5;color:#33404a">You asked us to tell you, so here it is: Triage for Mac, Windows, iPhone and Android.</td></tr>
<tr><td style="padding:22px 0 6px"><table role="presentation" cellspacing="0" cellpadding="0" border="0"><tr><td style="border-radius:12px;background:#00b49b">
<a href="${GET_URL}" style="display:inline-block;padding:16px 34px;${font};font-size:19px;font-weight:700;color:#06163a;text-decoration:none;border-radius:12px">Get Triage</a></td></tr></table></td></tr>
<tr><td style="padding:14px 0 0;${font};font-size:15px;line-height:1.5;color:#33404a">Every computer gets 14 days of the full version, free. After that the free parts stay free.</td></tr>
<tr><td style="padding:14px 0 0;${font};font-size:13px;line-height:1.5;color:#5b6670">That's the one email we promised. You're off the list now.</td></tr>
</table></td></tr></table></body></html>`;
}

// MARK: the daily summary (cron; at 8:00 New York, once a day, only when someone is waiting)

export async function betaDigest(env, sendMail, now = new Date()) {
  if (!env.BETA || !env.ALERT_EMAIL || !env.BETA_ADMIN_SECRET) return null;
  const p = Object.fromEntries(new Intl.DateTimeFormat("en-US", { timeZone: "America/New_York", hour: "numeric", minute: "numeric", hourCycle: "h23", year: "numeric", month: "2-digit", day: "2-digit" })
    .formatToParts(now).map(x => [x.type, x.value]));
  if (Number(p.hour) !== 8 || Number(p.minute) !== 0) return null;
  const today = `digest:${p.year}-${p.month}-${p.day}`;
  if (await env.BETA.get(today)) return null;
  const waiting = (await listRecs(env, "app:")).filter(r => r.status === "pending");
  if (!waiting.length) return null;
  await env.BETA.put(today, "1", { expirationTtl: 3 * 86400 });
  const tracker = TRACKER + "?show=pending";
  const lines = waiting.map(r => `${r.email} — ${devices(r)} (asked ${fmt(r.at)})`);
  const font = "font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Helvetica,Arial,sans-serif";
  const items = (await Promise.all(waiting.map(async r => `<li>${esc(r.email)} — ${esc(devices(r))} · <a href="${esc(await approveLink(env, r.email, now.getTime()))}" style="color:#007a69">Approve</a></li>`))).join("");
  const htmlBody = `<!DOCTYPE html><html><head><meta name="color-scheme" content="light only"><meta name="supported-color-schemes" content="light only"><style>:root{color-scheme:light only}</style></head><body style="margin:0;padding:24px 16px;${font};color:#33404a"><div style="max-width:560px;margin:0 auto">
<p style="font-size:24px;font-weight:700;color:#0c1d3e;margin:0">${waiting.length} waiting for the beta</p>
<ul style="padding-left:18px;font-size:15px;line-height:1.7">${items}</ul>
<p><a href="${esc(tracker)}" style="display:inline-block;padding:12px 22px;border-radius:10px;background:#00b49b;color:#06163a;font-weight:700;text-decoration:none">Open the tracker</a></p></div></body></html>`;
  await sendMail(env, env.ALERT_EMAIL, `Triage beta: ${waiting.length} waiting`, `${waiting.length} waiting:\n\n${lines.join("\n")}\n\nTracker (sign in with Cloudflare Access): ${tracker}\n`, htmlBody);
  return waiting.length;
}

// MARK: emails

const pretty = (iso) => new Date(iso + "T00:00:00Z").toLocaleDateString("en-US", { month: "long", day: "numeric", year: "numeric", timeZone: "UTC" });
const fmt = (iso) => iso ? new Date(iso).toLocaleString("en-US", { month: "short", day: "numeric", year: "numeric", hour: "numeric", minute: "2-digit", timeZone: "America/New_York" }) : "";

async function requestText(env, r) {
  const parts = [`${r.email} asked to join the Triage beta.`, `Devices: ${devices(r)}`, `Asked: ${fmt(r.at)} (New York)`, ""];
  if (env.BETA_ADMIN_SECRET) parts.push("Approve (opens a page with one button; the link lasts 14 days):", await approveLink(env, r.email), "");
  else parts.push("BETA_ADMIN_SECRET isn't set on the Worker, so there's no Approve link. Use the tracker.", "");
  parts.push("Every request (sign in with Cloudflare Access): " + TRACKER);
  return parts.join("\n");
}
async function requestHTML(env, r) {
  const font = "font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Helvetica,Arial,sans-serif";
  const can = !!env.BETA_ADMIN_SECRET;
  return `<!DOCTYPE html><html><head><meta name="color-scheme" content="light only"><meta name="supported-color-schemes" content="light only"><style>:root{color-scheme:light only}</style></head><body style="margin:0;padding:0;background:#ffffff"><table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0"><tr><td align="center" style="padding:28px 16px">
<table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0" style="max-width:560px">
<tr><td style="${font};font-size:13px;letter-spacing:.06em;color:#007a69;font-weight:600">BETA REQUEST</td></tr>
<tr><td style="padding:6px 0 0;${font};font-size:24px;font-weight:700;color:#0c1d3e">${esc(r.email)}</td></tr>
<tr><td style="padding:8px 0 0;${font};font-size:16px;color:#33404a">${esc(devices(r))} · asked ${esc(fmt(r.at))}</td></tr>
${can ? `<tr><td style="padding:22px 0 6px"><table role="presentation" cellspacing="0" cellpadding="0" border="0"><tr><td style="border-radius:12px;background:#00b49b">
<a href="${esc(await approveLink(env, r.email))}" style="display:inline-block;padding:16px 40px;${font};font-size:20px;font-weight:700;color:#06163a;background:#00b49b;text-decoration:none;border-radius:12px">Approve</a></td></tr></table>
<p style="margin:10px 0 0;${font};font-size:13px;color:#5b6670">Opens a page with one button, so nothing is approved until you press it. The link lasts 14 days.</p></td></tr>`
    : `<tr><td style="padding:18px 0 0;${font};font-size:14px;color:#b44">BETA_ADMIN_SECRET isn't set on the Worker, so there's no Approve button. Use the tracker.</td></tr>`}
<tr><td style="padding:22px 0 0;border-top:1px solid #e5e9ec;${font};font-size:13px;color:#5b6670"><a href="${TRACKER}" style="color:#007a69">See every request</a> · pending and approved, with CSV (sign in with Cloudflare Access)</td></tr>
</table></td></tr></table></body></html>`;
}

async function confirmText(env, email) {
  return ["Tap to confirm, and we'll email you once, when Triage is out:", "", await confirmLink(env, email), "",
    "Didn't sign up? Ignore this and you'll never hear from us."].join("\n");
}
async function confirmHTML(env, email) {
  const font = "font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Helvetica,Arial,sans-serif";
  return `<!DOCTYPE html><html><head><meta name="color-scheme" content="light only"><meta name="supported-color-schemes" content="light only"><style>:root{color-scheme:light only}</style></head><body style="margin:0;padding:0;background:#ffffff"><table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0"><tr><td align="center" style="padding:28px 16px">
<table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0" style="max-width:560px">
<tr><td style="${font};font-size:24px;font-weight:700;color:#0c1d3e">One tap, then one email on launch day.</td></tr>
<tr><td style="padding:22px 0 6px"><table role="presentation" cellspacing="0" cellpadding="0" border="0"><tr><td style="border-radius:12px;background:#00b49b">
<a href="${esc(await confirmLink(env, email))}" style="display:inline-block;padding:16px 34px;${font};font-size:19px;font-weight:700;color:#06163a;text-decoration:none;border-radius:12px">Confirm my address</a></td></tr></table></td></tr>
<tr><td style="padding:14px 0 0;${font};font-size:13px;color:#5b6670">Didn't sign up? Ignore this and you'll never hear from us.</td></tr>
</table></td></tr></table></body></html>`;
}

export function betaText(key) {
  const d = describe(parse(key)), ends = pretty(d.betaEnds);
  return [
    "Welcome to the Triage beta.",
    "",
    `Your key turns on everything in the full version, on up to ${d.computers} computers and all your phones, until ${ends}.`,
    "",
    "1. Get the apps (Mac, Windows, iPhone, Android): " + GET_URL,
    "2. Unlock Triage (one tap, on the computer or phone that has Triage):",
    activateURL(key),
    "",
    "Or paste the key in Triage › Settings › License:",
    key,
    "",
    `What we ask: when something breaks, looks wrong, or confuses you, tell us. Reply to this email or write to ${BUGS}. A screenshot helps.`,
    "",
    `After ${ends}, Triage keeps working on the free plan, and you'll get 40% off Founder's Lifetime as a thank-you.`,
  ].join("\n");
}

export function betaHTML(key) {
  const d = describe(parse(key)), ends = pretty(d.betaEnds), link = activateURL(key);
  const font = "font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Helvetica,Arial,sans-serif";
  const p = (t, extra = "") => `<tr><td style="padding:14px 0 0;${font};font-size:15px;line-height:1.5;color:#33404a;${extra}">${t}</td></tr>`;
  return `<!DOCTYPE html><html><head><meta name="color-scheme" content="light only"><meta name="supported-color-schemes" content="light only"><style>:root{color-scheme:light only}</style></head><body style="margin:0;padding:0;background:#ffffff">
<table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0"><tr><td align="center" style="padding:28px 16px">
<table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0" style="max-width:560px">
<tr><td style="${font};font-size:26px;font-weight:700;color:#0c1d3e">Welcome to the Triage beta.</td></tr>
${p(`Your key turns on everything in the full version, on up to ${d.computers} computers and all your phones, until <b>${esc(ends)}</b>.`)}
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
${p(`<b>What we ask:</b> when something breaks, looks wrong, or confuses you, tell us. Reply to this email or write to <a href="mailto:${BUGS}" style="color:#007a69">${BUGS}</a>. A screenshot helps.`, "padding-top:24px")}
${p(`After ${esc(ends)}, Triage keeps working on the free plan, and you'll get 40% off Founder's Lifetime as a thank-you.`, "color:#5b6670;font-size:13px")}
</table></td></tr></table></body></html>`;
}

// MARK: the pages (site fonts and colors; the site's stylesheet loads from the same host)

function page(title, body, wide = false) {
  return `<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex, nofollow"><meta name="referrer" content="no-referrer"><title>${esc(title)} · Triage</title>
<link rel="icon" href="/favicon.ico"><link rel="stylesheet" href="/css/base.css?v=2">
<style>
:root{--bg:#051230;--card:#0c1d3e;--line:#1a2d52;--g:#00b49b;--warn:#f15a30;--amb:#ffdd00;--ink:#F2F4F5;--mut:#b6bfc1}
body{margin:0;background:var(--bg);color:var(--ink);font:16px/1.55 Barlow,"Helvetica Neue",Arial,sans-serif}
main{max-width:${wide ? 1100 : 640}px;margin:0 auto;padding:40px 20px 80px}
.top{display:flex;align-items:center;gap:10px;font:700 22px "Barlow Condensed","Arial Narrow",sans-serif;color:var(--ink);text-decoration:none;margin-bottom:28px}
.top img{width:28px;height:28px;border-radius:7px}
h1{font:700 clamp(36px,6vw,56px)/1 "Barlow Condensed","Arial Narrow",sans-serif;margin:0 0 18px}
h2{font:700 28px "Barlow Condensed","Arial Narrow",sans-serif;margin:0 0 8px}
p{margin:12px 0}.mut{color:var(--mut)}a{color:var(--g)}
.btn{display:inline-flex;align-items:center;justify-content:center;min-height:44px;padding:0 18px;border-radius:12px;border:1px solid var(--line);background:var(--card);color:var(--ink);font:600 15px Barlow,sans-serif;text-decoration:none;cursor:pointer}
.btn.pri{background:var(--g);border-color:var(--g);color:#06163a}.btn.big{min-height:56px;font-size:18px;padding:0 28px}.btn.sm{min-height:34px;padding:0 12px;font-size:13px}
.btn[disabled]{opacity:.45;cursor:not-allowed}
.facts{display:grid;grid-template-columns:auto 1fr;gap:6px 18px;background:var(--card);border:1px solid var(--line);border-radius:14px;padding:16px 18px;margin:0 0 22px}
.facts dt{font:500 12px "IBM Plex Mono",monospace;color:var(--mut);letter-spacing:.06em;text-transform:uppercase;align-self:center}.facts dd{margin:0}
.tabs,.filt{display:flex;gap:6px;flex-wrap:wrap}.tabs{border-bottom:1px solid var(--line);margin-bottom:16px}
.tabs a{padding:10px 14px;color:var(--mut);text-decoration:none;border-bottom:2px solid transparent;font-weight:600}.tabs a.on{color:var(--ink);border-color:var(--g)}
.tabs span{font:500 12px "IBM Plex Mono",monospace;color:var(--mut);margin-left:4px}
.filt a{padding:6px 12px;border:1px solid var(--line);border-radius:99px;color:var(--mut);text-decoration:none;font-size:14px}.filt a.on{border-color:var(--g);color:var(--g)}
.bar{display:flex;justify-content:space-between;align-items:center;gap:10px;flex-wrap:wrap;margin:8px 0 14px}
.stats{font:500 14px "IBM Plex Mono",monospace;color:var(--mut)}.stats b{color:var(--ink)}
.tw{overflow-x:auto;border:1px solid var(--line);border-radius:14px}
table{width:100%;border-collapse:collapse;font-size:14.5px}th,td{padding:10px 12px;text-align:left;border-bottom:1px solid var(--line);white-space:nowrap}
th{font:500 11.5px "IBM Plex Mono",monospace;letter-spacing:.06em;text-transform:uppercase;color:var(--mut);background:var(--card)}
tr:last-child td{border-bottom:0}td form{margin:0}
.st{font:600 12px "IBM Plex Mono",monospace;padding:3px 8px;border-radius:99px}.st.pending{background:rgba(255,221,0,.12);color:var(--amb)}.st.approved{background:rgba(0,180,155,.14);color:var(--g)}
.launch{margin-top:34px;border-left:3px solid var(--warn);background:var(--card);border-radius:0 14px 14px 0;padding:18px 20px}
.launch label{display:block;margin:10px 0;color:var(--mut);font-size:14px}.launch input{margin-left:8px;min-height:38px;border-radius:10px;border:1px solid var(--line);background:#071533;color:var(--ink);padding:0 10px;font:inherit}
.row{display:flex;gap:10px;flex-wrap:wrap}
td code.key{display:inline-block;max-width:min(320px,45vw);overflow:hidden;text-overflow:ellipsis;vertical-align:middle}
.st.revoked{background:#3a1717;color:#ff9a8f}.over{color:#f5b451;font-weight:700}.btn.warn{border-color:#5a2a2a;color:#ff9a8f}
.btn.copy.sm{min-height:28px;padding:0 10px;font-size:12px;margin-left:6px;vertical-align:middle}.btn.copy.done{border-color:var(--g);color:var(--g)}.btn.pri.copy.done{color:#06163a}
</style></head><body><main><a class="top" href="${SITE}/"><img src="/img/icon.png" alt="">Triage</a><h1>${esc(title)}</h1>${body}</main>
<script>
document.addEventListener("click", async (e) => {
  const b = e.target.closest("button.copy"); if (!b) return;
  const text = b.dataset.copy, label = b.dataset.label || (b.dataset.label = b.textContent);
  try { await navigator.clipboard.writeText(text); }
  catch { const t = document.createElement("textarea"); t.value = text; document.body.appendChild(t); t.select(); document.execCommand("copy"); t.remove(); }
  b.textContent = "Copied"; b.classList.add("done");
  clearTimeout(b._t); b._t = setTimeout(() => { b.textContent = label; b.classList.remove("done"); }, 1600);
});
</script></body></html>`;
}
