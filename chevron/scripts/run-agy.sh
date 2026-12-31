#!/usr/bin/env bash
# run-agy.sh: run one delegated task on Google's Antigravity CLI inside agy-jail, within limits.
#
#   run.sh <worktree> agy/<model> <brief-file> [log-name]     the usual way in
#   run-agy.sh <worktree> <model> <brief-file> [log-name]     models: agy models
#
# Writes beside the worktree: <log>.agy.jsonl (events), <log>.agy.err, <log>.start
# and <log>.agy/ (proxy.log, jail/agy.log), then prints a summary.
# Refuses (exit 2) unless the model is a Gemini one, the user has confirmed that Google's data collection is off
# (roster.md, "Gemini trial"), and the account's weekly limit is readable and under 75% used. Checked at the start only.
#   AGY_MINUTES=45       time limit
#   AGY_MEMORY=2G        memory limit
# Exit 3: agy ended without finishing. Exit 4: bwrap can't start here.
# Adds a benchmark record, like run.sh, with how many points the week moved during the run. Any other
# Antigravity use moves it too.
set -euo pipefail

[ $# -ge 3 ] && [ $# -le 4 ] || {
  echo "usage: run-agy.sh <worktree> <model> <brief-file> [log-name]" >&2; exit 2; }
WT=$(realpath -e "$1"); MODEL=$2; BRIEF=$3
LOG=$(dirname "$WT")/${4:-$(basename "$WT")}
CAP=75
refuse() { echo "run-agy.sh: $*" >&2; exit 2; }
[ -s "$BRIEF" ] || refuse "brief $BRIEF is empty or missing"
MINUTES=${AGY_MINUTES:-45}
[[ $MINUTES =~ ^[1-9][0-9]*$ ]] || refuse "AGY_MINUTES must be a whole number of minutes"
for c in agy-jail agy; do command -v "$c" >/dev/null || refuse "$c is not installed"; done
[[ $MODEL == gemini-* ]] || refuse "$MODEL is not a Gemini model; agy is only for the Gemini trial"
[ -e "$HOME/.local/share/agy-jail/data-collection-off" ] ||
  refuse "the user hasn't confirmed that Google's data collection is off; see roster.md \"Gemini trial\". Never create that file for them"
if ! bwrap --ro-bind / / true 2>/dev/null; then
  echo "run-agy.sh: bwrap can't start here; see SKILL.md \"Running pi-jail from Claude Code\"" >&2; exit 4
fi
# {"used": percent of the week, "resets": time}; fails unless it is there. Asked outside the jail, of the user's own agy.
usage() {
  timeout 60 agy usage --json </dev/null 2>/dev/null | jq -ce '
    [.command.data.groups[].buckets[] | select(.id == "gemini-weekly")][0]
    | {used: ((1 - .remaining_fraction) * 1000 | round / 10), resets: .reset_time}'
}
before=$(usage) || refuse "the Antigravity allowance is unreadable, so not starting"
jq -e --argjson cap $CAP '.used < $cap' <<<"$before" >/dev/null || refuse "Gemini is at or over $CAP% of its week: $before"

start=$(date +%s); echo "$start" > "$LOG.start"
status=0
systemd-run --user --scope -q -p MemoryMax="${AGY_MEMORY:-2G}" -p MemorySwapMax=300M -p OOMPolicy=continue \
  timeout -k 10 $((MINUTES * 60)) \
  agy-jail "$WT" "$LOG.agy" "$MODEL" --output-format stream-json -p "$(cat "$BRIEF")" \
  </dev/null >"$LOG.agy.jsonl" 2>"$LOG.agy.err" || status=$?
wall=$(( $(date +%s) - start ))

# A run cut off mid-line leaves a broken last line, so read line by line and skip what doesn't parse.
result=$(jq -cRn '[inputs | fromjson? | select(.event == "result") | .result] | last // {}' "$LOG.agy.jsonl")
outcome=$(jq -r 'if . == {} then "no result" elif .status == "SUCCESS" then "finished" else "error" end' <<<"$result")
echo "model: agy/$MODEL   outcome: $outcome   exit: $status   wall: $((wall / 60))m$((wall % 60))s"
jq -r 'if . == {} then empty else "tokens: \(.usage.total_tokens // 0)" end' <<<"$result"
moved=null
if after=$(usage); then
  # A week that reset meanwhile has no usable difference.
  moved=$(jq -n --argjson b "$before" --argjson a "$after" 'if $a.used < $b.used then null else ($a.used - $b.used) * 10 | round / 10 end')
  echo "allowance: week ${moved/null/unknown} points (other Antigravity use included)   now: $(jq .used <<<"$after")%"
else echo "allowance: unreadable after the run"; fi
REPO=$(basename "$(dirname "$(git -C "$WT" rev-parse --path-format=absolute --git-common-dir)")")
"$(dirname "$0")/record.sh" add-agy "$LOG" "$start" "$REPO" "$MODEL" "$moved" ||
  echo "run-agy.sh: benchmark record failed; add it with record.sh add-agy" >&2
echo; echo "final message:"; jq -r '.response // "(none)"' <<<"$result"
if [ "$status" -ne 0 ] || [ "$outcome" != finished ]; then
  echo; echo "run-agy.sh: agy did not finish: $(jq -r '.error // "no error given"' <<<"$result"); stderr tail:" >&2
  tail -20 "$LOG.agy.err" >&2
  exit 3
fi
