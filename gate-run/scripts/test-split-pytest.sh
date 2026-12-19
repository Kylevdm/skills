#!/usr/bin/env bash
# Checks split-pytest.sh on a throwaway suite: test-split-pytest.sh <pytest-binary>
set -euo pipefail
S=$(cd "$(dirname "$0")" && pwd)/split-pytest.sh; PY=$1
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
mkdir -p "$D/tests/sub"
for f in test_a test_b sub/test_c test_d test_e; do
  printf 'import pathlib\ndef test_one():\n    open(pathlib.Path(__file__).parents[%s] / "ran", "a").write("%s\\n")\n' \
    "$([[ $f == sub/* ]] && echo 2 || echo 1)" "$f" >"$D/tests/$f.py"
done
fail() { echo "FAIL: $1" >&2; exit 1; }
"$S" "$D" "$PY" 3 >"$D/o" || fail "a passing suite must exit 0"
[ "$(sort "$D/ran" | uniq -c | awk '$1 == 1' | wc -l)" -eq 5 ] || fail "each file must run exactly once"
printf 'import pytest\npytest.importorskip("nothing_here")\n' >"$D/tests/test_skip.py"
"$S" "$D" "$PY" 3 >"$D/o" || fail "a file skipped at collection must not fail the run"
grep -q '^SKIPPED.*test_skip.py' "$D/o" || fail "a file skipped at collection must be named"
echo 'def test_bad(): assert False' >"$D/tests/test_b2.py"
if "$S" "$D" "$PY" 3 >"$D/o"; then fail "one failing part must fail the run"; fi
grep -q 'FAILED tests/test_b2.py::test_bad' "$D/o" || fail "the failing test must be named"
echo 'import nothing_here' >"$D/tests/test_b2.py"
if "$S" "$D" "$PY" >"$D/o" 2>&1; then fail "a collection error must fail the run"; fi
rm -r "$D/tests"; mkdir "$D/tests"
if "$S" "$D" "$PY" >"$D/o" 2>&1; then fail "an empty suite must fail the run"; fi
echo "ok"
