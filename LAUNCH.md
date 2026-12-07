# Launch day (December 15)

Everything the site links to lives in one file, `config.js`. An empty value means "not live yet": the page shows
"Available December 15" or "Checkout opens at launch" instead of a link.

## 1. Fill in `config.js`

| Constant | Set it to |
|---|---|
| `MAC_DMG_URL` | The notarized Mac download (`.dmg`), e.g. the GitHub release asset |
| `WIN_SETUP_URL` | The signed Windows installer (`.exe`) |
| `TESTFLIGHT_URL` | The public TestFlight link (`https://testflight.apple.com/join/…`) |
| `PADDLE_CHECKOUT_URL` | Paddle checkout for Triage Pro. `/buy/?plan=family` forwards `?plan=family`, so either read that on the checkout page or point the Family button (`index.html`, `#pricing`) at its own link |
| `PADDLE_RENEW_URL` | Paddle checkout for the $19 updates renewal (the apps link to `/renew`) |
| `WAITLIST_URL` | The Worker's waitlist endpoint: replace `<account>` in `https://triage-license.<account>.workers.dev/waitlist`. It receives `POST {"email": "…"}` and should answer 2xx. Set this now, before launch, so the list fills up |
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
