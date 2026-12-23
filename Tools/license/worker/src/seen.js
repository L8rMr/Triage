// Key check-ins: which keys are in use, on how many computers, and which are revoked.
//
//   POST /api/license/seen   {"k": "<sha-256 of the key, hex>", "i": "<install id>", "p": "windows|mac|iphone|android", "v": "1.0.2"}
//                            → {"ok": true, "revoked": false, "computers": 2}
//
// The apps send this when a key is entered and then about once a day. Never the key itself: its SHA-256 (upper-cased,
// trimmed first), which can't be turned back into a key. The install id is random, made by the app on first use; no
// name, email, or device details. Offline, keys keep working and the app checks in later.
//
// KV (BETA namespace): seen:<hash> → {first, last, installs: {<id>: {p, v, first, last}}}; revoked:<hash> → reason; deleted:<hash> → when.
// Phones don't count toward the 3 computers (they're unlimited), and an install not seen for 90 days stops counting.

const json = (o, status = 200) => new Response(JSON.stringify(o), { status, headers: { "content-type": "application/json", "cache-control": "no-store" } });
const PLATFORMS = ["windows", "mac", "iphone", "android"];
export const COMPUTERS = ["windows", "mac"];
const MAX_INSTALLS = 50;
const DAY = 86400000;
const readJSON = async (kv, key) => { try { const t = await kv.get(key); return t ? JSON.parse(t) : null; } catch { return null; } };

/// The same hash the apps send: SHA-256 of the key, trimmed and upper-cased, as lowercase hex.
export async function keyHash(key) {
  const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(String(key ?? "").trim().toUpperCase()));
  return [...new Uint8Array(d)].map(b => b.toString(16).padStart(2, "0")).join("");
}

/// Computers (not phones) seen in the last 90 days.
export function computersOf(rec, now = Date.now()) {
  if (!rec?.installs) return 0;
  return Object.values(rec.installs).filter(x => COMPUTERS.includes(x.p) && now - Date.parse(x.last + "T00:00:00Z") <= 90 * DAY).length;
}

export async function seen(request, env, now = new Date()) {
  if (request.method !== "POST") return json({ ok: false, error: "POST only" }, 405);
  if (!env.BETA) return json({ ok: false, error: "Not set up" }, 503);
  if (env.BETA_LIMIT) {
    const ip = request.headers.get("cf-connecting-ip") ?? "?";
    const { success } = await env.BETA_LIMIT.limit({ key: "seen:" + ip }).catch(() => ({ success: true }));
    if (!success) return json({ ok: false, error: "Slow down" }, 429);
  }
  let o;
  try { o = await request.json(); } catch { return json({ ok: false, error: "Bad JSON" }, 400); }
  const k = String(o?.k ?? ""), i = String(o?.i ?? ""), p = String(o?.p ?? ""), v = String(o?.v ?? "").slice(0, 20);
  if (!/^[0-9a-f]{64}$/.test(k) || !/^[A-Za-z0-9-]{8,64}$/.test(i) || !PLATFORMS.includes(p)) return json({ ok: false, error: "Bad check-in" }, 400);

  const today = now.toISOString().slice(0, 10);
  const [revoked, rec0] = await Promise.all([env.BETA.get(`revoked:${k}`), readJSON(env.BETA, `seen:${k}`)]);
  const rec = rec0 ?? { first: today, last: today, installs: {} };
  const had = rec.installs[i];
  const changed = !had || had.last !== today || had.v !== v || had.p !== p;
  rec.installs[i] = { p, v, first: had?.first ?? today, last: today };
  rec.last = today;
  // keep the newest 50 installs (a key passed around a forum would otherwise grow without end)
  const ids = Object.keys(rec.installs);
  if (ids.length > MAX_INSTALLS)
    for (const old of ids.sort((a, b) => rec.installs[a].last.localeCompare(rec.installs[b].last)).slice(0, ids.length - MAX_INSTALLS)) delete rec.installs[old];
  // a deleted key (always revoked too) isn't tracked again
  if (changed && !(revoked != null && await env.BETA.get(`deleted:${k}`) != null)) await env.BETA.put(`seen:${k}`, JSON.stringify(rec));     // at most once a day per install: KV's write budget
  return json({ ok: true, revoked: revoked != null, computers: computersOf(rec, now.getTime()) });
}

/// What the tracker shows for one key: unused, or when it was first used and on how many computers; and revoked.
export async function keyStatus(env, key, now = Date.now()) {
  const k = await keyHash(key);
  const [rec, revoked] = await Promise.all([readJSON(env.BETA, `seen:${k}`), env.BETA.get(`revoked:${k}`)]);
  return {
    hash: k, revoked: revoked != null, used: !!rec, first: rec?.first ?? null, last: rec?.last ?? null,
    computers: rec ? computersOf(rec, now) : 0,
    phones: rec ? Object.values(rec.installs).filter(x => !COMPUTERS.includes(x.p)).length : 0,
  };
}

export async function setRevoked(env, key, on, reason = "") {
  const k = await keyHash(key);
  if (on) await env.BETA.put(`revoked:${k}`, JSON.stringify({ at: new Date().toISOString(), reason: String(reason).slice(0, 120) }));
  else await env.BETA.delete(`revoked:${k}`);
  return k;
}
