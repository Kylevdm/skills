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
owner, and recorded in the chevron benchmark. See [council/SKILL.md](council/SKILL.md).

## fog

Capture, route and maintain unresolved future work across sessions and Wayfinder
maps in a repository fog ledger. See [fog/SKILL.md](fog/SKILL.md); the reasoning
behind a standalone ledger is in
[fog/docs/adr/0001-standalone-cross-map-fog-ledger.md](fog/docs/adr/0001-standalone-cross-map-fog-ledger.md).

## implement-spec

Owner-invoked: implement a spec and its tickets on one integration branch, the frontier of the task graph built
through `chevron`'s lanes and the whole branch reviewed fresh before the PR is marked ready. Forked from Matt
Pocock's skill of the same name; see [implement-spec/UPSTREAM.md](implement-spec/UPSTREAM.md). See
[implement-spec/SKILL.md](implement-spec/SKILL.md).

## chevron

Hand coding work to cheaper models through `pi` inside `pi-jail`, or Mistral Vibe inside `vibe-jail`, with Claude
briefing, reviewing every diff, running the gates and committing. See
[chevron/SKILL.md](chevron/SKILL.md); `scripts/run.sh` runs one jailed
task and records it in a local benchmark (`scripts/bench.sh` reports on it and
scores models by task size and risk, starting from the published baseline in
[assets/baseline.tsv](chevron/assets/baseline.tsv)),
`scripts/summarize.sh` reports a run's cost and final message, and
[references/batch.md](chevron/references/batch.md) covers delegating a
whole spec's tickets onto one integration branch.
The jails (`pi-jail`, `vibe-jail` and the others, the file rules they share, pi's guard extensions and protect lists)
live in [chevron/jail/](chevron/jail/); run `chevron/jail/install.sh`
once per machine. It copies rather than links, because the jails hide `$HOME`.

## gate-run

Run a project's lint, type and test gates on a worktree in a Haiku subagent, judged by exit code
only. See [gate-run/SKILL.md](gate-run/SKILL.md).

## handoff

End a session's job: a short check for loose ends, a dated handoff note in the project's private memory wiki, the
next-session pointer updated, and a prompt printed for the next session. Forked from Matt Pocock's skill of the same
name; see [handoff/UPSTREAM.md](handoff/UPSTREAM.md). See [handoff/SKILL.md](handoff/SKILL.md).

## public-scrub

Before anything goes to a public repo or a free-tier model, sweep it for household and
identifying details and replace them with placeholders. See
[public-scrub/SKILL.md](public-scrub/SKILL.md).

## release

Cut a release in the project's order: bump commit, tag pushed before merge, every CI check read,
stacked PRs retargeted, Release published. See [release/SKILL.md](release/SKILL.md).

## review-delegated

A fresh Opus session reviews a pi, Sonnet or Haiku diff before it merges, using mutation testing to show
that each new test pins something. See [review-delegated/SKILL.md](review-delegated/SKILL.md).

## route-work

Pick the lane for a piece of work: the main session, a Haiku subagent, pi, the Sonnet trial, or ask the owner. See
[route-work/SKILL.md](route-work/SKILL.md).

## show-preview

Serve a page from a headless machine over Tailscale, send it to the owner, and stop the server
afterwards. See [show-preview/SKILL.md](show-preview/SKILL.md).

## to-tickets

User-invoked: split a spec or plan into vertical-slice tickets with blocking edges, each carrying a build card (lane,
protected paths, checks the jail can't run, wire-layout byte totals). Forked from Matt Pocock's skill of the same
name; see [to-tickets/UPSTREAM.md](to-tickets/UPSTREAM.md). See [to-tickets/SKILL.md](to-tickets/SKILL.md).

## wayfinder

User-invoked: plan work too big for one session as a map of decision tickets, with research sent to jailed runs and
"next" checked against the map's Destination. Forked from Matt Pocock's skill of the same name; see
[wayfinder/UPSTREAM.md](wayfinder/UPSTREAM.md). See [wayfinder/SKILL.md](wayfinder/SKILL.md).

## Installing

Symlink a skill into your Claude Code skills directory, so edits here are live
without a copy step. The checkout can live anywhere; skills find their scripts
relative to their own directory.

```sh
git clone git@github.com:Kylevdm/skills.git ~/skills
ln -s ~/skills/fog ~/.claude/skills/fog
```
