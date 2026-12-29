#!/usr/bin/env bash
# Phase 0 (#1): check a finished job against docs/contracts.md.
#
#   phase0/check.sh <job_id>
#
# Reads the job card fire.sh saved, finds the result comment on the issue the
# way Heinzel will (marker + author + matching job_id), parses its JSON block,
# and checks the branch name, the PR and the label. Needs gh, logged in to an
# account that can read the repo. Prints one line per check; exits 1 if any
# check fails.
set -euo pipefail

job_id="${1:?usage: check.sh <job_id>}"
state="${HEINZEL_STATE:-$HOME/.local/state/heinzel/phase0}"
card="$state/$job_id/card.json"
[ -f "$card" ] || { echo "no card at $card" >&2; exit 2; }

repo=$(jq -r .repo "$card")
issue=$(jq -r .issue "$card")
issue_type=$(jq -r .issue_type "$card")
base=$(jq -r .base_branch "$card")
fired_at=$(cat "$state/$job_id/fired_at" 2>/dev/null || echo "1970-01-01T00:00:00Z")
me=$(gh api user --jq .login)

fails=0
ok()  { echo "ok    $*"; }
bad() { echo "FAIL  $*"; fails=$((fails + 1)); }

# 1-2. Comments since the fire, by the routine's account, carrying the marker.
comments=$(gh api "repos/$repo/issues/$issue/comments?since=$fired_at&per_page=100")
marker="<!-- heinzel:result job_id=$job_id -->"
results=$(echo "$comments" | jq --arg me "$me" --arg m "$marker" \
  '[.[] | select(.user.login == $me and (.body | startswith($m)))]')
count=$(echo "$results" | jq length)
case "$count" in
  0) bad "no result comment by $me with the marker for $job_id"; echo "$fails check(s) failed"; exit 1 ;;
  1) ok "one result comment: $(echo "$results" | jq -r '.[0].html_url')" ;;
  *) bad "$count result comments for one job (the first wins)" ;;
esac

# 3. First ```json fence of the first result.
body=$(echo "$results" | jq -r '.[0].body')
payload=$(printf '%s\n' "$body" | awk '/^```json[[:space:]]*$/ {on=1; next} on && /^```/ {exit} on {print}')
if ! result=$(printf '%s' "$payload" | jq -e . 2>/dev/null); then
  bad "result block is not valid JSON"; echo "$fails check(s) failed"; exit 1
fi
ok "result block parses"

field() { echo "$result" | jq -r "$1"; }
[ "$(field .heinzel_result)" = "1" ] && ok "heinzel_result is 1" || bad "heinzel_result is $(field .heinzel_result)"
[ "$(field .job_id)" = "$job_id" ] && ok "job_id matches" || bad "job_id is $(field .job_id)"
[ "$(field .issue)" = "$issue" ] && ok "issue matches" || bad "issue is $(field .issue)"
outcome=$(field .outcome)
case "$outcome" in
  pr_open|gave_up|expired) ok "outcome: $outcome" ;;
  *) bad "unknown outcome: $outcome" ;;
esac
echo "$result" | jq -e '.findings | type == "array"' >/dev/null && ok "findings is an array" || bad "findings is not an array"
summary=$(field .summary)
[ -n "$summary" ] && [ "${#summary}" -le 200 ] && ok "summary: $summary" || bad "summary missing or over 200 characters"
echo "$body" | grep -q "$(jq -r '.callback_token // "no-token-in-card"' "$card")" \
  && bad "the comment contains the callback token" || ok "no callback token in the comment"

# Labels.
labels=$(gh api "repos/$repo/issues/$issue/labels" --jq '[.[].name]')
want_label=needs-triage
[ "$outcome" = "pr_open" ] && want_label=agent:pr-open
echo "$labels" | jq -e --arg l "$want_label" 'index($l) != null' >/dev/null \
  && ok "issue has $want_label" || bad "issue is missing $want_label"

# Branch and PR.
if [ "$outcome" = "pr_open" ]; then
  pr=$(field .pr)
  branch=$(field .branch)
  prefix=$(echo "$issue_type" | tr '[:upper:]' '[:lower:]')
  [[ "$branch" =~ ^$prefix/$issue-[a-z0-9-]{1,40}$ ]] && ok "branch name: $branch" || bad "branch name: $branch (want $prefix/$issue-<slug>)"
  prj=$(gh api "repos/$repo/pulls/$pr")
  [ "$(echo "$prj" | jq -r .head.ref)" = "$branch" ] && ok "PR #$pr is from $branch" || bad "PR #$pr head is $(echo "$prj" | jq -r .head.ref)"
  [ "$(echo "$prj" | jq -r .base.ref)" = "$base" ] && ok "PR targets $base" || bad "PR targets $(echo "$prj" | jq -r .base.ref)"
  [ "$(echo "$prj" | jq -r .state)" = "open" ] && ok "PR is open" || bad "PR state is $(echo "$prj" | jq -r .state)"
  echo "$prj" | jq -r .body | grep -qiE "^(closes|fixes|resolves) #$issue\b" \
    && ok "PR body closes #$issue" || bad "PR body doesn't start a line with Closes #$issue"
  echo "ci: $(field .ci) (session's view when it stopped)"
fi

# Stop hook callbacks, if any arrived.
if [ -f "$state/callbacks.jsonl" ]; then
  n=$(jq -c --arg j "$job_id" 'select(.body.job_id == $j)' "$state/callbacks.jsonl" | wc -l)
  echo "stop hook callbacks for this job: $n"
fi

if [ "$fails" -gt 0 ]; then echo "$fails check(s) failed"; exit 1; fi
echo "all checks passed"
