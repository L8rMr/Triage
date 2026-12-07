#!/usr/bin/env node
// Cache-busting, automatically: every page loads config.js, site.js, key.js, checkout.js and the CSS as ?v=<hash of
// their contents>, so a change to any of them (a config flip on launch day) reaches returning visitors at once instead of
// after Cloudflare's 4-hour browser cache.   node .github/stamp.mjs          rewrite every page
//                                            node .github/stamp.mjs --check  CI: fail if a page is out of date
import { readFileSync, writeFileSync, readdirSync, statSync } from "node:fs";
import { createHash } from "node:crypto";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const assets = ["config.js", "site.js", "key.js", "checkout.js", "css/base.css", "css/parts.css"];
const h = createHash("sha256");
for (const a of assets) h.update(a + "\0" + readFileSync(join(root, a)));
const v = h.digest("hex").slice(0, 8);
const pages = [];
(function walk(d) {
  for (const n of readdirSync(d)) {
    if (n.startsWith(".") || n === "duo" || n === "fonts" || n === "img") continue;
    const p = join(d, n);
    if (statSync(p).isDirectory()) walk(p); else if (n.endsWith(".html")) pages.push(p);
  }
})(root);
const re = /((?:config|site|key|checkout)\.js|css\/(?:base|parts)\.css)\?v=[0-9a-z]+/g;
let stale = [];
for (const p of pages) {
  const s = readFileSync(p, "utf8"), t = s.replace(re, `$1?v=${v}`);
  if (s !== t) { stale.push(p.slice(root.length + 1)); if (!process.argv.includes("--check")) writeFileSync(p, t); }
}
if (process.argv.includes("--check")) {
  if (stale.length) { console.error(`Out of date (want ?v=${v}): ${stale.join(", ")}\nRun: node .github/stamp.mjs`); process.exit(1); }
  console.log(`every page loads ?v=${v}`);
} else console.log(stale.length ? `stamped ?v=${v} into ${stale.length} page(s)` : `already ?v=${v}`);
