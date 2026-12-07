// Beta requests and the launch waitlist, with Alen's tracker. All of it lives in the BETA KV namespace.
//
//   POST /api/beta                 {"email", "computer": mac|windows|both, "phone": iphone|android|none}
//                                  BETA_MODE "approve" (default): stores a pending request and emails ALERT_EMAIL an
//                                  Approve button; the applicant gets nothing yet. BETA_MODE "open": emails a key at once.
//   GET  /api/beta/approve?e&sig   a confirm page with one button (mail scanners that prefetch links can't approve)
//   POST /api/beta/approve         mints the key, sends the welcome email, marks it approved. Twice is harmless.
//   GET  /api/beta/admin?sig       the tracker: beta requests and the waitlist, filters, CSV, Approve buttons
//   POST /api/beta/admin/launch    launch day: "Triage is out" to the waitlist, once per address, in batches
//   POST /api/waitlist             {"email"}: the homepage's "Tell me when it's out". Stored only; no email now.
//
// sig = hex HMAC-SHA256(BETA_ADMIN_SECRET, lowercased email) for approve links, of "admin" for the tracker. Without
// BETA_ADMIN_SECRET, approve and admin answer 503. Requests are off unless BETA_OPEN = "true"; the waitlist is always on.
// BETA_CAP counts approved keys. No captcha: a hidden "website" field catches bots (a polite 200, nothing stored).
// Each record is stored as its KV value and as the key's metadata, so the tracker is one list call.
import { importPrivate, sign, idHash, parse, describe, activateURL, BETA_ENDS } from "./license.js";

const SITE = "https://triage.fyi";
export const betaCap = (env) => Math.max(0, Number(env.BETA_CAP ?? 500) || 0);
export const betaEnds = (env) => /^\d{4}-\d{2}-\d{2}$/.test(env.BETA_ENDS ?? "") ? env.BETA_ENDS : BETA_ENDS;
export const OFFER_URL = SITE + "/beta/thanks/";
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
const sigOK = async (env, msg, sig) => !!env.BETA_ADMIN_SECRET && same(await hmac(env.BETA_ADMIN_SECRET, msg), sig);
export const approveLink = async (env, email) => `${SITE}/api/beta/approve?e=${encodeURIComponent(email)}&sig=${await hmac(env.BETA_ADMIN_SECRET, email.toLowerCase())}`;
export const adminLink = async (env, q = "") => `${SITE}/api/beta/admin?sig=${await hmac(env.BETA_ADMIN_SECRET, "admin")}${q}`;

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
const goodEmail = (e) => e.length <= 254 && EMAIL.test(e);

// MARK: storage

const appKey = async (email) => "app:" + await sha("triage-beta-v1:" + email.toLowerCase());
const wlKey = async (email) => "wl:" + await sha("triage-waitlist-v1:" + email.toLowerCase());
async function getRec(env, key) { const v = await env.BETA.get(key); try { return v ? JSON.parse(v) : null; } catch { return null; } }
async function putRec(env, key, rec) { await env.BETA.put(key, JSON.stringify(rec), { metadata: rec }); }
async function listRecs(env, prefix) {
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
  if (path === "/api/waitlist") return waitlist(request, env, cors);
  if (path === "/api/beta") return apply(request, env, cors, sendMail);
  if (!env.BETA_ADMIN_SECRET) return html(page("Not set up", `<p>BETA_ADMIN_SECRET isn't set on the Worker, so approving and the tracker are off.</p>`), 503);
  if (path === "/api/beta/approve") return approve(request, env, url, sendMail);
  if (path === "/api/beta/admin") return admin(request, env, url);
  if (path === "/api/beta/admin/launch") return launch(request, env, url, sendMail);
  return json({ ok: false, error: "Not found" }, 404, cors);
}

