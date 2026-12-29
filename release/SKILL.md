---
name: release
description: Cut a release (version bump, changelog, tag, merge, published Release). Use when the owner says "release", "tag", "publish" or "ship X.Y.Z", or asks to land a release PR.
---

# Release

A release changes what users are offered, so the owner's word starts it: tag, merge and publish
only when the owner has asked for this version in this session. The version is the unit. Approval
for one version is not approval for the next.

## 1. Read the project's order

Read the project's release doc before touching anything. The order of steps comes from there,
not from this skill. For ha-spark, read [references/ha-spark.md](references/ha-spark.md) first.
Done when you can name every file the bump touches and the order of tag, push, merge and publish.

## 2. Bump commit

Make one commit holding the version bump in every copy and the folded changelog.

- Release notes describe what this version ships, not decided-but-unbuilt work.
- Below 1.0.0, write no rollback or downgrade notes.
- Run the full quality gates on the bump commit with `bash -e -o pipefail`, and judge them by exit
  code. A `| tail` without pipefail hides a failure.

Done when every gate exits 0 on the bump commit.

## 3. Tag before merge

Push an annotated `vX.Y.Z` tag on the bump commit, then check that it is on the remote:

```bash
git ls-remote --tags origin "refs/tags/vX.Y.Z"
```

Done when that prints the tag. Only then may the release PR merge. A release PR merged before its
tag offers users a version whose build can only fail (ha-spark 0.49.0: about 25 hours).

## 4. PR and checks

Open the PR (or find it), bind it, and turn on Auto-fix without asking. Then read **every** check,
sorted, never the tail of `--watch`:

```bash
gh pr checks <N> --json name,state --jq '.[] | "\(.state) \(.name)"' | sort
```

For a known flake, rerun that job and wait for it to pass. Done when every line reads `SUCCESS`
(or `SKIPPED` for a job the project expects to skip).

## 5. Merge

Merge at the owner's word. With stacked PRs, retarget each child to the default branch
(`PATCH base=master`) **before** deleting the merged base branch: deleting it first closes the
children. Done when the default branch shows the bump commit and no child PR closed.

## 6. Publish

Publish the GitHub Release for the tag, with notes taken from the version's changelog section (a
pre-release for release candidates). Done when `gh release view vX.Y.Z` shows it with the right
notes.

## 7. Record

- Close the milestone, and every epic or spec issue whose tickets have all shipped.
- If the project keeps a release table, its row for this version holds the shipped date.
- Update the project's state or handoff notes with the version, tag SHA and date.
- Check that the next release's notes do not repeat this one's.

Done when each line above is true or doesn't apply.
