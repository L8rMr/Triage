# Triage licenses

No accounts, no license server. A key is a signed note: who bought (as a hash of their email), which plan, how many
seats, when, and how long updates last. The Mac and Windows apps check the signature offline against a public key
compiled into them. The one server here, a Cloudflare Worker, only **mints** keys after a purchase and emails them.
It never checks a key, so if it's down, nobody's Triage stops working.

## The plans

| | Free | Pro, $39 once | Family, $59 once |
|---|---|---|---|
| Who | anyone | 1 person | 5 people |
| Computers | any | up to 3, any mix of Mac and PC | up to 10 |
| Phones | 1 computer's vitals + widget | unlimited | unlimited |
| Updates | always | 12 months; renew for $19 a year | same |

Free: Heart and Checkup with diagnoses and Quit, the menu bar pulse, Home, Files (list view, Quick Look), safe cleanup.
Pro: remote screen control, remote files, AI-agent alerts, two-computer switching, every tool and theme, App Uninstaller,
"Your call" cleanup, the grab-text and clipboard hotkeys. Every computer gets a 14-day full-Pro trial, counted down
quietly in the menu bar / tray panel. The founding price ($29) is a Paddle discount, not something the apps know about.

**Updates:** a key unlocks every build made on or before its *updates until* date (release builds stamp
`TriageBuildDate` into the Mac's Info.plist; Windows stamps `BuildDate` into Triage.Core). Those builds stay Pro for good.
A newer build runs free with a calm "Renew updates ($19 a year) or keep using a version from before …" card, and the
updaters won't auto-install a build the key wouldn't unlock. A renewal is a new key for the same email with 12 more
months (give the renewal price `custom_data {"plan": "renew"}`, or `"family"` for a Family renewal).

**Enforced on the computer:** the Mac and PC refuse the phone's Pro requests themselves when they aren't Pro
(licensed or in their trial): remote screen and input, file actions, tools, AI alerts. Vitals, browsing and Quit stay
free. The refusal starts with "Part of Triage Pro", which the phone shows as its locked card.

## The key format

80 bytes, base32 (A–Z, 2–7), in groups of 8 after `TRIAGE-`. The first 16 bytes are the payload, the other 64 are an
Ed25519 signature of them:

| byte | meaning |
|---|---|
| 0 | format version, 1 |
| 1 | plan: 1 Pro, 2 Family, 3 Pro bought on the iPhone |
| 2 | computers |
| 3 | people |
| 4–5 | issued, days since 2024-01-01 UTC (big-endian) |
| 6–7 | updates until, same |
| 8–15 | first 8 bytes of SHA-256 of `triage-license-v1:` + the lowercased email (or `appstore:` + the original transaction id) |

`worker/src/license.js` is the reference; `Sources/Triage/License.swift` and `Windows/Triage.Core/Core/License.cs` read
the same bytes. Input is forgiving: any case, with or without dashes, spaces or the prefix, and `0/1/8` for `O/I/B`.

## One-time setup

1. **Make the key pair. Do this first** (Node 20+):
   ```sh
   node Tools/license/keygen.mjs --write
   ```
   The public key committed today (`3DUVa1bh…`) is a throwaway from the coding session; its private half was deleted,
   so nobody can mint keys for it, you included. Tagged releases refuse to build while it's still there (mac-release.yml
   and windows.yml check). The script prints the new private key once and writes the public key into the Mac and
   Windows apps; put the private key in your password manager and never commit it. Rotating later means keys from the
   old pair stop working in new builds.

2. **Paddle (Billing)**: make a product "Triage Pro" with a $39 one-time price, and "Triage Family" at $59. Add a
   discount for the founding price. Point the website's buy button (`https://triage.alenlvovich.com/buy`) at a Paddle
   checkout. Under *Developer tools › Notifications*, add a destination
   `https://triage.alenlvovich.com/api/license/paddle` for `transaction.completed`, and copy its secret key. Make an
   API key with *customers: read* (the webhook only carries a customer id; the Worker looks the email up).