function corsFor(request, env) {
  const allowed = String(env.SITE_ORIGIN ?? SITE).split(",").map(s => s.trim()).filter(Boolean);
  const asked = request.headers.get("origin");
  return { "access-control-allow-origin": allowed.includes(asked) ? asked : allowed[0], "access-control-allow-methods": "POST, OPTIONS",
    "access-control-allow-headers": "content-type", vary: "Origin" };
}
const json = (o, status, cors = {}) => new Response(JSON.stringify(o), { status, headers: { ...cors, "content-type": "application/json" } });
const html = (body, status = 200) => new Response(body, { status, headers: { "content-type": "text/html; charset=utf-8", "cache-control": "no-store",
  "referrer-policy": "no-referrer", "x-robots-tag": "noindex", "x-frame-options": "DENY" } });

async function readBody(request) {
  const raw = await request.text();
  if (raw.length > 4096) return null;
  try { return (request.headers.get("content-type") ?? "").includes("application/x-www-form-urlencoded") ? Object.fromEntries(new URLSearchParams(raw)) : JSON.parse(raw); }
  catch { return null; }
}

// MARK: POST /api/beta

async function apply(request, env, cors, sendMail) {
  if (request.method !== "POST") return json({ ok: false, error: "POST {\"email\": …}" }, 405, cors);
  if (env.BETA_OPEN !== "true") return json({ ok: false, closed: true, error: "The beta isn't taking requests right now." }, 403, cors);
  const o = await readBody(request);
  if (!o) return json({ ok: false, error: "Send {\"email\": …}" }, 400, cors);
  if (String(o.website ?? "").trim()) return json({ ok: true, pending: true }, 200, cors);   // the honeypot
  const ip = request.headers.get("cf-connecting-ip") ?? "local";
  if (await limited(env, `beta:${ip}`, 5, 3600)) return json({ ok: false, error: "That's a lot of requests from here. Try again in an hour." }, 429, cors);

  const email = String(o.email ?? "").trim();
  if (!goodEmail(email)) return json({ ok: false, error: "That address doesn't look right." }, 400, cors);
  const open = env.BETA_MODE === "open";
  const computer = String(o.computer ?? (open ? "both" : "")).toLowerCase(), phone = String(o.phone ?? (open ? "none" : "")).toLowerCase();
  if (!COMPUTERS[computer]) return json({ ok: false, error: "Pick which computer: Mac, Windows or both." }, 400, cors);
  if (!PHONES[phone]) return json({ ok: false, error: "Pick which phone: iPhone, Android or none." }, 400, cors);

  const key = await appKey(email);
  const had = await getRec(env, key);
  if (had) return json({ ok: true, already: true, status: had.status }, 200, cors);   // one per address; never a second email
  const rec = { email, computer, phone, at: new Date().toISOString(), status: "pending" };

  if (open) {                                     // instant: a key by email now, if there's room
    if ((await approvedCount(env)) >= betaCap(env)) return json({ ok: false, full: true, error: "The beta is full. Thank you for wanting in." }, 410, cors);
    await mintAndSend(env, rec, sendMail);
    await putRec(env, key, rec);
    return json({ ok: true, sent: true, ends: betaEnds(env) }, 200, cors);
  }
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
  await env.BETA.put("approved", String((await approvedCount(env)) + 1));
}

// MARK: approve

