// The one Triage server: it mints license keys and emails them. It never checks a key; the apps do that offline.
//
//   POST /api/license/paddle     Paddle Billing webhook (transaction.completed) → key → email
//   POST /api/license/appstore   {"jws": "<StoreKit 2 signed transaction>"} → {"key": "TRIAGE-…"} for a phone purchase
//
// Secrets (wrangler secret put …): LICENSE_PRIVATE_KEY, PADDLE_WEBHOOK_SECRET, PADDLE_API_KEY, EMAIL_API_KEY,
// APPSTORE_ISSUER_ID, APPSTORE_KEY_ID, APPSTORE_PRIVATE_KEY. See ../README.md.
import { importPrivate, sign, idHash, parse, describe } from "./license.js";

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    try {
      if (request.method === "POST" && url.pathname.endsWith("/paddle")) return await paddle(request, env);
      if (request.method === "POST" && url.pathname.endsWith("/appstore")) return await appStore(request, env);
      return json({ ok: true, service: "triage-license" });
    } catch (e) {
      console.error(e);
      return json({ ok: false, error: "Something went wrong minting the key" }, 500);
    }
  },
};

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
  const family = (env.PADDLE_PRICE_FAMILY ?? "").split(",").map(s => s.trim()).filter(Boolean);
  const issued = new Date(t.billed_at ?? t.created_at ?? event.occurred_at ?? Date.now());
  const priv = await importPrivate(env.LICENSE_PRIVATE_KEY);

  const keys = [];
  for (const item of t.items ?? []) {
    // a typo'd plan name on a Paddle price mustn't stop the buyer's email (Paddle would retry for days): Pro, and say so
    const named = String(item.price?.custom_data?.plan ?? "").trim().toLowerCase();
    let plan = named || (family.includes(item.price?.id) ? "family" : "pro");
    if (plan !== "pro" && plan !== "family") { console.log(`unknown plan "${named}" on price ${item.price?.id}: minting Pro`); plan = "pro"; }
    const n = Math.max(1, Math.min(20, item.quantity ?? 1));
    for (let i = 0; i < n; i++) {
      // the same purchase always mints the same key (Ed25519 is deterministic), so a retried webhook is harmless
      const id = await idHash(i === 0 ? email : `${email}#${t.id}#${i}`);
      keys.push({ plan, key: await sign(priv, { plan, issued, id }) });
    }
  }
  if (keys.length === 0) return json({ ok: true, ignored: "no items" });
  await sendEmail(env, email, keys);
  if (env.SENT) await env.SENT.put(t.id, "1", { expirationTtl: 60 * 60 * 24 * 30 });
  return json({ ok: true, sent: keys.length });
}

async function customerEmail(id, env) {
  if (!id || !env.PADDLE_API_KEY) return null;
  const host = env.PADDLE_ENV === "sandbox" ? "https://sandbox-api.paddle.com" : "https://api.paddle.com";
  const r = await fetch(`${host}/customers/${id}`, { headers: { Authorization: `Bearer ${env.PADDLE_API_KEY}` } });
  if (!r.ok) throw new Error(`Paddle customer lookup: ${r.status}`);
  return (await r.json()).data?.email ?? null;
}

// MARK: Email

export function emailText(keys) {
  const lines = keys.map(k => {
    const d = describe(parse(k.key));
    const what = d.plan === "family" ? `Triage Family: ${d.people} people, ${d.computers} computers` : `Triage Pro: you, on up to ${d.computers} computers`;
    return `${what}\n\n${k.key}\n`;
  });
  const until = describe(parse(keys[0].key)).updatesUntil;
  return [
    "Thanks for buying Triage.",
    "",
    ...lines,
    "To unlock: open Triage › Settings › License, paste the key and press Enter Key.",
    "It works offline, on any mix of Macs and PCs, and every phone you own.",
    `Updates are included until ${until}. After that, Triage keeps working as it is.`,
    "",
    "Keep this email: it's your receipt and your key. Lost it? Reply and we'll send it again.",
  ].join("\n");
}

