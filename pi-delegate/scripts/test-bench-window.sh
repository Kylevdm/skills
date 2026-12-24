#!/usr/bin/env bash
# test-bench-window.sh: bench.sh --window paces by the billing cycle and doubles DeepSeek's peak-hour runs.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
export PI_DELEGATE_RUNS=$tmp/runs.jsonl; unset PI_DELEGATE_GO_RENEWS PI_DELEGATE_NOW
row() { printf '{"id":"t@%s","started":"%s","provider":"%s","model":"%s","wall_s":%s,"allowance":%s}\n' "$1" "$1" "$2" "$3" "$4" "$5" >>"$PI_DELEGATE_RUNS"; }
fail=0
check() { # check <name> <now> <renews> <line label> <expected text>
    out=$(PI_DELEGATE_NOW=$2 PI_DELEGATE_GO_RENEWS=$3 bash "$here/bench.sh" --window 2>&1 || true)
    if grep "^$4" <<<"$out" | grep -qF -- "$5"; then echo "ok   $1"; else echo "FAIL $1: wanted '$5' in:"; echo "$out"; fail=1; fi
}
row 2026-12-02T12:00:00Z opencode-go glm-5.3 60 0.10              # before a cycle that starts on the 3rd
row 2026-12-10T12:00:00Z opencode-go deepseek-v4.1-flash 60 0.01  # Thursday, normal price
row 2026-12-10T07:00:00Z opencode-go deepseek-v4.1-flash 60 0.01  # Thursday peak: counts 0.02
row 2026-12-10T05:50:00Z opencode-go deepseek-v4.1-flash 1200 0.01 # runs into the peak: 0.02
row 2026-12-12T07:00:00Z opencode-go deepseek-v4.1-flash 60 0.01  # Saturday: normal
row 2026-12-10T07:00:00Z opencode-go glm-5.3 60 0.01              # not DeepSeek
row 2026-12-10T07:00:00Z openai gpt 60 null                       # not Go
N=2026-12-18T12:00:00Z
check "cycle from the 3rd leaves out 2 December" $N 3 "this month" "  7.0% of"
check "pace is half way through a 31-day cycle" $N 3 "this month" "to now 50.0%"
check "no renewal day means the 1st" $N "" "this month" " 17.0% of"
check "before the renewal day the cycle began last month" 2027-01-02T00:00:00Z 3 "this month" "cycle from 03 Dec"
check "a new cycle starts at zero" 2027-01-03T01:00:00Z 3 "this month" "  0.0% of"
check "day 31 falls on a short month's last day" 2027-03-01T00:00:00Z 31 "this month" "cycle from 28 Feb"
check "7 days counts the surcharge too" 2026-12-14T12:00:00Z 3 "last 7 days" "  7.0% of"
check "a bad renewal day is refused" $N 32 "bench.sh" "must be 1 to 31"
echo 3 >"$tmp/go-renews"
check "the go-renews file is read" $N "" "this month" "  7.0% of"
exit $fail
