# skills

Agent skills, one directory each. Everything a skill owns lives inside its own
directory — glossary, decision records, templates — so a skill can be copied out
whole.

## check

User-invoked pre-clear audit: before clearing a session, sweep memory,
unpublished files, tracker drift, branch hygiene, running jobs and unkept
promises; report the loose ends and fix the ones you approve. See
[check/SKILL.md](check/SKILL.md).

## chief-of-staff

Run a long-lived goal as its directly responsible owner: plan and decide in the main session,
send building to pi and coordination to background Claude subagents, propose environment
improvements, and keep a dated wiki so the next session picks up the thread. See
[chief-of-staff/SKILL.md](chief-of-staff/SKILL.md).

## council

Review a spec, ADR or plan with three or more pi models in `pi-jail` on one brief, Claude
chairing: findings are clustered, verified blind against the code, spot-checked, ruled on with the
owner, and recorded in the pi-delegate benchmark. See [council/SKILL.md](council/SKILL.md).

## fog

Capture, route and maintain unresolved future work across sessions and Wayfinder
maps in a repository fog ledger. See [fog/SKILL.md](fog/SKILL.md); the reasoning
behind a standalone ledger is in
[fog/docs/adr/0001-standalone-cross-map-fog-ledger.md](fog/docs/adr/0001-standalone-cross-map-fog-ledger.md).

## pi-delegate

Hand coding work to cheaper models through `pi` inside `pi-jail`, with Claude
briefing, reviewing every diff, running the gates and committing. See
[pi-delegate/SKILL.md](pi-delegate/SKILL.md); `scripts/run.sh` runs one jailed
task and records it in a local benchmark (`scripts/bench.sh` reports on it and
scores models by task size and risk, starting from the published baseline in
[assets/baseline.tsv](pi-delegate/assets/baseline.tsv)),
`scripts/summarize.sh` reports a run's cost and final message, and
[references/batch.md](pi-delegate/references/batch.md) covers delegating a
whole spec's tickets onto one integration branch.
The jail itself (`pi-jail`, pi's guard extensions and per-repo protect lists)
lives in [pi-delegate/jail/](pi-delegate/jail/); run `pi-delegate/jail/install.sh`
once per machine. It copies rather than links, because the jail hides `$HOME`.

## Installing

Symlink a skill into your Claude Code skills directory, so edits here are live
without a copy step. The checkout can live anywhere; skills find their scripts
relative to their own directory.

```sh
git clone git@github.com:Kylevdm/skills.git ~/skills
ln -s ~/skills/fog ~/.claude/skills/fog
```
