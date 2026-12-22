/* Triage site settings. Every page reads these; nothing else in the site holds a link or an address.
   The download tiles (homepage and /get/) always link straight to the files below. An empty string means "not live yet"
   (that tile falls back to /get/). Launch-day steps: Tools/site/LAUNCH.md on the main branch. */
const LAUNCHED = true;             // search indexing only: true lets search engines index the site. After flipping it, run
                                   // node .github/stamp.mjs and commit: that rewrites every page's robots tag (noindex until now)
                                   // and sitemap.xml. CI fails if you forget. It no longer gates the download tiles.
const MAC_DMG_URL = 'https://github.com/L8rMr/Triage/releases/download/v1.1.12/Triage-1.1.12.dmg';   // the signed, notarized .dmg (each release replaces it)
const WIN_STORE_URL = 'https://apps.microsoft.com/detail/9PH23BJ2138M';   // Triage in the Microsoft Store (what Windows gets first)
const WIN_SETUP_URL = 'https://github.com/L8rMr/Triage/releases/download/windows-feed/TriageSetup.exe';   // always the newest Windows release (each windows-v release copies its installer here); Store first while WIN_STORE_URL is set
const TESTFLIGHT_URL = 'https://testflight.apple.com/join/ARta6Fa5';         // the public TestFlight link (https://testflight.apple.com/join/…)
const TESTFLIGHT_LIVE = false;     // false while Apple reviews the beta: the iPhone tile says "Join the beta" and opens /beta/.
                                   // true once the TestFlight link works: the iPhone tile opens TESTFLIGHT_URL. APP_STORE_URL beats both.
const APP_STORE_URL = 'https://apps.apple.com/us/app/triage-mac-vitals-files/id6839702521';          // the App Store page, once it's out of TestFlight; wins over TESTFLIGHT_URL
const ANDROID_APK_URL = 'https://github.com/L8rMr/Triage/releases/download/android-latest/Triage.apk';   // the Android release APK (android-beta/Triage-beta.apk is the beta)
const BETA_URL = 'https://triage.fyi/api/beta';   // POST {"email", "computer", "phone"} → a beta request Alen approves (the license Worker)
const BETA_DISCOUNT_CODE = '';   // retired Dec 16, 2026: Pro is $5 once for everyone
// Checkout: Paddle.js overlay on /buy/ and /renew/. Empty token → those pages wait calmly ("opens at launch").
// The client-side token is public by design (Paddle › Developer tools › Authentication › Client-side tokens); a
// token starting "test_" uses Paddle's sandbox.
const PADDLE_CLIENT_TOKEN = 'live_7929c1b4920d11406862fd66233';
const PADDLE_PRICES = {            // the Worker mints from these same price ids (Tools/license/worker/wrangler.toml)
  pro: 'pri_01m98h9y7grdg3rn2d46z2byc0',        // Triage Pro, $5 once, every update forever (the only plan on sale)
  family: 'pri_01m98hb1aa6exbxg6jjkffp85k',     // retired Dec 16, 2026 (kept so old links still open Pro checkout's plan picker)
  lifetime: 'pri_01m98has5rc4h0vj3re7sg0t9y',   // retired Dec 16, 2026
  renew: 'pri_01m98hbaq60x6bhns7ex87nqws',      // retired Dec 16, 2026: keys get every update forever
};
const FOUNDERS_URL = '';   // retired with Founder's Lifetime (was https://triage.fyi/api/license/founders)   // GET → {"sold": n, "left": n} from the license Worker; empty hides the counter
const TURNSTILE_SITE_KEY = '0x4AAAAAAGkv7bOb0LAQb97z';     // Cloudflare Turnstile site key for the beta and waitlist forms; empty → those forms say they're paused
const WAITLIST_URL = 'https://triage.fyi/api/waitlist';   // POST {"email", "turnstile"}: the license Worker keeps the launch list (double opt-in; one email on launch day)
const PRIVACY_EMAIL = 'privacy@triage.fyi';   // privacy and security reports (Cloudflare Email Routing)
const PRESS_EMAIL = 'press@triage.fyi';       // press and review requests
const SUPPORT_EMAIL = 'hello@triage.fyi';     // everything else; the receipt emails come from here too
const LAUNCH_DAY = 'December 15';
const FOUNDER_PHOTO = 'img/alen.webp';        // e.g. 'img/alen.jpg' (square, site root): fills the STAFF badge on the homepage and /press; empty shows initials
