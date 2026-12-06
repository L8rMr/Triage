// The landing page's waitlist: an email in, one KV entry out. No accounts, no tracking.
//
//   POST /waitlist          {"email": "…", "website": ""}  → {"ok": true}   (website is a honeypot: people leave it empty)
//   GET  /waitlist/export   Authorization: Bearer <WAITLIST_EXPORT_TOKEN>  → CSV of email,at,source
//
// KV binding WAITLIST: key = the lowercased email, value (and metadata, so export needs one list call per 1000) =
// {email, at, source}. Signing up twice changes nothing and sends nothing. Rate limit: 5 a minute per IP, through the
// WAITLIST_LIMITER rate-limit binding when there is one, otherwise a short-lived "rl:" key in the same namespace.
// If RESEND_API_KEY is set, one plain confirmation email goes out from WAITLIST_FROM (or EMAIL_FROM).

const SITE = "https://triage.alenlvovich.com";
const PER_MINUTE = 5;

export function allowedOrigin(origin, env = {}) {
  if (!origin) return null;
  const extra = String(env.WAITLIST_ORIGINS ?? "").split(",").map(s => s.trim()).filter(Boolean);
  if (origin === SITE || extra.includes(origin)) return origin;
  if (/^http:\/\/(localhost|127\.0\.0\.1)(:\d{1,5})?$/.test(origin)) return origin;   // testing the page locally
  return null;
}

