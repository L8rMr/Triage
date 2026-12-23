// The real Claude Code and Codex, in a real terminal on Windows or a Mac, against stand-in AI servers. See README.md.
//   node drive.mjs <empty folder> <Triage the hooks should run> <the rig> <this folder>
import pty from 'node-pty'
import { spawn, spawnSync } from 'node:child_process'
import fs from 'node:fs'
import path from 'node:path'

const [given, exe, rig, tools] = process.argv.slice(2), root = fs.realpathSync(given)      // a Mac's /tmp is really /private/tmp
const f = n => path.join(root, n), rd = n => { try { return fs.readFileSync(f(n), 'utf8') } catch { return '' } }
const wr = (n, s) => fs.writeFileSync(f(n), s), sleep = ms => new Promise(r => setTimeout(r, ms))
const win = process.platform === 'win32'
const home = f('home'), slash = p => p.replaceAll('\\', '/')
for (const d of ['home/.claude', 'home/.codex', 'proj', 'cproj', 'store']) fs.mkdirSync(f(d), { recursive: true })
for (const p of ['proj', 'cproj']) spawnSync('git', ['init', '-q'], { cwd: f(p) })
const key = 'dummykey-dummykey-aa', projs = Object.fromEntries([slash(f('proj')), f('proj')].map(p => [p, { hasTrustDialogAccepted: true, allowedTools: [] }]))
wr('home/.claude.json', JSON.stringify({ numStartups: 9, hasCompletedOnboarding: true, theme: 'dark', customApiKeyResponses: { approved: [key], rejected: [] }, projects: projs }))
wr('home/.claude/settings.json', JSON.stringify({ permissions: { defaultMode: 'default' } }))
wr('home/.codex/config.toml', `model = "gpt-5"\nmodel_provider = "mock"\napproval_policy = "on-request"\nsandbox_mode = "workspace-write"\ncheck_for_update_on_startup = false\n[model_providers.mock]\nname = "mock"\nbase_url = "http://127.0.0.1:8766/v1"\nwire_api = "responses"\nenv_key = "MOCKKEY"\n${[...new Set([f('cproj'), f('cproj').toLowerCase()])].map(p => `[projects.'${p}']\ntrust_level = "trusted"\n`).join('')}`)
wr('idle', '999'); wr('answer', ''); wr('mode', 'bash')
const base = { ...process.env, USERPROFILE: home, HOME: home, CFFIXED_USER_HOME: home, SHELL: win ? '' : '/bin/zsh', RIG_ROOT: root, TRIAGE_HOME: f('store') }
for (const s of ['claude-server.py', 'codex-server.py']) spawn(win ? 'python' : 'python3', [path.join(tools, s)], { env: base, stdio: ['ignore', 'ignore', fs.openSync(f(s + '.err'), 'w')] })
let app; const up = async () => { wr('app.log', ''); app = spawn(rig, win ? [root, exe] : ['--agent-rig', root], { env: base, stdio: ['ignore', 'ignore', fs.openSync(f('rig.err'), 'w')] }); for (let i = 0; i < 60 && !rd('app.log').includes(' up'); i++) await sleep(250) }
await up()
console.log(rd('app.log').trim()); console.log('Claude Code hooks:', rd('home/.claude/settings.json').replace(/\s+/g, ' ').slice(0, 700)); console.log('Codex hooks:', rd('home/.codex/hooks.json').replace(/\s+/g, ' ').slice(0, 500))

