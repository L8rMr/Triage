// Checks that a StoreKit 2 signed transaction (JWS) really comes from Apple, with WebCrypto and a tiny DER reader:
//   the JWS is signed (ES256) by the leaf certificate in its x5c header,
//   the leaf is signed by the intermediate, the intermediate by the root,
//   the root is byte-for-byte Apple Root CA - G3 (pinned by SHA-256),
//   and the leaf and intermediate carry Apple's App Store receipt-signing markers (so a developer certificate
//   that also chains to Apple's root can't sign a fake purchase).

/// SHA-256 of Apple Root CA - G3, as Apple lists it (support.apple.com, "List of available root certificates").
export const APPLE_ROOT_G3 = "63343abfb89a6a03ebb57e9b3f5fa7be7c4f5c756f3017b3a8c488c3653e9179";
/// Tests swap in their own root; nothing else touches this.
export const trust = { root: APPLE_ROOT_G3 };

const OID = {
  leafMarker: [0x2a, 0x86, 0x48, 0x86, 0xf7, 0x63, 0x64, 0x06, 0x0b, 0x01],        // 1.2.840.113635.100.6.11.1
  intermediateMarker: [0x2a, 0x86, 0x48, 0x86, 0xf7, 0x63, 0x64, 0x06, 0x02, 0x01], // 1.2.840.113635.100.6.2.1
  ecdsaSha256: [0x2a, 0x86, 0x48, 0xce, 0x3d, 0x04, 0x03, 0x02],
  ecdsaSha384: [0x2a, 0x86, 0x48, 0xce, 0x3d, 0x04, 0x03, 0x03],
  p256: [0x2a, 0x86, 0x48, 0xce, 0x3d, 0x03, 0x01, 0x07],
  p384: [0x2b, 0x81, 0x04, 0x00, 0x22],
};

const b64 = (s) => Uint8Array.from(atob(s), c => c.charCodeAt(0));
const b64url = (s) => b64(s.replace(/-/g, "+").replace(/_/g, "/") + "===".slice((s.length + 3) % 4));
const hex = (buf) => [...new Uint8Array(buf)].map(b => b.toString(16).padStart(2, "0")).join("");

function contains(hay, needle) {
  outer: for (let i = 0; i + needle.length <= hay.length; i++) {
    for (let j = 0; j < needle.length; j++) if (hay[i + j] !== needle[j]) continue outer;
    return true;
  }
  return false;
}

/// One DER element at `off`: its tag, where its content starts and where it ends.
function tlv(b, off) {
  const tag = b[off];
  let len = b[off + 1], p = off + 2;
  if (len & 0x80) { const n = len & 0x7f; len = 0; for (let i = 0; i < n; i++) len = len * 256 + b[p++]; }
  return { tag, off, start: p, end: p + len };
}
function children(b, el) { const out = []; for (let p = el.start; p < el.end;) { const c = tlv(b, p); out.push(c); p = c.end; } return out; }

function parseCert(der) {
  const cert = tlv(der, 0);
  const [tbs, alg, sig] = children(der, cert);
  const parts = children(der, tbs);
  const fields = parts[0].tag === 0xa0 ? parts.slice(1) : parts;   // [0] version is optional
  const spki = fields[5];
  const algOid = der.slice(children(der, alg)[0].start, children(der, alg)[0].end);
  return {
    der,
    tbs: der.slice(tbs.off, tbs.end),
    spki: der.slice(spki.off, spki.end),
    sigAlg: algOid,
    signature: der.slice(sig.start + 1, sig.end),                  // BIT STRING: skip the unused-bits byte
  };
}

const same = (a, b) => a.length === b.length && a.every((x, i) => x === b[i]);
function curveOf(spki) { return contains(spki, OID.p384) ? ["P-384", 48] : contains(spki, OID.p256) ? ["P-256", 32] : null; }

/// DER ECDSA signature → the raw r||s WebCrypto wants.
function rawSig(der, n) {
  const seq = tlv(der, 0);
  const [r, s] = children(der, seq).map(x => der.slice(x.start, x.end));
  const fix = (v) => { while (v.length > n && v[0] === 0) v = v.slice(1); const o = new Uint8Array(n); o.set(v, n - v.length); return o; };
  const out = new Uint8Array(2 * n); out.set(fix(r)); out.set(fix(s), n);
  return out;
}

async function signedBy(child, issuer) {
  const curve = curveOf(issuer.spki);
  const hash = same(child.sigAlg, OID.ecdsaSha384) ? "SHA-384" : same(child.sigAlg, OID.ecdsaSha256) ? "SHA-256" : null;
  if (!curve || !hash) return false;
  const key = await crypto.subtle.importKey("spki", issuer.spki, { name: "ECDSA", namedCurve: curve[0] }, false, ["verify"]);
  return crypto.subtle.verify({ name: "ECDSA", hash }, key, rawSig(child.signature, curve[1]), child.tbs);
}

/// The transaction inside, if (and only if) Apple signed it. Throws with a short reason otherwise.
export async function verifyAppleJWS(jws) {
  const [h, p, s] = String(jws).split(".");
  if (!h || !p || !s) throw new Error("Not a signed transaction");
  const header = JSON.parse(new TextDecoder().decode(b64url(h)));
  if (header.alg !== "ES256" || !Array.isArray(header.x5c) || header.x5c.length < 3) throw new Error("Not signed by the App Store");
  const [leaf, mid, root] = header.x5c.slice(0, 3).map(c => parseCert(b64(c)));
  if (hex(await crypto.subtle.digest("SHA-256", root.der)) !== trust.root) throw new Error("Not Apple's root certificate");
  if (!contains(leaf.der, OID.leafMarker) || !contains(mid.der, OID.intermediateMarker)) throw new Error("Not an App Store signing certificate");
  if (!(await signedBy(mid, root)) || !(await signedBy(leaf, mid))) throw new Error("Broken certificate chain");
  if (curveOf(leaf.spki)?.[0] !== "P-256") throw new Error("Unexpected signing key");
  const key = await crypto.subtle.importKey("spki", leaf.spki, { name: "ECDSA", namedCurve: "P-256" }, false, ["verify"]);
  const ok = await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, key, b64url(s), new TextEncoder().encode(`${h}.${p}`));
  if (!ok) throw new Error("Bad signature");
  return JSON.parse(new TextDecoder().decode(b64url(p)));
}
