// key.js (the web's key-shape check) against real keys: a v1 Family key and a v2 beta key from the apps' test vectors,
// plus the things it must refuse. The apps and the Worker check signatures; this is only the shape.
import assert from "node:assert/strict";
import { createRequire } from "node:module";
const K = createRequire(import.meta.url)("../key.js");
const fam = "TRIAGE-AEBAUBIC-4QCFDL3U-QLWPJCDW-EAMVGOEL-57ERW4YJ-RTWUFC2M-GZXCWRMF-WXSABYWP-IV4I6FXF-V4YU2CID-NKTMO72C-ZCX4DBMG-LJQ5RBFZ-BTDTK2TV-TEZG52D7-6IPOUHQA";
const life = "TRIAGE-AECQGAIE-F3777SLR-JIA5OWIA-FIOYLNCK-74N437FO-JU7FMHV2-254ZJI5C-FUOBOMUZ-GFCW53O5-S5332U7D-232BDIXR-35LFDTPR-UBZNTQCT-AP4L2HKG-JTVBQPGS-3XOVJ5QM";
const beta = "TRIAGE-AIDAGAIE-F4CKCMTV-KE35CPG4-VBAMYS4A-QBRBAZGD-5LOID7ZF-PZNTCPFU-6ZIA5VBL-VGATBPOR-LWVLIXZO-FWF333QA-DYFADC4Y-AE2UGF7N-CKFMLIVV-QN3BRD7K-UZRMDJQH";
const unknownPlan = "TRIAGE-AEEQGAIE-F4CKCMTV-KE35CPG4-VDC3LGLJ-C6RMNJ7B-M2DKOW6Q-YZGAOOKG-MJFE72J6-VV5Y2TBT-NZMQ7CCF-CAVR7PQX-E2FJPIVW-6NQR32RW-AQ6374FB-FDN4Y2U2-YMG3XVAO";
const betaV1 = "TRIAGE-AEDAGAIE-F4CKCMTV-KE35CPG4-VAQYI4SM-TOCUG6IQ-LDSYHUQP-U37IXUHB-GXEHVTMT-PHPRHWST-BJPQNABP-DAL6OBRL-F2YDALBM-DHSBE6IG-GEFLYTK6-HMHVKJOK-QPGH32YL";
let r = K.check(fam.toLowerCase().replace(/-/g, " "));
assert.equal(r.key, fam); assert.equal(r.plan, "family"); assert.equal(r.version, 1); assert.equal(r.id, "af7482ecf4887620");
r = K.check(life); assert.equal(r.plan, "lifetime"); assert.equal(r.version, 1);
r = K.check("triage-" + beta.slice(7)); assert.equal(r.key, beta); assert.equal(r.plan, "beta"); assert.equal(r.version, 2, "v2 beta keys pass"); assert.equal(r.id, "32755137d13cdca8");
assert.ok(K.check(unknownPlan).why, "an unknown plan is refused");
assert.ok(K.check(betaV1).why, "beta in a v1 key is refused");
assert.match(K.check(beta.slice(0, 60)).why, /cut short/);
assert.match(K.check("").why, /no key/);
assert.ok(K.check(beta + "AA").why);
console.log("key.js ok: v1 and v2 keys, unknown plans, and mismatched versions refused");
