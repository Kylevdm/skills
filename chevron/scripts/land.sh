#!/usr/bin/env bash
# land.sh: merge one batch ticket into the integration branch only if the gates pass.
#
#   land.sh <integration-worktree> <ticket-worktree> <merge-message> <gate-command...>
#
# Runs the gate command in the ticket worktree, merges the ticket's branch with
# --no-ff, then runs it again in the integration worktree. A merge that conflicts or
# fails the gates is undone, so the integration branch never keeps a failing merge.
# Give the gates as a command and its arguments, e.g. ./check.sh or bash -c 'a && b'.
set -euo pipefail

[ $# -ge 4 ] || {
  echo "usage: land.sh <integration-worktree> <ticket-worktree> <merge-message> <gate-command...>" >&2
  exit 2; }
export TMPDIR=/tmp  # a long temp path breaks tests that open Unix sockets
into=$1 ticket=$2 message=$3; shift 3

for tree in "$into" "$ticket"; do
  changes=$(git -C "$tree" status --porcelain)
  [ -z "$changes" ] || { echo "land.sh: uncommitted changes in $tree" >&2; exit 1; }
done
branch=$(git -C "$ticket" symbolic-ref --short HEAD)
tip=$(git -C "$ticket" rev-parse HEAD)
before=$(git -C "$into" rev-parse HEAD)
[ "$tip" != "$before" ] || { echo "land.sh: $branch has nothing to merge" >&2; exit 1; }

(cd "$ticket" && "$@") || { echo "land.sh: gates fail on $branch; not merged" >&2; exit 1; }
git -C "$into" merge -q --no-ff "$tip" -m "$message" || {
  git -C "$into" merge --abort || true
  echo "land.sh: $branch doesn't merge cleanly; not merged" >&2; exit 1; }
(cd "$into" && "$@") || {
  git -C "$into" reset -q --hard "$before"
  echo "land.sh: gates fail after merging $branch; merge undone" >&2; exit 1; }
git -C "$into" log --oneline -1
