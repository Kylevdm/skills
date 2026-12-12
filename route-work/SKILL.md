---
name: route-work
description: Pick the lane for a piece of work (main session, Haiku subagent, pi, or ask the owner) before starting it. Use before any build, fix, chore, review or gate run, or when unsure whether to delegate.
---

# Route work

Pick the lane before starting. Delegating is the default. Keeping work in Claude is the exception,
and one the owner gets to make.

| Work | Lane |
|---|---|
| Protect-listed or security-critical code | **Ask the owner** which lane, with your recommendation |
| Planning, rulings, specs, owner dialogue, chairing a council | Main session |
| Code, tests, fixes, prototypes, follow-up fixes from review | pi via `pi-delegate` |
| Small code change (under about 150 lines, not protect-listed) | Haiku subagent (Agent tool, model `haiku`) |
| Coordination chores: filing issues, clustering findings, wiki updates, small maps | Haiku subagent |
| Gate runs | Haiku subagent via `gate-run` |
| Review of a pi or Haiku diff | Fresh Opus session via `review-delegated` |
| Reading code for notes, merging | Background Claude subagent |

A Claude subagent or fork writing code is not delegation. Build work goes to pi or, when small,
to Haiku.

## Picking the pi model and account

The roster, the accounts and the allowance rules live in `pi-delegate`'s Roster. Use that, not
memory. Before launching:

- Go runs: `scripts/bench.sh --window` and pace by the month.
- Plus runs while `openai-plus2` is paused: `CODEX_HOME=~/.codex quota-axi --provider codex
  --profile-only --no-credential-refresh --json`. It reads the `openai` account alone; trust the
  figures only when `state.status` is `fresh`. The paused account stays set up.
- Plus runs once both accounts are in use again: `quota-axi --provider codex
  --no-credential-refresh --full --max-age 5m`, which reads every stored account.
- Spread a batch across accounts before starting, so no allowance runs out mid-batch.
- A free-tier model only gets a brief that passes `public-scrub`.

## Recording

Haiku is on trial. Log each Haiku task (what it was, tokens, minutes, pass or fixes) in the
project's improvements ledger so the trial can be judged. Done when the lane is picked, the owner
has answered if they had to be asked, and the brief names its lane's acceptance criteria.
