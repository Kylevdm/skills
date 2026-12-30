#!/usr/bin/env bash
# test-par-mutate.sh <pytest-binary>: checks par-mutate.py on a small throwaway repo.
set -euo pipefail
[ $# -eq 1 ] || { echo "usage: test-par-mutate.sh <pytest-binary>" >&2; exit 2; }
here=$(cd "$(dirname "$0")" && pwd); pytest=$(realpath -s "$1"); d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
fail() { echo "FAIL: $1"; cat "$d/out"; exit 1; }
run() { code=0; "$here/par-mutate.py" "$d/repo" "$pytest" "$d/breaks" 3 test_m.py >"$d/out" 2>&1 || code=$?; }
git init -q "$d/repo"
printf 'def cap(x):\n    return min(x, 10)\n\n\ndef unused():\n    return 1\n' > "$d/repo/m.py"
printf 'from m import cap\n\n\ndef test_cap():\n    assert cap(20) == 10\n' > "$d/repo/test_m.py"
# The caller's TMPDIR must reach neither the copies nor the tests: a long one breaks Unix sockets.
printf '\n\ndef test_short_tmp():\n    import os, tempfile\n    assert tempfile.gettempdir() == "/tmp" and os.getcwd().startswith("/tmp/mut")\n' >> "$d/repo/test_m.py"
export TMPDIR="$d/caller"; mkdir "$TMPDIR"
git -C "$d/repo" add . ; git -C "$d/repo" -c user.name=t -c user.email=t@example.com commit -qm t

printf 'cap gone\tm.py\tmin(x, 10)\tx\nsyntax\tm.py\tdef cap(x):\\n\tdef cap(x)\\n\n' > "$d/breaks"; run
[ $code -eq 0 ] && grep -q $'^cap gone\tcaught: FAILED test_m.py::test_cap' "$d/out" && grep -q $'^syntax\tcaught' "$d/out" || fail "caught breaks"
printf 'dead code\tm.py\treturn 1\treturn 2\n' > "$d/breaks"; run
[ $code -eq 1 ] && grep -q $'^dead code\tSURVIVED' "$d/out" || fail "a survivor must fail the run"
printf 'stale\tm.py\tnot there\tx\noutside\t../m.py\ta\tb\nshort\tm.py\n' > "$d/breaks"; run
[ $code -eq 1 ] && grep -q '0 caught, 0 survived, 3 not run' "$d/out" || fail "lines that can't run must fail the run"
: > "$d/breaks"; run; [ $code -eq 2 ] || fail "an empty list must be refused"
printf 'cap gone\tm.py\tmin(x, 10)\tx\n' > "$d/breaks"
echo '# edit' >> "$d/repo/m.py"; run; [ $code -eq 2 ] && grep -q uncommitted "$d/out" || fail "a dirty worktree must be refused"
git -C "$d/repo" checkout -q m.py
echo 'assert False' >> "$d/repo/test_m.py"; git -C "$d/repo" -c user.name=t -c user.email=t@example.com commit -qam t
run; [ $code -eq 2 ] && grep -q 'must pass before' "$d/out" || fail "failing tests must be refused"
[ "$(git -C "$d/repo" worktree list | wc -l)" -eq 1 ] && [ -z "$(git -C "$d/repo" status --porcelain)" ] || fail "copies left behind"
echo "all par-mutate checks passed"
