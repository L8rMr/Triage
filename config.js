/* Triage site settings. Every page reads these; nothing else in the site holds a link or an address.
   Launch day: fill in the empty ones (see LAUNCH.md). An empty string means "not live yet", and the page says
   "Available December 15" or "Checkout opens at launch" instead of linking anywhere. */
const MAC_DMG_URL = '';            // the notarized Triage .dmg
const WIN_SETUP_URL = '';          // the signed Windows installer (.exe)
const TESTFLIGHT_URL = '';         // the public TestFlight link (https://testflight.apple.com/join/…)
const PADDLE_CHECKOUT_URL = '';    // Paddle checkout for Triage Pro; /buy/?plan=family passes its query string along
const PADDLE_RENEW_URL = '';
const FOUNDERS_URL = '';          // GET → {"sold": n, "left": n} from the license Worker's /founders; empty hides the counter       // Paddle checkout for the $19 updates renewal (the apps link to /renew)
const WAITLIST_URL = 'https://triage-license.<account>.workers.dev/waitlist';   // POST {"email": "…"}; replace <account>
const PRIVACY_EMAIL = 'privacy@triage.fyi';   // privacy and security reports (Cloudflare Email Routing)
const PRESS_EMAIL = 'press@triage.fyi';       // press and review requests
const SUPPORT_EMAIL = 'hello@triage.fyi';     // everything else; the receipt emails come from here too
const LAUNCH_DAY = 'December 15';
