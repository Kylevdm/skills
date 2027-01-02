#!/usr/bin/env bash
# Checks ha-spark-gates.sh with stand-in tools: test-ha-spark-gates.sh
set -euo pipefail
S=$(cd "$(dirname "$0")" && pwd)/ha-spark-gates.sh
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
fail() { echo "FAIL: $1" >&2; cat "$D/o" >&2; exit 1; }
run() {
  code=0; "$S" "$D/wt" "$D/main" "$D/dir" >"$D/o" 2>&1 || code=$?
  grep -E ' exit [0-9]+$' "$D/o" | grep -v '^overall' >"$D/gates" || true
}
mkdir -p "$D/wt" "$D/main/.venv/bin" "$D/dir/.venv-ha/bin"
git -C "$D/wt" init -q
git -C "$D/wt" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m t
# Each stand-in fails only when its name is in $D/bad.
for t in ruff mypy pytest; do
  printf '#!/bin/sh\n[ "$1" = --collect-only ] && echo "tests/test_a.py::test_a"\n! grep -qx %s "%s/bad"\n' \
    "$t" "$D" >"$D/main/.venv/bin/$t"
done
printf '#!/bin/sh\n! grep -qx "ha-$2" "%s/bad"\n' "$D" >"$D/dir/.venv-ha/bin/python"
: >"$D/bad"; run; [ "$code" = 2 ] || fail "a missing tool must exit 2"
chmod +x "$D"/main/.venv/bin/* "$D/dir/.venv-ha/bin/python"
run; [ "$code" = 0 ] || fail "all gates passing must exit 0"
for pair in ruff:ruff mypy:mypy pytest:suite ha-pytest:tests_ha ha-mypy:mypy_ha; do
  echo "${pair%%:*}" >"$D/bad"; run
  [ "$code" = 1 ] || fail "a failing ${pair##*:} must exit 1"
  [ "$(wc -l <"$D/gates")" -eq 5 ] || fail "every gate must run"
  [ "$(grep -v ' exit 0$' "$D/gates")" = "${pair##*:} exit 1" ] || fail "only ${pair##*:} must fail"
done
: >"$D/bad"; touch "$D/wt/new"; run
grep -q 'uncommitted changes' "$D/o" || fail "uncommitted changes must be named"
echo "ok"
