# ha-spark gates

`$MAIN` is the main checkout and `$WT` the worktree under test. Their paths differ per machine;
the machine notes in private agent memory have them.

To run all five gates in one go (about 7 minutes; start it in the background, since a foreground
command stops at 10):

```bash
<gate-run skill dir>/scripts/ha-spark-gates.sh "$WT" "$MAIN" "<worktrees dir>"
```

It needs the HA venv, which `ha-venv.sh` below builds. Single gates:

```bash
cd "$WT" && PYTHONPATH="$WT" "$MAIN/.venv/bin/ruff" check .
cd "$WT" && PYTHONPATH="$WT" "$MAIN/.venv/bin/mypy" ha_spark
<gate-run skill dir>/scripts/split-pytest.sh "$WT" "$MAIN/.venv/bin/pytest"
```

The script runs the whole suite in parallel parts. Don't split it by hand: some tests fail when the
file order changes or the temp path is long.

The HA integration tests need Home Assistant, which neither the main venv nor pi-jail has. Run
them from the separate HA venv beside the worktrees, without `-p no:logging` (the tests use
`caplog`):

```bash
<gate-run skill dir>/scripts/ha-venv.sh "$MAIN/.github/workflows/ci.yml" "<worktrees dir>/.venv-ha"
cd "$WT" && PYTHONPATH="$WT" <gate-run skill dir>/scripts/locked-run.sh "<worktrees dir>/.gates.lock" 540 \
  "<worktrees dir>/.venv-ha/bin/python" -m pytest -q tests_ha
cd "$WT" && "<worktrees dir>/.venv-ha/bin/python" -m mypy --config-file tests_ha/mypy.ini custom_components tests_ha
```

`ha-venv.sh` builds the venv from the CI integration job's Python version and pins, and skips the
build when they haven't changed (a first build takes a few minutes). Point it at the main
checkout's `ci.yml`, not the worktree's, so an old release tag still gets today's pins.

Run every `tests_ha` run, a single file included, through `locked-run.sh`: the frozen test clock can
make a test spin forever, and the lock is shared by every session on the machine. Exit 124 means it
was stopped at the limit; treat it as a hang. Keep it to one worker, as CI does (about 5 minutes):
with `-n 6`, tests that reload the entry can write before the supply guard has opened, and fail.

pi-jail can't run `python -m ha_spark*`, the full `-m ui` suite, the asset-manifest generator or
`tests_ha`. Run those here and name them in pi briefs as checks done outside the jail.