async function approve(request, env, url, sendMail) {
  let e, sig, back;
  if (request.method === "POST") { const o = await readBody(request) ?? {}; e = o.e; sig = o.sig; back = o.back; }
  else if (request.method === "GET") { e = url.searchParams.get("e"); sig = url.searchParams.get("sig"); }
  else return html(page("No", "<p>GET or POST only.</p>"), 405);
  e = String(e ?? "").trim();
  if (!e || !(await sigOK(env, e.toLowerCase(), sig))) return html(page("That link doesn't check out", `<p>The approve link is incomplete or was changed. Open it again from the request email, or use the tracker.</p>`), 403);
  const key = await appKey(e), rec = await getRec(env, key);
  if (!rec) return html(page("No such request", `<p>There's no beta request from <b>${esc(e)}</b>.</p>`), 404);
  const tracker = await adminLink(env);
  const done = (title, text, status = 200) => back === "1"
    ? new Response(null, { status: 303, headers: { location: tracker, "cache-control": "no-store" } })
    : html(page(title, `<p>${text}</p><p class="row"><a class="btn" href="${esc(tracker)}">Open the tracker</a></p>`), status);

  if (rec.status === "approved") return done("Already approved", `<b>${esc(rec.email)}</b> was approved ${esc(fmt(rec.approvedAt))}. Nothing new was sent.`);
  if (request.method === "GET") {
    return html(page("Approve this beta request?", `
<dl class="facts"><dt>Email</dt><dd>${esc(rec.email)}</dd><dt>Devices</dt><dd>${esc(devices(rec))}</dd><dt>Asked</dt><dd>${esc(fmt(rec.at))}</dd></dl>
<form method="post" action="/api/beta/approve"><input type="hidden" name="e" value="${esc(rec.email)}"><input type="hidden" name="sig" value="${esc(sig)}">
<button class="btn pri big" type="submit">Approve and send the key</button></form>
<p class="mut">Sends one beta key (Pro until ${esc(pretty(betaEnds(env)))}) and the welcome email to ${esc(rec.email)}.</p>`));
  }
  if ((await approvedCount(env)) >= betaCap(env)) return done("The beta is full", `${betaCap(env)} keys are out (BETA_CAP). Raise it in wrangler.toml to approve more.`, 409);
  await mintAndSend(env, rec, sendMail);
  await putRec(env, key, rec);
  return done("Approved", `A beta key is on its way to <b>${esc(rec.email)}</b>.`);
}

// MARK: POST /api/waitlist

async function waitlist(request, env, cors) {
  if (request.method !== "POST") return json({ ok: false, error: "POST {\"email\": …}" }, 405, cors);
  const o = await readBody(request);
  if (!o) return json({ ok: false, error: "Send {\"email\": …}" }, 400, cors);
  if (String(o.website ?? "").trim()) return json({ ok: true }, 200, cors);
  const ip = request.headers.get("cf-connecting-ip") ?? "local";
  if (await limited(env, `wl:${ip}`, 5, 3600)) return json({ ok: false, error: "That's a lot of sign-ups from here. Try again in an hour." }, 429, cors);
  const email = String(o.email ?? "").trim();
  if (!goodEmail(email)) return json({ ok: false, error: "That address doesn't look right." }, 400, cors);
  const key = await wlKey(email);
  if (await env.BETA.get(key)) return json({ ok: true, already: true }, 200, cors);
  await putRec(env, key, { email, at: new Date().toISOString() });
  return json({ ok: true }, 200, cors);
}

// MARK: the tracker

