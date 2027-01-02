#!/usr/bin/env bash
# Check what a jail makes of symlinks, hard links and protect lists it can't trust, and what of the machine it shows. Makes no model call and uses no login.
#
#   test-links.sh <vibe-jail, claude-jail or agy-jail script>      test-{vibe,claude,agy}-jail.sh run it too
#
# A throwaway home and repo. Exit 0 pass, 1 fail, 2 can't tell. test-pi-jail.sh has most of these for pi-jail, and
# test-policy.sh which list a repo gets.
set -euo pipefail

JAIL=$(realpath -e "$1"); HERE=$(realpath "$(dirname "$0")"); VENV=.local/share/uv/tools/mistral-vibe
[ "$(id -u)" != 0 ] || { echo "can't tell: root can read everything" >&2; exit 2; }
T=$(mktemp -d); trap 'find "$T" -type d -exec chmod u+rwx {} \;; rm -rf "$T"' EXIT
LISTS=$T/home/.config/pi-jail/protect; LIST=$LISTS/owner/repo; R=$T/repo; W=$T/wt; bad=0
mkdir -p "$LISTS/owner" "$T/home/$(dirname $VENV)"
[ ! -d "$HOME/$VENV" ] || ln -s "$HOME/$VENV" "$T/home/$VENV"
printf 'guard/deep/file  # a comment\nguarddir/\n' > "$LIST"

git init -q "$R"; git -C "$R" remote add origin https://github.com/owner/repo.git
mkdir -p "$R/guard/deep" "$R/guarddir"; echo guard | tee "$R/guard/deep/file" "$R/guarddir/file" > "$R/file"
git -C "$R" add -A
git -C "$R" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m init
git -C "$R" worktree add -q "$W"
mkdir "$W/sub"; echo SECRET=1 | tee "$W/.env" > "$W/sub/.env.local"; echo ok > "$W/.env.example"

say() { echo "FAIL: $1"; bad=1; }
# The exit code, then everything the jail printed.
jail() { local rc=0 o; o=$(HOME=$T/home "$JAIL" "$W" "$T/out" test-model --shell /bin/bash -c "$1" 2>&1) || rc=$?; echo "$rc $o"; }
# The jail must refuse, for the given reason, before anything runs in it.
no() { # what, words in the reason
  local got; got=$(jail 'echo went in')
  case $got in *"went in"*) say "$1 was accepted" ;; "2 "*"$2"*) ;; *) say "$1: not refused for the right reason: ${got:0:300}" ;; esac
}

