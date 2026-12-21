# Crash reports

Opt-in on all four apps. After a crash, the next launch asks once: **Send Report** or **Don't Send**. Settings has
**Ask me** (the default), **Always**, and **Never**. Nothing leaves the device without a yes.

## What a report holds

The kind of error, where in the code it happened, the Triage version, the system version, a random id, and the time.
Error messages, file names, screenshots, clipboard, computer names, install ids, and license keys are never in it.
Each app builds the report from a fixed list (`CrashReports.swift`, `CrashReports.cs`, `CrashReports.kt`), with a test
that fails if a path, a message, or a new field gets in.

Windows and Android post straight to Sentry's intake, with no Sentry library in the app. The Mac and iPhone use Sentry's
kit to catch the crash only: it's pointed at a dead address and every event is dropped before it could send.

## Turning it on

Off until these exist, and the apps show no sign of it. **Publish the new privacy wording first.**

1. In Sentry, make four projects: `triage-mac` and `triage-iphone` (Apple), `triage-windows` (.NET), `triage-android` (Android).
2. In each project, Settings › Security & Privacy: turn on **Prevent Storing of IP Addresses**. Client Keys: set a rate limit.
3. In GitHub, Settings › Secrets and variables › Actions › Variables: `TRIAGE_CRASH_DSN_MAC`, `TRIAGE_CRASH_DSN_IPHONE`,
   `TRIAGE_CRASH_DSN_WINDOWS`, `TRIAGE_CRASH_DSN_ANDROID` (each project's DSN), and `SENTRY_ORG` (the organization's slug).
4. Same page, Secrets: `SENTRY_AUTH_TOKEN` (an organization token), so Mac and iPhone reports show function names.
5. Update the store forms: App Store privacy (Crash Data, not linked, not tracking), Google Play Data safety (Crash logs,
   optional), and the Microsoft Store privacy answers.
6. Release all four apps.

To turn it off, delete the variables and release again.
