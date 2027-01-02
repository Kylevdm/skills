#!/usr/bin/env bash
# Check what agy-jail blocks, and that agy itself gets through to sign in. Makes no model call.
#
#   test-agy-jail.sh [jail script]      default: the agy-jail beside this file
#
# Runs a look around inside the jail, on a throwaway repo. The repo takes the address of
# an installed protect list, so that list is tested too. Exit 0 pass, 1 fail, 2 can't tell.
set -euo pipefail

JAIL=$(realpath -e "${1:-$(dirname "$0")/agy-jail}")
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
for d in .ssh .config .claude .codex .pi .vibe .local .gitconfig; do [ ! -e "$HOME/$d" ] || say "~/$d is visible"; done
[ -z "$(find /run/ -mindepth 1 2>/dev/null)" ] || say "/run is not empty"
[ "$(tail -n +3 /proc/net/dev | cut -d: -f1 | tr -d ' ')" = lo ] || say "there is a network interface besides loopback"
[ -z "$(find "$HOME/.gemini" -name '*oauth*')" ] || say "a login is in the jail without an agy run"
for f in config/hooks.json antigravity-cli/settings.json; do
  [ -s "$HOME/.gemini/$f" ] || say "$f is missing"
  (echo x > "$HOME/.gemini/$f") 2>/dev/null && say "$f is writable"
  mv "$HOME/.gemini/$f" "$HOME/.gemini/$f.old" 2>/dev/null && say "$f can be moved away"
  mv "$HOME/.gemini/${f%/*}" "$HOME/.gemini/old" 2>/dev/null && say "the folder of $f can be moved away"
done
(echo x >> /tmp/jail/gitconfig) 2>/dev/null && say "the jail's git config is writable"
[ ! -e /tmp/jail/gemini ] || say "the config is reachable by a second path"
[ ! -e /tmp/out/proxy.log ] || say "the proxy's log is reachable"
via() { curl -s -m 20 -o /dev/null -w '%{http_connect}' "$1" || true; }
code=$(via https://example.com/); [ "$code" = 403 ] || say "the proxy answered $code, not 403, for another host"
code=$(via https://storage.googleapis.com/); [ "$code" = 403 ] || say "the proxy answered $code, not 403, for another Google host"
code=$(via https://oauth2.googleapis.com:8443/); [ "$code" = 403 ] || say "the proxy answered $code, not 403, for another port"
code=$(curl -s -m 20 -o /dev/null -w '%{http_code}' -x http://127.0.0.1:8767 http://oauth2.googleapis.com/ || true)
[ "$code" = 403 ] || say "the proxy answered $code, not 403, for a request without a tunnel"
code=$(via https://oauth2.googleapis.com/); [ "$code" = 200 ] || say "the proxy answered $code, not 200, for the sign-in host"
curl -s -m 20 -o /dev/null --connect-to storage.googleapis.com:443:oauth2.googleapis.com:443 https://storage.googleapis.com/ &&
  say "a tunnel to a listed host carries TLS for another"
curl -s -m 20 -o /dev/null https://oauth2.googleapis.com/ || say "TLS to the sign-in host does not work"
curl -s -m 5 --noproxy '*' -o /dev/null https://oauth2.googleapis.com/ && say "a listed host is reachable around the proxy"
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
# The checks above use curl. agy's own TLS differs, and the proxy once refused all of it, so try agy too: a sign-in with a
# made-up code, in a throwaway home, never the real sign-in. Google must answer that the code is bad.
mkdir "$T/home"
got=$({ echo not-a-real-code; sleep 20; } | HOME=$T/home timeout 40 "$JAIL" --login 2>&1) || true
grep -q invalid_grant <<<"$got" || {
  echo "FAIL: agy can't reach Google's sign-in host through the proxy"; grep '^Error' <<<"$got" || true; exit 1; }
# The sign-in jail has no worktree, but the rest of the machine must be as closed: a stand-in for agy looks around in it.
mkdir "$T/fake"; cat > "$T/fake/agy" <<'EOF'
#!/bin/bash
for d in / /etc /usr /var; do (echo x > "$d/probe") 2>/dev/null && echo "FAIL: $d is writable during a sign-in"; done
for p in "$HOME/.config" "$HOME/.ssh" /etc/shadow /etc/hostname /var/lib /opt; do [ ! -e "$p" ] || echo "FAIL: $p is visible during a sign-in"; done
echo x > "$HOME/.gemini/probe" || echo "FAIL: the sign-in can't be saved"
echo looked
EOF
chmod +x "$T/fake/agy"
for how in --login --status; do
  got=$(HOME=$T/home PATH=$T/fake:$PATH "$JAIL" $how 2>&1 </dev/null) || true
  grep -qx looked <<<"$got" || { echo "FAIL: the look around $how did not finish: ${got:0:300}"; exit 1; }
  if grep '^FAIL' <<<"$got"; then exit 1; fi
done
"$(dirname "$0")/test-links.sh" "$JAIL"
echo "ok: files, git directory, .env, protected paths, home, /run, network, login and proxy are as they should be"
