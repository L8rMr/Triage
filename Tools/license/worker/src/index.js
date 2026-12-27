// The one Triage server: it mints license keys and emails them. It never checks a key; the apps do that offline.
//
//   POST /api/license/paddle     Paddle Billing webhook (transaction.completed) → key → email
//   POST /api/license/appstore   {"jws": "<StoreKit 2 signed transaction>"} → {"key": "TRIAGE-…", "link": "https://…/activate#TRIAGE-…"}
//   GET  /api/license/founders   {"cap": 1000, "sold": n, "left": m}: the site's Founder's Lifetime counter (CORS)
//   POST /api/beta               {"email", "computer", "phone"} → a beta request Alen approves (beta.js: approve, tracker)
//   POST /api/waitlist           {"email"} → the launch list (beta.js)
//   cron (every minute)          the launch email in the background; 8am New York: "N waiting for the beta" to ALERT_EMAIL
//   POST /api/license/seen       a key check-in from the apps (key hash, random install id) → revoked?, computers (seen.js)
//   /api/relay/*                 phones without iCloud (Android): blind mailbox + push, all end-to-end encrypted (relay.js)
//
// Secrets (wrangler secret put …): LICENSE_PRIVATE_KEY, PADDLE_WEBHOOK_SECRET, PADDLE_API_KEY, EMAIL_API_KEY,
// APPSTORE_ISSUER_ID, APPSTORE_KEY_ID, APPSTORE_PRIVATE_KEY, and for the relay's pushes FCM_SERVICE_ACCOUNT_JSON
// (+ optional FCM_PROJECT_ID). See ../README.md.
import * as Sentry from "@sentry/cloudflare";
import { collect, recordSale } from "./stats.js";
import { admin } from "./admin.js";
import { Stats as StatsObject } from "./stats.js";
import { foundersCap, claimFounder } from "./founders.js";
import { importPrivate, sign, signPayload, signedBy, idHash, parse, describe, activateURL, toDays, fromDays, NEVER } from "./license.js";
import { verifyAppleJWS } from "./appstore.js";
import { relay } from "./relay.js";
import { signups, betaDigest, launchTick } from "./beta.js";
import { seen } from "./seen.js";

const handler = {
  async fetch(request, env) {
    const url = new URL(request.url);
    try {
      if (url.pathname.replace(/\/+$/, "") === "/api/stats") return await collect(request, env);
      if (url.pathname === "/admin" || url.pathname.startsWith("/admin/")) return await admin(request, env, url, sendMail);
      if (url.pathname.startsWith("/api/relay/")) return await relay(request, env, url);
      if (url.pathname.replace(/\/+$/, "") === "/api/license/seen") return await seen(request, env);
      if (/^\/api\/(license\/)?(beta|waitlist)(\/|$)/.test(url.pathname)) return await signups(request, env, url, sendMail);
      if (request.method === "POST" && url.pathname.endsWith("/paddle")) return await paddle(request, env);
      if (request.method === "POST" && url.pathname.endsWith("/appstore")) return await appStore(request, env);
      if (url.pathname.endsWith("/founders")) return await founders(request, env);
      return json({ ok: true, service: "triage-license" });
    } catch (e) {
      console.error(e);
      Sentry.captureException(e);
      return json({ ok: false, error: "Something went wrong minting the key" }, 500);
    }
  },
  // the Cron Trigger (wrangler.toml, every minute): the launch email, a batch at a time, and the daily beta summary
  async scheduled(event, env, ctx) {
    const now = new Date(event.scheduledTime ?? Date.now());
    ctx.waitUntil(Promise.all([
      betaDigest(env, sendMail, now).catch(e => { console.error("beta digest:", e); Sentry.captureException(e); }),
      launchTick(env, sendMail).catch(e => { console.error("launch email:", e); Sentry.captureException(e); }),
    ]));
  },
};

