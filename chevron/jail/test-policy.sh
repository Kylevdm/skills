#!/usr/bin/env bash
# Check which protect list a repo gets (pi-jail --policy, which uses what every jail uses), and when it gets none. Starts no jail.
#
#   test-policy.sh [pi-jail script]      default: the pi-jail beside this file
set -euo pipefail
JAIL=$(realpath -e "${1:-$(dirname "$0")/pi-jail}")
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export HOME=$T/home; LISTS=$HOME/.config/pi-jail/protect; R=$T/repo; bad=0
mkdir -p "$LISTS/owner"; printf '# why\nsrc/guard.py  # a comment\n\ndocs/\n' > "$LISTS/owner/repo"
echo wrong > "$LISTS/repo"; echo other > "$LISTS/owner/elsewhere"
git init -q "$R"; git -C "$R" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m x
origin() { git -C "$R" config --unset-all remote.origin.url || true; for u; do git -C "$R" config --add remote.origin.url "$u"; done; }
say() { echo "FAIL: $1"; bad=1; }
gives() { local o; o=$("$JAIL" --policy "${2:-$R}" 2>&1) && [ "$o" = "# $LISTS/owner/repo"$'\nsrc/guard.py\ndocs/' ] || say "$1: $o"; }
no() { local rc=0 o; o=$("$JAIL" --policy "$R" 2>&1) || rc=$?; [ "$rc" = 2 ] && grep -qF -- "$2" <<<"$o" || say "$1 ($rc): $o"; }

for u in https://github.com/owner/repo.git https://github.com/owner/repo https://github.com/owner/repo/ https://x:y@github.com/Owner/Repo.git \
         git@github.com:owner/repo.git ssh://git@github.com/owner/repo.git; do origin "$u"; gives "$u"; done
git -C "$R" worktree add -q "$T/wt"; gives "a linked worktree" "$T/wt"
git -C "$T/wt" config extensions.worktreeConfig true; git -C "$T/wt" config --worktree remote.origin.url https://github.com/owner/elsewhere
gives "a worktree with an address of its own" "$T/wt"
mkdir "$T/moved"; mv "$R" "$T/moved/elsewhere"; R=$T/moved/elsewhere; gives "a renamed and moved checkout"
git -C "$R" worktree repair "$T/wt" >/dev/null 2>&1; gives "its worktree" "$T/wt"
git clone -q "$R" "$T/clone"; R=$T/clone; origin https://github.com/owner/repo; gives "a fresh clone under another name"

origin; no "no origin" "no addresses for origin"
origin https://github.com/owner/repo https://github.com/owner/elsewhere; no "two origins" "2 addresses"
for u in /some/path https://example.com/owner/repo https://github.com.example.com/owner/repo https://github.com/owner https://github.com/owner/repo/more \
         https://github.com/../repo https://github.com/owner/.. https://example.com/@github.com/owner/repo; do origin "$u"; no "$u" "not a GitHub repo"; done
origin https://github.com/someone/repo; no "a fork without its own list" "no protect list"
origin https://github.com/owner/repo
printf '[include]\n\tpath = %s\n' "$T/inc" >> "$R/.git/config"; printf '[remote "origin"]\n\turl = https://github.com/owner/elsewhere\n' > "$T/inc"; gives "an included config file"
L=$LISTS/owner/repo
: > "$L"; no "an empty list" "is empty"
echo '# nothing' > "$L"; no "only comments" "is empty"
printf 'none\nsrc/\n' > "$L"; no "none and a path" "also lists paths"
for p in /etc ../x a/../b a//b .; do echo "$p" > "$L"; no "the path $p" "bad path"; done
echo 'none  # nothing here needs it' > "$L"; [ "$("$JAIL" --policy "$R")" = "# $L" ] || say "a list that says none was not accepted"
rm "$L"; no "a missing list" "no protect list"
ln -s nowhere "$L"; no "a link to nowhere" "can't read"; rm "$L"; mkdir "$L"; no "a folder for a list" "can't read"
[ "$bad" = 0 ] || exit 1
echo "ok: every repo gets its own protect list, or none"
