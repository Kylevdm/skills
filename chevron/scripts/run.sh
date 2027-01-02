#!/usr/bin/env bash
# run.sh: run one delegated pi task inside pi-jail and log it next to the worktree.
#
#   run.sh <worktree> <provider/model> <brief-file> [log-name]
#
# Writes <log>.pi.jsonl (events), <log>.pi.err (stderr) and <log>.start (launch
# epoch) beside the worktree, then prints summarize.sh's summary. <log> defaults
# to the worktree's name; pass a log name when several runs share one worktree
# (an implementation and its review, or parallel reviewers).
# Exits non-zero when pi fails or the run ends on a provider error (pi itself
# exits 0 on a 429 usage-limit error). A connect timeout or a usage-limit error
# on a ChatGPT Plus model is retried once on the other Plus account (<log>-retry;
# skipped when pi-jail doesn't take that account, as now with openai-plus2);
# a usage limit there too moves the run to opencode-go/glm-5.3 when the Go window
# has room (<log>-go, or <log>-retry-go after that retry), else exits naming both limits.
# vibe/<model> goes to run-vibe.sh instead: Mistral Vibe in vibe-jail, with its
# own limits and log names.
# claude/<model> goes to run-claude.sh: Claude Code in claude-jail, likewise.
# agy/<model> goes to run-agy.sh: Gemini through the Antigravity CLI in agy-jail, likewise.
# Long runs: launch this in the background and wait for it to exit.
set -euo pipefail

[ $# -ge 3 ] && [ $# -le 4 ] || {
  echo "usage: run.sh <worktree> <provider/model> <brief-file> [log-name]" >&2; exit 2; }
WT=$(realpath -e "$1"); MODEL=$2; BRIEF=$3
LOG=$(dirname "$WT")/${4:-$(basename "$WT")}
[ -s "$BRIEF" ] || { echo "run.sh: brief $BRIEF is empty or missing" >&2; exit 2; }
# A brief can sit in the worktree, where an earlier run could have put a link to something outside the jail.
[ -f "$BRIEF" ] && [ ! -L "$BRIEF" ] || { echo "run.sh: brief $BRIEF is a link, or not a plain file" >&2; exit 2; }
# The jails refuse a repo without a usable protect list too, but only after a log is written. pi-jail says why.
pi-jail --policy "$WT" >/dev/null || {
  echo "run.sh: not starting without the repo's protect list (if pi-jail printed its help, it is an old one: see jail/install.sh)" >&2; exit 2; }