// Error monitoring (Sentry). Off until the SENTRY_DSN secret is set. Nothing personal leaves: no request bodies, cookies,
// IP addresses, query strings (approve and confirm links carry signed tokens), user details, or console lines (they can
// hold email addresses). Release comes from SENTRY_RELEASE, which the deploy sets to the commit.
const scrubUrl = (u) => String(u ?? "").replace(/[?#].*$/, "");
const scrubRequest = (event) => {
  if (event.request) {
    const r = event.request;
    if (r.url) r.url = scrubUrl(r.url);
    delete r.query_string; delete r.cookies; delete r.data; delete r.env;
    if (r.headers) for (const k of Object.keys(r.headers)) if (!/^(user-agent|content-type|accept|cf-ray)$/i.test(k)) delete r.headers[k];
  }
  delete event.user;
  return event;
};
export const sentryOptions = (env) => ({
  dsn: env.SENTRY_DSN || undefined,
  environment: env.SENTRY_ENVIRONMENT || "production",
  release: env.SENTRY_RELEASE || undefined,
  tracesSampleRate: 0.1,
  sendDefaultPii: false,
  enableLogs: true,
  beforeBreadcrumb: (b) => (b.category === "console" ? null : (b.data?.url ? { ...b, data: { ...b.data, url: scrubUrl(b.data.url) } } : b)),
  beforeSend: scrubRequest,
  beforeSendTransaction: (event) => { if (event.transaction) event.transaction = scrubUrl(event.transaction); return scrubRequest(event); },
  beforeSendSpan: (span) => {
    if (span.name) span.name = scrubUrl(span.name);
    const a = span.attributes || span.data;
    if (a) for (const k of Object.keys(a)) if (/url|query|client\.address|user/i.test(k)) { if (/query|client\.address|user/i.test(k)) delete a[k]; else a[k] = scrubUrl(a[k]); }
    return span;
  },
});
export default Sentry.withSentry(sentryOptions, handler);
export const Stats = Sentry.instrumentDurableObjectWithSentry(sentryOptions, StatsObject);

const json = (o, status = 200) => new Response(JSON.stringify(o), { status, headers: { "content-type": "application/json" } });
const hex = (buf) => [...new Uint8Array(buf)].map(b => b.toString(16).padStart(2, "0")).join("");

// MARK: Paddle

/// Paddle-Signature: ts=1671552777;h1=eb4d… — HMAC-SHA256 of "ts:rawBody" with the notification's secret key.
export async function paddleSignatureOK(header, raw, secret, now = Date.now()) {
  if (!header || !secret) return false;
  let ts = null; const h1 = [];
  for (const kv of header.split(";")) {
    const [k, v] = kv.split("=");
    if (k?.trim() === "ts") ts = v?.trim();
    if (k?.trim() === "h1") h1.push(v?.trim());
  }
  if (!ts || h1.length === 0) return false;
  const t = Number(ts);
  if (!Number.isFinite(t) || Math.abs(now / 1000 - t) > 300) return false;        // a replay from long ago (or no real time)
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const mac = hex(await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(`${ts}:${raw}`)));
  return h1.some(h => h && h.length === mac.length && timingSafe(h, mac));
}

function timingSafe(a, b) { let d = 0; for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i); return d === 0; }

