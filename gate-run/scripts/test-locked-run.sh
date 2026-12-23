#!/usr/bin/env bash
# Checks locked-run.sh: test-locked-run.sh (takes about 15 s)
set -euo pipefail
S=$(cd "$(dirname "$0")" && pwd)/locked-run.sh
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
fail() { echo "FAIL: $1" >&2; exit 1; }
code() { local c=0; "$@" >"$D/o" 2>&1 || c=$?; echo "$c"; }
[ "$(code "$S" "$D/l" 5 true)" = 0 ] || fail "a passing command must exit 0"
[ "$(code "$S" "$D/l" 5 bash -c 'exit 7')" = 7 ] || fail "the command's own code must be kept"
[ "$(code "$S" "$D/l" 0 true)" = 2 ] || fail "a zero limit must be refused"
# A hung command with a child, both holding on: stopped, and the lock is free again.
[ "$(code "$S" "$D/l" 1 bash -c 'sleep 61.7 & echo $! >"$0"; wait' "$D/child")" = 124 ] ||
  fail "a hung command must exit 124"
grep -q '^stopped after 1 s' "$D/o" || fail "a stop must be named"
if kill -0 "$(cat "$D/child")" 2>/dev/null; then fail "the hung command's child must be stopped"; fi
flock -n "$D/l" true || fail "the lock must be free after a stop"
[ "$(code "$S" "$D/l" 1 bash -c 'trap "" TERM; while :; do :; done')" = 124 ] ||
  fail "a command that ignores TERM must be killed"
# Two runs never overlap, and waiting for the lock doesn't use up the limit.
"$S" "$D/l" 5 bash -c 'echo a >>"$0"; sleep 2; echo b >>"$0"' "$D/log" &
sleep 0.5
[ "$(code "$S" "$D/l" 1 bash -c 'echo c >>"$0"' "$D/log")" = 0 ] || fail "waiting must not count"
wait
[ "$(tr -d '\n' <"$D/log")" = abc ] || fail "runs must not overlap"
echo "ok"
