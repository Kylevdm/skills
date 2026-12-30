#!/usr/bin/env bash
# split-pytest.sh: run one full pytest suite as parallel parts; exit 0 only if every part passes.
#
#   split-pytest.sh <worktree> <pytest-binary> [parts]     (default 4, at most half the CPUs)
#
# pytest's own collection gives the file list, so nothing is left out, and each part keeps the
# normal file order. Temp folders go in /tmp whatever the caller's TMPDIR: a long path breaks Unix sockets.
set -euo pipefail

[ $# -ge 2 ] && [ $# -le 3 ] || { echo "usage: split-pytest.sh <worktree> <pytest-binary> [parts]" >&2; exit 2; }
cd "$1"; PYTEST=$2; PARTS=${3:-4}
[[ $PARTS =~ ^[1-9][0-9]*$ ]] || { echo "parts must be a positive number" >&2; exit 2; }
MAX=$(( $(nproc) / 2 )); [ "$MAX" -ge 1 ] || MAX=1
[ "$PARTS" -le "$MAX" ] || PARTS=$MAX
export PYTHONPATH=$PWD
export TMPDIR=/tmp
OUT=$(mktemp -d)

"$PYTEST" --collect-only -q -rs -p no:cacheprovider >"$OUT/collect" 2>&1 || {
  tail -20 "$OUT/collect"; echo "collection failed" >&2; exit 1; }

# Consecutive files, cut into parts holding about the same number of tests.
awk -v parts="$PARTS" -v out="$OUT" '
  /^[^ ]+\.py::/ { split($0, p, "::"); if (!(p[1] in n)) f[++k] = p[1]; n[p[1]]++; total++ }
  END { if (!total) exit 1
        for (i = 1; i <= k; i++) { print f[i] > (out "/files" int(done * parts / total)); done += n[f[i]] }
        print total > (out "/total") }' "$OUT/collect" || {
  echo "no tests found in the collection output" >&2; exit 1; }

declare -A pid
for list in "$OUT"/files*; do
  k=${list##*files}; mapfile -t files <"$list"
  "$PYTEST" -q -p no:cacheprovider "${files[@]}" >"$OUT/log$k" 2>&1 &
  pid[$k]=$!
done
status=0
for k in $(printf '%s\n' "${!pid[@]}" | sort -n); do
  code=0; wait "${pid[$k]}" || code=$?
  echo "part $k exit $code: $(tail -1 "$OUT/log$k")"
  [ "$code" -eq 0 ] || { status=1; grep -E '^(FAILED|ERROR)' "$OUT/log$k" || tail -20 "$OUT/log$k"; }
done
# Files skipped while collecting (a missing optional package) are in no part, so name them.
grep '^SKIPPED' "$OUT/collect" || true
echo "ran $(cat "$OUT/total") tests; logs in $OUT; overall exit $status"
exit "$status"