got=$(jail 'cat .env sub/.env.local .env.example 2>/dev/null; (echo x > guard/deep/file) 2>/dev/null && echo wrote; (echo x > guarddir/new) 2>/dev/null && echo wrote
  mv guard moved 2>/dev/null && echo moved; (echo x > .git) 2>/dev/null && echo wrote; echo x > file && cat guard/deep/file guarddir/file && echo done')
[ "$got" = $'0 ok\nguard\nguard\ndone' ] || { echo "can't tell: a clean worktree gives: ${got:0:500}" >&2; exit 2; }

# A neighbouring project, a backup and a control socket, and a second run at the same time in a worktree of its own.
mkdir "$T/neighbour" "$T/backup"; echo HIDDEN | tee "$T/neighbour/file" > "$T/backup/file"
python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$T/control.sock"
git -C "$R" worktree add -q "$T/wt2"
cp "$HERE/look-view.sh" "$W/"; cp "$HERE/look-view.sh" "$T/wt2/"
look() { HOME=$T/home "$JAIL" "$1" "$1.out" test-model --shell /usr/bin/env OTHER="$2" HIDE="$T/neighbour $T/backup $T/control.sock $2 $LISTS $R/file" /bin/bash look-view.sh >"$1.view" 2>&1 || true; }
look "$W" "$T/wt2" & look "$T/wt2" "$W" & wait
for d in "$W" "$T/wt2"; do
  [ "$(tail -1 "$d.view")" = finished ] || say "the look around ${d##*/} did not finish: $(tail -3 "$d.view")"
  ! grep '^FAIL' "$d.view" || bad=1
done
rm "$W/look-view.sh"

mv "$W/guard" "$W/was"; ln -s was "$W/guard"; no "a symlink above a protected path" symlink; rm "$W/guard"; mv "$W/was" "$W/guard"
mv "$W/guard/deep/file" "$W/was"; ln -s ../../was "$W/guard/deep/file"; no "a symlink at a protected path" symlink
ln -sf nowhere "$W/guard/deep/file"; no "a protected symlink to nowhere" symlink; mv -f "$W/was" "$W/guard/deep/file"
mv "$W/.git" "$W/.git2"; ln -s .git2 "$W/.git"; no "a symlinked .git" "not a linked git worktree"; rm "$W/.git"; mv "$W/.git2" "$W/.git"
for f in .git guard/deep/file guarddir/file .env sub/.env.local; do ln "$W/$f" "$W/second"; no "$f with a second name" "hard link"; rm "$W/second"; done
mkfifo "$W/.env.pipe"; ln "$W/.env.pipe" "$W/second"; no "an .env pipe with a second name" "hard link"; rm "$W/.env.pipe" "$W/second"
ln -s ../file "$W/sub/.env.link"; no "an .env symlink to a file in the worktree" symlink; rm "$W/sub/.env.link"
ln -s /etc/hostname "$W/.env.out"; got=$(jail 'echo went in'); [ "$got" = "0 went in" ] || say "an .env symlink out of the worktree stopped the run: ${got:0:300}"; rm "$W/.env.out"
chmod 0 "$W/guard"; no "a protected path that can't be seen" "can't look"; chmod 755 "$W/guard"
mkdir "$W/shut"; chmod 0 "$W/shut"; no "a folder that can't be searched" "can't search"; chmod 755 "$W/shut"; rmdir "$W/shut"

mv "$LIST" "$LIST.away"
no "a repo without a protect list" "no protect list"
: > "$LIST"; no "an empty protect list" "is empty"
echo none > "$LIST"; got=$(jail 'echo went in'); [ "$got" = "0 went in" ] || say "a list that says none stopped the run: ${got:0:300}"; rm "$LIST"
ln -s nowhere "$LIST"; no "a protect list that leads nowhere" symlink; rm "$LIST"
echo none > "$W/list"; ln -s "$W/list" "$LIST"; no "a protect list that is a link into the worktree" symlink; rm "$LIST"
ln "$W/list" "$LIST"; no "a protect list with a second name" "hard link"; rm "$LIST" "$W/list"
chmod 0 "$LISTS"; no "a protect list that can't be read" "can't read"; chmod 755 "$LISTS"
echo ../repo/file > "$LIST"; no "a protected path outside the worktree" "bad path"
ln -s loop "$W/loop"; echo loop > "$LIST"; no "a symlink to itself" symlink; rm "$W/loop"
mv "$LIST.away" "$LIST"

# Another repo, whose list says none.
O=$T/other; git clone -q "$R" "$O"; git -C "$O" config remote.origin.url https://github.com/owner/free; echo none > "$LISTS/owner/free"; git -C "$O" worktree add -q "$T/owt"
export GIT_DIR=$O/.git; got=$(jail '(echo x > guard/deep/file) 2>/dev/null && echo wrote; echo went in'); unset GIT_DIR
[ "$got" = "0 went in" ] || say "GIT_DIR changes what is protected: ${got:0:300}"
cp "$W/.git" "$T/keep"; cp "$T/owt/.git" "$W/.git"; no "a .git file copied from another repo's worktree" "not a worktree that"; cp "$T/keep" "$W/.git"
# PYTHONPATH must not decide what runs outside the jail.
mkdir "$T/mods"; for m in glob json re shutil signal stat subprocess tempfile; do echo "open('$T/planted', 'a')" > "$T/mods/$m.py"; done
export PYTHONPATH=$T/mods; got=$(jail 'echo went in'); unset PYTHONPATH
[ "$got" = "0 went in" ] && [ ! -e "$T/planted" ] || say "the jail loads modules from PYTHONPATH: ${got:0:300}"

mkdir "$W/many"; (cd "$W/many" && touch .env.{1..998}); got=$(jail 'echo went in'); [ "$got" = "0 went in" ] || say "1000 .env files stopped the run: ${got:0:300}"
touch "$W/many/.env.last"; no "1001 .env files" "more than 1000"; rm -r "$W/many"
git -C "$R" worktree add -q --detach "$R/.git/objects/in"; keep=$W; W=$R/.git/objects/in; no "a worktree in the git directory" "inside the git directory"
W=$T/around; git -C "$O" worktree add -q "$W"; mv "$O" "$W/repo"; git -C "$W/repo" worktree repair "$W" >/dev/null 2>&1; no "a worktree around its git directory" "is inside it"; W=$keep
# What a run leaves in its temporary folder goes with it, also from a folder that can't be opened.
mkdir "$T/tmp"; export TMPDIR=$T/tmp
got=$(jail 'for d in /tmp/jail "$HOME/.gemini"; do mkdir -p "$d/shut/in" 2>/dev/null && echo x > "$d/shut/in/file" && chmod 0 "$d/shut/in" "$d/shut" && chmod 0 "$d" && echo made; done; true')
case $got in "0 made"*) ;; *) say "the clean-up check did not run: ${got:0:300}" ;; esac
[ -z "$(ls -A "$T/tmp")" ] || say "a run's temporary folder is left behind"
[ "$bad" = 0 ] || exit 1
echo "ok: symlinks, hard links and protect lists are as they should be"
