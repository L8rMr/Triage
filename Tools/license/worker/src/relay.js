// The relay: what the iPhone gets from iCloud, for phones without it (Android). A blind mailbox and a push sender.
//
// Every paired phone and computer share a 32-byte pairing secret S (made during pairing, never sent anywhere). From it
// both sides derive, with HKDF-SHA256 (no salt):
//   auth = HKDF(S, "triage-relay-auth-v1")   signs requests to this Worker (HMAC-SHA256); sent here once, on register
//   id   = hex(SHA-256(auth))[0..32]         the pairing's mailbox name; anyone can check auth belongs to it
//   key  = HKDF(S, "triage-relay-key-v1")    ChaChaPoly key for every envelope; never leaves the phone or the computer
// So this Worker (and Google, for pushes) only ever sees ids, FCM tokens and ciphertext. It can't read an alert, a
// route card or a knock, can't forge one (the apps open envelopes with `key`, bound to their kind), and can't learn S.
//
//   POST   /api/relay/register        {id, auth}              file the pairing's auth key (self-certifying: id = H(auth))
//   POST   /api/relay/push            {token, env}            signed: FCM data message {t: "alert", rid, env} to token
//   PUT    /api/relay/box/<slot>      {env}                   signed: leave an envelope (card, knock, door)
//   GET    /api/relay/box/<slot>                              signed: {env, at} or 404
//   DELETE /api/relay/box/<slot>                              signed
//   PUT    /api/relay/invite/<iid>    {env}                   a computer's "pair from anywhere" invite (10 minutes)
//   GET    /api/relay/invite/<iid>                            the phone that has the code reads it
//
// Signed requests carry x-triage-relay: id, x-triage-time: unix seconds, x-triage-sig: hex HMAC-SHA256(auth,
// "METHOD\nPATH\nTIME\nhex(SHA-256(body))"). Five minutes of clock slack.
//
// Needs a KV namespace bound as RELAY. Pushes need the secrets FCM_SERVICE_ACCOUNT_JSON (and FCM_PROJECT_ID, else
// the service account's project_id). Without them the endpoints answer 503 and the apps carry on without the relay.

