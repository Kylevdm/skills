#!/usr/bin/env bash
# Install pi-jail, vibe-jail, claude-jail, agy-jail, their shared jail_files.py, vibe-budget, the pi guard extensions and the protect lists from this directory.
#
#   chevron/jail/install.sh [--force]
#
# Copies (never symlinks: the jail mounts a tmpfs over /home, so links into this
# repo would dangle inside it). An existing file that differs is left alone and
# reported unless --force is given. A protect list is this machine's own: --force only
# adds the entries it lacks. Never touches pi's auth, settings or models.
set -euo pipefail

SRC=$(cd "$(dirname "$0")" && pwd)
FORCE=0; [ "${1:-}" = "--force" ] && FORCE=1

command -v bwrap >/dev/null || { echo "install: bubblewrap missing (apt install bubblewrap)" >&2; exit 1; }
[ -x "$HOME/.pi/agent/bin/pi" ] || { echo "install: pi not found at ~/.pi/agent/bin/pi" >&2; exit 1; }

[ -x "$HOME/.local/share/uv/tools/mistral-vibe/bin/vibe" ] || echo "note: Mistral Vibe not found (uv tool install mistral-vibe); vibe-jail needs it" >&2

drift=0
put() { # src dest mode
  mkdir -p "$(dirname "$2")"
  if [ -e "$2" ] && ! cmp -s "$1" "$2"; then
    if [ $FORCE -eq 0 ]; then echo "differs, kept: $2"; drift=1; return; fi
    echo "overwrote: $2"
  elif [ -e "$2" ]; then echo "up to date: $2"; return
  else echo "installed: $2"; fi
  install -m "$3" "$1" "$2"
}

entries() { sed 's/#.*//; s/^[[:space:]]*//; s/[[:space:]]*$//; /^$/d' "$1"; }
putlist() { # src dest
  if [ -L "$2" ]; then echo "a link, which the jails refuse; replace it with a file: $2"; drift=1; return; fi
  if [ ! -e "$2" ]; then put "$1" "$2" 644; return; fi
  local lacks; lacks=$(grep -vxFf <(entries "$2") <(entries "$1") || true)
  if [ -z "$lacks" ]; then echo "up to date: $2"
  elif [ $FORCE -eq 0 ] || entries "$2" | grep -qx none; then echo "kept: $2, which does not protect: ${lacks//$'\n'/, }"; drift=1
  else printf '\n# added by install.sh\n%s\n' "$lacks" >> "$2"; echo "added to $2: ${lacks//$'\n'/, }"; fi
}

for f in pi-jail vibe-jail claude-jail agy-jail vibe-budget; do put "$SRC/$f" "$HOME/.local/bin/$f" 755; done
put "$SRC/jail_files.py" "$HOME/.local/bin/jail_files.py" 644
for f in "$SRC"/extensions/*.ts; do put "$f" "$HOME/.pi/agent/extensions/$(basename "$f")" 644; done
LISTS=$HOME/.config/pi-jail/protect
for f in "$SRC"/protect/*/*; do
  name=${f#"$SRC/protect/"}
  # Lists used to be named after the repo's folder alone. This machine's copy can have entries of its own, so start from it.
  if [ ! -e "$LISTS/$name" ] && [ -f "$LISTS/${name#*/}" ]; then
    mkdir -p "$LISTS/${name%/*}"; cp "$LISTS/${name#*/}" "$LISTS/$name"; echo "copied: $LISTS/${name#*/} to $LISTS/$name"
  fi
  putlist "$f" "$LISTS/$name"
done
for f in "$LISTS"/*; do
  [ ! -f "$f" ] || echo "note: $f is no longer read; the list must be at $LISTS/<owner>/<repo>, in lower case (delete the old one once every jail is up to date)" >&2
done

[ $drift -eq 0 ] || echo "install: some files differ; diff them, then rerun with --force to take this repo's copy (protect lists only gain entries; one that says none is yours to change)" >&2
case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) echo "note: add ~/.local/bin to PATH" ;; esac
exit $drift
