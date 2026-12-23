. /tmp/askrig/t.sh
M=/tmp/spike/made-by-codex
start c bash 999 '{"answer":"allow"}'; sleep 8; ok "Codex: approved from the phone, and it ran" '[ -f $M ]'
start c bash 999 '{"answer":"deny","message":"not there"}'; sleep 8; ok "Codex: denied, and it did not run" '[ ! -f $M ] && scr | grep -q "not there"'
start c bash 5 '{"answer":"allow"}'; sleep 5; ok "Codex: at the desk, its own prompt comes straight up" '! log told && [ ! -f $M ] && scr | grep -q "Would you like to run"'
start c bash 999 ''; sleep 4; ok "Codex: waiting on the phone" 'log told && ! scr | grep -q "Would you like"'; echo 1 > $A/idle; sleep 3; ok "  touch the computer and the prompt appears there" 'log gone && scr | grep -q "Would you like to run" && [ ! -f $M ]'
start c bash 999 ''; sleep 4; tmux send-keys -t c Escape; sleep 3; ok "Codex: Escape clears the phone, nothing ran" 'log gone && [ ! -f $M ]'
start c text 999 '{"answer":"reply","message":"PHONE-REPLY run the tests"}'; sleep 8; ok "Codex: reply after it finished" 'scr | grep -q GOT-REPLY'
kill $(cat $A/app.pid); sleep 1; start c bash 999 '{"answer":"allow"}'; sleep 7; ok "Codex: with Triage closed, it asks at the computer" '[ ! -f $M ] && scr | grep -q "Would you like to run"'
start a bash 999 '{"answer":"allow"}'; sleep 5; ok "Claude: with Triage closed, it asks at the computer" '[ ! -f /tmp/spike/proj/made-it ] && scr | grep -q "Do you want to proceed"'
echo "passed $P, failed $X"
