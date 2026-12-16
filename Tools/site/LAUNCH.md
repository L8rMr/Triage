> **Dec 16, 2026:** the only plan on sale is Pro, $12 once, updates forever. Family, Founder's Lifetime, renewals, and BETA40 are retired (config.js keeps their ids commented as retired).

# Launch day (December 15)

This lives on the main code branch (Tools/site/LAUNCH.md) and not on the `site` branch, which GitHub Pages serves to
the public. Everything below refers to files on the `site` branch.

Everything the site links to lives in one file, `config.js`. `LAUNCHED = false` keeps the homepage's download buttons on
"Available December 15"; flip it to `true` on launch day. `/get/` (the link in the apps' QR codes, the beta email, and the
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
- The homepage's "Tell me when it's out" posts to `WAITLIST_URL` (`POST /api/waitlist`). It's double opt-in: a confirm
  email goes out, and only confirmed addresses get the launch email. On launch day, open the tracker's Waitlist tab, type
  SEND, and the Worker sends "Triage is out" in the background (about 20 a minute, once per address).
- The tracker is `https://triage.fyi/api/beta/admin`, behind Cloudflare Access. Set `ACCESS_TEAM_DOMAIN` and `ACCESS_AUD`
  in the Worker's wrangler.toml once the Access app exists.
- Both forms need **Cloudflare Turnstile**: put the site key in `TURNSTILE_SITE_KEY` (config.js) and the secret in the
  `TURNSTILE_SECRET` GitHub secret (the Worker deploy pushes it). Until both are set, the forms say they're paused.
- `/beta/thanks/` is where the apps send a tester once their key runs out (default March 31, 2027). Make a Paddle discount
  `BETA40` (40% off, Founder's Lifetime price only; or change `BETA_DISCOUNT_CODE`). The button opens
  `/buy/?plan=lifetime&discount_code=BETA40`, and the checkout applies the code.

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
| `PADDLE_CLIENT_TOKEN` | Paddle › Developer tools › Authentication › client-side token (`live_…`; `test_…` uses the sandbox). With it, `/buy/` opens Paddle's overlay checkout for `?plan=pro\|family\|lifetime` (plus an allow-listed `discount_code`), and `/renew/` takes the key from the apps' link (or a paste) for the $19 renewal. Without it, both pages wait |
| `PADDLE_PRICES` | Set: the Pro, Family, Founder's Lifetime, and renewal price ids (the Worker uses the same ids) |
| `TURNSTILE_SITE_KEY` | Cloudflare Turnstile site key for the beta and waitlist forms |
| `FOUNDER_PHOTO` | `img/alen.jpg` once that square photo is in the repo (the STAFF badge shows initials until then) |
| `WAITLIST_URL` | Set: `https://triage.fyi/api/waitlist` (the license Worker keeps the list) |
| `PRIVACY_EMAIL` | Set: `privacy@triage.fyi` (shown on /privacy and /security) |
| `PRESS_EMAIL` | Set: `press@triage.fyi` (shown on /press) |
| `SUPPORT_EMAIL` | Set: `hello@triage.fyi` (general questions; the receipt emails come from it) |

## 2. Let search engines in

Remove this line from the `<head>` of every page:

```html
<meta name="robots" content="noindex, nofollow">
```

Files: every `index.html`: the homepage, `security/`, `privacy/`, `terms/`, `refunds/`, `press/`, `get/`, `beta/`,
`beta/thanks/`, `buy/`, `renew/`, `activate/`. Keep it on `buy/`, `renew/`, `activate/` and `beta/thanks/`, which aren't
for search. `robots.txt` already keeps out `/buy/`, `/renew/` and `/activate`. `sitemap.xml` lists the rest.

## 2b. After every change to the site

- Run `node .github/stamp.mjs` on the `site` branch whenever config.js, site.js, key.js, checkout.js, or the CSS
  changes. It stamps every page with `?v=<hash>`, so returning visitors get the new file at once. CI ("Site checks")
  fails if you forget.
- Purge Cloudflare's cache (Caching › Purge Everything) after a launch-day flip, to be safe.

## 3. Check by hand

- Download buttons go to the right files; the "Available December 15" notes are gone.
- `/buy/` opens Paddle's checkout on Pro; `/buy/?plan=family` on Family; `/beta/thanks/`'s button on Founder's Lifetime with BETA40 applied.
- `/renew/` from an app's Renew button shows the key filled in; a test renewal's email carries the same license with a later date.
- One-tap unlock: in a test purchase's email, tap **Unlock Triage** on a Mac, a PC, and the iPhone (TestFlight build with Associated Domains). Each should say "Pro unlocked". `https://triage.fyi/.well-known/apple-app-site-association` must load as JSON.
- Domain: `https://triage.fyi` loads over HTTPS (GitHub Pages → Settings → Pages: custom domain `triage.fyi`, Enforce HTTPS), and `https://triage.alenlvovich.com/activate#…` lands on the same path at triage.fyi with the key intact.
- The sign-up says "check your inbox"; the confirm email's button says "You're on the list".
- Founder's Lifetime: set `FOUNDERS_URL` in config.js to the Worker's `/founders` endpoint so the pricing card shows the real count. When it reads 0, the button greys out by itself; close the Paddle product too. Afterwards, remove the `.founding` card and the FAQ sentence.
- Refunds: the FAQ says "write to us and we'll sort out a refund". If you settle on a fixed window, put the number there.
- Founder photo: add `img/alen.jpg` and set `FOUNDER_PHOTO` (the badge shows "AL" until then).
