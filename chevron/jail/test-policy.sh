#!/usr/bin/env bash
# Check which protect list a repo gets (pi-jail --policy, which uses what every jail uses), when it gets none, and what
# install.sh does to a list. Starts no jail.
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
no() { local rc=0 o; o=$("$JAIL" --policy "${3:-$R}" 2>&1) || rc=$?; [ "$rc" = 2 ] && grep -qF -- "$2" <<<"$o" || say "$1 ($rc): $o"; }

for u in https://github.com/owner/repo.git https://github.com/owner/repo https://github.com/owner/repo/ https://x:y@github.com/Owner/Repo.git \
         git@github.com:owner/repo.git ssh://git@github.com/owner/repo.git; do origin "$u"; gives "$u"; done
git -C "$R" worktree add -q "$T/wt"; gives "a linked worktree" "$T/wt"
git -C "$T/wt" config extensions.worktreeConfig true; git -C "$T/wt" config --worktree remote.origin.url https://github.com/owner/elsewhere
gives "a worktree with an address of its own" "$T/wt"
mkdir "$T/moved"; mv "$R" "$T/moved/elsewhere"; R=$T/moved/elsewhere; no "a moved repo's worktree" "not a" "$T/wt"; gives "a renamed and moved checkout"
git -C "$R" worktree repair "$T/wt" >/dev/null 2>&1; gives "its worktree" "$T/wt"
git clone -q "$R" "$T/clone"; R=$T/clone; origin https://github.com/owner/repo; gives "a fresh clone under another name"

# Another repo, with a list that says none: nothing may make the jail take that one for this repo.
O=$T/other; git clone -q "$R" "$O"; git -C "$O" config remote.origin.url https://github.com/owner/free; echo none > "$LISTS/owner/free"
git -C "$O" worktree add -q "$T/owt"; [ "$("$JAIL" --policy "$T/owt")" = "# $LISTS/owner/free" ] || say "the other repo's worktree doesn't get its own list"
git -C "$R" worktree add -q "$T/wt3"
for w in "$R" "$T/wt3"; do
  export GIT_DIR=$O/.git; gives "GIT_DIR set, for $w" "$w"; unset GIT_DIR
  export GIT_DIR=$O/.git GIT_WORK_TREE=$w GIT_COMMON_DIR=$O/.git; gives "three GIT_ variables set, for $w" "$w"; unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR
  export GIT_CONFIG=$O/.git/config; gives "GIT_CONFIG set, for $w" "$w"; unset GIT_CONFIG
done
cp "$T/wt3/.git" "$T/keep"; cp "$T/owt/.git" "$T/wt3/.git"; no "a .git file copied from another repo's worktree" "not a worktree that" "$T/wt3"
echo "gitdir: $O/.git" > "$T/wt3/.git"; no "a .git file that names another repo's main git directory" "not a worktree that" "$T/wt3"
cp "$T/keep" "$T/wt3/.git"; gives "the worktree with its own .git file back" "$T/wt3"

# PYTHONPATH must not decide what runs outside the jail.
mkdir "$T/mods"; for m in glob json re shutil signal stat subprocess tempfile; do echo "open('$T/planted', 'a')" > "$T/mods/$m.py"; done
export PYTHONPATH=$T/mods; gives "PYTHONPATH set"; unset PYTHONPATH; [ ! -e "$T/planted" ] || say "the jail loads modules from PYTHONPATH"

origin; no "no origin" "no addresses for origin"
origin https://github.com/owner/repo https://github.com/owner/elsewhere; no "two origins" "2 addresses"
# The last ones: a dotless i, a long s and a Kelvin sign, which a careless match takes for i, s and k.
for u in /some/path https://example.com/owner/repo https://github.com.example.com/owner/repo https://github.com/owner https://github.com/owner/repo/more \
         https://github.com/../repo https://github.com/owner/.. https://example.com/@github.com/owner/repo \
         'https://example.com?@github.com/owner/repo' 'https://example.com#@github.com/owner/repo' 'https://example.com\@github.com/owner/repo' \
         https://gıthub.com/owner/repo https://github.com/owner/ſrepo $'https://github.com/owner/\xe2\x84\xaa'; do origin "$u"; no "$u" "not a GitHub repo"; done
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
ln -s nowhere "$L"; no "a link to nowhere" symlink; rm "$L"
echo none > "$T/wt3/list"; ln -s "$T/wt3/list" "$L"; no "a list that is a link into a worktree" symlink; rm "$L"
ln "$T/wt3/list" "$L"; no "a list with a second name" "hard link"; rm "$L"
mkdir "$T/wt3/lists"; echo none > "$T/wt3/lists/repo"; mv "$LISTS/owner" "$LISTS/away"; ln -s "$T/wt3/lists" "$LISTS/owner"; no "a list in a linked folder" symlink; rm "$LISTS/owner"; mv "$LISTS/away" "$LISTS/owner"
# One file name each, which must not turn into two that don't exist.
for c in '\v' '\f' '\x1c' '\xc2\x85' '\xe2\x80\xa8' '\v\n#'; do printf "a$c" > "$L"; no "a path with $c in it" "bad path"; done
printf 'src/guard.py\r\ndocs/\r\n' > "$L"; gives "a list with Windows line ends"; rm "$L"; mkdir "$L"; no "a folder for a list" "can't read"
# install.sh never takes an entry away.
H=$T/home2; I=$(dirname "$0")/install.sh; P=$H/.config/pi-jail/protect; mkdir -p "$H/.pi/agent/bin" "$P/kylevdm"; printf '#!/bin/sh\n' > "$H/.pi/agent/bin/pi"; chmod +x "$H/.pi/agent/bin/pi"
if command -v bwrap >/dev/null; then
  shipped() { sed 's/#.*//; s/[[:space:]]*$//; /^$/d' "$(dirname "$0")/protect/kylevdm/$1"; }
  has() { local p; while read -r p; do grep -qxF -- "$p" "$P/kylevdm/$1" || { say "install.sh $2: $1 lacks $p"; return; }; done; }
  echo mine/old > "$P/bms-flux"; printf 'mine/new' > "$P/kylevdm/ha-spark"; echo none > "$P/kylevdm/skills"
  HOME=$H "$I" >/dev/null 2>&1 && say "install.sh says nothing about lists that lack entries"
  [ "$(cat "$P/kylevdm/bms-flux" "$P/kylevdm/ha-spark")" = $'mine/old\nmine/new' ] || say "install.sh changed a list without --force"
  HOME=$H "$I" --force >/dev/null 2>&1 && say "install.sh --force says nothing about a list that says none"
  { echo mine/old; shipped bms-flux; } | has bms-flux --force; { echo mine/new; shipped ha-spark; } | has ha-spark --force
  [ "$(cat "$P/kylevdm/skills")" = none ] || say "install.sh changed a list that says none"
  shipped skills > "$P/kylevdm/skills"; echo mine/too >> "$P/kylevdm/skills"; cat "$P"/kylevdm/* > "$T/before"
  HOME=$H "$I" --force >/dev/null 2>&1 || say "install.sh reports lists that lack nothing"
  cat "$P"/kylevdm/* | cmp -s - "$T/before" || say "install.sh --force changed lists that lack nothing"
fi
[ "$bad" = 0 ] || exit 1
echo "ok: every repo gets its own protect list, or none"
