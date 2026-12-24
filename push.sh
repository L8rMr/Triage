#!/bin/bash
# push, then print what App Store Connect said
cd /home/claude/wt-asc; git add -A; git -c user.name="Alen Lvovich" -c user.email="L8rMr@users.noreply.github.com" commit --allow-empty -qm "$1"; h=$(git rev-parse HEAD); timeout 60 git push -q origin HEAD:refs/heads/appstore-listing 2>&1 | grep -i "error\|reject"
for i in 1 2 3 4 5 6 7 8; do sleep 6; r=$(gh api "repos/L8rMr/Triage/actions/runs?head_sha=$h&per_page=1" --jq '.workflow_runs[0].id // empty'); [ -n "$r" ] && break; done
for i in $(seq 1 45); do [ "$(gh api repos/L8rMr/Triage/actions/runs/$r --jq .status)" = completed ] && break; sleep 11; done
gh run view $r -R L8rMr/Triage --log | cut -f3 | cut -c30- | grep -E "^(STATE|NO |NOT|NOTE|STOP|BUILD|SCREEN|REMOVED|READY|CHECK|SUBMITTED|PROBLEM|BEFORE|NOW|[A-Za-z.]*Error)" | uniq
