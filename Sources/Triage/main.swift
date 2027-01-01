import Foundation

// `triage notify "…"` (an AI agent asking for you) runs and exits here; anything else starts the app.
if let code = TriageCLI.run(CommandLine.arguments) { exit(code) }
#if TRIAGE_RIG
if let i = CommandLine.arguments.firstIndex(of: "--agent-rig"), i + 1 < CommandLine.arguments.count { AgentRig.run(CommandLine.arguments[i + 1]) }
#endif
// `--rate-check`: the screen stream's bitrate rules (CI), then quit.
if CommandLine.arguments.contains("--rate-check") { exit(RateControl.selfCheck()) }
// `--cpace-check`: pairing with a typed code against the vectors the PC and Android share (CI), then quit.
if CommandLine.arguments.contains("--cpace-check") { exit(Cpace.selfCheck()) }
// `--appfit-check`: App mode's window-fitting and tap-mapping math (CI), then quit.
if CommandLine.arguments.contains("--appfit-check") { exit(AppFit.selfCheck()) }
// `--link-check`: the receipt email's one-tap unlock links parse and check out (CI), then quit.
if CommandLine.arguments.contains("--link-check") { exit(LicenseLink.selfCheck()) }
// `--license-check`: beta keys (format v2), end dates and unknown plans (CI), then quit.
if CommandLine.arguments.contains("--license-check") { exit(LicenseKey.selfCheck()) }
// `--renew-check`: the renewal reminder thresholds (CI), then quit.
if CommandLine.arguments.contains("--renew-check") { exit(RenewReminder.selfCheck()) }
// `--undo-check`: putting back what a phone moved (CI), then quit.
if CommandLine.arguments.contains("--undo-check") { exit(RemoteUndo.selfCheck()) }
// `--ask-check`: answering an AI agent from the phone (CI), then quit.
if CommandLine.arguments.contains("--ask-check") { exit(AskFormat.selfCheck()) }
// `--connector-check`: what other AI apps may ask Triage, and the words both sides use (CI), then quit.
if CommandLine.arguments.contains("--connector-check") { exit(ConnectorCheck.run()) }
// `--guide-check`: every place in the guide is a real page here (CI), then quit.
if CommandLine.arguments.contains("--guide-check") { exit(Guide.check()) }
// `--ground-check`: the color rules behind your own background, against the cases every app is tested with (CI), then quit.
if CommandLine.arguments.contains("--ground-check") { exit(Ground.check()) }
// `--api-check`: the triage command in scripts, and webhooks (CI), then quit.
if CommandLine.arguments.contains("--api-check") { exit(ApiCheck.run()) }
// `--guard-check`: what AI agents may do, what they did, and what changed (CI), then quit.
if CommandLine.arguments.contains("--guard-check") { exit(GuardCheck.run()) }
// `--sweep-check`: telling a real key from an example (CI), then quit.
if CommandLine.arguments.contains("--sweep-check") { exit(SweepCheck.run()) }
// `--tally-check`: Your Stats: days that add up, and Undo taking its number back (CI), then quit.
if CommandLine.arguments.contains("--tally-check") { exit(TallyCheck.run()) }
// `--xray-check`: Process X-Ray, on real processes (CI), then quit.
if CommandLine.arguments.contains("--xray-check") { exit(XRayCheck.run()) }
// `--rewind-check`: Rewind, on what this Mac wrote down (CI), then quit.
if CommandLine.arguments.contains("--rewind-check") { exit(RewindCheck.run()) }
// `--wires-check`: Live Connections, on real connections (CI), then quit.
if CommandLine.arguments.contains("--wires-check") { exit(WiresCheck.run()) }
// `--exposure-check`: Exposure Map, on programs really waiting (CI), then quit.
if CommandLine.arguments.contains("--exposure-check") { exit(ExposureCheck.run()) }
// `--terminal-check`: Pocket Terminal, with a real shell and a real key (CI), then quit.
if CommandLine.arguments.contains("--terminal-check") { exit(TerminalCheck.run()) }
// `--signin-check`: a password box waiting with nobody there (CI), then quit.
if CommandLine.arguments.contains("--signin-check") { exit(SignInWatch.selfCheck()) }
// `--scroll-check`: what's under the pointer, without ever asking Accessibility about our own windows (CI), then quit.
if CommandLine.arguments.contains("--scroll-check") { exit(MainActor.assumeIsolated { ScrollContext.selfCheck() }) }
if CommandLine.arguments.contains("--signin-look") { SignInWatch.printNow() }
// `--phone-check`: asking a phone for its files (CI), then quit.
if CommandLine.arguments.contains("--phone-check") { Task.detached { exit(await PhoneFiles.selfCheck()) }; RunLoop.main.run() }
// `--watch-check`: alerts you pick yourself (CI), then quit.
if CommandLine.arguments.contains("--watch-check") { exit(WatchState.selfCheck()) }
// `--sound-check`: the Mac's sound for the phone (CI), then quit.
if CommandLine.arguments.contains("--sound-check") { exit(SoundShare.selfCheck()) }
// `--crash-check`: what a crash report holds, and doesn't (CI), then quit.
if CommandLine.arguments.contains("--apps-check") { exit(ProcessSampler.selfCheck()) }
if CommandLine.arguments.contains("--crash-check") { exit(CrashReport.selfCheck()) }
// GPU, camera and mic, crashes, and browsers: the rules, then each report once on this machine
if CommandLine.arguments.contains("--report-check") { exit(Report.selfCheck()) }
// `--shots <folder>`: pictures of every theme for the website (CI), then quit.
if let i = CommandLine.arguments.firstIndex(of: "--shots"), i + 1 < CommandLine.arguments.count {
    exit(MainActor.assumeIsolated { Shots.run(CommandLine.arguments[i + 1]) })
}
MainActor.assumeIsolated { TriageApp.main() }
