/* Triage site settings. Every page reads these; nothing else in the site holds a link or an address.
   Launch day: set LAUNCHED to true and fill in the empty ones (see LAUNCH.md). Until LAUNCHED, the homepage's download
   buttons say "Available December 15"; /get/ (the one link the apps' QR codes and the beta email use) always works,
   so testers can install from these links today. An empty string means "not live yet". */
const LAUNCHED = false;            // true on launch day: the homepage's download buttons link straight to the files below
const MAC_DMG_URL = 'https://github.com/L8rMr/Triage/releases/download/v0.9.6/Triage-0.9.6.dmg';   // the signed, notarized .dmg (each release replaces it)
const WIN_STORE_URL = 'https://apps.microsoft.com/detail/9PH23BJ2138M';   // Triage in the Microsoft Store (what Windows gets first)
const WIN_SETUP_URL = '';          // the signed Windows installer (.exe): offered under the Store button, and used if WIN_STORE_URL is empty
const TESTFLIGHT_URL = 'https://testflight.apple.com/join/ARta6Fa5';         // the public TestFlight link (https://testflight.apple.com/join/…): iPhones go here until APP_STORE_URL is set
const APP_STORE_URL = '';          // the App Store page, once it's out of TestFlight; wins over TESTFLIGHT_URL
const ANDROID_APK_URL = 'https://github.com/L8rMr/Triage/releases/download/android-beta/Triage-beta.apk';   // the Android beta APK
const BETA_URL = 'https://triage.fyi/api/beta';   // POST {"email": "…"} → a beta key by email (the license Worker; BETA_OPEN must be "true" there)
const BETA_DISCOUNT_CODE = 'BETA40';   // after the beta: 40% off Founder's Lifetime (make this code in Paddle, see LAUNCH.md)
const PADDLE_CHECKOUT_URL = '';    // Paddle checkout for Triage Pro; /buy/?plan=family passes its query string along
const PADDLE_RENEW_URL = '';
const FOUNDERS_URL = 'https://triage.fyi/api/license/founders';          // GET → {"sold": n, "left": n} from the license Worker's /founders; empty hides the counter       // Paddle checkout for the $19 updates renewal (the apps link to /renew)
const WAITLIST_URL = 'https://triage-license.<account>.workers.dev/waitlist';   // POST {"email": "…"}; replace <account>
const PRIVACY_EMAIL = 'privacy@triage.fyi';   // privacy and security reports (Cloudflare Email Routing)
const PRESS_EMAIL = 'press@triage.fyi';       // press and review requests
const SUPPORT_EMAIL = 'hello@triage.fyi';     // everything else; the receipt emails come from here too
const LAUNCH_DAY = 'December 15';