async function paddle(request, env) {
  const raw = await request.text();
  if (!(await paddleSignatureOK(request.headers.get("Paddle-Signature"), raw, env.PADDLE_WEBHOOK_SECRET)))
    return json({ ok: false, error: "Bad signature" }, 401);
  const event = JSON.parse(raw);
  if (event.event_type !== "transaction.completed") return json({ ok: true, ignored: event.event_type });
  const t = event.data;
  if (env.SENT && await env.SENT.get(t.id)) return json({ ok: true, duplicate: t.id });

  const email = (t.custom_data?.email ?? await customerEmail(t.customer_id, env))?.trim();
  if (!email) return json({ ok: false, error: "No email for this customer" }, 500);   // Paddle retries
  const list = (v) => (v ?? "").split(",").map(s => s.trim()).filter(Boolean);
  const family = list(env.PADDLE_PRICE_FAMILY), lifetime = list(env.PADDLE_PRICE_LIFETIME), renewPrices = list(env.PADDLE_PRICE_RENEW);
  const issued = new Date(t.billed_at ?? t.created_at ?? event.occurred_at ?? Date.now());
  const priv = await importPrivate(env.LICENSE_PRIVATE_KEY);

  const keys = [], soldOut = [], refused = [];
  for (const item of t.items ?? []) {
    // The plan comes from the price id, never from anything the buyer's checkout can set. A price's own custom_data
    // "renew" (set by Alen in Paddle) also marks the renewal; any other name there mints Pro, so the buyer still gets mail.
    const named = String(item.price?.custom_data?.plan ?? "").trim().toLowerCase();
    let plan = lifetime.includes(item.price?.id) ? "lifetime" : renewPrices.includes(item.price?.id) || named === "renew" ? "renew"
      : family.includes(item.price?.id) ? "family" : "pro";
    if (named && named !== plan && named !== "renew") console.log(`plan name "${named}" on price ${item.price?.id} ignored: minting ${plan}`);
    if (plan === "renew") {
      // $19 buys 12 more months for a key the buyer already has, and nothing else
      const r = await renewal(priv, t.custom_data ?? {}, issued);
      if (r.error) { refused.push(r.error); continue; }
      keys.push({ plan: r.plan, key: r.key, renewal: true });
      continue;
    }
    const n = Math.max(1, Math.min(20, item.quantity ?? 1));
    for (let i = 0; i < n; i++) {
      // the same purchase always mints the same key (Ed25519 is deterministic), so a retried webhook is harmless
      const id = await idHash(i === 0 ? email : `${email}#${t.id}#${i}`);
      let serial;
      if (plan === "lifetime") {
        serial = await claimFounder(env, `${t.id}#${item.price?.id}#${i}`);
        if (serial == null) { soldOut.push(i); continue; }
      }
      // One price for life (Dec 16, 2026): Pro and Family keys carry updates-until "never", so every update is included
      // (shipped apps read it as updates until 2203, which is the same thing).
      const updatesUntil = plan === "pro" || plan === "family" ? fromDays(NEVER) : undefined;
      keys.push({ plan, key: await sign(priv, { plan, issued, id, serial, updatesUntil }) });
    }
  }
  if (soldOut.length) {
    // #1,001 (or more): no key. Tell Alen once so he can refund it, and keep failing so Paddle shows it as undelivered.
    console.error(`Founder's Lifetime sold out: transaction ${t.id} (${email}) needs a refund`);
    if (!(await env.FOUNDERS.get(`alerted:${t.id}`))) {
      if (env.ALERT_EMAIL) await sendMail(env, env.ALERT_EMAIL, `Refund needed: Founder's Lifetime #${foundersCap(env) + 1}+ sold`,
        `Founder's Lifetime is sold out (${foundersCap(env)} keys), but Paddle transaction ${t.id} from ${email} bought ${soldOut.length} more.\n` +
        `No key was sent. Refund it in Paddle, and close the Founder's Lifetime price if it's still on sale.`);
      await env.FOUNDERS.put(`alerted:${t.id}`, "1");
    }
    return json({ ok: false, error: "Founder's Lifetime is sold out: refund this purchase", transaction: t.id }, 409);
  }
  if (refused.length) {
    // a renewal with no good key behind it: no key at all. Tell Alen once so he can refund it; Paddle sees it undelivered.
    console.error(`Renewal refused: transaction ${t.id} (${email}): ${refused.join("; ")}`);
    const seen = env.SENT ?? env.FOUNDERS;
    if (!(seen && await seen.get(`alerted:${t.id}`))) {
      if (env.ALERT_EMAIL) await sendMail(env, env.ALERT_EMAIL, "Refund needed: a renewal without a valid key",
        `Paddle transaction ${t.id} from ${email} bought the $19 updates renewal, but ${refused.join("; ")}.\n` +
        `No key was sent. Refund it in Paddle, or ask them for their key and mint a renewal with issue.mjs.`);
      if (seen) await seen.put(`alerted:${t.id}`, "1");
    }
    return json({ ok: false, error: "Renewal needs the existing key: refund this purchase", transaction: t.id }, 409);
  }
  if (keys.length === 0) return json({ ok: true, ignored: "no items" });
  await sendEmail(env, email, keys);
  if (env.SENT) await env.SENT.put(t.id, "1", { expirationTtl: 60 * 60 * 24 * 30 });
  await recordSale(env, { id: "paddle:" + t.id, at: issued.toISOString(), source: "Paddle", plan: keys[0]?.renewal ? "renew" : keys[0]?.plan ?? "pro",
    cents: Number(t.details?.totals?.grand_total ?? t.details?.totals?.total ?? 0), currency: t.currency_code ?? "USD",
    country: t.address?.country_code ?? t.billing_details?.country_code ?? "" });
  return json({ ok: true, sent: keys.length });
}

// MARK: Renewals: the same key, 12 more months of updates

