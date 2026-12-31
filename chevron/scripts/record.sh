#!/usr/bin/env bash
# record.sh: the delegation benchmark, one anonymised record per pi, Vibe, Claude Code or Antigravity run.
#
#   record.sh add <run.pi.jsonl> <start-epoch> <repo-label> [log-label]
#                                                              append a run's metrics (run.sh does this)
#   record.sh add-vibe <log-path> <start-epoch> <repo-label> <model> <month-% used | null> <limit-usd>
#                                                              the same for a Vibe run (run-vibe.sh does this)
#   record.sh add-claude <log-path> <start-epoch> <repo-label> <model> <5-hour points | null> <week points | null>
#                                                              the same for a Claude Code run (run-claude.sh does this)
#   record.sh add-agy <log-path> <start-epoch> <repo-label> <model> <week points | null>
#                                                              the same for an Antigravity run (run-agy.sh does this)
#   record.sh set <id|start-epoch> key=value...               add review outcomes to a record
#   record.sh show [n]                                         print the last n records (default 10)
#
# Records live in ${PI_DELEGATE_RUNS:-~/.local/share/pi-delegate/runs.jsonl}, outside
# any repo. They hold metrics and labels only: never code, brief text, paths or output.
# Outcome keys (set after review; see references/benchmark.md):
#   role=implement|review|trial-implement|trial-review|prototype  brief=single|batch
#   issue=<n>  task=feature|fix|tests|refactor|review|spec-review|docs  size=S|M|L
#   files=<n>  lines=<n> (changed, added+deleted; size S < 150, M < 500, L >= 500)
#   risk=low|medium|high  touched_safety=true|false  attempt=<n>
#   outcome=merged|fixed-small|rerun|rejected  findings_real=<n>  findings_total=<n>
#   cause=model|provider|brief|setup (why a run was rerun or rejected; only model scores)
#   defects=<n>  defects_severe=<n> (real problems found in the delivered diff, by anyone)
#   findings_severe=<n>  findings_missed=<n>  missed_severe=<n> (reviews; missed = real bugs
#   in that diff the reviewer didn't report)  group=<label> (runs on the same diff and brief)
#   safety_relaxed=true|false  backfilled=<comma-separated keys>
# Values that parse as JSON (numbers, true/false) are stored as such; the rest as strings.
set -euo pipefail

RUNS=${PI_DELEGATE_RUNS:-$HOME/.local/share/pi-delegate/runs.jsonl}
LIMITS=$(dirname "$0")/../assets/go-limits.tsv
mkdir -p "$(dirname "$RUNS")"; touch "$RUNS"

