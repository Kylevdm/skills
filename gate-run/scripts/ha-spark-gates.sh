#!/usr/bin/env bash
# ha-spark-gates.sh: run all five ha-spark gates on one worktree; exit 0 only if every gate passes.
#
#   ha-spark-gates.sh <worktree> <main-checkout> <worktrees-dir>
#
# Uses <main-checkout>/.venv, and <worktrees-dir>/.venv-ha and .gates.lock. A failed gate doesn't stop
# the rest. Prints one "<gate> exit <code>" line each; the full output goes in the log it names.
set -euo pipefail

[ $# -eq 3 ] || { echo "usage: ha-spark-gates.sh <worktree> <main-checkout> <worktrees-dir>" >&2; exit 2; }
S=$(cd "$(dirname "$0")" && pwd)
WT=$(cd "$1" && pwd); BIN=$(cd "$2" && pwd)/.venv/bin; DIR=$(cd "$3" && pwd); HA=$DIR/.venv-ha/bin/python
for tool in "$BIN/ruff" "$BIN/mypy" "$BIN/pytest" "$HA"; do
  [ -x "$tool" ] || { echo "missing: $tool" >&2; exit 2; }
done
export TMPDIR=/tmp PYTHONPATH=$WT  # a long temp path breaks tests that open Unix sockets
LOG=$(mktemp -d)/gates.log
cd "$WT"
echo "$(git rev-parse --short HEAD)$([ -z "$(git status --porcelain)" ] || echo ' + uncommitted changes'), log $LOG"

status=0
gate() {
  local name=$1 code=0; shift
  echo "== $name" >>"$LOG"
  "$@" >>"$LOG" 2>&1 || code=$?
  echo "$name exit $code"
  [ "$code" -eq 0 ] || status=1
}
gate ruff "$BIN/ruff" check .
gate mypy "$BIN/mypy" ha_spark
gate suite "$S/split-pytest.sh" "$WT" "$BIN/pytest"
gate tests_ha "$S/locked-run.sh" "$DIR/.gates.lock" 540 "$HA" -m pytest -q tests_ha
gate mypy_ha "$HA" -m mypy --config-file tests_ha/mypy.ini custom_components tests_ha
grep -E '^(FAILED|ERROR)' "$LOG" || true
echo "overall exit $status"
exit "$status"
