P=0; X=0; A=/tmp/askrig
ok(){ if eval "$2"; then echo "ok   $1"; P=$((P+1)); else echo "FAIL $1"; X=$((X+1)); tmux capture-pane -pt $S | grep -v '^\s*$' | tail -12; cat $A/app.log; fi; }
start(){ S=$1; : > $A/app.log; echo "$2" > /tmp/spike/mode; echo "$3" > $A/idle; echo "$4" > $A/answer; cd /tmp/spike; rm -f proj/made-it made-by-codex; [ $1 = a ] && ./run.sh a || ./crun.sh; sleep 7; [ $1 = c ] && tmux capture-pane -pt c | grep -q "need review" && { tmux send-keys -t c 2; sleep .7; tmux send-keys -t c Enter; sleep 3; }; tmux send-keys -t $1 "please go"; sleep .7; tmux send-keys -t $1 Enter; }
scr(){ tmux capture-pane -pt $S; }
log(){ grep -q "$1" $A/app.log; }
