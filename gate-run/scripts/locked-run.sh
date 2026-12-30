#!/usr/bin/env bash
# locked-run.sh: run one command under a shared lock, with a time limit.
#
#   locked-run.sh <lock-file> <seconds> <command> [args...]
#
# Waits for the lock, then starts the clock. A command over its limit is stopped with everything it
# started, so a hung test can't keep the lock. Exits with the command's own code, or 124 if stopped.
set -euo pipefail

[ $# -ge 3 ] && [[ $2 =~ ^[1-9][0-9]*$ ]] || {
  echo "usage: locked-run.sh <lock-file> <seconds> <command> [args...]" >&2; exit 2; }
LOCK=$1; LIMIT=$2; shift 2
export TMPDIR=/tmp  # a long temp path breaks tests that open Unix sockets
exec 9>>"$LOCK"
flock -n 9 || { echo "waiting for $LOCK" >&2; flock 9; }
SECONDS=0; code=0
# The command doesn't inherit the lock: only this script holds it.
timeout -k 10 "$LIMIT" "$@" 9>&- || code=$?
# timeout reports 137 when it had to use KILL; a command killed early by something else keeps 137.
if [ "$code" -eq 124 ] || { [ "$code" -eq 137 ] && [ "$SECONDS" -ge "$LIMIT" ]; }; then
  echo "stopped after $LIMIT s: $*" >&2; exit 124
fi
exit "$code"