case "$MODEL" in
  vibe/*) exec "$(dirname "$0")/run-vibe.sh" "$WT" "${MODEL#vibe/}" "$BRIEF" "${LOG##*/}" ;;
  claude/*) exec "$(dirname "$0")/run-claude.sh" "$WT" "${MODEL#claude/}" "$BRIEF" "${LOG##*/}" ;;
  agy/*) exec "$(dirname "$0")/run-agy.sh" "$WT" "${MODEL#agy/}" "$BRIEF" "${LOG##*/}" ;;
  openai/gpt-6-sol|openai-*/gpt-6-sol) echo "run.sh: gpt-6-sol is never used for delegation (any ChatGPT account)" >&2; exit 2 ;;
  opencode-go/*-contributor) echo "run.sh: ${MODEL#opencode-go/} trains on prompts and completions (Go contributor terms); never send it a brief" >&2; exit 2 ;;
  deepseek/*) echo "run.sh: direct deepseek/* spends paid credits; use opencode-go/* unless the user asked" >&2; exit 2 ;;
  opencode-go/*)
    # A $15-limit Go model burns the shared allowance four times faster than a
    # $60 one. Set PI_DELEGATE_ALLOW_LOW_LIMIT=1 when the user asked for it.
    limit=$(awk -F'\t' -v m="${MODEL#opencode-go/}" '!/^#/ && $1 == m {print $2}' \
      "$(dirname "$0")/../assets/go-limits.tsv")
    if [ -z "$limit" ]; then
      echo "run.sh: ${MODEL#opencode-go/} is not in assets/go-limits.tsv; add its limit first" >&2; exit 2
    fi
    if [ "$limit" != free ] && [ "$limit" -le 15 ] && [ "${PI_DELEGATE_ALLOW_LOW_LIMIT:-}" != 1 ]; then
      echo "run.sh: $MODEL has a \$$limit/month Go limit; avoid unless the user asked (PI_DELEGATE_ALLOW_LOW_LIMIT=1)" >&2
      exit 2
    fi ;;
esac
# The jail has the last word on providers and models; ask it before a log is written.
pi-jail --check "$MODEL" || exit 2
# bwrap can't create a user namespace inside Claude Code's own (bubblewrap)
# sandbox. Fail here, before a log or an empty benchmark record is written.
if ! bwrap --ro-bind / / true 2>/dev/null; then
  echo "run.sh: bwrap can't start here (inside Claude Code's sandbox?); run.sh must run unsandboxed, see SKILL.md \"Running pi-jail from Claude Code\"" >&2
  exit 4
fi

text=$(cat "$BRIEF")  # read once: this run may change the file, and a retry must not read it again
date +%s > "$LOG.start"
# pi-jail's /tmp is private, so the brief travels as an argument. </dev/null
# because pi -p otherwise waits on stdin forever. Streaming message_update
# events are ~99% of the output and nothing reads them, so they are dropped.
status=0
pi-jail "$WT" -p --mode json --no-session -na --model "$MODEL" "$text" \
  </dev/null 2>"$LOG.pi.err" \
  | jq -c --unbuffered 'select(.type != "message_update")' >"$LOG.pi.jsonl" \
  || status=$?

"$(dirname "$0")/summarize.sh" "$LOG.pi.jsonl" "$(cat "$LOG.start")"
echo
REPO=$(basename "$(dirname "$(git -C "$WT" rev-parse --path-format=absolute --git-common-dir)")")
"$(dirname "$0")/record.sh" add "$LOG.pi.jsonl" "$(cat "$LOG.start")" "$REPO" \
  || echo "run.sh: benchmark record failed; add it with record.sh add" >&2
if [ "$status" -ne 0 ]; then
  echo; echo "pi-jail exited $status; stderr tail:"; tail -20 "$LOG.pi.err"
  exit "$status"
fi
last_stop=$(jq -rs '[.[] | select(.type == "message_end" and .message.role == "assistant")
  | .message.stopReason] | last // "none"' "$LOG.pi.jsonl")
if [ "$last_stop" = error ] || [ "$last_stop" = none ]; then
  echo; echo "run.sh: run ended without a final answer (last stop: $last_stop)" >&2
  # A transient connect timeout or one account's usage limit is not worth a lost
  # run: retry once on the other ChatGPT Plus account, telling the delegate the
  # worktree may hold its partial first attempt. If that account is limited too,
  # move to opencode-go/glm-5.3 while the Go window has room. Record each failed
  # run as outcome=rerun cause=provider.
  # Only the last answer's own error counts: a brief or a file the run read can mention these words too.
  error=$(jq -rs '[.[] | select(.type == "message_end" and .message.role == "assistant")
    | .message.errorMessage // ""] | last // ""' "$LOG.pi.jsonl")
  limited=; grep -qi 'usage limit' <<<"$error" && limited=1
  # Both Plus accounts are in use (user, 2026-12-18): a limited run retries once on the other.
  case "$MODEL" in openai/*) other="openai-plus2/${MODEL#openai/}" ;; openai-plus2/*) other="openai/${MODEL#openai-plus2/}" ;; *) other= ;; esac
  # Skip an account (or model) that the jail doesn't take.
  if [ -n "$other" ] && ! pi-jail --check "$other"; then
    echo "run.sh: not retrying on $other" >&2
    other=
  fi
  retry_brief=$BRIEF
  if [ -z "${PI_DELEGATE_RETRIED:-}" ]; then
    retry_brief="$LOG.retry-brief.md"
    { printf '%s' "$text"; printf '\n\n## Previous attempt\n\n%s\n' \
      "A previous run on this brief ended on a provider error (network timeout or usage limit). The worktree may hold its partial changes: check git status and git diff, keep what is sound, and finish the task."
    } >"$retry_brief"
  fi
  if [ -n "$other" ] && [ -z "${PI_DELEGATE_RETRIED:-}" ] \
      && { [ -n "$limited" ] || grep -q UND_ERR_CONNECT_TIMEOUT <<<"$error"; }; then
    echo "run.sh: ${limited:+usage limit}${limited:-connect timeout}; retrying once on $other (log ${LOG##*/}-retry)" >&2
    PI_DELEGATE_RETRIED=plus exec "$0" "$WT" "$other" "$retry_brief" "${LOG##*/}-retry"
  fi
  plus=; case "$MODEL" in openai/*|openai-plus2/*) plus=1 ;; esac
  # A limited Plus run reaches the Go check after its retry on the other account.
  if [ -n "$plus" ] && [ -n "$limited" ] && {
      [ "${PI_DELEGATE_RETRIED:-}" = plus ] || { [ -z "$other" ] && [ -z "${PI_DELEGATE_RETRIED:-}" ]; }; }; then
    # Every usable Plus account is limited. Go is the summed, scarce allowance: move
    # only while the last 5 hours stay under 15% (cap 20%) and the month is
    # within its pace budget (bench.sh --window).
    window=$("$(dirname "$0")/bench.sh" --window 2>/dev/null || true)
    five=$(sed -n 's/^last 5 h *\([0-9.]*\)%.*/\1/p' <<<"$window")
    month=$(sed -n 's/^this month *\([0-9.]*\)%.*/\1/p' <<<"$window")
    pace=$(sed -n 's/^this month.*pace budget to now \([0-9.]*\)%.*/\1/p' <<<"$window")
    if [ -n "$five" ] && [ -n "$month" ] && [ -n "$pace" ] \
        && awk -v f="$five" -v m="$month" -v p="$pace" 'BEGIN { exit !(f < 15 && m < p) }'; then
      echo "run.sh: every usable Plus account at its usage limit; moving to opencode-go/glm-5.3 (log ${LOG##*/}-go)" >&2
      PI_DELEGATE_RETRIED=go exec "$0" "$WT" opencode-go/glm-5.3 "$retry_brief" "${LOG##*/}-go"
    fi
    echo "run.sh: every usable Plus account at its usage limit and the Go window has no room (5 h ${five:-?}%, month ${month:-?}% of pace ${pace:-?}%); wait or ask the user" >&2
  fi
  exit 3
fi
