# ha-spark release notes

The order and the files are in the repo; read them, don't restate them:

- `docs/releasing.md`: the two things that must agree (the `config.yaml` version on `master` and a
  pushed `vX.Y.Z` tag), the order (bump → tag → push branch and tag → merge → publish), and how
  changelog fragments in `ha_spark_addon/changelog.d/` are folded.
- `scripts/bump-version.sh X.Y.Z`: bumps every lockstep copy and runs the packaging test.

The CI job `release-tag` ([ha-spark#950](https://github.com/Kylevdm/ha-spark/issues/950)) enforces
tag before merge. If it fails on a release PR, push the tag, then re-run the job.

Things the repo doesn't say:

- `gh pr edit` fails on this repo (Projects classic GraphQL error). Edit PR text with
  `gh api --method PATCH repos/Kylevdm/ha-spark/pulls/<N> -f body=...`.
- The HA integration tests (`tests_ha`) can't run in pi-jail. Run them locally before the tag; see
  [../../gate-run/references/ha-spark.md](../../gate-run/references/ha-spark.md).
- DOCS.md and README describe the shipped add-on. Decided-but-unbuilt changes get one short
  "in v1 …" note at most.
- Release notes, DOCS.md and fragments go to a public repo: run `public-scrub` on them.
