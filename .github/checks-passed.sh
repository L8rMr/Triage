#!/usr/bin/env bash
# Waits until "Build check" (ci.yml) has passed for exactly the code in $GITHUB_SHA. Releases run this first, so code
# that doesn't build or fails its tests never reaches anyone.
#
# A squash merge is a new commit, but when the pull request was up to date its files are identical, and its checks
# already ran on them: those count. Otherwise the checks are started for this commit.
# Needs GH_TOKEN with actions: write, contents: read, and pull-requests: read.
set -euo pipefail
repo=$GITHUB_REPOSITORY sha=$GITHUB_SHA
check=$sha
head=$(gh api "repos/$repo/commits/$sha/pulls" --jq '[.[] | select(.merge_commit_sha=="'"$sha"'")][0].head.sha // empty')
if [ -n "$head" ]; then
  a=$(gh api "repos/$repo/git/commits/$sha" --jq .tree.sha)
  b=$(gh api "repos/$repo/git/commits/$head" --jq .tree.sha)
  if [ "$a" = "$b" ]; then check=$head; echo "Same files as the merged pull request: using its checks"; fi
fi

latest() { gh api "repos/$repo/actions/workflows/ci.yml/runs?head_sha=$check&per_page=1" --jq '.workflow_runs[0] // empty | "\(.id) \(.status) \(.conclusion)"'; }
if [ -z "$(latest)" ]; then
  check=$sha
  if [ -z "$(latest)" ]; then
    echo "No checks for this code yet: starting them"
    gh workflow run ci.yml --repo "$repo" --ref "$GITHUB_REF_NAME"
  fi
fi

retries=0
for _ in $(seq 1 300); do                # up to 5 hours: the Mac machines are often busy
  r=$(latest || true)
  read -r id status conclusion <<<"${r:-none none none}"
  if [ "$status" = completed ]; then
    if [ "$conclusion" = success ]; then echo "::notice::Checks passed for $check"; exit 0; fi
    # GitHub sometimes never finds a machine and calls that a failure: try those again
    why=$(gh api "repos/$repo/actions/runs/$id/jobs?per_page=50" --jq '.jobs[] | select(.conclusion!="success" and .conclusion!="skipped") | .id' \
      | while read -r j; do gh api "repos/$repo/check-runs/$j/annotations" --jq '.[].message' 2>/dev/null || true; done)
    if [ $retries -lt 5 ] && { [ "$conclusion" = cancelled ] || grep -q "not acquired by Runner" <<<"$why"; }; then
      retries=$((retries + 1)); echo "::notice::No machine for the checks; trying again in half an hour ($retries)"
      sleep 1800                             # each try that finds no machine emails Alen, so not in quick succession
      gh api -X POST "repos/$repo/actions/runs/$id/rerun-failed-jobs" >/dev/null || true
      sleep 30; continue
    fi
    echo "::error::Not released: the checks for $check ended with $conclusion. Fix it, or re-run this job once they pass."
    exit 1
  fi
  if [ "$status" = none ] && [ "$(gh api "repos/$repo/commits/${GITHUB_REF_NAME/\//%2F}" --jq .sha)" != "$sha" ]; then
    echo "::error::Not released: $GITHUB_REF_NAME moved on before the checks started. Start this workflow again from the Actions page."
    exit 1
  fi
  sleep 60
done
echo "::error::Not released: the checks for $check didn't finish in 5 hours. Re-run this job once they have."
exit 1
