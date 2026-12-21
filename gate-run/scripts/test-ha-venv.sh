#!/usr/bin/env bash
# Checks ha-venv.sh's parsing (--print only, no install): test-ha-venv.sh
set -euo pipefail
S=$(cd "$(dirname "$0")" && pwd)/ha-venv.sh
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
fail() { echo "FAIL: $1" >&2; exit 1; }
cat >"$D/ci.yml" <<'Y'
jobs:
  quality-gates:
    steps:
      - uses: actions/setup-python@x
        with:
          python-version: "3.11"
      - run: pip install wrong==1.0
  integration:
    steps:
      - uses: actions/setup-python@x
        with:
          python-version: "3.14"
      - name: Install
        run: pip install a-pkg==0.13.374 b_pkg==2.4.0 c.pkg==9.0.0
  later:
    steps:
      - run: pip install later==1.0
Y
[ "$("$S" "$D/ci.yml" "$D/v" --print)" = "python3.14 a-pkg==0.13.374 b_pkg==2.4.0 c.pkg==9.0.0" ] ||
  fail "must read only the integration job's version and pins"
sed -i 's/c.pkg==9.0.0/c.pkg>=9/' "$D/ci.yml"
if "$S" "$D/ci.yml" "$D/v" --print >/dev/null 2>&1; then fail "a non-exact pin must be refused"; fi
sed -i 's/c.pkg>=9/c.pkg==9;touch x/' "$D/ci.yml"
if "$S" "$D/ci.yml" "$D/v" --print >/dev/null 2>&1; then fail "shell text in a pin must be refused"; fi
sed -i '/^  integration:/,$d' "$D/ci.yml"
if "$S" "$D/ci.yml" "$D/v" --print >/dev/null 2>&1; then fail "a missing integration job must fail"; fi
echo "ok"