const enc = new TextEncoder();
const json = (o, status = 200) => new Response(JSON.stringify(o), { status, headers: { "content-type": "application/json", "cache-control": "no-store" } });
const hex = (buf) => [...new Uint8Array(buf)].map(b => b.toString(16).padStart(2, "0")).join("");
const b64 = (s) => Uint8Array.from(atob(s), c => c.charCodeAt(0));
const b64url = (u8) => btoa(String.fromCharCode(...u8)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");

export const SLOTS = { card: 30 * 86400, knock: 120, door: 120 };
const INVITE_TTL = 600;
const MAX_ENV = 3500;          // FCM data messages carry 4 KB at most

export async function relayID(authBytes) { return hex(await crypto.subtle.digest("SHA-256", authBytes)).slice(0, 32); }

export async function signature(authBytes, method, path, time, body) {
  const k = await crypto.subtle.importKey("raw", authBytes, { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const bodyHash = hex(await crypto.subtle.digest("SHA-256", enc.encode(body)));
  return hex(await crypto.subtle.sign("HMAC", k, enc.encode(`${method}\n${path}\n${time}\n${bodyHash}`)));
}

function same(a, b) { if (a.length !== b.length) return false; let d = 0; for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i); return d === 0; }

// MARK: Rate limits: the Workers rate-limit binding when there is one (RELAY_LIMIT), else per isolate (best effort)

const counts = new Map();
async function limited(env, key, n, windowSec) {
  if (env.RELAY_LIMIT?.limit) { try { return !(await env.RELAY_LIMIT.limit({ key })).success; } catch { /* fall through */ } }
  const now = Date.now(), w = Math.floor(now / (windowSec * 1000));
  const k = `${key}#${w}`;
  const c = (counts.get(k) ?? 0) + 1;
  counts.set(k, c);
  if (counts.size > 5000) for (const old of counts.keys()) { if (!old.endsWith(`#${w}`)) counts.delete(old); }
  return c > n;
}

// MARK: Requests

export async function relay(request, env, url) {
  if (!env.RELAY) return json({ ok: false, error: "The relay isn't set up on this server" }, 503);
  const parts = url.pathname.split("/").filter(Boolean);           // api, relay, <what>, <arg>
  const what = parts[2] ?? "", arg = parts[3] ?? "";
  const ip = request.headers.get("cf-connecting-ip") ?? "local";
  const raw = request.method === "GET" || request.method === "DELETE" ? "" : await request.text();
  if (raw.length > 8192) return json({ ok: false, error: "Too big" }, 413);

  if (what === "register" && request.method === "POST") {
    if (await limited(env, `reg:${ip}`, 30, 600)) return json({ ok: false, error: "Slow down" }, 429);
    let o; try { o = JSON.parse(raw); } catch { return json({ ok: false, error: "Send {id, auth}" }, 400); }
    let auth; try { auth = b64(String(o.auth ?? "")); } catch { auth = new Uint8Array(); }
    if (auth.length !== 32 || typeof o.id !== "string" || (await relayID(auth)) !== o.id) return json({ ok: false, error: "That key doesn't match" }, 400);
    if ((await env.RELAY.get(`a:${o.id}`)) !== o.auth) {
      // a new pairing: a global daily ceiling, so many IPs together can't grow the mailbox without end
      const day = `day:reg:${new Date().toISOString().slice(0, 10)}`, n = Number((await env.RELAY.get(day)) ?? 0);
      if (n >= Number(env.RELAY_DAILY_REGISTER ?? 2000)) return json({ ok: false, error: "Too many new pairings today. Try again tomorrow." }, 429);
      await env.RELAY.put(day, String(n + 1), { expirationTtl: 3 * 86400 });
      await env.RELAY.put(`a:${o.id}`, o.auth);
    }
    return json({ ok: true });
  }

  if (what === "invite" && /^[0-9a-f]{32}$/.test(arg)) {
    if (request.method === "PUT") {
      if (await limited(env, `inv-put:${ip}`, 20, 600)) return json({ ok: false, error: "Slow down" }, 429);
      const e = envOf(raw);
      if (!e) return json({ ok: false, error: "Send {env}" }, 400);
      await env.RELAY.put(`i:${arg}`, JSON.stringify({ env: e, at: Date.now() / 1000 }), { expirationTtl: INVITE_TTL });
      return json({ ok: true });
    }
    if (request.method === "GET") {
      if (await limited(env, `inv-get:${ip}`, 30, 600)) return json({ ok: false, error: "Slow down" }, 429);
      const v = await env.RELAY.get(`i:${arg}`);
      return v ? json({ ok: true, ...JSON.parse(v) }) : json({ ok: false, error: "No invite with that code (they last 10 minutes)" }, 404);
    }
    if (request.method === "DELETE") { await env.RELAY.delete(`i:${arg}`); return json({ ok: true }); }
  }

  // everything else is signed by a registered pairing
  const id = request.headers.get("x-triage-relay") ?? "", t = request.headers.get("x-triage-time") ?? "", sig = request.headers.get("x-triage-sig") ?? "";
  if (!/^[0-9a-f]{32}$/.test(id)) return json({ ok: false, error: "Not signed" }, 401);
  const time = Number(t);
  if (!Number.isFinite(time) || Math.abs(Date.now() / 1000 - time) > 300) return json({ ok: false, error: "Check the clock" }, 401);
  const auth = await env.RELAY.get(`a:${id}`);
  if (!auth) return json({ ok: false, error: "Not registered" }, 401);
  if (!same(sig, await signature(b64(auth), request.method, url.pathname, t, raw))) return json({ ok: false, error: "Bad signature" }, 401);
  if (await limited(env, `id:${id}`, 240, 600)) return json({ ok: false, error: "Slow down" }, 429);

  if (what === "push" && request.method === "POST") {
    if (await limited(env, `push:${id}`, 30, 600)) return json({ ok: false, error: "Too many alerts in 10 minutes" }, 429);
    let o; try { o = JSON.parse(raw); } catch { return json({ ok: false, error: "Send {token, env}" }, 400); }
    const e = envOf(raw);
    if (!e || typeof o.token !== "string" || o.token.length < 20 || o.token.length > 4096) return json({ ok: false, error: "Send {token, env}" }, 400);
    return await fcmSend(env, o.token, { t: "alert", rid: id, env: e });
  }

  if (what === "box" && arg in SLOTS) {
    const k = `b:${id}:${arg}`;
    if (request.method === "PUT") {
      const e = envOf(raw);
      if (!e) return json({ ok: false, error: "Send {env}" }, 400);
      await env.RELAY.put(k, JSON.stringify({ env: e, at: Date.now() / 1000 }), { expirationTtl: SLOTS[arg] });
      return json({ ok: true });
    }
    if (request.method === "GET") {
      const v = await env.RELAY.get(k);
      return v ? json({ ok: true, ...JSON.parse(v) }) : json({ ok: false, error: "Empty" }, 404);
    }
    if (request.method === "DELETE") { await env.RELAY.delete(k); return json({ ok: true }); }
  }
  return json({ ok: false, error: "Unknown relay request" }, 404);
}

function envOf(raw) {
  try {
    const e = JSON.parse(raw).env;
    return typeof e === "string" && e.length >= 40 && e.length <= MAX_ENV && /^[A-Za-z0-9+/=]+$/.test(e) ? e : null;
  } catch { return null; }
}

// MARK: Firebase Cloud Messaging (HTTP v1), signed in here with the service account

let fcmToken = null;            // { token, exp, email }

export function resetFcmCache() { fcmToken = null; }

async function accessToken(sa) {
  const now = Math.floor(Date.now() / 1000);
  if (fcmToken && fcmToken.email === sa.client_email && fcmToken.exp - 60 > now) return fcmToken.token;
  const pem = String(sa.private_key).replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const key = await crypto.subtle.importKey("pkcs8", b64(pem), { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const part = (o) => b64url(enc.encode(JSON.stringify(o)));
  const aud = sa.token_uri || "https://oauth2.googleapis.com/token";
  const head = part({ alg: "RS256", typ: "JWT" });
  const body = part({ iss: sa.client_email, scope: "https://www.googleapis.com/auth/firebase.messaging", aud, iat: now, exp: now + 3600 });
  const sig = new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, enc.encode(`${head}.${body}`)));
  const r = await fetch(aud, {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: `grant_type=${encodeURIComponent("urn:ietf:params:oauth:grant-type:jwt-bearer")}&assertion=${head}.${body}.${b64url(sig)}`,
  });
  if (!r.ok) throw new Error(`Google sign-in said ${r.status}`);
  const t = await r.json();
  fcmToken = { token: t.access_token, exp: now + (t.expires_in ?? 3600), email: sa.client_email };
  return fcmToken.token;
}

async function fcmSend(env, token, data) {
  let sa;
  try { sa = JSON.parse(env.FCM_SERVICE_ACCOUNT_JSON ?? ""); } catch { sa = null; }
  const project = env.FCM_PROJECT_ID || sa?.project_id;
  if (!sa?.private_key || !sa?.client_email || !project) return json({ ok: false, error: "Push isn't set up on this server" }, 503);
  let bearer;
  try { bearer = await accessToken(sa); } catch (e) { console.error(e); return json({ ok: false, error: "Couldn't sign in to Firebase" }, 502); }
  const r = await fetch(`https://fcm.googleapis.com/v1/projects/${encodeURIComponent(project)}/messages:send`, {
    method: "POST",
    headers: { "content-type": "application/json", authorization: `Bearer ${bearer}` },
    // a data message (the app decrypts and shows it), high priority so a sleeping phone wakes for it, kept 10 minutes
    body: JSON.stringify({ message: { token, data, android: { priority: "HIGH", ttl: "600s" } } }),
  });
  if (r.ok) return json({ ok: true });
  const why = await r.text();
  if (r.status === 404 || /UNREGISTERED|registration-token-not-registered/.test(why)) return json({ ok: false, error: "That phone isn't registered for push any more", gone: true }, 410);
  if (r.status === 401) fcmToken = null;
  console.error(`FCM said ${r.status}: ${why}`);
  return json({ ok: false, error: `Firebase said ${r.status}` }, 502);
}
