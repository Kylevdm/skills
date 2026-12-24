#!/usr/bin/env bash
# new-brief.sh: start a fresh-review brief, and refuse while a rule has no test seen failing.
#
#   new-brief.sh <worktree> <rules.tsv> <brief.md>
#
# rules.tsv has one line per safety property, tab-separated:
#   property <TAB> how it was broken <TAB> test that failed
# It fills the worktree, branch, SHA and rule table of assets/brief.md; fill in the rest by hand.
set -euo pipefail
[ $# -eq 3 ] || { echo "usage: new-brief.sh <worktree> <rules.tsv> <brief.md>" >&2; exit 2; }
here=$(cd "$(dirname "$0")" && pwd)
[ -z "$(git -C "$1" status --porcelain)" ] || { echo "new-brief.sh: $1 has uncommitted changes" >&2; exit 1; }
[ ! -e "$3" ] || { echo "new-brief.sh: $3 exists already" >&2; exit 1; }
python3 -I - "$here/../assets/brief.md" "$2" "$3" "$(git -C "$1" rev-parse --show-toplevel)" \
    "$(git -C "$1" branch --show-current)" "$(git -C "$1" rev-parse HEAD)" <<'PY'
import pathlib, re, sys

template, rules, out, worktree, branch, sha = sys.argv[1:]
rows, bad = [], []
for n, line in enumerate(pathlib.Path(rules).read_text().splitlines(), 1):
    if not line.strip():
        continue
    cells = [cell.strip() for cell in line.split("\t")]
    if len(cells) != 3 or any(not re.search(r"\w", c) or re.fullmatch(r"<.*>|(?i:todo|tbd|none|n/a)", c)
                              for c in cells):
        bad.append(f"  line {n}: {line}")
    else:
        rows.append("  | " + " | ".join([str(len(rows) + 1), *(c.replace("|", "\\|") for c in cells)]) + " |")
if bad:
    sys.exit("new-brief.sh: every rule needs a property, how it was broken and the test that failed:\n"
             + "\n".join(bad))
if not rows:
    sys.exit(f"new-brief.sh: {rules} has no rules")
text = pathlib.Path(template).read_text()
head, rule, tail = text.partition("  |---|---|---|---|\n")
tail = re.sub(r"\A(?:  \|.*\n)+", "", tail)
for old, new in (("<absolute path>", worktree), ("<branch>", branch or "detached"), ("<sha>", sha)):
    if head.count(old) != 1:
        sys.exit(f"new-brief.sh: the template no longer has one {old}")
    head = head.replace(old, new)
pathlib.Path(out).write_text(head + rule + "\n".join(rows) + "\n" + tail)
PY
echo "wrote $3; fill in its remaining <placeholders>"