/// custom_data from the /renew/ checkout: {plan: "renew", key: "TRIAGE-…" (the whole key), renew_of: "<its id>"}.
/// The key must be one this Worker signed, of a paid plan (Pro, Family, bought on the iPhone). The renewal keeps its id,
/// plan and seats and moves updates-until to 12 months after the later of now and the old date. Deterministic, so a
/// retried webhook mints the very same key.
export async function renewal(priv, cd, billed) {
  if (!cd.key) return { error: "the checkout carried no key" };
  const b = await signedBy(priv, String(cd.key));
  if (!b) return { error: "the key it carried isn't a real Triage key" };
  const d = describe(b);
  if (d.plan === "lifetime") return { error: "a Founder's Lifetime key already has every update" };
  if (d.updatesUntil === "never") return { error: "this key already has every update" };
  if (!["pro", "family", "appstore"].includes(d.plan)) return { error: `a ${d.plan} key can't be renewed` };
  if (cd.renew_of && String(cd.renew_of).toLowerCase() !== d.id) return { error: "renew_of doesn't match the key" };
  const oldEnd = fromDays((b[6] << 8) | b[7]);
  const from = Math.max(billed.getTime(), oldEnd.getTime());
  const p = b.slice(0, 16);
  const u = toDays(new Date(from + 365 * 86400000));
  p[6] = u >> 8; p[7] = u & 255;
  return { plan: d.plan, key: await signPayload(priv, p) };
}

// MARK: Founder's Lifetime: the first 1,000 only

export { foundersCap } from "./founders.js";

/// GET /founders → {cap, sold, left}, for the site's live counter.
async function founders(request, env) {
  // SITE_ORIGIN: comma-separated; the first is the default.
  const allowed = String(env.SITE_ORIGIN ?? "https://triage.fyi").split(",").map(s => s.trim()).filter(Boolean);
  const asked = request.headers.get("origin");
  const origin = allowed.includes(asked) ? asked : allowed[0];
  const cors = { "access-control-allow-origin": origin, "access-control-allow-methods": "GET, OPTIONS", vary: "Origin" };
  if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: cors });
  if (request.method !== "GET") return new Response("GET only", { status: 405, headers: cors });
  const cap = foundersCap(env);
  const sold = Math.min(cap, Number((env.FOUNDERS && await env.FOUNDERS.get("sold")) ?? 0));
  return new Response(JSON.stringify({ cap, sold, left: cap - sold }),
    { headers: { ...cors, "content-type": "application/json", "cache-control": "public, max-age=30" } });
}

async function customerEmail(id, env) {
  if (!id || !env.PADDLE_API_KEY) return null;
  const host = env.PADDLE_ENV === "sandbox" ? "https://sandbox-api.paddle.com" : "https://api.paddle.com";
  const r = await fetch(`${host}/customers/${id}`, { headers: { Authorization: `Bearer ${env.PADDLE_API_KEY}` } });
  if (!r.ok) throw new Error(`Paddle customer lookup: ${r.status}`);
  return (await r.json()).data?.email ?? null;
}

// MARK: Email

function keyLines(keys) {
  return keys.map(k => {
    const d = describe(parse(k.key));
    const what = d.plan === "family" ? `Triage Family: ${d.people} people, ${d.computers} computers`
      : d.plan === "lifetime" ? `Triage Founder's Lifetime, Founder #${d.founder} of 1,000: you, on up to ${d.computers} computers`
      : `Triage, full version: you, on up to ${d.computers} computers and every phone, updates forever`;
    return { what, key: k.key, link: activateURL(k.key) };
  });
}

const thanks = (keys) => keys.some(k => k.renewal) ? "Thanks for renewing Triage." : "Thanks for buying Triage.";

function updatesLine(keys) {
  const d0 = describe(parse(keys[0].key));
  return d0.plan === "lifetime" || d0.updatesUntil === "never"
    ? "Every update is yours, forever: new versions and future major versions, on Mac, Windows, iPhone, and Android."
    : `Updates are included until ${d0.updatesUntil}. After that, Triage keeps working as it is (or renew updates for $19 a year).`;
}

export function emailText(keys) {
  const lines = keyLines(keys).map(k => `${k.what}\n\nUnlock Triage (one tap, on the computer or phone that has Triage):\n${k.link}\n\nOr paste the key yourself:\n${k.key}\n`);
  return [
    thanks(keys),
    ...(keys.some(k => k.renewal) ? ["Your new key replaces the old one: same license, updates for 12 more months."] : []),
    "",
    ...lines,
    "To unlock by hand: open Triage › Settings › License, paste the key and press Enter Key.",
    "It works offline, on any mix of Macs and PCs, and every phone you own.",
    updatesLine(keys),
    "",
    "Keep this email: it's your receipt and your key. Lost it? Reply and we'll send it again.",
  ].join("\n");
}

const esc = (s) => String(s).replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));

