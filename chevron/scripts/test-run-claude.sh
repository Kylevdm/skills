#!/usr/bin/env bash
# test-run-claude.sh: run.sh claude/<model> keeps its limits and records the run.
# Starts no Claude run: claude-jail, quota-axi, bwrap and systemd-run are stand-ins on PATH.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
export PI_DELEGATE_RUNS=$tmp/runs.jsonl HOME=$tmp T=$tmp PATH=$tmp/bin:$PATH; unset CLAUDE_ALLOW_MODEL CLAUDE_MINUTES CLAUDE_MEMORY
mkdir "$tmp/bin"
stub() { printf '#!/usr/bin/env bash\n%s\n' "$2" >"$tmp/bin/$1"; chmod +x "$tmp/bin/$1"; }
stub bwrap 'exit 0'
stub pi-jail '[ "$1" = --policy ]'
stub systemd-run 'while [ "$1" != timeout ]; do shift; done; exec "$@"'
# Answers from quota-1.json before the run and quota-2.json after it.
stub quota-axi 'if [ -e "$T/ran" ]; then cat "$T/quota-2.json"; else cat "$T/quota-1.json"; fi'
stub claude-jail 'touch "$T/ran"; printf "%s\n" "$@" >"$T/args"; mkdir -p "$2"; cp "$T/proxy" "$2/proxy.log"; cat "$T/events"; exit "$(cat "$T/rc")"'
quota() { # quota <1|2> <5h left> <week left> [5h reset]
  printf '{"providers":[{"windows":[{"id":"five_hour","percentRemaining":%s,"resetsAt":"%s"},{"id":"seven_day","percentRemaining":%s,"resetsAt":"2026-12-28T00:00:00+00:00"}]}]}' \
    "$2" "${4:-2026-12-26T01:10:00+00:00}" "$3" >"$tmp/quota-$1.json"; }
git init -q "$tmp/repo"; git -C "$tmp/repo" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m x
git -C "$tmp/repo" worktree add -q "$tmp/wt" 2>/dev/null
echo "the brief" >"$tmp/brief.md"
use='{"type":"assistant","message":{"id":"m1","usage":{"input_tokens":3,"output_tokens":4},"content":[{"type":"tool_use","name":"Bash"}]}}'
bad='{"type":"user","message":{"content":[{"type":"tool_result","is_error":true}]}}'
done='{"type":"result","is_error":false,"num_turns":2,"total_cost_usd":0.5,"result":"all done","modelUsage":{"m":{"inputTokens":10,"outputTokens":20,"cacheReadInputTokens":30,"cacheCreationInputTokens":40}}}'
fail=0
reset() { rm -f "$tmp/ran" "$tmp/args"; quota 1 80 60; quota 2 75 59; echo 0 >"$tmp/rc"; printf '%s\n' "$use" "$bad" "$done" >"$tmp/events"
  echo "10:00:00 POST /v1/messages claude-sonnet-5-6 200 5h=0.2 7d=0.4" >"$tmp/proxy"; }
go() { rc=0; out=$("$here/run.sh" "$tmp/wt" "claude/${1:-claude-sonnet-5-6}" "$tmp/brief.md" log 2>&1) || rc=$?; }
ok() { if "${@:2}" >/dev/null 2>&1; then echo "ok   $1"; else echo "FAIL $1 (rc $rc)"; echo "$out"; fail=1; fi; }
rec() { tail -1 "$PI_DELEGATE_RUNS" | jq -e "$1"; }
refused() { [ "$rc" = 2 ] && [ ! -e "$tmp/ran" ] && grep -qF -- "$1" <<<"$out"; }

reset; go
ok "a good run exits 0 with its last message" eval '[ $rc = 0 ] && grep -q "all done" <<<"$out"'
ok "the jail gets the worktree, model, effort and brief" eval 'grep -qx "$tmp/wt" "$tmp/args" && grep -qx claude-sonnet-5-6 "$tmp/args" && grep -qx high "$tmp/args" && grep -qx "the brief" "$tmp/args"'
ok "the record has the metrics" rec '.provider == "claude" and .repo == "repo" and .tokens == 100 and .cost_usd == 0.5 and .turns == 1 and .tool_calls == 1 and .tool_errors == 1 and .error == null'
ok "the record has the allowance used" rec '.claude_5h_points == 5 and .claude_week_points == 1 and .allowance == null'
ok "bench.sh can report the record" "$here/bench.sh"
reset; quota 1 25 60; go; ok "75% of the 5-hour window refuses" refused "at or over 75%"
reset; quota 1 80 25; go; ok "75% of the week refuses" refused "at or over 75%"
reset; quota 1 26 26; go; ok "74% runs" test "$rc" = 0
reset; echo '{}' >"$tmp/quota-1.json"; go; ok "an unreadable allowance refuses" refused "unreadable"
reset; quota 1 null 60; go; ok "a missing figure refuses" refused ""
reset; go claude-haiku-5-5; ok "a model off the list refuses" refused "not on the Claude roster"
reset; CLAUDE_ALLOW_MODEL=1 go claude-haiku-5-5; ok "unless the user asked for it" test "$rc" = 0
reset; quota 2 98 59 2026-12-26T06:10:00+00:00; go; ok "a window that reset gives no figure" rec '.claude_5h_points == null and .claude_week_points == 1'
reset; echo '{}' >"$tmp/quota-2.json"; go; ok "unreadable afterwards still records" rec '.claude_5h_points == null and .cost_usd == 0.5'
reset; echo 124 >"$tmp/rc"; { echo "$use"; printf '{"type":"assi'; } >"$tmp/events"; go
ok "a run cut off mid-line exits 3" test "$rc" = 3
ok "and is recorded, not blamed on the provider" rec '.error == null and .cost_usd == null and .tokens == 7'
reset; echo 1 >"$tmp/rc"; echo '{"type":"result","is_error":true,"result":"limit"}' >"$tmp/events"; echo "10:00:00 POST /v1/messages claude-sonnet-5-6 429 5h=1 7d=0.4" >"$tmp/proxy"; go
ok "a usage limit exits 3" test "$rc" = 3
ok "and is recorded as one" rec '.error == "rate_limit"'
reset; echo 1 >"$tmp/rc"; echo "$use" >"$tmp/events"; echo "10:00:00 POST /v1/messages  REFUSED 403 path blocked" >>"$tmp/proxy"; go
ok "the jail's own refusal is not a provider error" rec '.error == null'
exit $fail
