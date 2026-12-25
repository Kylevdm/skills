#!/usr/bin/env bash
# run-vibe.sh: run one delegated task on Mistral Vibe inside vibe-jail, within limits.
#
#   run.sh <worktree> vibe/<model> <brief-file> [log-name]     the usual way in
#   run-vibe.sh <worktree> <model> <brief-file> [log-name]
#
# Writes beside the worktree: <log>.vibe.jsonl (events), <log>.vibe.err, <log>.start
# and <log>.vibe/ (export.json, session, proxy.log), then prints a summary.
# Refuses (exit 2) unless the repo is public on GitHub, the model is on the list and
# Vibe's weekly and monthly use are both readable and under 80%.
#   VIBE_ALLOW_PRIVATE=1  the user has confirmed training on prompts is off
#   VIBE_ALLOW_MODEL=1    the user asked for this other model
#   VIBE_MINUTES=45       time limit
#   VIBE_MEMORY=1300M     memory limit
# Exit 3: vibe ended without finishing. Exit 4: bwrap can't start here.
# Adds a benchmark record, like run.sh. Its allowance is how far the account's month moved
# during the run, so other Vibe use at the same time counts too.
set -euo pipefail

[ $# -ge 3 ] && [ $# -le 4 ] || {
  echo "usage: run-vibe.sh <worktree> <model> <brief-file> [log-name]" >&2; exit 2; }
WT=$(realpath -e "$1"); MODEL=$2; BRIEF=$3
LOG=$(dirname "$WT")/${4:-$(basename "$WT")}
CAP=80
refuse() { echo "run-vibe.sh: $*" >&2; exit 2; }
[ -s "$BRIEF" ] || refuse "brief $BRIEF is empty or missing"
MINUTES=${VIBE_MINUTES:-45}
[[ $MINUTES =~ ^[1-9][0-9]*$ ]] || refuse "VIBE_MINUTES must be a whole number of minutes"
for c in vibe-jail vibe-budget; do
  command -v "$c" >/dev/null || refuse "$c is not installed; run jail/install.sh"
done
case $MODEL in
  mistral-5-0-flash | deepseek-v4-1-flash-1017 | mistral-large-4-0) ;;
  *) [ "${VIBE_ALLOW_MODEL:-}" = 1 ] ||
    refuse "$MODEL is not on the Vibe roster; ask the user before using it (VIBE_ALLOW_MODEL=1)" ;;
esac
if [ "${VIBE_ALLOW_PRIVATE:-}" != 1 ]; then
  origin=$(git -C "$WT" remote get-url origin 2>/dev/null || true)
  seen=; [ -z "$origin" ] || seen=$(gh repo view "$origin" --json visibility -q .visibility 2>/dev/null || true)
  [ "$seen" = PUBLIC ] ||
    refuse "this repo is ${seen:-of unknown visibility}; Vibe is for public repos until the user confirms training on prompts is off (VIBE_ALLOW_PRIVATE=1)"
fi
if ! bwrap --ro-bind / / true 2>/dev/null; then
  echo "run-vibe.sh: bwrap can't start here; see SKILL.md \"Running pi-jail from Claude Code\"" >&2; exit 4
fi
before=$(vibe-budget 2>/dev/null) || refuse "Vibe's allowance is unreadable, so not starting"
jq -e --argjson cap $CAP '.week < $cap and .month < $cap' <<<"$before" >/dev/null ||
  refuse "Vibe is at or over $CAP% of its week or month: $before"

start=$(date +%s); echo "$start" > "$LOG.start"
rm -f "$LOG.vibe/export.json"   # a stale one would pass for this run's result
status=0
systemd-run --user --scope -q -p MemoryMax="${VIBE_MEMORY:-1300M}" -p MemorySwapMax=300M -p OOMPolicy=continue \
  timeout -k 10 $((MINUTES * 60 + 60)) \
  vibe-jail "$WT" "$LOG.vibe" "$MODEL" --thinking high --time-limit $((MINUTES * 60)) --output streaming -p "$(cat "$BRIEF")" \
  </dev/null >"$LOG.vibe.jsonl" 2>"$LOG.vibe.err" || status=$?
wall=$(( $(date +%s) - start ))

outcome=$(jq -r '.outcome // "none"' "$LOG.vibe/export.json" 2>/dev/null) || outcome="no export"
echo "model: vibe/$MODEL   outcome: $outcome   exit: $status   wall: $((wall / 60))m$((wall % 60))s"
jq -r '"steps: \(.steps // 0)   tokens: \(.usage.total_tokens // 0)"' "$LOG.vibe/export.json" 2>/dev/null || true
jq -rs '[.[] | select(.type == "effect") | .generationStatus] | "tool calls: \(length)   not completed: \(map(select(. != "completed")) | length)"' "$LOG.vibe.jsonl" || true
sleep 10   # the account's figure lags a little
used=null
if after=$(vibe-budget 2>/dev/null); then
  jq -rn --argjson b "$before" --argjson a "$after" '"allowance: \($a.month - $b.month | . * 1000 | round / 1000)% of the Vibe month   now: week \($a.week | . * 10 | round / 10)%, month \($a.month | . * 10 | round / 10)%"'
  used=$(jq -n --argjson b "$before" --argjson a "$after" '$a.month - $b.month | if . < 0 then null else . end')
else echo "allowance: unreadable after the run"; fi
REPO=$(basename "$(dirname "$(git -C "$WT" rev-parse --path-format=absolute --git-common-dir)")")
"$(dirname "$0")/record.sh" add-vibe "$LOG" "$start" "$REPO" "$MODEL" "$used" "$(jq .limit_usd <<<"$before")" ||
  echo "run-vibe.sh: benchmark record failed; add it with record.sh add-vibe" >&2
echo; echo "final message:"
jq -rs '[.[] | select(.type == "message" and .role == "assistant") | [.content[]? | select(.type == "text") | .text] | add] | last // "(none)"' "$LOG.vibe.jsonl" || true
if [ "$status" -ne 0 ] || [ "$outcome" != finished ]; then
  echo; echo "run-vibe.sh: vibe did not finish; stderr tail:" >&2; tail -20 "$LOG.vibe.err" >&2
  exit 3
fi