case "${1:-}" in
  add)
    [ $# -ge 4 ] && [ $# -le 5 ] || {
      echo "usage: record.sh add <run.pi.jsonl> <start-epoch> <repo-label> [log-label]" >&2; exit 2; }
    LOG=$2; START=$3; REPO=$4; LABEL=${5:-$(basename "$LOG" .pi.jsonl)}
    END=$(stat -c %Y "$LOG")
    jq -cs --arg log "$LABEL" --arg repo "$REPO" \
      --argjson start "$START" --argjson end "$END" --rawfile limits "$LIMITS" '
      ($limits | split("\n") | map(select(length > 0 and (startswith("#") | not)) | split("\t"))
        | map({(.[0]): .[1]}) | add) as $lim
      | [.[] | select(.type == "message_end" and .message.role == "assistant") | .message] as $a
      | [.[] | select(.type == "tool_execution_end")] as $t
      | ($a[0].provider // "unknown") as $provider | ($a[0].model // "unknown") as $model
      | ([$a[].usage.cost.total // 0] | add // 0) as $cost
      | ($a[-1].errorMessage // null) as $err
      | {
          id: "\($repo)/\($log)@\($start)",
          started: ($start | todate), repo: $repo, log: $log,
          provider: $provider, model: $model,
          wall_s: ($end - $start), turns: ($a | length),
          tool_calls: ($t | length), tool_errors: ([$t[] | select(.isError)] | length),
          tokens: ([$a[].usage.totalTokens // 0] | add // 0),
          cost_usd: ($cost * 10000 | round / 10000),
          allowance: (if $provider != "opencode-go" then null
                      elif $lim[$model] == "free" then 0
                      elif $lim[$model] == null then null
                      else ($cost / ($lim[$model] | tonumber) * 10000 | round / 10000) end),
          error: (if ($a[-1].stopReason // "none") != "error" then null
                  elif ($err // "" | test("GoUsageLimit")) then "go_usage_limit"
                  elif ($err // "" | test("429|rate.?limit"; "i")) then "rate_limit"
                  else "other" end)
        }' "$LOG" | tee -a "$RUNS" | jq -r '"recorded \(.id)"'
    ;;
  add-vibe)
    [ $# -eq 7 ] || {
      echo "usage: record.sh add-vibe <log-path> <start-epoch> <repo-label> <model> <month-% used | null> <limit-usd>" >&2; exit 2; }
    LOG=$2; START=$3; REPO=$4; MODEL=$5; USED=$6; LIMIT=$7
    END=$(stat -c %Y "$LOG.vibe.jsonl")
    # The last model call's status says whether the provider ended the run; a timeout is not its fault.
    last=$(awk '$2 == "POST" {s = $NF} END {print s + 0}' "$LOG.vibe/proxy.log" 2>/dev/null || echo 0)
    export_json=$(cat "$LOG.vibe/jail/export.json" 2>/dev/null || echo '{}')
    jq -cs --arg log "$(basename "$LOG")" --arg repo "$REPO" --arg model "$MODEL" --argjson x "$export_json" \
      --argjson start "$START" --argjson end "$END" --argjson used "$USED" --argjson limit "$LIMIT" --argjson last "$last" '
      [.[] | select(.type == "effect") | .generationStatus] as $t
      | {
          id: "\($repo)/\($log)@\($start)",
          started: ($start | todate), repo: $repo, log: $log,
          provider: "vibe", model: $model,
          wall_s: ($end - $start), turns: ($x.steps // 0),
          tool_calls: ($t | length), tool_errors: ([$t[] | select(. != "completed")] | length),
          tokens: ($x.usage.total_tokens // 0), 
          cost_usd: (if $used == null then null else ($used * $limit * 100 | round / 10000) end),
          allowance: (if $used == null then null else ($used * 100 | round / 10000) end),
          error: (if $x.outcome == "finished" or $last < 400 then null
                  elif $last == 429 then "rate_limit" else "other" end)
        }' "$LOG.vibe.jsonl" | tee -a "$RUNS" | jq -r '"recorded \(.id)"'
    ;;
  add-claude)
    [ $# -eq 7 ] || {
      echo "usage: record.sh add-claude <log-path> <start-epoch> <repo-label> <model> <5-hour points | null> <week points | null>" >&2; exit 2; }
    LOG=$2; START=$3; REPO=$4; MODEL=$5; H5=$6; D7=$7
    END=$(stat -c %Y "$LOG.claude.jsonl")
    # The status of the last forwarded model call, as for Vibe. Lines read: time POST path model status 5h= 7d=; the jail's own refusals are skipped.
    last=$(awk '$2 == "POST" && $4 != "REFUSED" && $5 ~ /^[0-9]+$/ {s = $5} END {print s + 0}' "$LOG.claude/proxy.log" 2>/dev/null || echo 0)
    # allowance stays null: it means a share of a month, which the Claude plan doesn't have. cost_usd is list price.
    jq -cRn --arg log "$(basename "$LOG")" --arg repo "$REPO" --arg model "$MODEL" \
      --argjson start "$START" --argjson end "$END" --argjson h5 "$H5" --argjson d7 "$D7" --argjson last "$last" '
      [inputs | fromjson?] as $e
      | ([$e[] | select(.type == "result")] | last) as $r
      | [$e[] | select(.type == "assistant" or .type == "user") | .message.content | arrays | .[]] as $c
      | ([$e[] | select(.type == "assistant") | {(.message.id): (.message.usage // {})}] | add // {}) as $use
      | {
          id: "\($repo)/\($log)@\($start)",
          started: ($start | todate), repo: $repo, log: $log,
          provider: "claude", model: $model,
          wall_s: ($end - $start), turns: ($use | length),
          tool_calls: ([$c[] | select(.type == "tool_use")] | length),
          tool_errors: ([$c[] | select(.type == "tool_result" and .is_error == true)] | length),
          tokens: (if $r then [$r.modelUsage // {} | .[] | .inputTokens, .outputTokens, .cacheReadInputTokens, .cacheCreationInputTokens | . // 0] | add // 0
                   else [$use[] | .input_tokens, .output_tokens, .cache_read_input_tokens, .cache_creation_input_tokens | . // 0] | add // 0 end),
          cost_usd: (if $r then ($r.total_cost_usd // 0 | . * 10000 | round / 10000) else null end),
          allowance: null, claude_5h_points: $h5, claude_week_points: $d7,
          error: (if ($r and ($r.is_error | not)) or $last < 400 then null
                  elif $last == 429 then "rate_limit" else "other" end)
        }' "$LOG.claude.jsonl" | tee -a "$RUNS" | jq -r '"recorded \(.id)"'
    ;;
  add-agy)
    [ $# -eq 6 ] || {
      echo "usage: record.sh add-agy <log-path> <start-epoch> <repo-label> <model> <week points | null>" >&2; exit 2; }
    LOG=$2; START=$3; REPO=$4; MODEL=$5; WEEK=$6
    END=$(stat -c %Y "$LOG.agy.jsonl")
    # allowance stays null: it means a share of a month, and this plan has a week. agy gives no cost.
    jq -cRn --arg log "$(basename "$LOG")" --arg repo "$REPO" --arg model "$MODEL" \
      --argjson start "$START" --argjson end "$END" --argjson week "$WEEK" '
      [inputs | fromjson?] as $e
      | ([$e[] | select(.event == "result") | .result] | last) as $r
      | [$e[] | select(.event == "step_update") | .step_update | select(.state == "DONE")] as $s
      | [$s[] | select(.step_type == "tool")] as $t
      | {
          id: "\($repo)/\($log)@\($start)",
          started: ($start | todate), repo: $repo, log: $log,
          provider: "agy", model: $model,
          wall_s: ($end - $start), turns: ([$s[] | select(.step_type == "agent_response")] | length),
          tool_calls: ($t | length), tool_errors: ([$t[] | select(.tool_info.error)] | length),
          tokens: ($r.usage.total_tokens // ([$s[].usage.total_tokens // 0] | add) // 0),
          cost_usd: null, allowance: null, agy_week_points: $week,
          error: (if $r == null or $r.status == "SUCCESS" then null
                  elif ($r.error // "" | test("429|RESOURCE_EXHAUSTED|quota|rate.?limit"; "i")) then "rate_limit" else "other" end)
        }' "$LOG.agy.jsonl" | tee -a "$RUNS" | jq -r '"recorded \(.id)"'
    ;;
  set)
    [ $# -ge 3 ] || { echo "usage: record.sh set <id> key=value..." >&2; exit 2; }
    ID=$2; shift 2
    if [[ $ID =~ ^[0-9]+$ ]]; then
      # A bare start epoch names its run when only one run started then; batch waves share one.
      matches=$(jq -r --arg s "@$ID" 'select(.id | endswith($s)) | .id' "$RUNS")
      case $(grep -c . <<<"$matches") in
        0) echo "record.sh: no record started at $ID" >&2; exit 2 ;;
        1) ID=$matches ;;
        *) echo "record.sh: several runs started at $ID; use the full id:" >&2
           sed 's/^/  /' <<<"$matches" >&2; exit 2 ;;
      esac
    fi
    grep -qF "\"id\":\"$ID\"" "$RUNS" || { echo "record.sh: no record $ID" >&2; exit 2; }
    patch='{}'
    for kv in "$@"; do
      k=${kv%%=*}; v=${kv#*=}
      [ "$k" != "$kv" ] || { echo "record.sh: expected key=value, got $kv" >&2; exit 2; }
      if [ "$k" = backfilled ]; then
        patch=$(jq -c --arg v "$v" '.backfilled = ($v | split(","))' <<<"$patch")
      elif jq . >/dev/null 2>&1 <<<"$v"; then
        patch=$(jq -c --arg k "$k" --argjson v "$v" '.[$k] = $v' <<<"$patch")
      else
        patch=$(jq -c --arg k "$k" --arg v "$v" '.[$k] = $v' <<<"$patch")
      fi
    done
    tmp=$(mktemp "$RUNS.XXXX")
    jq -c --arg id "$ID" --argjson p "$patch" 'if .id == $id then . + $p else . end' "$RUNS" >"$tmp"
    mv "$tmp" "$RUNS"
    echo "updated $ID"
    ;;
  show)
    tail -n "${2:-10}" "$RUNS" | jq -c .
    ;;
  *)
    sed -n '2,26p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
