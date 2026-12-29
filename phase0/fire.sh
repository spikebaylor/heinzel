#!/usr/bin/env bash
# Phase 0 (#1): fire the Wanderleaf implement routine for one issue by hand.
#
#   phase0/fire.sh [--dry-run] <issue> [issue_type] [base_branch]
#
# issue_type is Feature, Bug or Task (default Feature); base_branch defaults
# to main. Reads the routine's fire URL and token from $HEINZEL_ENV (default
# ~/.config/heinzel/phase0.env), never from the command line, and keeps each
# job's card and the fire response under $HEINZEL_STATE (default
# ~/.local/state/heinzel/phase0/<job_id>/). The token is never printed.
set -euo pipefail

dry_run=false
if [ "${1:-}" = "--dry-run" ]; then dry_run=true; shift; fi

issue="${1:?usage: fire.sh [--dry-run] <issue> [Feature|Bug|Task] [base_branch]}"
issue_type="${2:-Feature}"
base_branch="${3:-main}"
repo="${HEINZEL_REPO:-spikebaylor/Wanderleaf}"
env_file="${HEINZEL_ENV:-$HOME/.config/heinzel/phase0.env}"
state="${HEINZEL_STATE:-$HOME/.local/state/heinzel/phase0}"

case "$issue" in *[!0-9]*|'') echo "issue must be a number" >&2; exit 2 ;; esac
case "$issue_type" in Feature|Bug|Task) ;; *) echo "issue_type must be Feature, Bug or Task" >&2; exit 2 ;; esac
for tool in jq curl openssl; do
  command -v "$tool" >/dev/null || { echo "needs $tool" >&2; exit 2; }
done

[ -f "$env_file" ] || { echo "missing $env_file (see phase0/README.md)" >&2; exit 2; }
if [ "$(stat -c %a "$env_file" 2>/dev/null || stat -f %Lp "$env_file")" != "600" ]; then
  echo "$env_file should be chmod 600" >&2; exit 2
fi
# shellcheck source=/dev/null
. "$env_file"
: "${ROUTINE_FIRE_URL:?set ROUTINE_FIRE_URL in $env_file}"
: "${ROUTINE_TOKEN:?set ROUTINE_TOKEN in $env_file}"
case "$ROUTINE_FIRE_URL" in
  https://api.anthropic.com/v1/claude_code/routines/trig_*/fire) ;;
  *) echo "ROUTINE_FIRE_URL doesn't look like a routine fire URL" >&2; exit 2 ;;
esac

now=$(date -u +%Y%m%dT%H%MZ)
job_id="wl-${issue}-implement-r1-${now}"
deadline=$(date -u -d "+${HEINZEL_DEADLINE_HOURS:-4} hours" +%Y-%m-%dT%H:%M:%SZ 2>/dev/null \
  || date -u -v+"${HEINZEL_DEADLINE_HOURS:-4}"H +%Y-%m-%dT%H:%M:%SZ)
callback_token=$(openssl rand -hex 16)

card=$(jq -n \
  --arg job_id "$job_id" --arg repo "$repo" --argjson issue "$issue" \
  --arg issue_type "$issue_type" --arg base "$base_branch" --arg deadline "$deadline" \
  --arg cb_url "${CALLBACK_URL:-}" --arg cb_token "$callback_token" \
  '{heinzel_job: 1, job_id: $job_id, kind: "implement", repo: $repo, issue: $issue,
    pr: null, issue_type: $issue_type, base_branch: $base, round: 1, deadline: $deadline}
   + (if $cb_url != "" then {callback_url: $cb_url, callback_token: $cb_token} else {} end)')
body=$(jq -n --arg text "$card" '{text: $text}')

if $dry_run; then
  echo "Would POST to $ROUTINE_FIRE_URL with this job card:"
  echo "$card" | jq .
  exit 0
fi

dir="$state/$job_id"
mkdir -p "$dir"
chmod 700 "$state" "$dir"
umask 077
echo "$card" | jq . > "$dir/card.json"

headers=$(mktemp)
trap 'rm -f "$headers"' EXIT
printf 'Authorization: Bearer %s\nanthropic-version: 2023-06-01\nanthropic-beta: experimental-cc-routine-2026-04-01\nContent-Type: application/json\n' \
  "$ROUTINE_TOKEN" > "$headers"

code=$(curl -sS -o "$dir/response.json" -D "$dir/response-headers.txt" -w '%{http_code}' \
  -X POST "$ROUTINE_FIRE_URL" -H @"$headers" --data "$body")
date -u +%Y-%m-%dT%H:%M:%SZ > "$dir/fired_at"

if [ "$code" != "200" ]; then
  echo "Fire failed with HTTP $code:" >&2
  jq . "$dir/response.json" >&2 2>/dev/null || cat "$dir/response.json" >&2
  grep -i '^retry-after' "$dir/response-headers.txt" >&2 || true
  exit 1
fi

echo "Fired $job_id"
jq -r '"session: \(.claude_code_session_id)\nwatch:   \(.claude_code_session_url)"' "$dir/response.json"
echo "card and response: $dir"
echo "when it's done: phase0/check.sh $job_id"
