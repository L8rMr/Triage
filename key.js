/* Triage license keys on the web: the same shape the apps accept (Tools/license/worker/src/license.js is the reference).
   80 bytes in base32 after "TRIAGE-": byte 0 is the format version, byte 1 the plan. Every plan is version 1 except beta
   (6), which is version 2. Forgiving: any case, spaces or dashes, the prefix or not, 0/1/8 typed for O/I/B.
   The signature is checked by the apps (offline) and the Worker; this only reads the shape, so the pages can say
   something useful. Nothing here leaves the browser. */
var TriageKey = (function () {
  var ALPHABET = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  var PLANS = { 1: 'pro', 2: 'family', 3: 'appstore', 4: 'test', 5: 'lifetime', 6: 'beta' };
  function versionOf(plan) { return plan === 6 ? 2 : 1; }
  function normalize(text) {
    var s = String(text || '').toUpperCase().replace(/[^A-Z0-9]/g, '').replace(/0/g, 'O').replace(/1/g, 'I').replace(/8/g, 'B');
    if (s.length === 134 && s.indexOf('TRIAGE') === 0) s = s.slice(6);
    return s;
  }
  function bytes(s) {
    var out = [], bits = 0, value = 0;
    for (var i = 0; i < s.length; i++) {
      var v = ALPHABET.indexOf(s[i]); if (v < 0) return null;
      value = ((value << 5) | v) & 0xffff; bits += 5;
      if (bits >= 8) { out.push((value >>> (bits - 8)) & 255); bits -= 8; }
    }
    return out;
  }
  /* {key, plan, version, id} for a well-formed key, else {why} in plain words */
  function check(text) {
    var bad = 'That doesn’t look like a Triage key. Paste it again from your receipt email, dashes and all.';
    var s = normalize(text);
    if (!s) return { why: 'This link has no key in it. Paste the key from your receipt email.' };
    if (s.length < 128) return { why: 'This key looks cut short (some mail apps break long links). Paste the whole key from your receipt email.' };
    if (s.length > 128 || !/^[A-Z2-7]+$/.test(s)) return { why: bad };
    var b = bytes(s);
    if (!b || b.length !== 80 || !PLANS[b[1]] || b[0] !== versionOf(b[1])) return { why: bad };
    var id = b.slice(8, 16).map(function (x) { return (x < 16 ? '0' : '') + x.toString(16); }).join('');
    return { key: 'TRIAGE-' + s.match(/.{8}/g).join('-'), plan: PLANS[b[1]], version: b[0], id: id };
  }
  return { check: check, normalize: normalize, PLANS: PLANS, versionOf: versionOf };
})();
if (typeof module !== 'undefined') module.exports = TriageKey;
