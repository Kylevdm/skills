#!/usr/bin/env bash
# test-bench-window.sh: bench.sh --window reports the account's figures, and fails when it has none.
# Makes no network request: the account's reply comes from a file, and HOME has no saved key.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
export PI_DELEGATE_RUNS=$tmp/runs.jsonl HOME=$tmp; unset OPENCODE_API_KEY PI_DELEGATE_NOW PI_DELEGATE_GO_USAGE
row() { printf '{"id":"t@%s","started":"%s","provider":"%s","model":"%s","wall_s":%s,"allowance":%s}\n' "$1" "$1" "$2" "$3" "$4" "$5" >>"$PI_DELEGATE_RUNS"; }
reply() { printf '{"usage":{"rolling":{"percent":1},"weekly":{"percent":93},"monthly":{"percent":78,"resetsAt":"%s"}}}' "$1" >"$tmp/usage.json"; }
fail=0
window() { rc=0; out=$(bash "$here/bench.sh" --window 2>&1) || rc=$?; }
check() { # check <name> <wanted rc> <expected text>
    if [ "$rc" = "$2" ] && grep -qF -- "$3" <<<"$out"; then echo "ok   $1"; else echo "FAIL $1 (rc $rc): wanted '$3' in:"; echo "$out"; fail=1; fi
}
export PI_DELEGATE_NOW=2026-12-19T00:00:00Z PI_DELEGATE_GO_USAGE=$tmp/usage.json
reply 2027-01-03T12:00:00.000Z
window
check "works before any run is recorded" 0 "recorded here: 0.0% in 5 h"
check "5 hours is a share of the month" 0 "last 5 h       0.2% of"
check "so is the week" 0 "this week     46.5% of"
check "the month is the account's figure" 0 "this month    78.0% of"
check "pace is half way through the 31-day cycle" 0 "pace budget to now 50.0%"
reply 2027-03-31T00:00:00.000Z; PI_DELEGATE_NOW=2027-03-01T00:00:00Z window
check "a cycle can start on a short month's last day" 0 "pace budget to now 3.2%"
row 2026-12-17T07:00:00Z opencode-go deepseek-v4.1-flash 60 0.01   # Thursday peak: 0.02
row 2026-12-17T05:50:00Z opencode-go deepseek-v4.1-flash 1200 0.01 # runs into the peak: 0.02
row 2026-12-17T12:00:00Z opencode-go deepseek-v4.1-flash 60 0.01   # normal price
row 2026-12-12T07:00:00Z opencode-go deepseek-v4.1-flash 60 0.01   # Saturday: normal price
row 2026-12-17T07:00:00Z opencode-go glm-5.3 60 0.01               # not DeepSeek
row 2026-12-17T07:00:00Z openai gpt 60 null                        # not Go
window
check "recorded use counts DeepSeek's peak hours twice" 0 "7.0% in 7 days"
echo '{}' >"$tmp/usage.json"; window
check "an unexpected reply fails" 1 "account usage unavailable"
echo '{"month":12.5,"week":40,"limit_usd":150,"month_resets":"2027-01-03T12:00:00Z","week_resets":"2026-12-24T16:00:00Z"}' >"$tmp/vibe.json"
export PI_DELEGATE_VIBE_USAGE=$tmp/vibe.json; window
check "Vibe's month is paced, even when Go is unreadable" 1 "vibe month    12.5% of the Vibe allowance used, of \$150 (pace budget to now 50.0%"
check "Vibe's week is a share of its own limit" 1 "vibe week     40.0% of the Vibe week's limit"
echo '{}' >"$tmp/vibe.json"; window
check "an unexpected Vibe reply gives no figure" 1 "vibe usage unavailable"
unset PI_DELEGATE_GO_USAGE PI_DELEGATE_VIBE_USAGE; window
check "no saved key fails" 1 "account usage unavailable"
if grep -qE '^this month|pace budget' <<<"$out"; then echo "FAIL a failure must not print a pace"; fail=1; else echo "ok   a failure prints no pace for run.sh to read"; fi
exit $fail