/// The same email with a big "Unlock Triage" button per key. Plain tables and inline styles: what every mail app renders.
export function emailHTML(keys) {
  const font = "font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Helvetica,Arial,sans-serif";
  const blocks = keyLines(keys).map(k => `
<tr><td style="padding:24px 0 6px;${font};font-size:17px;font-weight:600;color:#0c1d3e">${esc(k.what)}</td></tr>
<tr><td style="padding:10px 0 18px">
  <table role="presentation" cellspacing="0" cellpadding="0" border="0"><tr>
    <td style="border-radius:12px;background:#00b49b">
      <a href="${esc(k.link)}" style="display:inline-block;padding:16px 34px;${font};font-size:19px;font-weight:700;color:#06163a;text-decoration:none;border-radius:12px">Unlock Triage</a>
    </td></tr></table>
  <p style="margin:10px 0 0;${font};font-size:13px;color:#5b6670">Open this email on the computer or phone that has Triage, then tap the button.</p>
</td></tr>
<tr><td style="padding:0 0 6px;${font};font-size:13px;color:#5b6670">Or paste the key yourself (Triage › Settings › License):</td></tr>
<tr><td style="padding:12px 14px;background:#f2f4f5;border-radius:8px;font-family:Menlo,Consolas,monospace;font-size:13px;line-height:1.6;color:#0c1d3e;word-break:break-all">${esc(k.key)}</td></tr>`).join("");
  const p = (t, extra = "") => `<tr><td style="padding:14px 0 0;${font};font-size:15px;line-height:1.5;color:#33404a;${extra}">${esc(t)}</td></tr>`;
  return `<!DOCTYPE html><html><head><meta name="color-scheme" content="light only"><meta name="supported-color-schemes" content="light only"><style>:root{color-scheme:light only}</style></head><body style="margin:0;padding:0;background:#ffffff">
<table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0"><tr><td align="center" style="padding:28px 16px">
<table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0" style="max-width:560px">
<tr><td style="${font};font-size:26px;font-weight:700;color:#0c1d3e">${esc(thanks(keys))}</td></tr>
${blocks}
${p("It works offline, on any mix of Macs and PCs, and every phone you own.", "padding-top:24px")}
${p(updatesLine(keys))}
${p("Keep this email: it's your receipt and your key. Lost it? Reply and we'll send it again.", "color:#5b6670;font-size:13px")}
</table></td></tr></table></body></html>`;
}

async function sendEmail(env, to, keys) {
  await sendMail(env, to, keys.length > 1 ? "Your Triage keys" : "Your Triage key", emailText(keys), emailHTML(keys));
}

async function sendMail(env, to, subject, text, html) {
  const from = env.EMAIL_FROM ?? "Triage <hello@triage.fyi>";
  const provider = (env.EMAIL_PROVIDER ?? "resend").toLowerCase();
  let r;
  if (provider === "postmark") {
    r = await fetch("https://api.postmarkapp.com/email", {
      method: "POST",
      headers: { "content-type": "application/json", accept: "application/json", "X-Postmark-Server-Token": env.EMAIL_API_KEY },
      body: JSON.stringify({ From: from, To: to, Subject: subject, TextBody: text, ...(html ? { HtmlBody: html } : {}), MessageStream: env.POSTMARK_STREAM ?? "outbound" }),
    });
  } else {
    r = await fetch("https://api.resend.com/emails", {
      method: "POST",
      headers: { "content-type": "application/json", Authorization: `Bearer ${env.EMAIL_API_KEY}` },
      body: JSON.stringify({ from, to: [to], subject, text, ...(html ? { html } : {}), reply_to: env.EMAIL_REPLY_TO }),
    });
  }
  if (!r.ok) throw new Error(`${provider} said ${r.status}: ${await r.text()}`);
}

// MARK: App Store (a purchase made on the iPhone → a key the computers accept)
//
// The phone posts the signed transaction StoreKit gave it. The Worker checks Apple's signature on it (the x5c chain up to
// a pinned Apple Root CA - G3, see appstore.js), so a made-up or copied transaction id gets nothing. If App Store Connect
// keys are set, it also asks Apple's App Store Server API whether the purchase was refunded since.
// Sandbox (TestFlight) purchases are free: they never mint a real key. With APPSTORE_ALLOW_SANDBOX = "true" (a staging
// Worker only) they mint a test key (plan 4) that stops unlocking after 14 days.
// Deterministic: the same purchase always gets the same key, so "restore" just asks again.