async function admin(request, env, url) {
  if (!(await sigOK(env, "admin", url.searchParams.get("sig")))) return html(page("Not allowed", "<p>That tracker link doesn't check out.</p>"), 403);
  const tab = url.searchParams.get("tab") === "waitlist" ? "waitlist" : "beta";
  const show = ["pending", "approved"].includes(url.searchParams.get("show")) ? url.searchParams.get("show") : "all";
  const apps = await listRecs(env, "app:"), wl = await listRecs(env, "wl:");
  const sig = url.searchParams.get("sig"), base = `/api/beta/admin?sig=${esc(sig)}`;

  if (url.searchParams.get("format") === "csv") {
    const c = (v) => { let s = String(v ?? ""); if (/^[=+\-@]/.test(s)) s = "'" + s; return /[",\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s; };
    const rows = tab === "waitlist"
      ? [["email", "joined", "launch_email_sent"], ...wl.map(r => [r.email, r.at, r.sentAt ?? ""])]
      : [["email", "computer", "phone", "applied", "status", "approved"], ...apps.filter(r => show === "all" || r.status === show).map(r => [r.email, r.computer, r.phone, r.at, r.status, r.approvedAt ?? ""])];
    return new Response(rows.map(r => r.map(c).join(",")).join("\n") + "\n", { headers: { "content-type": "text/csv; charset=utf-8", "cache-control": "no-store",
      "content-disposition": `attachment; filename="triage-${tab}-${new Date().toISOString().slice(0, 10)}.csv"` } });
  }

  const pending = apps.filter(r => r.status === "pending").length, approved = apps.length - pending;
  const tabs = `<nav class="tabs"><a href="${base}" class="${tab === "beta" ? "on" : ""}">Beta requests <span>${apps.length}</span></a><a href="${base}&amp;tab=waitlist" class="${tab === "waitlist" ? "on" : ""}">Waitlist <span>${wl.length}</span></a></nav>`;
  let body;
  if (tab === "beta") {
    const list = apps.filter(r => show === "all" || r.status === show);
    const rows = await Promise.all(list.map(async r => `<tr><td>${esc(r.email)}</td><td>${esc(devices(r))}</td><td>${esc(fmt(r.at))}</td>
<td><span class="st ${r.status === "approved" ? "approved" : "pending"}">${esc(r.status)}</span></td><td>${esc(fmt(r.approvedAt))}</td><td>${r.status === "pending"
      ? `<form method="post" action="/api/beta/approve"><input type="hidden" name="e" value="${esc(r.email)}"><input type="hidden" name="sig" value="${await hmac(env.BETA_ADMIN_SECRET, r.email.toLowerCase())}"><input type="hidden" name="back" value="1"><button class="btn pri sm" type="submit">Approve</button></form>` : ""}</td></tr>`));
    const f = (k, label) => `<a href="${base}${k === "all" ? "" : "&amp;show=" + k}" class="${show === k ? "on" : ""}">${label}</a>`;
    body = `${tabs}
<p class="stats"><b>${pending}</b> waiting · <b>${approved}</b> approved of ${betaCap(env)} · keys run to ${esc(pretty(betaEnds(env)))}</p>
<div class="bar"><nav class="filt">${f("all", "All")}${f("pending", "Pending")}${f("approved", "Approved")}</nav><a class="btn sm" href="${base}${show === "all" ? "" : "&amp;show=" + show}&amp;format=csv">Download CSV</a></div>
<div class="tw"><table><thead><tr><th>Email</th><th>Devices</th><th>Applied</th><th>Status</th><th>Approved</th><th></th></tr></thead>
<tbody>${rows.join("") || `<tr><td colspan="6" class="mut">Nothing here yet.</td></tr>`}</tbody></table></div>`;
  } else {
    const unsent = wl.filter(r => !r.sentAt).length;
    const rows = wl.map(r => `<tr><td>${esc(r.email)}</td><td>${esc(fmt(r.at))}</td><td>${r.sentAt ? esc(fmt(r.sentAt)) : `<span class="mut">not yet</span>`}</td></tr>`);
    body = `${tabs}
<p class="stats"><b>${wl.length}</b> on the list · <b>${unsent}</b> haven't had the launch email</p>
<div class="bar"><span></span><a class="btn sm" href="${base}&amp;tab=waitlist&amp;format=csv">Download CSV</a></div>
<div class="tw"><table><thead><tr><th>Email</th><th>Joined</th><th>Launch email</th></tr></thead>
<tbody>${rows.join("") || `<tr><td colspan="3" class="mut">Nobody yet.</td></tr>`}</tbody></table></div>
<section class="launch"><h2>Launch day</h2>
<p>Sends “Triage is out” from hello@ to everyone above who hasn't had it, once each, ${LAUNCH_BATCH} at a time (press again for the next batch).</p>
<form method="post" action="/api/beta/admin/launch?sig=${esc(sig)}" onsubmit="return confirm('Email ${unsent} people that Triage is out? This can\\'t be undone.')">
<label>Type SEND to confirm <input name="confirm" autocomplete="off" required pattern="SEND"></label>
<button class="btn pri" type="submit" ${unsent ? "" : "disabled"}>Send the launch email to ${unsent}</button></form></section>`;
  }
  return html(page("Beta tracker", body, true));
}

// MARK: launch day

export const LAUNCH_BATCH = 40;   // stays well under a Worker's subrequests per request

async function launch(request, env, url, sendMail) {
  if (request.method !== "POST" || !(await sigOK(env, "admin", url.searchParams.get("sig")))) return html(page("Not allowed", "<p>That link doesn't check out.</p>"), 403);
  const o = await readBody(request) ?? {};
  const back = await adminLink(env, "&tab=waitlist");
  if (o.confirm !== "SEND") return html(page("Not sent", `<p>Type SEND to confirm. Nothing went out.</p><p class="row"><a class="btn" href="${esc(back)}">Back</a></p>`), 400);
  const todo = (await listRecs(env, "wl:")).filter(r => !r.sentAt);
  let sent = 0, failed = 0;
  for (const r of todo.slice(0, LAUNCH_BATCH)) {
    try {
      await sendMail(env, r.email, "Triage is out", launchText(), launchHTML());
      r.sentAt = new Date().toISOString();
      await putRec(env, await wlKey(r.email), r);
      sent++;
    } catch (e) { console.error("launch email:", e); failed++; }
  }
  const left = todo.length - sent;
  return html(page("Launch email", `<p><b>${sent}</b> sent${failed ? `, ${failed} failed (they stay on the to-do list)` : ""}. <b>${left}</b> still to go.</p>
<p class="row"><a class="btn pri" href="${esc(back)}">Back to the waitlist</a></p>`));
}

export function launchText() {
  return ["Triage is out.", "", "You asked us to tell you, so here it is: Triage for Mac, Windows, iPhone and Android.", "",
    "Get it on every device: " + GET_URL, "", "Every computer gets 14 days of full Pro, free. After that the free parts stay free.", "",
    "That's the one email we promised. You're off the list now."].join("\n");
}
export function launchHTML() {
  const font = "font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Helvetica,Arial,sans-serif";
  return `<!DOCTYPE html><html><body style="margin:0;padding:0;background:#ffffff"><table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0"><tr><td align="center" style="padding:28px 16px">
<table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0" style="max-width:560px">
<tr><td style="${font};font-size:28px;font-weight:700;color:#0c1d3e">Triage is out.</td></tr>
<tr><td style="padding:14px 0 0;${font};font-size:15px;line-height:1.5;color:#33404a">You asked us to tell you, so here it is: Triage for Mac, Windows, iPhone and Android.</td></tr>
<tr><td style="padding:22px 0 6px"><table role="presentation" cellspacing="0" cellpadding="0" border="0"><tr><td style="border-radius:12px;background:#00b49b">
<a href="${GET_URL}" style="display:inline-block;padding:16px 34px;${font};font-size:19px;font-weight:700;color:#06163a;text-decoration:none;border-radius:12px">Get Triage</a></td></tr></table></td></tr>
<tr><td style="padding:14px 0 0;${font};font-size:15px;line-height:1.5;color:#33404a">Every computer gets 14 days of full Pro, free. After that the free parts stay free.</td></tr>
<tr><td style="padding:14px 0 0;${font};font-size:13px;line-height:1.5;color:#5b6670">That's the one email we promised. You're off the list now.</td></tr>
</table></td></tr></table></body></html>`;
}

// MARK: the daily summary (Cron Trigger; only at 8am New York time, only when someone is waiting)

export async function betaDigest(env, sendMail, now = new Date()) {
  if (!env.BETA || !env.ALERT_EMAIL || !env.BETA_ADMIN_SECRET) return null;
  const hour = Number(new Intl.DateTimeFormat("en-US", { timeZone: "America/New_York", hour: "numeric", hourCycle: "h23" }).format(now));
  if (hour !== 8) return null;
  const waiting = (await listRecs(env, "app:")).filter(r => r.status === "pending");
  if (!waiting.length) return null;
  const tracker = await adminLink(env, "&show=pending");
  const lines = waiting.map(r => `${r.email} — ${devices(r)} (asked ${fmt(r.at)})`);
  const font = "font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Helvetica,Arial,sans-serif";
  const items = (await Promise.all(waiting.map(async r => `<li>${esc(r.email)} — ${esc(devices(r))} · <a href="${esc(await approveLink(env, r.email))}" style="color:#007a69">Approve</a></li>`))).join("");
  const htmlBody = `<!DOCTYPE html><html><body style="margin:0;padding:24px 16px;${font};color:#33404a"><div style="max-width:560px;margin:0 auto">
<p style="font-size:24px;font-weight:700;color:#0c1d3e;margin:0">${waiting.length} waiting for the beta</p>
<ul style="padding-left:18px;font-size:15px;line-height:1.7">${items}</ul>
<p><a href="${esc(tracker)}" style="display:inline-block;padding:12px 22px;border-radius:10px;background:#00b49b;color:#06163a;font-weight:700;text-decoration:none">Open the tracker</a></p></div></body></html>`;
  await sendMail(env, env.ALERT_EMAIL, `Triage beta: ${waiting.length} waiting`, `${waiting.length} waiting:\n\n${lines.join("\n")}\n\nTracker: ${tracker}\n`, htmlBody);
  return waiting.length;
}

// MARK: emails

const pretty = (iso) => new Date(iso + "T00:00:00Z").toLocaleDateString("en-US", { month: "long", day: "numeric", year: "numeric", timeZone: "UTC" });
const fmt = (iso) => iso ? new Date(iso).toLocaleString("en-US", { month: "short", day: "numeric", year: "numeric", hour: "numeric", minute: "2-digit", timeZone: "America/New_York" }) : "";

async function requestText(env, r) {
  const parts = [`${r.email} asked to join the Triage beta.`, `Devices: ${devices(r)}`, `Asked: ${fmt(r.at)} (New York)`, ""];
  if (env.BETA_ADMIN_SECRET) parts.push("Approve (opens a page with one button):", await approveLink(env, r.email), "", "Every request: " + await adminLink(env));
  else parts.push("BETA_ADMIN_SECRET isn't set on the Worker, so there's no Approve link yet.");
  return parts.join("\n");
}
async function requestHTML(env, r) {
  const font = "font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Helvetica,Arial,sans-serif";
  const can = !!env.BETA_ADMIN_SECRET;
  return `<!DOCTYPE html><html><body style="margin:0;padding:0;background:#ffffff"><table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0"><tr><td align="center" style="padding:28px 16px">
<table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0" style="max-width:560px">
<tr><td style="${font};font-size:13px;letter-spacing:.06em;color:#007a69;font-weight:600">BETA REQUEST</td></tr>
<tr><td style="padding:6px 0 0;${font};font-size:24px;font-weight:700;color:#0c1d3e">${esc(r.email)}</td></tr>
<tr><td style="padding:8px 0 0;${font};font-size:16px;color:#33404a">${esc(devices(r))} · asked ${esc(fmt(r.at))}</td></tr>
${can ? `<tr><td style="padding:22px 0 6px"><table role="presentation" cellspacing="0" cellpadding="0" border="0"><tr><td style="border-radius:12px;background:#00b49b">
<a href="${esc(await approveLink(env, r.email))}" style="display:inline-block;padding:16px 40px;${font};font-size:20px;font-weight:700;color:#06163a;text-decoration:none;border-radius:12px">Approve</a></td></tr></table>
<p style="margin:10px 0 0;${font};font-size:13px;color:#5b6670">Opens a page with one button, so nothing is approved until you press it.</p></td></tr>
<tr><td style="padding:22px 0 0;border-top:1px solid #e5e9ec;${font};font-size:13px;color:#5b6670"><a href="${esc(await adminLink(env))}" style="color:#007a69">See every request</a> · pending and approved, with CSV</td></tr>`
    : `<tr><td style="padding:18px 0 0;${font};font-size:14px;color:#b44">BETA_ADMIN_SECRET isn't set on the Worker, so there's no Approve button yet.</td></tr>`}
</table></td></tr></table></body></html>`;
}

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
</style></head><body><main><a class="top" href="${SITE}/"><img src="/img/icon.png" alt="">Triage</a><h1>${esc(title)}</h1>${body}</main></body></html>`;
}
