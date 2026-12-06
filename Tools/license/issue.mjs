#!/usr/bin/env node
// Mint a license key by hand (a refund swap, a friend, a giveaway).
//
//   TRIAGE_LICENSE_PRIVATE_KEY=… node issue.mjs --email someone@example.com [--plan pro|family]
//                                              [--issued 2026-12-05] [--updates-until 2027-12-05]
//                                              [--computers 3] [--people 1]
//   --plan lifetime --serial 17         Founder's Lifetime (updates forever); the number must be one the Worker hasn't
//                                       used (check GET /api/license/founders), and minting by hand doesn't move its counter
//   node issue.mjs --key-file ~/triage-license.key --email …       (the private key in a file instead)
import { readFileSync } from "node:fs";
import { importPrivate, sign, verify, idHash, parse, describe } from "./worker/src/license.js";

const args = Object.fromEntries(process.argv.slice(2).join(" ").split(/\s*--/).filter(Boolean).map(a => {
  const [k, ...v] = a.trim().split(/\s+/); return [k, v.join(" ") || true];
}));
if (!args.email) { console.error("Usage: node issue.mjs --email someone@example.com [--plan pro|family]"); process.exit(2); }
const seed = process.env.TRIAGE_LICENSE_PRIVATE_KEY ?? (args["key-file"] ? readFileSync(args["key-file"], "utf8").trim() : null);
if (!seed) { console.error("Set TRIAGE_LICENSE_PRIVATE_KEY or pass --key-file"); process.exit(2); }

const issued = args.issued ? new Date(args.issued + "T00:00:00Z") : new Date();
const key = await sign(await importPrivate(seed), {
  plan: args.plan ?? "pro",
  issued,
  updatesUntil: args["updates-until"] ? new Date(args["updates-until"] + "T00:00:00Z") : undefined,
  computers: args.computers ? Number(args.computers) : undefined,
  people: args.people ? Number(args.people) : undefined,
  serial: args.serial ? Number(args.serial) : undefined,
  id: await idHash(args.email),
});
console.log(key);
console.error(JSON.stringify(describe(parse(key))));
