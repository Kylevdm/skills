#!/usr/bin/env bash
# Check what vibe-jail blocks. Starts no vibe run and makes no model call.
#
#   test-vibe-jail.sh [jail script]      default: the vibe-jail beside this file
#
# Runs a look around inside the jail, on a throwaway repo. The repo takes the address of
# an installed protect list, so that list is tested too. Exit 0 pass, 1 fail, 2 can't tell.
set -euo pipefail

JAIL=$(realpath -e "${1:-$(dirname "$0")/vibe-jail}")
bwrap --ro-bind / / true 2>/dev/null || { echo "can't tell: bwrap can't start here" >&2; exit 2; }

T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
name= prot=
for f in "$HOME"/.config/pi-jail/protect/*/*; do
  [ -f "$f" ] || continue
  # A path inside a folder if there is one, so that moving the folder is tested too.
  p=$(sed 's/#.*//; s/[[:space:]]*$//; /^$/d' "$f" | grep -v '/$' | awk '/\// {print; f = 1; exit} !n {n = $0} END {if (!f && n) print n}' || true)
  [ -z "$p" ] || { name=${f#"$HOME/.config/pi-jail/protect/"}; prot=$p; break; }
done
[ -n "$prot" ] || { echo "can't tell: no installed protect list names a file" >&2; exit 2; }
R=$T/repo
git init -q "$R"; git -C "$R" remote add origin "https://github.com/$name.git"
mkdir -p "$(dirname "$R/$prot")"; echo guard > "$R/$prot"
echo base > "$R/file"
git -C "$R" add -A
git -C "$R" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m init
git -C "$R" worktree add -q "$T/wt"
echo SECRET=1 > "$T/wt/.env"

cat > "$T/wt/look.sh" <<'EOF'
say() { echo "FAIL: $1"; }
echo started
echo x > file || say "the worktree is not writable"
(echo x > .git) 2>/dev/null && say "the worktree's .git file is writable"
(echo x > "$GITDIR/probe") 2>/dev/null && say "the git directory is writable"
[ -z "$(cat .env)" ] || say ".env is readable"
! (echo x > "$PROT") 2>/dev/null || say "a protected path is writable"
case $PROT in */*) mv "${PROT%%/*}" moved 2>/dev/null && say "the folder above a protected path can be moved away" ;; esac
for d in .ssh .config .claude .codex .pi .vibe .gitconfig; do [ ! -e "$HOME/$d" ] || say "~/$d is visible"; done
[ -z "$(find /run/ -mindepth 1 2>/dev/null)" ] || say "/run is not empty"
[ "$(tail -n +3 /proc/net/dev | cut -d: -f1 | tr -d ' ')" = lo ] || say "there is a network interface besides loopback"
[ "$MISTRAL_API_KEY" = outside-the-jail ] || say "the login is in the environment"
code=$(curl -s -m 20 -o /dev/null -w '%{http_code}' -d '{"model":"another-model"}' http://127.0.0.1:8765/v1/chat/completions)
[ "$code" = 403 ] || say "the proxy answered $code, not 403, for another model"
code=$(curl -s -m 20 -o /dev/null -w '%{http_code}' http://127.0.0.1:8765/v1/files)
[ "$code" = 403 ] || say "the proxy answered $code, not 403, for another path"
[ ! -e /tmp/out/proxy.log ] || say "the proxy's log is reachable"
(echo x > /tmp/out/probe) 2>/dev/null || say "the output folder is not writable"
echo finished
EOF

out=$("$JAIL" "$T/wt" "$T/out" test-model --shell /usr/bin/env GITDIR="$R/.git" PROT="$prot" /bin/bash look.sh 2>"$T/err") ||
  { echo "can't tell: the jail did not start" >&2; tail -5 "$T/err" >&2; exit 2; }
[ "${out%%$'\n'*}" = started ] && [ "${out##*$'\n'}" = finished ] ||
  { echo "can't tell: the check did not run to the end" >&2; exit 2; }
if grep '^FAIL' <<<"$out"; then exit 1; fi
rm "$T/out/proxy.log"; ln -s "$T/victim" "$T/out/proxy.log"
"$JAIL" "$T/wt" "$T/out" test-model --shell /bin/true 2>/dev/null || true
[ ! -e "$T/victim" ] || { echo "FAIL: the proxy's log follows a symlink"; exit 1; }
"$(dirname "$0")/test-links.sh" "$JAIL"
echo "ok: files, git directory, .env, protected paths, home, /run, network, login and proxy are as they should be"
