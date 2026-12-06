#!/usr/bin/env node
// Check a key against the public key the Mac app ships with:  node verify.mjs TRIAGE-…
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { dirname, join } from "node:path";
import { importPublic, verify } from "./worker/src/license.js";

const swift = readFileSync(join(dirname(fileURLToPath(import.meta.url)), "../../Sources/Triage/LicenseKey.swift"), "utf8");
const pub = swift.match(/"([A-Za-z0-9+/=]{44})"\s*\/\/ LICENSE_PUBLIC_KEY/)[1];
const r = await verify(await importPublic(pub), process.argv.slice(2).join(""));
console.log(r ? JSON.stringify(r, null, 2) : "Not a valid Triage key for this public key");
process.exit(r ? 0 : 1);
