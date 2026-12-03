import Foundation

// `triage notify "…"` (an AI agent asking for you) runs and exits here; anything else starts the app.
if let code = TriageCLI.run(CommandLine.arguments) { exit(code) }
// `--shots <folder>`: pictures of every theme for the website (CI), then quit.
if let i = CommandLine.arguments.firstIndex(of: "--shots"), i + 1 < CommandLine.arguments.count {
    exit(MainActor.assumeIsolated { Shots.run(CommandLine.arguments[i + 1]) })
}
MainActor.assumeIsolated { TriageApp.main() }