const b64url = (s) => Uint8Array.from(atob(s.replace(/-/g, "+").replace(/_/g, "/") + "===".slice((s.length + 3) % 4)), c => c.charCodeAt(0));
const b64urlOf = (u8) => btoa(String.fromCharCode(...u8)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
export const jwsPayload = (jws) => JSON.parse(new TextDecoder().decode(b64url(String(jws).split(".")[1] ?? "")));

async function appStoreToken(env) {
  const pem = env.APPSTORE_PRIVATE_KEY.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const key = await crypto.subtle.importKey("pkcs8", Uint8Array.from(atob(pem), c => c.charCodeAt(0)), { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const now = Math.floor(Date.now() / 1000);
  const enc = (o) => b64urlOf(new TextEncoder().encode(JSON.stringify(o)));
  const head = enc({ alg: "ES256", kid: env.APPSTORE_KEY_ID, typ: "JWT" });
  const body = enc({ iss: env.APPSTORE_ISSUER_ID, iat: now, exp: now + 600, aud: "appstoreconnect-v1", bid: env.APP_BUNDLE_ID });
  const sig = new Uint8Array(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, new TextEncoder().encode(`${head}.${body}`)));
  return `${head}.${body}.${b64urlOf(sig)}`;
}

/// Apple's current view of the transaction (refunds show up here), or null when the server API isn't set up.
async function lookUp(t, env) {
  if (!env.APPSTORE_PRIVATE_KEY || !env.APPSTORE_KEY_ID || !env.APPSTORE_ISSUER_ID) return null;
  const host = t.environment === "Sandbox" ? "https://api.storekit-sandbox.itunes.apple.com" : "https://api.storekit.itunes.apple.com";
  const r = await fetch(`${host}/inApps/v1/transactions/${encodeURIComponent(t.transactionId)}`, { headers: { Authorization: `Bearer ${await appStoreToken(env)}` } });
  if (!r.ok) throw new Error(`App Store said ${r.status}`);
  return jwsPayload((await r.json()).signedTransactionInfo);
}

async function appStore(request, env) {
  let jws;
  try { jws = (await request.json()).jws; } catch { return json({ ok: false, error: "Send {\"jws\": …}" }, 400); }
  let t;
  try { t = await verifyAppleJWS(jws); } catch (e) { return json({ ok: false, error: `That purchase didn't check out: ${e.message}` }, 400); }
  if (t.bundleId !== env.APP_BUNDLE_ID || t.productId !== env.APP_PRO_PRODUCT) return json({ ok: false, error: "That isn't a Triage purchase" }, 400);
  if (t.revocationDate) return json({ ok: false, error: "That purchase was refunded" }, 410);
  const sandbox = t.environment !== "Production";
  if (sandbox && env.APPSTORE_ALLOW_SANDBOX !== "true") return json({ ok: false, error: "Test purchases don't make license keys" }, 403);
  const now = await lookUp(t, env);
  if (now?.revocationDate) return json({ ok: false, error: "That purchase was refunded" }, 410);
  const issued = new Date(t.originalPurchaseDate ?? t.purchaseDate);
  const key = await sign(await importPrivate(env.LICENSE_PRIVATE_KEY), sandbox
    ? { plan: "test", issued, updatesUntil: new Date(issued.getTime() + 14 * 86400000), id: await idHash("sandbox:" + t.originalTransactionId) }
    : { plan: "appstore", issued, updatesUntil: fromDays(NEVER), id: await idHash("appstore:" + t.originalTransactionId) });   // one price for life: every update
  if (!sandbox) await recordSale(env, { id: "appstore:" + t.originalTransactionId, at: new Date(t.purchaseDate ?? Date.now()).toISOString(), source: "App Store",
    plan: "appstore", cents: Number(t.price ?? 0) / 10, currency: t.currency ?? "USD", country: storefront2(t.storefront) });
  return json({ ok: true, key, link: activateURL(key), ...describe(parse(key)) });
}

// App Store storefronts are 3-letter (USA, MEX); the dashboard's countries are 2-letter
const ISO3 = { USA: "US", MEX: "MX", CAN: "CA", GBR: "GB", DEU: "DE", FRA: "FR", JPN: "JP", BRA: "BR", AUS: "AU", ESP: "ES", ITA: "IT", NLD: "NL", IND: "IN", CHN: "CN", KOR: "KR", ISR: "IL", RUS: "RU", UKR: "UA", POL: "PL", SWE: "SE", CHE: "CH" };
function storefront2(s) { return ISO3[String(s ?? "").toUpperCase()] ?? String(s ?? "").slice(0, 2).toUpperCase(); }
