#!/usr/bin/env bash
# test-new-brief.sh: new-brief.sh writes a filled table, and refuses an unproven rule.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT; fail=0
git init -q -b feat "$tmp/wt"
git -C "$tmp/wt" -c user.name=t -c user.email=t@t commit -q --allow-empty -m one
run() { # run <name> <wanted rc> <rules text>
    rm -f "$tmp/brief.md"; printf "$3" >"$tmp/rules.tsv"; rc=0
    "$here/new-brief.sh" "$tmp/wt" "$tmp/rules.tsv" "$tmp/brief.md" >"$tmp/out" 2>&1 || rc=$?
    wrote=no; [ ! -e "$tmp/brief.md" ] || wrote=yes
    want=no; [ "$2" != 0 ] || want=yes
    if [ "$rc" = "$2" ] && [ "$wrote" = "$want" ]; then echo "ok   $1"; else echo "FAIL $1 (rc $rc, wrote $wrote)"; cat "$tmp/out"; fail=1; fi
}
has() { if grep -qF -- "$2" "$tmp/brief.md"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
run "proven rules" 0 'No write\tdropped the gate\ttest_gate\nRead back\tskipped a|b\ttest_read\n'
has "first row" '  | 1 | No write | dropped the gate | test_gate |'
has "second row, pipe escaped" '  | 2 | Read back | skipped a\|b | test_read |'
has "SHA" "$(git -C "$tmp/wt" rev-parse HEAD)"
has "the rest of the template" '- Report to:'
if grep -qF 'authority is unknown' "$tmp/brief.md"; then echo "FAIL example row kept"; fail=1; fi
run "a rule without a test" 1 'No write\tdropped the gate\ttest_gate\nRead back\tskipped it\t\n'
run "a missing column" 1 'No write\tdropped the gate\n'
run "a placeholder" 1 'No write\tdropped the gate\tTODO\n'
run "no rules" 1 '\n'
touch "$tmp/wt/new"
run "uncommitted changes" 1 'No write\tdropped the gate\ttest_gate\n'
exit $fail
