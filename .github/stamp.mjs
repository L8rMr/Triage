#!/usr/bin/env node
// Cache-busting, automatically: every page loads config.js, site.js, key.js, checkout.js, and the CSS as ?v=<hash of
// their contents>, so a change to any of them (a config flip on launch day) reaches returning visitors at once instead of
// after Cloudflare's 4-hour browser cache.   node .github/stamp.mjs          rewrite every page
//                                            node .github/stamp.mjs --check  CI: fail if a page is out of date
//
// Search indexing follows LAUNCHED in config.js (it no longer gates the download tiles). While it's false,
// every page says <meta name="robots" content="noindex, nofollow">. Flip it to true, run this script, commit: the public
// pages say "index, follow" and sitemap.xml lists them with fresh lastmod dates. The pages in PRIVATE stay noindex
// for good (checkout, renewal, key activation, the post-beta thank-you). robots.txt never changes: crawlers have to
// be able to fetch a page to see its noindex, so it blocks nothing but /api/.
import { readFileSync, writeFileSync, readdirSync, statSync, existsSync } from "node:fs";
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const assets = ["config.js", "site.js", "key.js", "checkout.js", "css/base.css", "css/parts.css", "css/light.css"];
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
const re = /((?:config|site|key|checkout)\.js|css\/(?:base|parts|light)\.css)\?v=[0-9a-z]+/g;
let stale = [];
for (const p of pages) {
  const s = readFileSync(p, "utf8"), t = s.replace(re, `$1?v=${v}`);
  if (s !== t) { stale.push(p.slice(root.length + 1)); if (!process.argv.includes("--check")) writeFileSync(p, t); }
}
if (process.argv.includes("--check")) {
  if (stale.length) { console.error(`Out of date (want ?v=${v}): ${stale.join(", ")}\nRun: node .github/stamp.mjs`); process.exit(1); }
  console.log(`every page loads ?v=${v}`);
} else console.log(stale.length ? `stamped ?v=${v} into ${stale.length} page(s)` : `already ?v=${v}`);

// ---- search indexing, sitemap.xml, robots.txt ----
const SITE = "https://triage.fyi/";
const PRIVATE = ["activate/index.html", "buy/index.html", "renew/index.html", "beta/index.html", "beta/thanks/index.html", "404.html", "new/index.html"];
const m = readFileSync(join(root, "config.js"), "utf8").match(/^const LAUNCHED = (true|false)\b/m);
if (!m) { console.error("config.js: can't find `const LAUNCHED = true|false`"); process.exit(1); }
const launched = m[1] === "true";
const rel = (p) => p.slice(root.length + 1).replace(/\\/g, "/");
const urlOf = (r) => SITE + r.replace(/index\.html$/, "");
const robotsRe = /<meta name="robots" content="[^"]*">/;
const problems = [];
const publicPages = [];
for (const p of pages) {
  const r = rel(p), priv = PRIVATE.includes(r);
  if (!priv) publicPages.push(r);
  const want = `<meta name="robots" content="${!priv && launched ? "index, follow, max-image-preview:large" : "noindex, nofollow"}">`;
  const s = readFileSync(p, "utf8");
  if (!robotsRe.test(s)) { problems.push(`${r}: no <meta name="robots">`); continue; }
  if (s.match(robotsRe)[0] !== want) {
    if (process.argv.includes("--check")) problems.push(`${r}: robots meta should be ${want} (LAUNCHED = ${launched})`);
    else writeFileSync(p, s.replace(robotsRe, want));
  }
  if (!priv && !s.includes(`<link rel="canonical" href="${urlOf(r)}">`)) problems.push(`${r}: canonical should be ${urlOf(r)}`);
  for (const [, j] of s.matchAll(/<script type="application\/ld\+json">([\s\S]*?)<\/script>/g)) {
    try { JSON.parse(j); } catch (e) { problems.push(`${r}: JSON-LD doesn't parse (${e.message})`); }
  }
}
publicPages.sort((a, b) => (a === "index.html" ? -1 : b === "index.html" ? 1 : a.localeCompare(b)));
// lastmod: the day the page's words last changed. Ignores ?v= stamps and the robots line, so neither bumps it.
const norm = (t) => t.replace(/\?v=[0-9a-z]+/g, "").replace(robotsRe, "");
const git = (...a) => { try { return execFileSync("git", ["-C", root, ...a], { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] }).trim(); } catch { return ""; } };
const today = new Date().toISOString().slice(0, 10);
const lastmod = (r) => {
  const head = git("show", `HEAD:${r}`);
  if (!head || norm(head) !== norm(readFileSync(join(root, r), "utf8"))) return today;
  return git("log", "-1", "--format=%cs", "--", r) || today;
};
const smPath = join(root, "sitemap.xml");
const smOld = existsSync(smPath) ? readFileSync(smPath, "utf8") : "";
const smUrls = [...smOld.matchAll(/<loc>([^<]+)<\/loc>/g)].map((x) => x[1]);
const wantUrls = publicPages.map(urlOf);
if (process.argv.includes("--check")) {
  if (smUrls.join() !== wantUrls.join()) problems.push(`sitemap.xml should list ${wantUrls.join(", ")}`);
} else {
  const body = publicPages.map((r) => `  <url><loc>${urlOf(r)}</loc><lastmod>${lastmod(r)}</lastmod></url>`).join("\n");
  const sm = `<?xml version="1.0" encoding="UTF-8"?>\n<!-- Written by node .github/stamp.mjs: every page except the private ones listed there. -->\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${body}\n</urlset>\n`;
  if (sm !== smOld) { writeFileSync(smPath, sm); console.log(`sitemap.xml: ${publicPages.length} pages`); }
}
const robots = readFileSync(join(root, "robots.txt"), "utf8");
if (!robots.includes(`Sitemap: ${SITE}sitemap.xml`)) problems.push("robots.txt: missing the Sitemap line");
for (const [, d] of robots.matchAll(/^Disallow:\s*(\S+)/gim))
  for (const u of wantUrls) if (("/" + u.slice(SITE.length)).startsWith(d)) problems.push(`robots.txt blocks ${u}`);
if (problems.length) { console.error(problems.join("\n")); process.exit(1); }
console.log(`search: ${launched ? "public pages indexable" : "every page noindex until LAUNCHED"} (${publicPages.length} public, ${PRIVATE.length} always private)`);
