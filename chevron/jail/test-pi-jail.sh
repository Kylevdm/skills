#!/usr/bin/env bash
# Check that pi-jail hides the host's sockets in /run and keeps protected paths in place. Starts no pi run.
#
#   test-pi-jail.sh [jail script]      default: the pi-jail beside this file
#
# A stand-in bwrap keeps every argument the jail passes and swaps only the final
# command (pi) for a read-only look around. Exit 0 pass, 1 fail, 2 can't tell.
set -euo pipefail

JAIL=$(realpath -e "${1:-$(dirname "$0")/pi-jail}")
BWRAP=$(command -v bwrap) || { echo "can't tell: bwrap is not installed" >&2; exit 2; }
host=$(find /run -type s 2>/dev/null | head -1 || true)
[ -n "$host" ] || { echo "can't tell: this host has no visible sockets in /run" >&2; exit 2; }

T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
# The repo takes the name of an installed protect list, preferring one with a path inside a folder.
name=repo prot=
for f in "$HOME"/.config/pi-jail/protect/*; do
  [ -f "$f" ] || continue
  p=$(sed 's/#.*//; s/[[:space:]]*$//; /^$/d' "$f" | grep -v '/$' | awk '/\// {print; f = 1; exit} !n {n = $0} END {if (!f && n) print n}' || true)
  [ -z "$p" ] || { name=$(basename "$f"); prot=$p; }
  case $p in */*) break ;; esac
done
R=$T/$name
git init -q "$R"
if [ -n "$prot" ]; then mkdir -p "$(dirname "$R/$prot")"; echo guard > "$R/$prot"; git -C "$R" add -A; fi
git -C "$R" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false \
  commit -q --allow-empty -m init
git -C "$R" worktree add -q "$T/wt"

mkdir "$T/bin"
cat > "$T/bin/bwrap" <<EOF
#!/usr/bin/env bash
exec "$BWRAP" "\${@:1:\$#-1}" /bin/bash -c '
  echo started
  p="$prot"
  if [ -n "\$p" ]; then
    (echo x > "\$p") 2>/dev/null && echo "protect a protected path is writable"
    case \$p in */*) mv "\${p%%/*}" moved 2>/dev/null && echo "protect the folder above a protected path can be moved away" ;; esac
  fi
  find /run/ -type s 2>/dev/null | sed "s/^/socket /"
  find /run/ ! -type d ! -type s 2>/dev/null | sed "s/^/file /"
  [ ! -L /etc/resolv.conf ] || [ -r /etc/resolv.conf ] || echo no-resolver'
EOF
chmod +x "$T/bin/bwrap"

out=$(PATH="$T/bin:$PATH" bash "$JAIL" "$T/wt" </dev/null) ||
  { echo "can't tell: the jail did not start" >&2; exit 2; }
[ "${out%%$'\n'*}" = started ] || { echo "can't tell: the check did not run" >&2; exit 2; }

resolver=$(readlink -f /etc/resolv.conf || true)
fail=0 files=0
while read -r kind path; do
  case "$kind" in
    protect) echo "FAIL: $path"; fail=1 ;;
    socket) echo "FAIL: host socket visible in the jail: $path"; fail=1 ;;
    file) [ "$path" = "$resolver" ] || files=$((files + 1)) ;;
    no-resolver) echo "FAIL: the DNS resolver file is missing in the jail"; fail=1 ;;
  esac
done <<<"$out"
[ "$files" = 0 ] || { echo "FAIL: $files other host files in /run are visible in the jail"; fail=1; }
[ -n "$prot" ] || echo "note: no protect list installed, so protected paths were not tested"
[ "$fail" = 1 ] || echo "ok: /run in the jail holds nothing but the DNS resolver file, and protected paths stay in place"
exit "$fail"
