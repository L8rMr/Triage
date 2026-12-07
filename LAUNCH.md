# Launch day (December 15)

Everything the site links to lives in one file, `config.js`. `LAUNCHED = false` keeps the homepage's download buttons on
"Available December 15"; flip it to `true` on launch day. `/get/` (the link in the apps' QR codes, the beta email and the
"Get Triage for your computer" share sheets) always links, so testers can install today. An empty value means "not live
yet": that platform says "Link coming soon".

## Before launch: testers

- `/get/` detects the device and forwards: iPhone/iPad → `APP_STORE_URL` (else `TESTFLIGHT_URL`), Android → `ANDROID_APK_URL`,
  Mac → `MAC_DMG_URL`, Windows → `WIN_STORE_URL` (with `WIN_SETUP_URL` offered under it). `?p=mac|win|ios|android` picks one;
  `?stay=1` only shows the four. **Fill in `TESTFLIGHT_URL`** (public link), and bump `MAC_DMG_URL` with each Mac release.
- `/beta/` sends a request (email, computer, phone) to the license Worker (`BETA_URL`, `POST /api/beta`). Alen gets an
  email per request with an **Approve** button, and a daily 8am summary while anyone waits; the tracker link in those
  emails lists everyone (and the waitlist) with CSV. The Worker needs `BETA_ADMIN_SECRET` (Tools/license/README.md).
  Friends without the form: mint keys with `Tools/license/mint-beta.mjs` and forward them.
- The homepage's "Tell me when it's out" posts to `WAITLIST_URL` (`POST /api/waitlist`). On launch day, open the tracker's
  Waitlist tab and send "Triage is out" (type SEND; 40 at a time, once per address).
- `/beta/thanks/` is where the apps send a tester once their key runs out (default March 31, 2027). Make a Paddle discount
  `BETA40` (40% off, Founder's Lifetime price only; or change `BETA_DISCOUNT_CODE`). The button passes it on as
  `/buy/?plan=lifetime&discount_code=BETA40`; check that your Paddle checkout applies it, or testers type it in.

## 1. Fill in `config.js`

| Constant | Set it to |
|---|---|
| `LAUNCHED` | `true`: the homepage's download buttons link straight to the files below |
| `MAC_DMG_URL` | The notarized Mac download (`.dmg`), the GitHub release asset (set: v0.9.6; bump each release) |
| `WIN_STORE_URL` | Set: the Microsoft Store page (`9PH23BJ2138M`) |
| `WIN_SETUP_URL` | The signed Windows installer (`.exe`): offered under the Store button |
| `TESTFLIGHT_URL` | The public TestFlight link (`https://testflight.apple.com/join/…`) |
| `APP_STORE_URL` | The App Store page once it's out of TestFlight (wins over TestFlight) |
| `ANDROID_APK_URL` | Set: the `android-beta` release's APK |
| `PADDLE_CHECKOUT_URL` | Paddle checkout for Triage Pro. `/buy/?plan=family` forwards `?plan=family`, so either read that on the checkout page or point the Family button (`index.html`, `#pricing`) at its own link |
| `PADDLE_RENEW_URL` | Paddle checkout for the $19 updates renewal (the apps link to `/renew`) |
| `WAITLIST_URL` | Set: `https://triage.fyi/api/waitlist` (the license Worker keeps the list) |
| `PRIVACY_EMAIL` | Set: `privacy@triage.fyi` (shown on /privacy and /security) |
| `PRESS_EMAIL` | Set: `press@triage.fyi` (shown on /press) |
| `SUPPORT_EMAIL` | Set: `hello@triage.fyi` (general questions; the receipt emails come from it) |

## 2. Let search engines in

Remove this line from the `<head>` of every page:

```html
<meta name="robots" content="noindex, nofollow">
```

Files: `index.html`, `security/index.html`, `privacy/index.html`, `press/index.html`, `buy/index.html`, `renew/index.html`.
(Keep it on `buy/` and `renew/` if you'd rather they never show up in search.)

## 3. Check by hand

- Download buttons go to the right files; the "Available December 15" notes are gone.
- `/buy/` jumps straight to Paddle; `/buy/?plan=family` lands on Family.
- One-tap unlock: in a test purchase's email, tap **Unlock Triage** on a Mac, a PC and the iPhone (TestFlight build with Associated Domains). Each should say "Pro unlocked". `https://triage.fyi/.well-known/apple-app-site-association` must load as JSON.
- Domain: `https://triage.fyi` loads over HTTPS (GitHub Pages → Settings → Pages: custom domain `triage.fyi`, Enforce HTTPS), and `https://triage.alenlvovich.com/activate#…` lands on the same path at triage.fyi with the key intact.
- The sign-up says "You're on the list" with a real address.
- Founder's Lifetime: set `FOUNDERS_URL` in config.js to the Worker's `/founders` endpoint so the pricing card shows the real count. When it reads 0, the button greys out by itself; close the Paddle product too. Afterwards, remove the `.founding` card and the FAQ sentence.
- Refunds: the FAQ says "write to us and we'll sort out a refund". If you settle on a fixed window, put the number there.
- Founder photo: the press kit and "Who makes this" have an empty badge; add `img/alen.jpg` when you have one.
