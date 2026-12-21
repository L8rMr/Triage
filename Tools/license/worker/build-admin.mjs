// node build-admin.mjs: admin/admin.html → src/admin-ui.js (the Worker serves it as a string; tests check they match)
import { readFileSync, writeFileSync } from "node:fs";
const html = readFileSync(new URL("./admin/admin.html", import.meta.url), "utf8");
const out = `// Generated from admin/admin.html by build-admin.mjs. Edit the .html, then run: node build-admin.mjs
const HTML = ${JSON.stringify(html)};
const esc = (s) => String(s ?? "").replace(/[&<>"'\\\\]/g, c => "\\\\u" + c.charCodeAt(0).toString(16).padStart(4, "0"));
export const adminPage = (email) => HTML.replace("__EMAIL__", esc(email));
export const ADMIN_HTML = HTML;
`;
writeFileSync(new URL("./src/admin-ui.js", import.meta.url), out);
console.log("src/admin-ui.js:", out.length, "bytes");
