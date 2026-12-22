. /tmp/askrig/t.sh
start a bash 999 '{"answer":"allow"}'; sleep 7; ok "Claude: approved from the phone, and it ran" '[ -f /tmp/spike/proj/made-it ]'; ok "  the phone saw the whole command" 'log "wants to run | touch /tmp/spike/proj/made-it"'; ok "  a second answer is refused" 'log "second answer refused" && ! log TWICE'
start a bash 999 '{"answer":"deny","message":"not there"}'; sleep 7; ok "Claude: denied, and it did not run" '[ ! -f /tmp/spike/proj/made-it ] && scr | grep -q "not there"'
start a bash 5 '{"answer":"allow"}'; sleep 6; ok "Claude: at the desk, the phone stays quiet" '! log told && [ ! -f /tmp/spike/proj/made-it ]'; echo 200 > $A/idle; sleep 6; ok "  walk away and it goes to the phone, which approves" 'log told && [ -f /tmp/spike/proj/made-it ]'
start a bash 999 ''; sleep 5; tmux send-keys -t a 1; sleep 4; ok "Claude: answered at the desk clears the phone" 'log told && log gone && [ -f /tmp/spike/proj/made-it ]'
start a bash 999 ''; sleep 5; tmux send-keys -t a Escape; sleep 3; ok "Claude: Escape clears the phone, nothing ran" 'log gone && [ ! -f /tmp/spike/proj/made-it ]'
start a ask 999 '{"answer":"choose","answers":{"Which color?":"Blue"}}'; sleep 7; ok "Claude: picked Blue from the phone" 'scr | grep -q "Which color? → Blue"'
start a ask 999 '{"answer":"allow"}'; sleep 6; ok "Claude: approve is not an answer to a question" 'scr | grep -q "enter to select"'
start a text 999 '{"answer":"reply","message":"PHONE-REPLY run the tests"}'; sleep 7; ok "Claude: reply after it finished" 'scr | grep -q GOT-REPLY'
start a text 999 ''; sleep 4; echo 1 > $A/idle; sleep 2; ok "Claude: back at the desk, a finished turn lets go at once" 'log told && log gone && ! scr | grep -q "running Stop"'
start a bash 999 '{"answer":"nonsense"}'; sleep 6; ok "Claude: a garbled answer approves nothing" '[ ! -f /tmp/spike/proj/made-it ] && scr | grep -q "Do you want to proceed"'
echo text > /tmp/spike/mode; : > $A/app.log; : > $A/answer; T0=$(date +%s); (cd /tmp/spike/proj; timeout 30 env -i HOME=/tmp/spike/home PATH=$PATH ANTHROPIC_BASE_URL=http://127.0.0.1:8765 ANTHROPIC_API_KEY=dummykey-dummykey-aa CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 ../node_modules/.bin/claude -p hi </dev/null >/dev/null); ok "Claude: an unattended run isn't held up ($(( $(date +%s)-T0 )) s)" '! log told && [ $(( $(date +%s)-T0 )) -lt 12 ]'
echo "passed $P, failed $X"
