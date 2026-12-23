# Agent rig

Runs the real Claude Code and Codex in a terminal against stand-in AI servers, with Triage's own `Asks` code answering
as a pretend phone. No accounts, keys, or real AI involved. Tested with Claude Code 2.1.356 and Codex 0.179.0.

What the agents do, found by running them (their guides don't say):

- Claude Code shows its own prompt while the hook waits; the first answer wins. It does NOT tell the hook when you
  answered at the computer, so we watch the session log. Escape does end the hook.
- Codex shows nothing while the hook waits, so it's only asked when nobody's at the computer, and handed back at once.
- A Stop hook answering `block` with a reason carries on with that text, in both. The agent looks busy until then.
- Unattended: Claude sets CLAUDE_CODE_SESSION_ATTENDED=0; Codex's parent command is `codex exec`.
- Codex makes you review new hooks once before they run.

- Windows: Claude Code runs hooks in Git Bash (PowerShell without Git), which doesn't wait for a program with no console,
  and which changes whose name goes on the program's connections. Hence triage-ask.cmd and Asks.Dial.

`.github/workflows/agents.yml` runs drive.mjs on Windows and a Mac. The other scripts here are the first, Linux, version
(paths for the machine it was written on: /tmp/spike, /tmp/askrig).
