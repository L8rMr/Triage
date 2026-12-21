# Triage licenses

No accounts, no license server. A key is a signed note: who bought (as a hash of their email), which plan, how many
seats, when, and how long updates last. The Mac and Windows apps check the signature offline against a public key
compiled into them. The one server here, a Cloudflare Worker, only **mints** keys after a purchase and emails them.
It never checks a key, so if it's down, nobody's Triage stops working.

## The plans

> **December 18, 2026: one price for life, $5 (was $12 from Dec 16).** Triage Pro is **$5 once**, one person on up to 3 computers and every
> phone, with every update forever (the Worker mints Pro, Family and App Store keys with updates-until `0xFFFF`).
> Family, Founder's Lifetime, and the $19 renewal are no longer sold; the iPhone in-app purchase is $5 too. The
> table and notes below describe the original plans, and the code still reads every key they minted.

| | Free | Pro, $39 once | Family, $59 once | Founder's Lifetime, $59 once |
|---|---|---|---|---|
| Who | anyone | 1 person | 5 people | 1 person; **the first 1,000 buyers only** |
| Computers | any | up to 3, any mix of Mac and PC | up to 10 | up to 3, any mix |
| Phones | 1 computer's vitals + widget | unlimited | unlimited | unlimited |
| Updates | always | 12 months; renew for $19 a year | same as Pro | **forever**, including Android and future major versions |

Free: Heart and Checkup with diagnoses and Quit, the menu bar pulse, Home, Files (list view, Quick Look), safe cleanup.
Pro: remote screen control, remote files, AI-agent alerts, two-computer switching, every tool, and theme, App Uninstaller,
"Your call" cleanup, the grab-text and clipboard hotkeys. Every computer gets a 14-day full-Pro trial, counted down
quietly in the menu bar / tray panel. Founder's Lifetime replaces the old "$29 founding price": it's sold on the web only
(the iPhone sells Pro at $39.99), numbered 1–1,000, and the Worker refuses to mint #1,001. The apps' locked cards say
"$39 once"; Settings › License shows a lifetime key as "Founder's Lifetime · updates forever" and "Founder #N of 1,000".

**Updates:** a key unlocks every build made on or before its *updates until* date (release builds stamp
`TriageBuildDate` into the Mac's Info.plist; Windows stamps `BuildDate` into Triage.Core). Those builds stay Pro for good,
except Microsoft Store copies: the Store updates them past the date, so they run free until the key is renewed.
A newer build runs free with a calm "Renew updates ($19 a year) or keep using a version from before …" card, and the
updaters won't auto-install a build the key wouldn't unlock. A renewal is a new key for the same email with 12 more
months. Only an existing paid key can be renewed: triage.fyi/renew/ reads the key from the link's `#` (the apps put it
there) or a paste, and the checkout carries `custom_data {plan: "renew", key, renew_of}`. The Worker checks it signed
that key (Pro, Family, or iPhone; not Lifetime, beta, or test), keeps its id, plan, and seats, and moves updates-until to 12
months after the later of today and the old date. A renewal without a good key gets no key, and `ALERT_EMAIL` gets "Refund
needed". The renewal price is `PADDLE_PRICE_RENEW`.

**Enforced on the computer:** the Mac and PC refuse the phone's Pro requests themselves when they aren't Pro
(licensed or in their trial): remote screen and input, file actions, tools, AI alerts. Vitals, browsing, and Quit stay
free. The refusal starts with "Part of Triage Pro", which the phone shows as its locked card.

## The key format

80 bytes, base32 (A–Z, 2–7), in groups of 8 after `TRIAGE-`. The first 16 bytes are the payload, the other 64 are an
Ed25519 signature of them:

| byte | meaning |
|---|---|
| 0 | format version, 1 |
| 1 | plan: 1 Pro, 2 Family, 3 Pro bought on the iPhone, 4 test (sandbox, 14 days), 5 Founder's Lifetime, 6 beta (format version 2 only) |
| 2 | computers |
| 3 | people |
| 4–5 | issued, days since 2024-01-01 UTC (big-endian) |
| 6–7 | updates until, same; `0xFFFF` = never (Founder's Lifetime) |
| 8–15 | first 8 bytes of SHA-256 of `triage-license-v1:` + the lowercased email (or `appstore:` + the original transaction id). For Founder's Lifetime, bytes 14–15 are the founder number instead |

Older app builds read a lifetime key as Pro with updates until the year 2203, so it works there too.

**Beta keys** (plan 6) are format **version 2**: byte 0 is 2, and bytes 6–7 are the day the beta ends (default
2027-03-31). Pro's seats until then, whatever the build; after it the apps go free and show "Beta ended — thanks!" with
a link to `triage.fyi/beta/thanks/` (40% off Founder's Lifetime, Paddle code `BETA40`). Builds from before betas only take
version 1, so they refuse a beta key whole instead of reading plan 6 as Pro. Every verifier now refuses a plan byte it
doesn't know, and a plan in the wrong version.

`worker/src/license.js` is the reference; `Sources/Triage/LicenseKey.swift` and `Windows/Triage.Core/Core/License.cs` read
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

2. **Paddle (Billing)**: make a product "Triage Pro" with a $39 one-time price, and "Triage Family" at $59.
   **Founder's Lifetime**: a product "Triage Founder's Lifetime" with a $59 one-time price. Put its price id in
   `PADDLE_PRICE_LIFETIME` (wrangler.toml). Only that price id mints lifetime keys; a `plan` name in custom data
   doesn't. Paddle has no stock limit of its own, so also close the price at 1,000: archive it (or remove it from the
   checkout) when `GET https://triage.fyi/api/license/founders` says `"left": 0`. The Worker refuses to mint
   #1,001 anyway: it emails `ALERT_EMAIL` once ("Refund needed") and answers Paddle with a 409, so the transaction
   shows as undelivered and you can refund it. The site can show the live counter with
   `fetch(".../api/license/founders")` (CORS allows `SITE_ORIGIN` only; `{cap, sold, left}`, cached 30 s).
   Point the website's buy button (`https://triage.fyi/buy`) at a Paddle
   checkout. Under *Developer tools › Notifications*, add a destination
   `https://triage.fyi/api/license/paddle` for `transaction.completed`, and copy its secret key. Make an
   API key with *customers: read* (the webhook only carries a customer id; the Worker looks the email up).

3. **Email**: a [Resend](https://resend.com) (or Postmark) account with `triage.fyi` verified as a sending domain (its SPF/DKIM records go in Cloudflare DNS next to the Email Routing MX records; they don't clash), and an API key. Keys go out from `hello@triage.fyi`; Email Routing forwards replies to it, `privacy@` and `press@`.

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
   route if the site lives elsewhere. Make the `FOUNDERS` KV namespace (`npx wrangler kv namespace create FOUNDERS`;
   it counts lifetime keys, and lifetime purchases fail without it) and set `ALERT_EMAIL`. Make the `SENT` KV namespace (`npx wrangler kv namespace create SENT`) and paste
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

## Beta testers

- **Requests, approved by hand** (the only mode). `triage.fyi/beta` asks for an email, which computer, and which phone,
  plus a Cloudflare Turnstile check, and posts to `POST /api/beta`. The Worker stores a pending request in the `BETA` KV
  namespace (worker-deploy.yml makes it) and emails `ALERT_EMAIL` "Beta request: … — Mac + iPhone" with an **Approve**
  button. The applicant gets nothing until then. The Approve link is signed (`HMAC(BETA_ADMIN_SECRET, "approve:email:exp")`)
  and lasts 14 days. Opening it shows a confirm page with one button, so mail scanners approve nothing. Pressing it mints
  the key and sends the welcome email, once.
- **The tracker** is `https://triage.fyi/api/beta/admin`, behind **Cloudflare Access** (email code to hello@). The Worker
  also checks the `Cf-Access-Jwt-Assertion` JWT itself against `ACCESS_TEAM_DOMAIN` and `ACCESS_AUD` (wrangler.toml), and
  answers 503 until both are set. It shows requests (pending/approved, CSV, Approve) and the waitlist (CSV, and the
  launch email).
- **The waitlist** (`POST /api/waitlist`, the homepage's "Tell me when it's out") is double opt-in. The address gets a
  confirm link (7 days), and only confirmed addresses get the launch email. **Launch day**: the tracker's Waitlist tab,
  type SEND. That can happen once. The every-minute cron sends about 20 a minute (≤2 a second, retried when the mail
  service is busy), picking up where it left off.
- **Daily summary**: at 8:00 New York, if anyone is waiting, "Triage beta: N waiting" goes to `ALERT_EMAIL`.
- **Abuse limits**: a Turnstile token is required (secret `TURNSTILE_SECRET`; without it, no new sign-ups), a hidden
  `website` honeypot, the `BETA_LIMIT` rate limiter (3 a minute per IP) plus 5 an hour per IP, and daily ceilings
  `BETA_DAILY_CAP` (100) and `WAITLIST_DAILY_CAP` (1000). `BETA_CAP` (500) counts approved keys. `BETA_OPEN = "false"`
  stops new requests.
- **Secrets to add** (GitHub › Settings › Secrets, then rerun "Deploy license Worker"): `BETA_ADMIN_SECRET` (any long
  random string) and `TURNSTILE_SECRET`.
- **Friends, by hand** (no Paddle, no Worker): mint a batch and forward one key each.
  ```sh
  LICENSE_PRIVATE_KEY=… node Tools/license/mint-beta.mjs --count 25 --label friends        # → beta-keys-friends.csv
  LICENSE_PRIVATE_KEY=… node Tools/license/mint-beta.mjs --emails friends.txt [--ends 2027-03-31]
  ```
  The CSV holds live keys: it's git-ignored, keep it out of the repo.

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