async function sendEmail(env, to, keys) {
  const subject = keys.length > 1 ? "Your Triage keys" : "Your Triage key";
  const text = emailText(keys);
  const from = env.EMAIL_FROM ?? "Triage <keys@alenlvovich.com>";
  const provider = (env.EMAIL_PROVIDER ?? "resend").toLowerCase();
  let r;
  if (provider === "postmark") {
    r = await fetch("https://api.postmarkapp.com/email", {
      method: "POST",
      headers: { "content-type": "application/json", accept: "application/json", "X-Postmark-Server-Token": env.EMAIL_API_KEY },
      body: JSON.stringify({ From: from, To: to, Subject: subject, TextBody: text, MessageStream: env.POSTMARK_STREAM ?? "outbound" }),
    });
  } else {
    r = await fetch("https://api.resend.com/emails", {
      method: "POST",
      headers: { "content-type": "application/json", Authorization: `Bearer ${env.EMAIL_API_KEY}` },
      body: JSON.stringify({ from, to: [to], subject, text, reply_to: env.EMAIL_REPLY_TO }),
    });
  }
  if (!r.ok) throw new Error(`${provider} said ${r.status}: ${await r.text()}`);
}

// MARK: App Store (a purchase made on the iPhone → a key the computers accept)
//
// The phone sends the signed transaction StoreKit gave it. Rather than trust what's inside, the Worker asks Apple's
// App Store Server API for that transaction by id (authenticated with our own App Store Connect key, over TLS), then
// mints from Apple's answer. Deterministic: the same purchase always gets the same key, so "restore" just asks again.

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

async function lookUp(id, env) {
  const token = await appStoreToken(env);
  const hosts = ["https://api.storekit.itunes.apple.com"];
  if (env.APPSTORE_ALLOW_SANDBOX === "true") hosts.push("https://api.storekit-sandbox.itunes.apple.com");   // TestFlight
  for (const h of hosts) {
    const r = await fetch(`${h}/inApps/v1/transactions/${encodeURIComponent(id)}`, { headers: { Authorization: `Bearer ${token}` } });
    if (r.status === 404) continue;
    if (!r.ok) throw new Error(`App Store said ${r.status}`);
    return jwsPayload((await r.json()).signedTransactionInfo);
  }
  return null;
}

async function appStore(request, env) {
  if (!env.APPSTORE_PRIVATE_KEY || !env.APPSTORE_KEY_ID || !env.APPSTORE_ISSUER_ID)
    return json({ ok: false, error: "App Store keys aren't set up on the server yet" }, 503);
  let claimed;
  try { claimed = jwsPayload((await request.json()).jws); } catch { return json({ ok: false, error: "Send {\"jws\": …}" }, 400); }
  if (!claimed?.transactionId) return json({ ok: false, error: "No transaction in that" }, 400);
  const t = await lookUp(String(claimed.transactionId), env);
  if (!t) return json({ ok: false, error: "Apple doesn't know that purchase" }, 404);
  if (t.bundleId !== env.APP_BUNDLE_ID || t.productId !== env.APP_PRO_PRODUCT) return json({ ok: false, error: "That isn't a Triage Pro purchase" }, 400);
  if (t.revocationDate) return json({ ok: false, error: "That purchase was refunded" }, 410);
  const issued = new Date(t.originalPurchaseDate ?? t.purchaseDate);
  const key = await sign(await importPrivate(env.LICENSE_PRIVATE_KEY), {
    plan: "appstore", issued, id: await idHash("appstore:" + t.originalTransactionId),
    // a TestFlight (sandbox) purchase is free: its key only covers two weeks of updates
    ...(t.environment === "Sandbox" ? { updatesUntil: new Date(issued.getTime() + 14 * 86400000) } : {}),
  });
  return json({ ok: true, key, ...describe(parse(key)) });
}
