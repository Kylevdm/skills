#!/usr/bin/env bash
# test-run-retry.sh: where run.sh goes after a ChatGPT Plus run hits its limit or times out.
# Makes no model call: pi-jail and bwrap are stand-ins on PATH, and the Go allowance comes from a file.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
export PI_DELEGATE_RUNS=$tmp/runs.jsonl HOME=$tmp T=$tmp PATH=$tmp/bin:$PATH
export PI_DELEGATE_NOW=2026-12-19T00:00:00Z PI_DELEGATE_GO_USAGE=$tmp/usage.json
unset PI_DELEGATE_RETRIED PI_DELEGATE_ALLOW_LOW_LIMIT OPENCODE_API_KEY
mkdir -p "$tmp/bin"
stub() { printf '#!/usr/bin/env bash\n%s\n' "$2" >"$tmp/bin/$1"; chmod +x "$tmp/bin/$1"; }
stub bwrap 'exit 0'
# Plus models end on the error in $T/error; any other model finishes. Each call is noted in $T/calls.
# --check takes the models listed in $T/models.
stub pi-jail 'if [ "$1" = --policy ]; then [ ! -e "$T/no-list" ]; exit; fi
if [ "$1" = --check ]; then grep -qxF "${2%%/*} ${2#*/}" "$T/models"; exit; fi
while [ "$1" != --model ]; do shift; done; echo "$2" >>"$T/calls"; echo "${!#}" >>"$T/briefs"
if [ -e "$T/swap" ]; then ln -sf "$T/outside" "$T/brief.md"; fi
case "$2" in
  openai*) echo "{\"type\":\"message_end\",\"message\":{\"role\":\"user\",\"content\":\"about a usage limit\"}}"; jq -nc --arg e "$(cat "$T/error")" "{type:\"message_end\",message:{role:\"assistant\",stopReason:\"error\",errorMessage:\$e}}" ;;
  *) echo "{\"type\":\"message_end\",\"message\":{\"role\":\"assistant\",\"stopReason\":\"stop\"}}" ;;
esac'
git init -q "$tmp/repo"; git -C "$tmp/repo" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m x
git -C "$tmp/repo" worktree add -q "$tmp/wt" 2>/dev/null
echo "the brief" >"$tmp/brief.md"
fail=0
reset() { rm -f "$tmp/calls"; echo "You have hit your ChatGPT usage limit" >"$tmp/error"; go_used 20
  printf 'opencode-go glm-5.3\n%s\n' "$1" >"$tmp/models"; }
go_used() { printf '{"usage":{"rolling":{"percent":1},"weekly":{"percent":5},"monthly":{"percent":%s,"resetsAt":"2027-01-03T12:00:00.000Z"}}}' "$1" >"$tmp/usage.json"; }
run() { rc=0; out=$("$here/run.sh" "$tmp/wt" "$1" "$tmp/brief.md" log 2>&1) || rc=$?; }
check() { # check <name> <wanted rc> <models called, in order>
  if [ "$rc" = "$2" ] && [ "$(paste -sd' ' "$tmp/calls")" = "$3" ]; then echo "ok   $1"
  else echo "FAIL $1 (rc $rc, called: $(paste -sd' ' "$tmp/calls"))"; echo "$out"; fail=1; fi; }
one='openai gpt-6.2-sol'; both=$'openai gpt-6.2-sol\nopenai-plus2 gpt-6.2-sol'; GO=opencode-go/glm-5.3

reset "$one"; run openai/gpt-6.2-sol; check "a missing second account is skipped for Go" 0 "openai/gpt-6.2-sol $GO"
reset "$one"; go_used 99; run openai/gpt-6.2-sol; check "and stops when Go has no room" 3 "openai/gpt-6.2-sol"
# Vibe's month is nearly over and Go's is half over: 80% is over Go's pace, though under Vibe's.
echo '{"week":1,"month":1,"limit_usd":1,"week_resets":"2026-12-21T00:00:00Z","month_resets":"2026-12-22T00:00:00Z"}' >"$tmp/vibe.json"
export PI_DELEGATE_VIBE_USAGE=$tmp/vibe.json
reset "$one"; go_used 80; run openai/gpt-6.2-sol; check "Go is held to its own pace, not Vibe's" 3 "openai/gpt-6.2-sol"
reset "$both"; run openai/gpt-6.2-sol; check "a second account is tried before Go" 0 "openai/gpt-6.2-sol openai-plus2/gpt-6.2-sol $GO"
reset 'openai-plus2 gpt-6.2-sol'; run openai-plus2/gpt-6.2-sol; check "it works the other way round" 0 "openai-plus2/gpt-6.2-sol $GO"
reset $'openai gpt-6.2-sol\nopenai-plus2 gpt-6.3-astra'; run openai/gpt-6.2-sol; check "an account without the model is skipped" 0 "openai/gpt-6.2-sol $GO"
reset "$one"; touch "$tmp/calls"; run openai-plus2/gpt-6.2-sol; check "a model the jail doesn't take is not started" 2 ""
reset "$one"; echo UND_ERR_CONNECT_TIMEOUT >"$tmp/error"; run openai/gpt-6.2-sol; check "a timeout never moves to Go" 3 "openai/gpt-6.2-sol"
reset "$both"; echo UND_ERR_CONNECT_TIMEOUT >"$tmp/error"; run openai/gpt-6.2-sol; check "a timeout tries the second account" 3 "openai/gpt-6.2-sol openai-plus2/gpt-6.2-sol"
# A run that replaces its brief with a link to a file outside must not get that file in the retry.
reset "$one"; rm -f "$tmp/briefs"; echo OUTSIDE >"$tmp/outside"; touch "$tmp/swap"; run openai/gpt-6.2-sol; check "a brief swapped during the run is not read again" 0 "openai/gpt-6.2-sol $GO"
if grep -q OUTSIDE "$tmp/briefs" || [ "$(grep -c "^the brief" "$tmp/briefs")" != 2 ]; then echo "FAIL the retry's brief is not the first one"; fail=1; fi
rm "$tmp/swap"; reset "$one"; touch "$tmp/calls"; run openai/gpt-6.2-sol; check "a brief that is a link is refused" 2 ""
rm -f "$tmp/brief.md" "$tmp/log.start"; echo "the brief" >"$tmp/brief.md"; touch "$tmp/no-list"
for m in openai/gpt-6.2-sol vibe/x claude/x agy/x; do
  reset "$one"; touch "$tmp/calls"; run "$m"; check "no protect list: $m is not started" 2 ""
  if [ -e "$tmp/log.start" ] || ! grep -q "protect list" <<<"$out"; then echo "FAIL $m wrote a log, or gave another reason"; fail=1; fi
done
exit $fail