const made = () => fs.existsSync(f('made-it')), log = s => rd('app.log').includes(s)
let good = 0, bad = 0, t, out = ''
// the exe by itself first, started each way an agent might: the answer has to come back out of a program with no console
const hook = JSON.stringify({ hook_event_name: 'PermissionRequest', tool_name: 'Bash', cwd: f('proj'), tool_input: { command: 'echo café ✓' } })
const line = JSON.parse(rd('home/.claude/settings.json')).hooks.PermissionRequest[0].hooks[0].command, codexLine = JSON.parse(rd('home/.codex/hooks.json')).hooks.PermissionRequest[0].hooks[0].command
console.log(`Claude Code runs: ${line}\nCodex runs: ${codexLine}`)
wr('answer', '{"answer":"allow"}')
for (const [how, cmd, a, o] of !win ? [['from sh', '/bin/sh', ['-c', line], {}], ['Codex from zsh', '/bin/zsh', ['-c', codexLine], {}]] : [['directly', exe, ['ask', '--from', 'Claude Code'], {}], ['from Git Bash', 'C:/Program Files/Git/bin/bash.exe', ['-c', line], {}], ['Codex from cmd', 'cmd.exe', ['/d', '/s', '/c', `"${codexLine}"`], { windowsVerbatimArguments: true }], ['from PowerShell', 'powershell.exe', ['-NoProfile', '-Command', line], {}], ['Codex from PowerShell', 'pwsh.exe', ['-NoProfile', '-Command', codexLine], {}]]) {
  wr('app.log', ''); const at = Date.now()
  const r = spawnSync(cmd, a, { ...o, input: hook, env: { ...base, CLAUDE_CODE_ENTRYPOINT: 'cli' }, encoding: 'utf8', timeout: 20000 })
  const yes = (r.stdout || '').includes('"allow"') && log('echo café ✓'); yes ? good++ : bad++
  console.log(`${yes ? 'ok  ' : 'FAIL'} started ${how}: ${(r.stdout || '').trim()} ${(r.stderr || '').trim().slice(0, 600)} (exit ${r.status}, ${Date.now() - at} ms) ${yes ? '' : rd('app.log')}`)
}
// inside the Claude desktop app or VS Code: the phone when you're away, and never in the way when you're not
for (const [idle, want] of [[999, true], [5, false]]) {
  wr('app.log', ''); wr('idle', String(idle)); const at = Date.now()
  const r = spawnSync(win ? 'C:/Program Files/Git/bin/bash.exe' : '/bin/sh', ['-c', line], { input: hook, env: { ...base, CLAUDE_CODE_ENTRYPOINT: 'claude-desktop' }, encoding: 'utf8', timeout: 20000 })
  const yes = r.stdout.includes('"allow"') === want && (want || Date.now() - at < 5000); yes ? good++ : bad++
  console.log(`${yes ? 'ok  ' : 'FAIL'} in the desktop app, ${want ? 'away: the phone answers' : 'at the desk: let go at once'} (${Date.now() - at} ms)`)
}
wr('idle', '999')
const bin = n => f(`../node_modules/.bin/${n}${win ? '.cmd' : ''}`)
const screen = () => out.replace(/\x1b\[(\d+)C/g, (_, n) => ' '.repeat(+n)).replace(/\x1b\][^\x07\x1b]*(\x07|\x1b\\)/g, '').replace(/\x1b\[[0-9;?<>=]*[ -\/]*[@-~]/g, '\n').replace(/\n+/g, '\n')
const has = s => screen().replace(/\s+/g, ' ').includes(s) || screen().replace(/\s+/g, '').includes(s.replace(/\s+/g, ''))
const until = async (fn, ms) => { const end = Date.now() + ms; while (Date.now() < end) { if (fn()) return true; await sleep(200) } return fn() }
const ok = (what, yes) => { console.log(`${yes ? 'ok  ' : 'FAIL'} ${what}`); if (yes) good++; else { bad++; console.log(rd('app.log')); console.log(screen().split('\n').filter(x => x.trim() && !/^[●✽✻✶✢·\s]*$/.test(x)).slice(-14).join('\n')) } }
const shut = async () => { if (t) { try { win ? spawnSync('taskkill', ['/pid', String(t.pid), '/t', '/f']) : t.kill('SIGKILL') } catch {} t = null; await sleep(800) } }
let trusted = false
async function start(who, mode, idle, answer) {
  await shut(); fs.rmSync(f('made-it'), { force: true }); wr('app.log', ''); wr('mode', mode); wr('idle', String(idle)); wr('answer', answer ? JSON.stringify(answer) : ''); out = ''
  const env = who === 'claude' ? { ...base, ANTHROPIC_BASE_URL: 'http://127.0.0.1:8765', ANTHROPIC_API_KEY: key, DISABLE_AUTOUPDATER: '1', CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC: '1' } : { ...base, CODEX_HOME: path.join(home, '.codex'), MOCKKEY: 'x' }
  for (const k of Object.keys(env)) if (/^(CI|GITHUB_|ACTIONS_|RUNNER_)/.test(k)) delete env[k]
  t = pty.spawn(win ? 'cmd.exe' : bin(who), win ? ['/c', bin(who)] : [], { name: 'xterm-256color', cols: 130, rows: 45, cwd: f(who === 'claude' ? 'proj' : 'cproj'), env })
  t.onData(d => { out += d; if (d.includes('\x1b[6n')) t?.write('\x1b[1;1R'); if (d.includes('\x1b[c')) t?.write('\x1b[?62c') })
  await until(() => who === 'claude' ? has('? for shortcuts') || has('manual mode') : has('Ask Codex') || has('need review') || has('trust'), 40000)
  await sleep(1500)
  if (has("isn't trusted") || has('Error: loading')) { console.log(screen()); console.log('the test itself is set up wrong'); process.exit(1) }
  if (who === 'codex') {
    // "trust these hooks": asked once, the first time, and only a while after the rest of the screen on a slow machine
    if (!trusted && await until(() => has('without trusting'), 15000)) { await sleep(1000); t.write('2'); await sleep(1000); t.write('\r'); await sleep(4000) }
    trusted = true
  }
  t.write('please go'); await sleep(900); t.write('\r')
}

await start('claude', 'bash', 999, { answer: 'allow' })
ok('Claude: approved from the phone, and it ran', await until(made, 20000)); ok('  the phone saw the command', log('told permission')); ok('  a second answer is refused', log('second answer refused') && !log('TWICE'))
await start('claude', 'bash', 999, { answer: 'deny', message: 'not there' }); ok('Claude: denied, and it did not run', await until(() => has('not there'), 20000) && !made())
await start('claude', 'bash', 5, { answer: 'allow' }); await until(() => has('Do you want to proceed'), 15000); ok('Claude: at the desk, the phone stays quiet', !log('told') && !made())
wr('idle', '200'); ok('  walk away and the phone approves', await until(made, 15000) && log('told'))
await start('claude', 'bash', 999, null); await until(() => log('told') && has('Do you want to proceed'), 20000); await sleep(2500); t.write('1'); ok('Claude: answered at the desk, the phone clears', await until(() => made() && log('gone'), 12000))
await start('claude', 'bash', 999, null); await until(() => log('told') && has('Do you want to proceed'), 20000); await sleep(1500); t.write('\x1b'); ok('Claude: Escape clears the phone, nothing ran', await until(() => log('gone'), 10000) && !made())
await start('claude', 'ask', 999, { answer: 'choose', answers: { 'Which color?': 'Blue' } }); ok('Claude: picked Blue from the phone', await until(() => has('Which color? → Blue') || /Blue/.test(rd('mock.log').split('\n').slice(-2).join('')), 20000))
await start('claude', 'text', 999, { answer: 'reply', message: 'PHONE-REPLY run the tests' }); ok('Claude: reply after it finished', await until(() => has('GOT-REPLY'), 20000))
await start('claude', 'bash', 999, { answer: 'nonsense' }); await until(() => log('answered'), 15000); await sleep(2500); ok('Claude: a garbled answer approves nothing', !made() && has('Do you want to proceed'))

await start('codex', 'bash', 999, { answer: 'allow' }); ok('Codex: approved from the phone, and it ran', await until(made, 25000)); ok('  the phone saw the command', log('told permission'))
await start('codex', 'bash', 999, { answer: 'deny', message: 'no' }); await until(() => log('answered'), 20000); await sleep(3000); ok('Codex: denied, and it did not run', log('told') && !made())
await start('codex', 'bash', 5, { answer: 'allow' }); ok('Codex: at the desk, its own prompt comes straight up', await until(() => has('Would you like to run'), 20000) && !log('told') && !made())
await start('codex', 'bash', 999, null); await until(() => log('told'), 20000); wr('idle', '1'); ok('Codex: touch the computer and its prompt appears', await until(() => has('Would you like to run'), 12000) && log('gone') && !made())
await start('codex', 'text', 999, { answer: 'reply', message: 'PHONE-REPLY run the tests' }); ok('Codex: reply after it finished', await until(() => has('GOT-REPLY'), 25000))

for (const [who, name] of [['claude', 'Claude'], ['codex', 'Codex']]) {
  await start(who, 'text', 999, null); const told = await until(() => log('told reply'), 25000); await sleep(1500); await shut()
  // Codex works on in a server of its own after its window's gone, so its question still stands until someone's back
  if (who === 'codex') wr('idle', '1')
  ok(`${name}: close its window and the phone clears`, told && await until(() => log('gone'), 10000))
}

// nobody asked the AI to remember anything: it finishes, or asks, just after you leave, and the phone still hears
for (const [who, name] of [['claude', 'Claude Code'], ['codex', 'Codex']]) {
  await start(who, 'text', 40, null); await until(() => has('DONE'), 25000); await sleep(5000); const early = log('plain') || log('told')
  wr('idle', '400'); ok(`${name}: finished just after you left, and the phone hears once you've been gone 2 minutes`, !early && await until(() => log(`plain ${name} is done`), 12000))
  await sleep(5000); ok('  once', rd('app.log').split('plain ').length === 2)
}
await start('codex', 'bash', 40, null); await until(() => has('Would you like to run'), 20000); await sleep(4000); { const early = log('plain'); wr('idle', '400'); ok('Codex: asked just after you left, and the phone hears', !early && await until(() => log('plain Codex wants to run | Waiting at the'), 12000)) }
await start('codex', 'text', 40, null); await until(() => has('DONE'), 25000); await sleep(33000); wr('idle', '1'); await sleep(4500); wr('idle', '400'); await sleep(8000); ok('Codex: you came back and saw it, so no ping', !log('plain'))

app.kill(); await sleep(1000)
await start('claude', 'bash', 999, { answer: 'allow' }); ok('Claude: with Triage closed, it asks at the computer', await until(() => has('Do you want to proceed'), 25000) && !made())
await start('codex', 'bash', 999, { answer: 'allow' }); ok('Codex: with Triage closed, it asks at the computer', await until(() => has('Would you like to run'), 25000) && !made())
await shut(); console.log(`passed ${good}, failed ${bad}`); process.exit(bad ? 1 : 0)
