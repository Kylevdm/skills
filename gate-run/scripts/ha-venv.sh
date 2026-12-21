#!/usr/bin/env bash
# Builds the HA test venv from a CI workflow's integration job, if missing or its pins changed.
# ha-venv.sh <ci.yml> <venv-dir> [--print]
# Reads `python-version` and the `pip install` line from the job named `integration`. --print only
# shows what it read. Pins are passed to pip as separate arguments, never through a shell.
set -euo pipefail
CI=$1; VENV=$2; MODE=${3:-}
job=$(awk '/^  integration:/{f=1;next} f && /^  [A-Za-z0-9_-]+:/{exit} f' "$CI")
py=$(printf '%s\n' "$job" | sed -nE 's/^ *python-version: *"?([0-9]+\.[0-9]+)"?.*/\1/p' | head -n 1)
line=$(printf '%s\n' "$job" | sed -nE 's/^ *run: *pip install (.*)$/\1/p' | head -n 1)
[ -n "$py" ] || { echo "no python-version in the integration job of $CI" >&2; exit 2; }
[ -n "$line" ] || { echo "no 'run: pip install' line in the integration job of $CI" >&2; exit 2; }
read -r -a pins <<<"$line"
for p in "${pins[@]}"; do
  [[ $p =~ ^[A-Za-z0-9_.-]+==[A-Za-z0-9_.+!-]+$ ]] || { echo "not an exact pin: $p" >&2; exit 2; }
done
want="python$py ${pins[*]}"
if [ "$MODE" = --print ]; then echo "$want"; exit 0; fi
if [ -x "$VENV/bin/pytest" ] && [ "$(cat "$VENV/.ha-venv-pins" 2>/dev/null)" = "$want" ]; then
  echo "$VENV up to date"; exit 0
fi
command -v "python$py" >/dev/null || { echo "python$py is not installed" >&2; exit 2; }
rm -rf "$VENV.new"
"python$py" -m venv "$VENV.new"
"$VENV.new/bin/pip" install -q "${pins[@]}"
echo "$want" >"$VENV.new/.ha-venv-pins"
rm -rf "$VENV"; mv "$VENV.new" "$VENV"
echo "$VENV built: $want"
