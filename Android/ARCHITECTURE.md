# Triage for Android: how it's put together

Kotlin + Jetpack Compose, package `com.alenlvovich.triage`, min SDK 29. The iPhone app (iOS/Triage/Sources) is the spec;
the wire protocol is byte-identical to it (checked by `app/src/test` against vectors computed from Link.swift).

## Packages

| Package | What lives there | Owner |
|---|---|---|
| `core.crypto` | `P256Key`, `LinkCrypto` (HKDF, HMAC, ChaChaPoly combined), `Handshake` (pair / QR / auth / session key) | Foundation |
| `core.transport` | `Transport`, `Doors`, `WebSocketTransports` (ws/wss, OkHttp), `QuicTransports` (kwik), `Endpoints`, `LengthFramer`, `Stun` | Foundation |
| `core.discovery` | `Discovery` (NSD `_triage._tcp`, gives `Found`), `NetWatch` (Wi-Fi / VPN) | Foundation |
| `core.link` | `MacLink` (one computer), `Links` (up to 3 at once), `Repo` (what screens use), `Computers`, `Cards`, `args()` | Foundation |
| `core.models` | `Vitals`, `MacInfo`, `AppInfo`, `FileEntry`, `Glance`, `SpaceTarget`, `Clip`, `Place`, `Fmt`, `WireJson` | Foundation (add models in your feature package if only you use them) |
| `core.relay`, `core.push` | the Triage relay (mailboxes, invites, knock) and Firebase push | Parity-Net |
| `core.pro` | `LicenseKey` (offline Ed25519 check), `Pro` (trial, key, Pro-through-computer, `allow`) | Foundation |
| `core.store` | `Prefs` (SharedPreferences), `Secrets` (EncryptedSharedPreferences + Keystore) | Foundation |
| `core.Core` | the app's one set of services: `Core.repo`, `Core.links`, `Core.pro`, `Core.theme`, `Core.prefs`, `Core.discovery` | Foundation |
| `ui.theme` | `Palette` (the 14 themes' colors, same ids as the Mac), `ThemeModel`, `TriageTheme`, `Triage.palette` | Foundation |
| `ui.skin` | `Skin` (every shared piece, the shell, and Home, Heart, Tools, and Free Up Space, drawn by the theme), `ClassicSkin` (the default), `Pieces` (what screens call: Material's names, the skin's look), `Kit` (Themes/ at the top of the repo), `Skins` (the registry). How to build one: SKINS.md | Foundation |
| `ui.skins.<theme>` | one folder for each theme | its builder |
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

## Screens and skins

A screen says what is there, never how it looks: use `ui.skin`'s `Button`, `Switch`, `AlertDialog`, `Icon`, and the rest, not
Material's. Home, Heart, Tools, and Free Up Space hand the skin their state (`HomeState`, …) and it lays them out.

## Navigation entry points

`MainShell` hosts the NavHost. Tabs (bottom bar): `Routes.HOME`, `FILES`, `REMOTE`, `TOOLS`, `SETTINGS` (same five as
the iPhone). Other routes: `HEART` (from Home's heart tile), `APPS`, `ALERTS`, `WIDGETS`, `HELP`. Each feature file
keeps the signature `@Composable fun XScreen(nav: NavHostController)`. Go somewhere with `nav.navigate(Routes.HEART)`,
switch tabs with `nav.tab(Routes.FILES)`. Need sub-routes (a folder path, a tool)? Add them in `ui/nav/Nav.kt` as one
additive `composable("files/{path}")` line and say so in your PR.

## Away from home, push, and the relay (iCloud's jobs, without iCloud)

- `core.transport`: `Doors` picks the transport by scheme: `quic://` → `QuicTransports` (kwik, ALPN `triage`, one
  bidirectional stream, `LengthFramer` frames), else the WebSocket. `OpenOptions(network, localPort)` sends an attempt
  out on the phone's own network (around a VPN) or from the UDP port a STUN answer saw (after a knock). `Stun` as Cloud.swift.
- `MacLink.plan` is Link.swift's order: Wi-Fi, the card's LAN addresses, QUIC, the TCP/TLS door, the 443 door (VPN),
  IPv6, QUIC again, then `Route.Knock` when there's a relay mailbox. With a VPN on, every internet way is tried as
  `Route.AroundVpn` first (`NetWatch.physical`), then through the VPN; give-up is 28 s instead of 16.
- `core.relay`: one mailbox per pairing on the Worker (`Tools/license/worker/src/relay.js`): `RelayKeys` (auth/id/key
  from the pairing secret), `RelayClient` (signed HTTP), `Relay` (fresh route cards before an away connection, the
  knock, invites), `Invite` (pair from anywhere: 16-letter code / `triage://invite` QR, proof `pairinvite`).
- `core.push`: Firebase set up from BuildConfig `FIREBASE_*` (no google-services.json). After every connection the
  phone sends `pushRegister {token, platform}`; computers push alerts no phone took over the link through the relay
  (sealed, kind `alert`) and keep them for the next `pushRegister`. `TriageMessagingService` opens them and calls
  `AlertCenter.receive`. No Firebase settings: push stays off, alerts still come over the link and `CheckWorker`.

## Alerts, settings, and widgets (feature/alerts, feature/settings, feature/widgets)

- `FeatureBoot` (a manifest content provider) starts `AlertCenter` and `WidgetFeed` in every process, right after
  `TriageApp.onCreate`. `AlertsHook(nav)` sits in `MainShell` (permission prompt, tapped alert → that computer's screen).
- Alert channels: one per kind (`AlertKind`: Claude Code, Codex/ChatGPT, Gemini, Cursor, other agents, held for quiet
  hours, tests). History: last 50 in prefs `alerts.history`.
- Settings write the iPhone's @AppStorage keys through `Core.prefs`: `heart.haptics`, `pulse.strength` (0–2),
  `remote.quality` (fast/balanced/sharp), `remote.mode` (trackpad/touch), `remote.keyboard` (mac/iphone = the phone's
  own keyboard), `remote.sensitivity` (0.6–3.2), `remote.keyClicks`, `remote.autocorrect`, `remote.edgePan`,
  `remote.smartScroll`, `remote.fingers` (3/4), `remote.clipAuto`, `connect.details`, `device.name`. Bools are
  "true"/"false" (`prefs.bool`), numbers are their `toString()`.
- Widgets (TriageWidgets.swift, one for one): `VitalsWidget` (small / medium / large, Glance), `GaugeWidget` (1×1, the
  lock-screen circle) and `LineWidget` (2×1, the lock-screen rectangle). Each widget has its own settings
  (`WidgetConfigActivity`, the iPhone's Edit Widget: spots 1–6, status line, busiest apps, refresh), stored as
  `widget.config.<appWidgetId>`; the Widgets screen's `widget.config` is what a widget shows until it has its own. Fed by
  `WidgetFeed` from the computer on screen (redraws every 3 s while open), `CheckWorker` on the most eager widget's
  schedule, and one extra reading when a relay push arrives. A tap opens Home on the widget's computer
  (`WidgetOpenActivity`, also `triage://home`). Pure formatting lives in `WidgetModel.kt` (`Readings`) and is unit-tested.
- Update check (sideloaded builds, `BuildConfig.UPDATE_CHECK`; set `TRIAGE_PLAY_BUILD=1` for Play): reads the release
  its branch publishes (`BuildConfig.UPDATE_TAG`: `android-beta` from integrate/all, `android-latest` from main),
  compares versionCode if the notes carry "versionCode N" (CI writes it), else commit + publish time.
- Release signing: published APKs are `assembleRelease` builds (not debuggable), signed with the one production key from
  the repo secrets `ANDROID_KEYSTORE_B64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`, so
  each update installs over the last. versionCode is the workflow's run number. Pushes to main/integrate/all without
  those secrets fail instead of publishing a debug build; PRs and android/** branches build debug for tests.
