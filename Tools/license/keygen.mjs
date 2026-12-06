#!/usr/bin/env node
// Make a new Ed25519 key pair for Triage licenses.
//
//   node keygen.mjs            prints a new pair
//   node keygen.mjs --write    also puts the public key into the Mac and Windows apps
//
// The private key is printed once and never written into the repo. Keep it in a password manager and in the
// Worker (`wrangler secret put LICENSE_PRIVATE_KEY`). Lose it and you can't mint keys that today's apps accept;
// leak it and anyone can. Rotating means shipping new apps: keys signed by the old one stop working.
import { readFileSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { dirname, join } from "node:path";
import { generate } from "./worker/src/license.js";

const root = join(dirname(fileURLToPath(import.meta.url)), "../..");
export const EMBEDDED = [
  "Sources/Triage/LicenseKey.swift",       // the Mac and iPhone apps
  "Windows/Triage.Core/Core/License.cs",
];
const MARK = /("[A-Za-z0-9+/=]{44}")(;?\s*\/\/ LICENSE_PUBLIC_KEY)/;

const { privateKey, publicKey } = await generate();
console.log("Public key  (goes in the apps):  " + publicKey);
console.log("Private key (secret, never commit): " + privateKey);

if (process.argv.includes("--write")) {
  for (const f of EMBEDDED) {
    const p = join(root, f);
    const s = readFileSync(p, "utf8");
    if (!MARK.test(s)) { console.error(`No LICENSE_PUBLIC_KEY line in ${f}`); process.exit(1); }
    writeFileSync(p, s.replace(MARK, `"${publicKey}"$2`));
    console.log("Wrote the public key into " + f);
  }
  console.log("\nNext: wrangler secret put LICENSE_PRIVATE_KEY (paste the private key), then commit the apps.");
}
