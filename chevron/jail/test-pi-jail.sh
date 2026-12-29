#!/usr/bin/env bash
# Check that pi-jail hides the host's sockets in /run. Starts no pi run.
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
git init -q "$T/repo"
git -C "$T/repo" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false \
  commit -q --allow-empty -m init
git -C "$T/repo" worktree add -q "$T/wt"

mkdir "$T/bin"
cat > "$T/bin/bwrap" <<EOF
#!/usr/bin/env bash
exec "$BWRAP" "\${@:1:\$#-1}" /bin/bash -c '
  echo started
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
    socket) echo "FAIL: host socket visible in the jail: $path"; fail=1 ;;
    file) [ "$path" = "$resolver" ] || files=$((files + 1)) ;;
    no-resolver) echo "FAIL: the DNS resolver file is missing in the jail"; fail=1 ;;
  esac
done <<<"$out"
[ "$files" = 0 ] || { echo "FAIL: $files other host files in /run are visible in the jail"; fail=1; }
[ "$fail" = 1 ] || echo "ok: /run in the jail holds nothing but the DNS resolver file"
exit "$fail"
