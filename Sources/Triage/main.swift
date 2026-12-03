import Foundation

// `triage notify "…"` (an AI agent asking for you) runs and exits here; anything else starts the app.
if let code = TriageCLI.run(CommandLine.arguments) { exit(code) }
MainActor.assumeIsolated { TriageApp.main() }