// Plain and strict enough for a mailing list: one @, a dotted domain, no spaces or angle brackets, sane lengths.
export function validEmail(s) {
  if (typeof s !== "string") return false;
  s = s.trim();
  if (s.length < 6 || s.length > 254) return false;
  const m = /^([A-Za-z0-9.!#$%&'*+/=?^_`{|}~-]{1,64})@([A-Za-z0-9-]{1,63}(\.[A-Za-z0-9-]{1,63})+)$/.exec(s);
  if (!m) return false;
  const [, local, domain] = m;
  if (local.startsWith(".") || local.endsWith(".") || local.includes("..")) return false;
  if (domain.split(".").some(l => l.startsWith("-") || l.endsWith("-"))) return false;
  return /[A-Za-z]{2,}$/.test(domain);                                           // a real TLD, not an IP
}

export const csvCell = (v) => {
  let s = String(v ?? "");
  if (/^[=+\-@\t\r]/.test(s)) s = "'" + s;                                         // spreadsheets won't run it as a formula
  return /[",\r\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
};

export async function waitlist(request, env, ctx, url) {
  const origin = allowedOrigin(request.headers.get("Origin"), env);
  const cors = origin ? { "Access-Control-Allow-Origin": origin, "Vary": "Origin" } : { "Vary": "Origin" };
  const reply = (o, status = 200, more = {}) =>
    new Response(JSON.stringify(o), { status, headers: { "content-type": "application/json", ...cors, ...more } });

  if (url.pathname.replace(/\/$/, "").endsWith("/export")) {
    if (request.method !== "GET") return reply({ ok: false, error: "Use GET" }, 405, { Allow: "GET" });
    return exportCSV(request, env);
  }

  if (request.method === "OPTIONS") {
    if (!origin) return new Response(null, { status: 403, headers: cors });
    return new Response(null, { status: 204, headers: { ...cors,
      "Access-Control-Allow-Methods": "POST, OPTIONS", "Access-Control-Allow-Headers": "content-type", "Access-Control-Max-Age": "86400" } });
  }
  if (request.method !== "POST") return reply({ ok: false, error: "Use POST" }, 405, { Allow: "POST, OPTIONS" });
  if (request.headers.get("Origin") && !origin) return reply({ ok: false, error: "Not from the Triage site" }, 403);
  if (!env.WAITLIST) return reply({ ok: false, error: "The waitlist isn't set up yet" }, 503);

  const raw = await request.text();
  if (raw.length > 4096) return reply({ ok: false, error: "Too much" }, 413);
  let body;
  try { body = JSON.parse(raw); } catch { return reply({ ok: false, error: "Send {\"email\": …}" }, 400); }
  if (!body || typeof body !== "object") return reply({ ok: false, error: "Send {\"email\": …}" }, 400);

  if (typeof body.website === "string" && body.website.trim() !== "") return reply({ ok: true });   // a bot: say yes, keep nothing

  const ip = request.headers.get("CF-Connecting-IP") ?? "unknown";
  if (!(await underLimit(env, ip))) return reply({ ok: false, error: "Too many tries. Give it a minute." }, 429, { "Retry-After": "60" });

  if (!validEmail(body.email)) return reply({ ok: false, error: "That doesn't look like an email address" }, 400);
  const email = body.email.trim();
  const key = email.toLowerCase();
  if (await env.WAITLIST.get(key)) return reply({ ok: true });                   // already on the list: no second email

  const source = String(body.source ?? request.headers.get("Referer") ?? request.headers.get("Origin") ?? "").slice(0, 200);
  const entry = { email, at: new Date().toISOString(), source };
  await env.WAITLIST.put(key, JSON.stringify(entry), { metadata: entry });

  if (env.RESEND_API_KEY) {
    const mail = confirm(env, email).catch(e => console.error("waitlist email:", e.message));
    if (ctx?.waitUntil) ctx.waitUntil(mail); else await mail;                     // answer the page now, send after
  }
  return reply({ ok: true });
}

async function underLimit(env, ip) {
  if (env.WAITLIST_LIMITER?.limit) {
    const { success } = await env.WAITLIST_LIMITER.limit({ key: ip });
    return success;
  }
  const k = `rl:${ip}:${Math.floor(Date.now() / 60000)}`;
  const n = Number(await env.WAITLIST.get(k)) || 0;
  if (n >= PER_MINUTE) return false;
  await env.WAITLIST.put(k, String(n + 1), { expirationTtl: 120 });             // KV's shortest TTL is 60 s
  return true;
}

export const confirmText = "You're on the list for Triage. One email at launch, nothing else.";

async function confirm(env, to) {
  const from = env.WAITLIST_FROM || env.EMAIL_FROM || "Triage <hello@alenlvovich.com>";
  const r = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: { "content-type": "application/json", Authorization: `Bearer ${env.RESEND_API_KEY}` },
    body: JSON.stringify({ from, to: [to], subject: "You're on the Triage list", text: confirmText, reply_to: env.EMAIL_REPLY_TO || undefined }),
  });
  if (!r.ok) throw new Error(`resend said ${r.status}: ${await r.text()}`);
}

async function exportCSV(request, env) {
  const token = env.WAITLIST_EXPORT_TOKEN;
  const given = (request.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!token || !given || !(await sameSecret(given, token)))
    return new Response("Not allowed\n", { status: 401, headers: { "content-type": "text/plain", "WWW-Authenticate": "Bearer" } });
  if (!env.WAITLIST) return new Response("The waitlist isn't set up yet\n", { status: 503, headers: { "content-type": "text/plain" } });

  const rows = [];
  let cursor;
  do {
    const page = await env.WAITLIST.list({ cursor });
    for (const k of page.keys) {
      if (k.name.startsWith("rl:")) continue;
      let e = k.metadata;
      if (!e) { try { e = JSON.parse(await env.WAITLIST.get(k.name)); } catch { e = { email: k.name }; } }
      rows.push(e);
    }
    cursor = page.list_complete ? undefined : page.cursor;
  } while (cursor);
  rows.sort((a, b) => String(a.at ?? "").localeCompare(String(b.at ?? "")));
  const csv = ["email,at,source", ...rows.map(e => [e.email, e.at, e.source].map(csvCell).join(","))].join("\r\n") + "\r\n";
  const day = new Date().toISOString().slice(0, 10);
  return new Response(csv, { headers: { "content-type": "text/csv; charset=utf-8", "content-disposition": `attachment; filename="triage-waitlist-${day}.csv"`, "cache-control": "no-store" } });
}

// Compare digests, so the time taken says nothing about the token.
async function sameSecret(a, b) {
  const h = async (s) => new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s)));
  const [x, y] = await Promise.all([h(a), h(b)]);
  let d = 0; for (let i = 0; i < x.length; i++) d |= x[i] ^ y[i];
  return d === 0;
}