3. **Email**: a [Resend](https://resend.com) (or Postmark) account with the sending domain verified, and an API key.

4. **Deploy the Worker**:
   ```sh
   cd Tools/license/worker
   npx wrangler secret put LICENSE_PRIVATE_KEY     # from step 1
   npx wrangler secret put PADDLE_WEBHOOK_SECRET   # the notification destination's secret key
   npx wrangler secret put PADDLE_API_KEY
   npx wrangler secret put EMAIL_API_KEY           # Resend or Postmark
   npx wrangler deploy
   ```
   Edit `wrangler.toml` first: `PADDLE_PRICE_FAMILY` (the Family price id), `EMAIL_FROM`, `EMAIL_PROVIDER`, and the
   route (see *Where the Worker lives* below). Make the `SENT` KV namespace (`npx wrangler kv namespace create SENT`) and paste
   its id into `wrangler.toml`, so a retried webhook never emails twice. Use `PADDLE_ENV = "sandbox"` with sandbox keys
   to try it end to end. A webhook with a malformed timestamp is refused; an unexpected plan name mints Pro (logged)
   instead of failing, so a buyer always gets an email.

5. **iPhone purchases**: nothing is needed to mint keys for App Store purchases (the Worker checks Apple's signature
   itself). Optionally, so refunds are noticed, make an In-App Purchase key in App Store Connect › Users and Access ›
   Integrations › In-App Purchase, then
   ```sh
   npx wrangler secret put APPSTORE_ISSUER_ID
   npx wrangler secret put APPSTORE_KEY_ID
   npx wrangler secret put APPSTORE_PRIVATE_KEY    # the whole .p8 file
   ```

## Where the Worker lives

Two ways, same code (it matches on the end of the path, so both work at once):

- **workers.dev only (the default):** `workers_dev = true` and no `routes`. Nothing about alenlvovich.com has to be on
  Cloudflare. `npx wrangler deploy` prints the URL, `https://triage-license.<your-subdomain>.workers.dev` (your
  subdomain is under Workers & Pages › Overview). Use `<that>/paddle` as the Paddle destination, and point the iPhone's
  `Pro.keyEndpoint` (`iOS/Triage/Sources/Pro.swift`, today `https://triage.alenlvovich.com/api/license/appstore`) at
  `<that>/appstore`, or turn on the route below before shipping the phone app.
- **Under the website's host:** once alenlvovich.com is a Cloudflare zone, uncomment `routes` in `wrangler.toml`
  (`triage.alenlvovich.com/api/license/*`) and deploy again. Then `/api/license/paddle`, `/api/license/appstore` and
  `/api/license/waitlist` work there too.

## The waitlist

The landing page at `https://triage.alenlvovich.com` posts `{"email": "…"}` to `POST /waitlist` and gets `{"ok": true}`.
Only that origin (and `http://localhost:*` / `127.0.0.1` for testing; add more in `WAITLIST_ORIGINS`) passes CORS. The
Worker checks the address, ignores anyone who filled the hidden `website` field (bots), allows 5 tries a minute per IP,
and stores `{email, at, source}` in KV under the lowercased email. Signing up twice changes nothing and sends nothing.

Setup, once:

```sh
cd Tools/license/worker
npx wrangler kv namespace create WAITLIST         # paste the id into wrangler.toml's WAITLIST block and uncomment it
openssl rand -hex 24 | npx wrangler secret put WAITLIST_EXPORT_TOKEN   # or type one; keep a copy for exports
npx wrangler secret put RESEND_API_KEY            # optional: sends "You're on the list for Triage. One email at launch, nothing else."
npx wrangler deploy
```

`WAITLIST_FROM` in `wrangler.toml` is the sender (its domain must be verified in Resend). No `RESEND_API_KEY`, no email.
Optionally uncomment the `[[ratelimits]]` block to use Cloudflare's rate limiter instead of KV counters.

The site's form should post to `https://triage-license.<your-subdomain>.workers.dev/waitlist` (or
`https://triage.alenlvovich.com/api/license/waitlist` with the route on):

```js
await fetch(WAITLIST_URL, { method: "POST", headers: { "content-type": "application/json" },
  body: JSON.stringify({ email, website: honeypotInput.value, source: "landing" }) });
```

Get the list as a CSV (email, at, source):

```sh
curl -H "Authorization: Bearer $WAITLIST_EXPORT_TOKEN" https://triage-license.<your-subdomain>.workers.dev/waitlist/export -o waitlist.csv
```

Try it from a terminal: `curl -X POST -H 'content-type: application/json' -d '{"email":"you@example.com"}' <url>/waitlist`.

## How an iPhone purchase unlocks the computers

The phone can't sign keys, and the computers shouldn't need to parse Apple's certificate chain. So:

1. The phone buys `com.alenlvovich.triage.pro` with StoreKit 2.
2. It sends the signed transaction (JWS) to `POST /api/license/appstore`. The Worker checks it really is Apple's:
   the ES256 signature against the leaf certificate in its `x5c` header, leaf ← intermediate ← root, the root pinned to
   Apple Root CA - G3 by SHA-256, and Apple's App Store marker extensions on the leaf and intermediate (so a developer
   certificate can't sign a fake purchase). A bare or copied transaction id gets nothing. It checks the bundle id,
   product id and refunds (and asks the App Store Server API too, when its key is set), then mints a key (plan 3).
   The same purchase always gets the same key, so asking again is "restore".
3. **Sandbox (TestFlight) purchases are free, so they never mint a real key.** `APPSTORE_ALLOW_SANDBOX` is `"false"`;
   set it to `"true"` only on a staging Worker, where sandbox purchases get a *test* key (plan 4) that the apps honor
   for 14 days.
4. The phone shows the key (copy it to any computer), and sends it by itself to each computer it connects to over the
   encrypted link (`license` op), since the computers enforce Pro. The computer checks it offline like any other key.

The other way round needs no server: a computer that's Pro (licensed or in its trial) says `"pro": true` in its hello
and vitals, and the phone unlocks its Pro screens. A computer that doesn't send the field (pre-licensing) counts as
not Pro on the phone.

## Day to day

```sh
# a key by hand (a refund swap, a friend):
TRIAGE_LICENSE_PRIVATE_KEY=… node Tools/license/issue.mjs --email someone@example.com --plan family
# is this key good for the shipped apps?
node Tools/license/verify.mjs TRIAGE-…
# the Worker's own test (no network, throwaway keys):
node Tools/license/worker/test.mjs
```

Lost key? The same email always mints the same key: run `issue.mjs` with their email and the original purchase date
(`--issued 2026-12-05`).
