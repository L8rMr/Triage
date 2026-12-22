#!/bin/bash
tmux kill-session -t c 2>/dev/null; rm -f /tmp/spike/made-by-codex
tmux new-session -d -s c -x 120 -y 40 "cd /tmp/spike/cproj && env -i HOME=/tmp/spike/home CODEX_HOME=/tmp/spike/chome PATH=$PATH TERM=xterm-256color MOCKKEY=x /tmp/spike/node_modules/.bin/codex; sleep 99"
