#!/bin/bash
# run.sh <session> : the real Claude Code in a terminal, talking only to the stand-in server
tmux kill-session -t $1 2>/dev/null; rm -f /tmp/spike/proj/made-it
tmux new-session -d -s $1 -x 120 -y 40 "cd /tmp/spike/proj && env -i HOME=/tmp/spike/home PATH=$PATH TERM=xterm-256color ANTHROPIC_BASE_URL=http://127.0.0.1:8765 ANTHROPIC_API_KEY=dummykey-dummykey-aa DISABLE_AUTOUPDATER=1 CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 /tmp/spike/node_modules/.bin/claude; sleep 99"
