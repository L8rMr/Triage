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
| Updates | always | 12 months, then the app keeps working as it is | same |

Free: Heart and Checkup with diagnoses and Quit, the menu bar pulse, Home, Files (list view, Quick Look), safe cleanup.
Pro: remote screen control, remote files, AI-agent alerts, two-computer switching, every tool and theme, App Uninstaller,
"Your call" cleanup, the grab-text and clipboard hotkeys. Every computer gets a 14-day full-Pro trial, counted down
quietly in the menu bar / tray panel. The founding price ($29) is a Paddle discount, not something the apps know about.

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

1. **Make the key pair** (Node 20+):
   ```sh
   node Tools/license/keygen.mjs --write
   ```
   It prints the private key once and writes the public key into the Mac and Windows apps. Put the private key in your
   password manager. Never commit it. The public key committed now was made when this was built; if you don't hold
   its private key, run this before you sell anything. Rotating later means keys from the old pair stop working in
   new builds.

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
   route if the site lives elsewhere. Use `PADDLE_ENV = "sandbox"` with sandbox keys to try it end to end.

5. **iPhone purchases** (optional until the App Store build sells Pro): in App Store Connect › Users and Access ›
   Integrations › In-App Purchase, make a key, then
   ```sh
   npx wrangler secret put APPSTORE_ISSUER_ID
   npx wrangler secret put APPSTORE_KEY_ID
   npx wrangler secret put APPSTORE_PRIVATE_KEY    # the whole .p8 file
   ```

## How an iPhone purchase unlocks the computers

The phone can't sign keys, and the computers shouldn't need to parse Apple's certificate chain. So:

1. The phone buys `com.alenlvovich.triage.pro` with StoreKit 2. That alone makes the phone Pro.
2. It sends the signed transaction (JWS) to `POST /api/license/appstore`. The Worker doesn't trust the JWS's contents:
   it takes the transaction id and asks Apple's App Store Server API for that transaction with our own App Store
   Connect key, checks the bundle id, product id and that it wasn't refunded, then mints a normal key (plan 3) from
   Apple's answer. The same purchase always gets the same key, so asking again is "restore".
3. The phone shows the key (copy it to any computer) and offers **Unlock this computer**, which sends it over the
   existing encrypted link (`license` op). The computer checks it offline like any other key.

The other way round needs no server: a computer that's Pro (licensed or in its trial) says `"pro": true` in its hello
and vitals, and a phone paired to it unlocks its Pro screens. Older computers that don't send the field are treated as
Pro, so nothing breaks mid-update.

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
