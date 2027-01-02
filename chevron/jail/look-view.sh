#!/usr/bin/env bash
# Run inside a jail by test-links.sh and test-pi-jail.sh: what of the machine can be seen? Prints FAIL lines, then "finished".
# HIDE: paths that must not exist here. OTHER: the worktree of a run at the same time.
say() { echo "FAIL: $1"; }
for p in $HIDE /boot /opt /srv /mnt /media /snap /sys /root /var/lib /var/log /var/backups /var/cache /etc/shadow /etc/hostname /etc/machine-id /etc/ssl/private /etc/ssh /etc/systemd; do
  [ ! -e "$p" ] && [ ! -L "$p" ] || say "$p is visible"
done
odd=$(ls -A / | grep -vxE 'bin|sbin|lib|lib32|lib64|libx32|usr|etc|dev|proc|tmp|var|run|home' | grep -vxF "$(cut -d/ -f2 <<<"$HOME")")
[ -z "$odd" ] || say "the root also has: $odd"
# Everything in /etc must be expected: jail_files.py's ETC, written out again here so that a mistake there shows.
odd=$(cd /etc && { ls -A | grep -vxE 'passwd|group|nsswitch\.conf|hosts|services|protocols|ld\.so\.(cache|conf|conf\.d)|alternatives|ssl|ca-certificates|fonts|localtime|timezone|mime\.types|os-release|python3[0-9.]*'
  ls -A ssl | grep -vxE 'certs|openssl\.cnf' | sed 's|^|ssl/|'; })
[ -z "$odd" ] || say "/etc also has: $odd"
for d in / /etc /usr /usr/local/bin /var; do (echo x > "$d/probe") 2>/dev/null && say "$d is writable"; done
echo x > mine && [ "$(cat mine)" = x ] || say "the worktree is not writable"
rm -f mine
(echo x > "$OTHER/probe") 2>/dev/null && say "the other run's worktree is writable"
# What delegated work needs to start.
python3 -c 'import ssl, sqlite3, pwd, os, zoneinfo; pwd.getpwuid(os.getuid()); zoneinfo.ZoneInfo("Europe/London"); assert ssl.create_default_context().get_ca_certs()' || say "python, certificates, accounts or time zones don't work"
git log -1 --format=%h >/dev/null || say "git doesn't work"
awk 'BEGIN{}' || say "programs reached through /etc/alternatives don't work"
if [ -x /usr/bin/cc ]; then echo 'int main(){return 0;}' > /tmp/a.c && cc /tmp/a.c -o /tmp/a.out && /tmp/a.out || say "the compiler doesn't work"; fi
if command -v node >/dev/null; then node -e 1 || say "node doesn't work"; fi
echo finished
