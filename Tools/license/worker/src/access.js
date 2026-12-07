// Cloudflare Access in front of /api/beta/admin*: Access signs in Alen (email code to hello@triage.fyi) and adds a
// Cf-Access-Jwt-Assertion header. The Worker checks that JWT itself too, so a request that somehow skips Access
// (a misrouted path, a mistyped Access rule) still gets nothing. Needs ACCESS_TEAM_DOMAIN (e.g. "triage.cloudflareaccess.com")
// and ACCESS_AUD (the Access application's audience tag); without either, the admin pages answer 503.

const b64u = (s) => Uint8Array.from(atob(String(s).replace(/-/g, "+").replace(/_/g, "/") + "===".slice((String(s).length + 3) % 4)), c => c.charCodeAt(0));
let jwks = null, jwksAt = 0, jwksFor = "";

async function keys(team, force = false) {
  if (!force && jwks && jwksFor === team && Date.now() - jwksAt < 3600000) return jwks;
  const r = await fetch(`https://${team}/cdn-cgi/access/certs`);
  if (!r.ok) throw new Error(`Access certs: ${r.status}`);
  jwks = (await r.json()).keys ?? []; jwksAt = Date.now(); jwksFor = team;
  return jwks;
}
export function resetAccessCache() { jwks = null; jwksAt = 0; jwksFor = ""; }

/// The signed-in identity ({email, sub}) or null. Only RS256 tokens from the team's own keys, for this audience, unexpired.
export async function accessUser(request, env, now = Date.now()) {
  const team = String(env.ACCESS_TEAM_DOMAIN ?? "").replace(/^https?:\/\//, "").replace(/\/+$/, ""), aud = env.ACCESS_AUD;
  if (!team || !aud) return null;
  const jwt = request.headers.get("cf-access-jwt-assertion");
  if (!jwt) return null;
  const parts = jwt.split(".");
  if (parts.length !== 3) return null;
  let head, body;
  try { head = JSON.parse(new TextDecoder().decode(b64u(parts[0]))); body = JSON.parse(new TextDecoder().decode(b64u(parts[1]))); } catch { return null; }
  if (head.alg !== "RS256" || !head.kid) return null;
  let jwk = (await keys(team)).find(k => k.kid === head.kid);
  if (!jwk) jwk = (await keys(team, true)).find(k => k.kid === head.kid);       // keys rotate
  if (!jwk) return null;
  const key = await crypto.subtle.importKey("jwk", { kty: jwk.kty, n: jwk.n, e: jwk.e, alg: "RS256", ext: true },
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["verify"]);
  const ok = await crypto.subtle.verify("RSASSA-PKCS1-v1_5", key, b64u(parts[2]), new TextEncoder().encode(parts[0] + "." + parts[1]));
  if (!ok) return null;
  const auds = Array.isArray(body.aud) ? body.aud : [body.aud];
  if (!auds.includes(aud)) return null;
  if (body.iss !== `https://${team}`) return null;
  const t = now / 1000;
  if (!(typeof body.exp === "number" && body.exp > t) || (typeof body.nbf === "number" && body.nbf > t + 60)) return null;
  if (!body.email && !body.sub) return null;
  return { email: body.email ?? null, sub: body.sub };
}
