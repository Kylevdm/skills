#!/usr/bin/env bash
# test-run-agy.sh: run.sh agy/<model> keeps its limits and records the run.
# Starts no agy run: agy-jail, agy, bwrap and systemd-run are stand-ins on PATH.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
export PI_DELEGATE_RUNS=$tmp/runs.jsonl HOME=$tmp T=$tmp PATH=$tmp/bin:$PATH; unset AGY_MINUTES AGY_MEMORY
mkdir -p "$tmp/bin" "$tmp/.local/share/agy-jail"
stub() { printf '#!/usr/bin/env bash\n%s\n' "$2" >"$tmp/bin/$1"; chmod +x "$tmp/bin/$1"; }
stub bwrap 'exit 0'
stub pi-jail '[ "$1" = --policy ]'
stub systemd-run 'while [ "$1" != timeout ]; do shift; done; exec "$@"'
# Answers from quota-1.json before the run and quota-2.json after it.
stub agy 'if [ -e "$T/ran" ]; then cat "$T/quota-2.json"; else cat "$T/quota-1.json"; fi'
stub agy-jail 'touch "$T/ran"; printf "%s\n" "$@" >"$T/args"; cat "$T/events"; exit "$(cat "$T/rc")"'
quota() { # quota <1|2> <fraction left>
  printf '{"command":{"data":{"groups":[{"buckets":[{"id":"gemini-weekly","remaining_fraction":%s,"reset_time":"2027-01-06T13:42:51Z"}]}]}}}' "$2" >"$tmp/quota-$1.json"; }
git init -q "$tmp/repo"; git -C "$tmp/repo" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m x
git -C "$tmp/repo" worktree add -q "$tmp/wt" 2>/dev/null
echo "the brief" >"$tmp/brief.md"
step='{"event":"step_update","step_update":{"step_index":3,"state":"DONE","step_type":"agent_response","usage":{"total_tokens":7}}}'
tool='{"event":"step_update","step_update":{"step_index":4,"state":"ACTIVE","step_type":"tool","tool_name":"run_command"}}
{"event":"step_update","step_update":{"step_index":4,"state":"DONE","step_type":"tool","tool_name":"run_command","tool_info":{"error":{"type":"x"}}}}'
done='{"event":"result","result":{"status":"SUCCESS","response":"all done","usage":{"total_tokens":100}}}'
fail=0
reset() { rm -f "$tmp/ran" "$tmp/args"; touch "$tmp/.local/share/agy-jail/data-collection-off"; quota 1 0.93; quota 2 0.915; echo 0 >"$tmp/rc"
  printf '%s\n' "$step" "$tool" "$done" >"$tmp/events"; }
go() { rc=0; out=$("$here/run.sh" "$tmp/wt" "agy/${1:-gemini-4-hydrogen-high}" "$tmp/brief.md" log 2>&1) || rc=$?; }
ok() { if "${@:2}" >/dev/null 2>&1; then echo "ok   $1"; else echo "FAIL $1 (rc $rc)"; echo "$out"; fail=1; fi; }
rec() { tail -1 "$PI_DELEGATE_RUNS" | jq -e "$1"; }
refused() { [ "$rc" = 2 ] && [ ! -e "$tmp/ran" ] && grep -qF -- "$1" <<<"$out"; }

reset; go
ok "a good run exits 0 with its last message" eval '[ $rc = 0 ] && grep -q "all done" <<<"$out"'
ok "the jail gets the worktree, model and brief" eval 'grep -qx "$tmp/wt" "$tmp/args" && grep -qx gemini-4-hydrogen-high "$tmp/args" && grep -qx "the brief" "$tmp/args"'
ok "the record has the metrics" rec '.provider == "agy" and .repo == "repo" and .tokens == 100 and .turns == 1 and .tool_calls == 1 and .tool_errors == 1 and .error == null'
ok "the record has the allowance used" rec '.agy_week_points == 1.5 and .allowance == null'
ok "bench.sh can report the record" "$here/bench.sh"
reset; rm "$tmp/.local/share/agy-jail/data-collection-off"; go; ok "no word on data collection refuses" refused "data collection"
reset; quota 1 0.25; go; ok "75% of the week refuses" refused "at or over 75%"
reset; quota 1 0.26; go; ok "74% runs" test "$rc" = 0
reset; echo '{}' >"$tmp/quota-1.json"; go; ok "an unreadable allowance refuses" refused "unreadable"
reset; quota 1 null; go; ok "a missing figure refuses" refused "unreadable"
reset; go claude-opus-5-5; ok "a model that isn't Gemini refuses" refused "not a Gemini model"
reset; quota 2 1; go; ok "a week that reset gives no figure" rec '.agy_week_points == null'
reset; echo '{}' >"$tmp/quota-2.json"; go; ok "unreadable afterwards still records" rec '.agy_week_points == null and .tokens == 100'
reset; echo 124 >"$tmp/rc"; { echo "$step"; printf '{"event":"res'; } >"$tmp/events"; go
ok "a run cut off mid-line exits 3" test "$rc" = 3
ok "and is recorded, not blamed on the provider" rec '.error == null and .tokens == 7'
reset; echo 1 >"$tmp/rc"; echo '{"event":"result","result":{"status":"ERROR","error":"RESOURCE_EXHAUSTED (429)"}}' >"$tmp/events"; go
ok "a usage limit exits 3" test "$rc" = 3
ok "and is recorded as one" rec '.error == "rate_limit"'
exit $fail
