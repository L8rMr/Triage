# Triage for Android: how it's put together

Kotlin + Jetpack Compose, package `com.alenlvovich.triage`, min SDK 29. The iPhone app (iOS/Triage/Sources) is the spec;
the wire protocol is byte-identical to it (checked by `app/src/test` against vectors computed from Link.swift).

## Packages

| Package | What lives there | Owner |
|---|---|---|
| `core.crypto` | `P256Key`, `LinkCrypto` (HKDF, HMAC, ChaChaPoly combined), `Handshake` (pair / QR / auth / session key) | Foundation |
| `core.transport` | `Transport`, `WebSocketTransports` (ws/wss, OkHttp), `Endpoints`, `LengthFramer` (QUIC framing, unused yet) | Foundation |
| `core.discovery` | `Discovery` (NSD `_triage._tcp`, gives `Found`), `NetWatch` (Wi-Fi / VPN) | Foundation |
| `core.link` | `MacLink` (one computer), `Links` (up to 3 at once), `Repo` (what screens use), `Computers`, `Cards`, `args()` | Foundation |
| `core.models` | `Vitals`, `MacInfo`, `AppInfo`, `FileEntry`, `Glance`, `SpaceTarget`, `Clip`, `Place`, `Fmt`, `WireJson` | Foundation (add models in your feature package if only you use them) |
| `core.pro` | `LicenseKey` (offline Ed25519 check), `Pro` (trial, key, Pro-through-computer, `allow`) | Foundation |
| `core.store` | `Prefs` (SharedPreferences), `Secrets` (EncryptedSharedPreferences + Keystore) | Foundation |
| `core.Core` | the app's one set of services: `Core.repo`, `Core.links`, `Core.pro`, `Core.theme`, `Core.prefs`, `Core.discovery` | Foundation |
| `ui.theme` | `Palette` (the 10 themes, same ids as the Mac), `ThemeModel`, `TriageTheme`, `Triage.palette` | Foundation |
| `ui.components` | `TriageCard`, `Modifier.themedCard()`, `ThemeBackdrop`, `SectionLabel`, `VitalFill`, `Pulse`, `ProGate`, `ProLocked`, `LicenseField`, `ReachVerdict`, `Badge`, `levelColor/vitalColor/pulseColor`, `SwipeRow` (the iPhone's `.swipeActions`) | Foundation |
| `ui.nav` | `Pane`, `Routes`, `MainShell` (tabs + NavHost), `ComputerMenu`, `NavHostController.tab()` | Foundation (shared: additive edits only) |
| `ui.connect` | `ConnectScreen`, code entry, `PairScanner` (CameraX + ML Kit) | Foundation |
| `feature.<name>` | home, heart, apps, tools, files, remote, alerts, settings, widgets: one `XScreen(nav)` each | the feature agent |

## Getting data in a feature screen

Everything goes through `Core.repo` (always the computer on screen; it follows switches).

**Pushes are flows.** Collect them with `collectAsState`:
`repo.vitals: Flow<Vitals?>`, `repo.info: Flow<MacInfo?>`, `repo.phase`, `repo.macName`, `repo.platform`, `repo.ops`,
`repo.mode`, `repo.reconnecting`, `repo.session` (bumps on each reconnect: restart streams), `repo.frames`
(decrypted remote-screen frames, `F`+JPEG / `V`+video), `repo.events` and `repo.eventsOf<LinkEvent.X>()` for
`Theme`, `Clipboard`, `Cursor`, `Alert`, `Ctx`, `Windows`, `AppGone`, `DesktopEnded`, `Other(t, body)`.
`Core.links.events` carries every computer's pushes (alerts come from any of them).

**Requests are suspend calls.** Same op names and args as the Swift screens:
```kotlin
val g: Glance = Core.repo.fetch("glance")                                  // whole reply "data"
val list: List<FileEntry> = Core.repo.fetch("list", args("path" to p), field = "items") // one field of it
val raw: JsonObject = Core.repo.call("keepAwake", args("on" to true))
Core.repo.send("input", args("x" to 0.5, "y" to 0.2))                      // fire and forget
val glance by Core.repo.poll<Glance>("glance", 60_000).collectAsState(null) // ask again every minute
```
Errors are `LinkException` whose message is the computer's own sentence: show it. A "Part of Triage Pro: …"
refusal opens the locked card by itself. Wording that depends on the computer: `Core.repo.words.mac / .trash / .finder`.
Files: `Core.links.active.value.download(path, file) { progress }` and `.upload(bytes, name, dir) { progress }`.
Check `Core.repo.supports("op")` before offering something an older computer can't do.

**Pro.** Wrap a Pro screen in `ProGate("Feature name") { … }`; guard a button with `if (Core.pro.allow("Feature")) …`.
Free on the computer's side: see `License.freeOps` in Sources/Triage/License.swift.

## Navigation entry points

`MainShell` hosts the NavHost. Tabs (bottom bar): `Routes.HOME`, `FILES`, `REMOTE`, `TOOLS`, `SETTINGS` (same five as
the iPhone). Other routes: `HEART` (from Home's heart tile), `APPS`, `ALERTS`, `WIDGETS`, `HELP`. Each feature file
keeps the signature `@Composable fun XScreen(nav: NavHostController)`. Go somewhere with `nav.navigate(Routes.HEART)`,
switch tabs with `nav.tab(Routes.FILES)`. Need sub-routes (a folder path, a tool)? Add them in `ui/nav/Nav.kt` as one
additive `composable("files/{path}")` line and say so in your PR.

## Known gaps versus the iPhone

- No QUIC door yet (Android has no platform QUIC client): away from home uses the router's TCP door (plain or TLS)
  and IPv6, which every computer also offers. `LengthFramer` is ready for a QUIC transport.
- No iCloud: no same-Apple-ID pairing and no iCloud "knock". A phone pairs with the code or QR once on Wi-Fi; the
  computer's card (handed over on every connect) finds it from anywhere afterwards.
- No "go around the VPN" routing yet.
- No iCloud/APNs push for AI alerts. Alerts arrive over the link while Triage is open (any connected computer), and
  while it's closed only during a background check (`feature/widgets/Background.kt`: WorkManager, every 15 minutes on
  Wi-Fi, ~30 s connected, no foreground service). The computers don't queue alerts for a phone that isn't connected
  (they fall back to iCloud, which Android can't read), so an alert sent between checks never reaches Android. Closing
  that gap needs either a host-side queue the phone can ask for on connect, or an opt-in foreground service.

## Alerts, settings and widgets (feature/alerts, feature/settings, feature/widgets)

- `FeatureBoot` (a manifest content provider) starts `AlertCenter` and `WidgetFeed` in every process, right after
  `TriageApp.onCreate`. `AlertsHook(nav)` sits in `MainShell` (permission prompt, tapped alert → that computer's screen).
- Alert channels: one per kind (`AlertKind`: Claude Code, Codex/ChatGPT, Gemini, Cursor, other agents, held for quiet
  hours, tests). History: last 50 in prefs `alerts.history`.
- Settings write the iPhone's @AppStorage keys through `Core.prefs`: `heart.haptics`, `pulse.strength` (0–2),
  `remote.quality` (fast/balanced/sharp), `remote.mode` (trackpad/touch), `remote.keyboard` (mac/iphone = the phone's
  own keyboard), `remote.sensitivity` (0.6–3.2), `remote.keyClicks`, `remote.autocorrect`, `remote.edgePan`,
  `remote.smartScroll`, `remote.fingers` (3/4), `remote.clipAuto`, `connect.details`, `device.name`. Bools are
  "true"/"false" (`prefs.bool`), numbers are their `toString()`.
- Widgets: `VitalsWidget` (Glance, responsive 1×1 / strip / small / medium / large), fed by `WidgetFeed` from the
  computer on screen; one config for all widgets (`widget.config`), set on the Widgets screen.
- Update check (sideloaded builds, `BuildConfig.UPDATE_CHECK`; set `TRIAGE_PLAY_BUILD=1` for Play): reads the
  `android-latest` release, compares versionCode if the notes carry "versionCode N", else commit + publish time.
