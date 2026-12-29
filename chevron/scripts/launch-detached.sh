#!/usr/bin/env bash
# launch-detached.sh: start run.sh fully detached, safe from harness/shell
# timeouts. A plain `nohup run.sh ... & disown` died when the calling shell
# was killed at its 120s timeout (seen 2026-12-22);
# setsid puts the run in its own session, which survived the same kill.
#
#   launch-detached.sh <worktree> <provider/model> <brief-file> [log-name]
#
# Same arguments as run.sh. Writes <log>.pid (the wrapper pid — a live
# `kill -0 $(cat <log>.pid)` means the run is alive) and <log>.launch.log
# beside run.sh's other logs, and prints the jsonl path to poll.
set -euo pipefail

DIR=$(cd "$(dirname "$0")" && pwd)
[ $# -ge 3 ] && [ $# -le 4 ] || {
  echo "usage: launch-detached.sh <worktree> <provider/model> <brief-file> [log-name]" >&2; exit 2; }
WT=$(realpath -e "$1"); MODEL=$2; BRIEF=$3
LOG=$(dirname "$WT")/${4:-$(basename "$WT")}
[ -s "$BRIEF" ] || { echo "launch-detached.sh: brief $BRIEF is empty or missing" >&2; exit 2; }

if [ $# -eq 4 ]; then
  setsid nohup bash "$DIR/run.sh" "$WT" "$MODEL" "$BRIEF" "$4" \
    >"$LOG.launch.log" 2>&1 </dev/null &
else
  setsid nohup bash "$DIR/run.sh" "$WT" "$MODEL" "$BRIEF" \
    >"$LOG.launch.log" 2>&1 </dev/null &
fi
PID=$!
echo "$PID" > "$LOG.pid"
echo "launched pid $PID"
case "$MODEL" in vibe/*) EVENTS=$LOG.vibe.jsonl ;; claude/*) EVENTS=$LOG.claude.jsonl ;; *) EVENTS=$LOG.pi.jsonl ;; esac
echo "  poll:   $EVENTS"
echo "  output: $LOG.launch.log"
echo "  alive?  kill -0 \$(cat $LOG.pid)"
