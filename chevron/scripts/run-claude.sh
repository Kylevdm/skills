#!/usr/bin/env bash
# run-claude.sh: run one delegated task on Claude Code inside claude-jail, within limits.
#
#   run.sh <worktree> claude/<model> <brief-file> [log-name]     the usual way in
#   run-claude.sh <worktree> <model> <brief-file> [log-name]
#
# Writes beside the worktree: <log>.claude.jsonl (events), <log>.claude.err, <log>.start
# and <log>.claude/proxy.log, then prints a summary.
# Refuses (exit 2) unless the model is on the list and the Claude plan's 5-hour and weekly use are both
# readable and under 75%. Checked at the start only: a run may end above that.
#   CLAUDE_ALLOW_MODEL=1    the user asked for this other model
#   CLAUDE_MINUTES=45       time limit
#   CLAUDE_MEMORY=1300M     memory limit
# Exit 3: claude ended without finishing. Exit 4: bwrap can't start here.
# Adds a benchmark record, like run.sh, with how many points each window moved during the run. Every other
# Claude session on the plan moves them too, the orchestrator's included.
set -euo pipefail

[ $# -ge 3 ] && [ $# -le 4 ] || {
  echo "usage: run-claude.sh <worktree> <model> <brief-file> [log-name]" >&2; exit 2; }
WT=$(realpath -e "$1"); MODEL=$2; BRIEF=$3
LOG=$(dirname "$WT")/${4:-$(basename "$WT")}
CAP=75
refuse() { echo "run-claude.sh: $*" >&2; exit 2; }
[ -s "$BRIEF" ] || refuse "brief $BRIEF is empty or missing"
MINUTES=${CLAUDE_MINUTES:-45}
[[ $MINUTES =~ ^[1-9][0-9]*$ ]] || refuse "CLAUDE_MINUTES must be a whole number of minutes"
for c in claude-jail quota-axi; do command -v "$c" >/dev/null || refuse "$c is not installed"; done
case $MODEL in
  claude-sonnet-5-6) ;;
  *) [ "${CLAUDE_ALLOW_MODEL:-}" = 1 ] ||
    refuse "$MODEL is not on the Claude roster; ask the user before using it (CLAUDE_ALLOW_MODEL=1)" ;;
esac
if ! bwrap --ro-bind / / true 2>/dev/null; then
  echo "run-claude.sh: bwrap can't start here; see SKILL.md \"Running pi-jail from Claude Code\"" >&2; exit 4
fi
# {"h5": percent used, "h5_resets": time, "d7": ..., "d7_resets": ...}; fails unless both are there.
usage() {
  timeout 90 quota-axi --provider claude --json 2>/dev/null | jq -ce '
    [.providers[0].windows[] | {(.id): .}] | add
    | {h5: (100 - .five_hour.percentRemaining), h5_resets: .five_hour.resetsAt,
       d7: (100 - .seven_day.percentRemaining), d7_resets: .seven_day.resetsAt}'
}
before=$(usage) || refuse "the Claude allowance is unreadable, so not starting"
jq -e --argjson cap $CAP '.h5 < $cap and .d7 < $cap' <<<"$before" >/dev/null ||
  refuse "Claude is at or over $CAP% of its 5-hour or weekly window: $before"

start=$(date +%s); echo "$start" > "$LOG.start"
status=0
systemd-run --user --scope -q -p MemoryMax="${CLAUDE_MEMORY:-1300M}" -p MemorySwapMax=300M -p OOMPolicy=continue \
  timeout -k 10 $((MINUTES * 60)) \
  claude-jail "$WT" "$LOG.claude" "$MODEL" --effort high --output-format stream-json --verbose -p "$(cat "$BRIEF")" \
  </dev/null >"$LOG.claude.jsonl" 2>"$LOG.claude.err" || status=$?
wall=$(( $(date +%s) - start ))

# A run cut off mid-line leaves a broken last line, so read line by line and skip what doesn't parse.
result=$(jq -cRn '[inputs | fromjson? | select(.type == "result")] | last // {}' "$LOG.claude.jsonl")
outcome=$(jq -r 'if . == {} then "no result" elif .is_error then "error" else "finished" end' <<<"$result")
echo "model: claude/$MODEL   outcome: $outcome   exit: $status   wall: $((wall / 60))m$((wall % 60))s"
jq -r 'if . == {} then empty else "turns: \(.num_turns // 0)   list price: $\(.total_cost_usd // 0 | . * 100 | round / 100)" end' <<<"$result"
moved='{"h5":null,"d7":null}'
if after=$(usage); then
  # A window that reset meanwhile has no usable difference. Reset times can jitter by seconds.
  moved=$(jq -cn --argjson b "$before" --argjson a "$after" '
    def t: sub("\\.[0-9]+"; "") | sub("\\+00:00$"; "Z") | fromdate;
    def diff(k): if (($a[k + "_resets"] | t) - ($b[k + "_resets"] | t) | fabs) > 600 or $a[k] < $b[k] then null else $a[k] - $b[k] end;
    {h5: diff("h5"), d7: diff("d7")}' 2>/dev/null) || moved='{"h5":null,"d7":null}'
  jq -rn --argjson m "$moved" --argjson a "$after" '
    def p: if . == null then "unknown" else "\(.) points" end;
    "allowance: 5-hour \($m.h5 | p), week \($m.d7 | p) (other Claude sessions included)   now: 5-hour \($a.h5)%, week \($a.d7)%"'
else echo "allowance: unreadable after the run"; fi
REPO=$(basename "$(dirname "$(git -C "$WT" rev-parse --path-format=absolute --git-common-dir)")")
"$(dirname "$0")/record.sh" add-claude "$LOG" "$start" "$REPO" "$MODEL" "$(jq .h5 <<<"$moved")" "$(jq .d7 <<<"$moved")" ||
  echo "run-claude.sh: benchmark record failed; add it with record.sh add-claude" >&2
echo; echo "final message:"; jq -r '.result // "(none)"' <<<"$result"
if [ "$status" -ne 0 ] || [ "$outcome" != finished ]; then
  echo; echo "run-claude.sh: claude did not finish; stderr tail:" >&2; tail -20 "$LOG.claude.err" >&2
  exit 3
fi
