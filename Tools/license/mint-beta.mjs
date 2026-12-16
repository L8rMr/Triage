#!/usr/bin/env node
// Mint beta-tester keys in bulk: Pro on every computer and phone until the beta ends, then free (with 40% off
// Founder's Lifetime). For friends, a Discord, a newsletter: forward one key per person. No Paddle, no Worker.
//
//   LICENSE_PRIVATE_KEY=… node mint-beta.mjs --count 25                    → beta-keys-<label>.csv
//   LICENSE_PRIVATE_KEY=… node mint-beta.mjs --emails friends.txt         one key per address (one per line)
//       [--ends 2027-03-31]  the day the beta ends (Pro through that whole day, UTC)
//       [--label friends]    names the batch; the same label and number always mint the same key, so rerunning is safe
//       [--out keys.csv]     where the CSV goes ("-" for the terminal)
//   node mint-beta.mjs --key-file ~/triage-license.key --count 5          the private key in a file instead
//
// The CSV (n, email, key, link, ends, id) holds live keys: keep it out of git (Tools/license/.gitignore has it).
import { readFileSync, writeFileSync } from "node:fs";
import { importPrivate, sign, idHash, parse, describe, activateURL, BETA_ENDS } from "./worker/src/license.js";

const args = Object.fromEntries(process.argv.slice(2).join(" ").split(/\s*--/).filter(Boolean).map(a => {
  const [k, ...v] = a.trim().split(/\s+/); return [k, v.join(" ") || true];
}));
const usage = "Usage: LICENSE_PRIVATE_KEY=… node mint-beta.mjs --count 25 | --emails friends.txt [--ends 2027-03-31] [--label friends] [--out keys.csv]";
const seed = process.env.LICENSE_PRIVATE_KEY ?? process.env.TRIAGE_LICENSE_PRIVATE_KEY
  ?? (typeof args["key-file"] === "string" ? readFileSync(args["key-file"], "utf8").trim() : null);
if (!seed) { console.error("Set LICENSE_PRIVATE_KEY (or pass --key-file).\n" + usage); process.exit(2); }

const emails = typeof args.emails === "string"
  ? readFileSync(args.emails, "utf8").split(/\r?\n/).map(s => s.trim()).filter(s => s && !s.startsWith("#")) : null;
const count = emails ? emails.length : Number(args.count);
if (!(count >= 1 && count <= 10000)) { console.error(usage); process.exit(2); }
const ends = typeof args.ends === "string" ? args.ends : BETA_ENDS;
if (!/^\d{4}-\d{2}-\d{2}$/.test(ends) || Number.isNaN(Date.parse(ends + "T00:00:00Z"))) { console.error("--ends wants a date like 2027-03-31"); process.exit(2); }
const label = typeof args.label === "string" ? args.label : "beta";

const priv = await importPrivate(seed);
const csv = (v) => /[",\n]/.test(String(v)) ? `"${String(v).replace(/"/g, '""')}"` : String(v);
const rows = [["n", "email", "key", "link", "ends", "id"]];
for (let i = 0; i < count; i++) {
  const email = emails?.[i] ?? "";
  // a beta key's id: the tester's email when there is one, else the batch label and number (never a real buyer's hash)
  const id = await idHash(email ? "beta:" + email : `beta:${label}#${i + 1}`);
  const key = await sign(priv, { plan: "beta", issued: new Date(), updatesUntil: new Date(ends + "T00:00:00Z"), id });
  const d = describe(parse(key));
  rows.push([i + 1, email, key, activateURL(key), d.betaEnds, d.id]);
}
const text = rows.map(r => r.map(csv).join(",")).join("\n") + "\n";
const out = typeof args.out === "string" ? args.out : `beta-keys-${label}.csv`;
if (out === "-") process.stdout.write(text);
else { writeFileSync(out, text, { mode: 0o600 }); console.error(`${count} beta key${count === 1 ? "" : "s"} (Pro until ${ends}) → ${out}`); }
