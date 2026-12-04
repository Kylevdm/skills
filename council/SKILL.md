---
name: council
description: Council review of a spec, ADR or plan by three or more pi models, with Claude as chair who verifies, rules and asks the owner. Use when the user says "council", "council review", or asks for several models to review a decision document.
---

# Council

A **council** is several models reviewing one decision document (a spec, ADR or plan) on the same
brief, independently, with you as **chair**. Seats find; a verifier checks every finding against the
code; you rule and put anything that changes scope or an owner decision to the owner. Code diffs are
not council work: they go through pi-delegate's review route.

Seats run through `pi-jail` with pi-delegate's scripts (`~/skills/pi-delegate/scripts/`). Its safety
rules apply in full; read its "Safety: don't weaken" section if you haven't this session.

## 1. Stage

Pin the document to a commit and give every seat the same evidence.

- Worktree: `git -C <repo> worktree add --detach <wt-dir>/council-<doc> origin/<default-branch>`.
  Record the commit; every verdict is "true at <sha>".
- `.council/` in that worktree holds: the document (`<doc>.md`); **settled.md**, every owner decision
  the document carries, marked decided and outside review; and the **outside context**: everything
  the document cites or links that a seat can't reach from the jail (no network but the model
  providers, nothing outside the worktree): the body and comments of each linked issue or PR
  (`gh issue view <n> --comments > .council/issues/<n>.md`), cited wiki, ADR or notes pages from
  other locations, research files. Every citation in the document must resolve to the worktree or
  `.council/`.
- The **rules**: a numbered list of what must hold. Always: every code claim (file:line, name,
  behaviour) is true at the commit; tickets are complete, ordered and independently testable, with
  acceptance criteria that would catch a wrong build; wording follows the repo's glossary. Add each
  safety or security rule from the repo's CLAUDE.md/AGENTS.md that the document touches, stated as
  an observable rule with file:line.
- Brief: copy [assets/seat-brief.md](assets/seat-brief.md) to `.council/brief-<seat>.md` per seat and
  fill it.

Done when the worktree, settled.md, the outside context, the rules and one brief per seat exist.

## 2. Seat

Three seats by default: `openai/gpt-6.2-astra` and `opencode-go/deepseek-v4.1-flash` always, plus a
**rotating seat**. Pick it from `bench.sh --groups` / `--matrix` for `task=spec-review` among
`openai/gpt-6.2-sol`, `opencode-go/glm-5.3` and `opencode-go/kimi-k3.1-pro`: the least-tried model
until each has 3 council records, then the best score per allowance. Check `bench.sh --window`
first; a Go seat that doesn't fit the window moves to `openai/gpt-6.2-sol`.

**Claude seat (optional).** Add a background Claude subagent as an extra seat only when the
document turns on context that can't be copied into `.council/` (live system data, a judgement
across the whole tracker), and say why in the report. It takes the same brief and output shape,
and runs on a different Claude model from the one that drafted the document where one is available.
It is a seat, never the verifier.

Launch every seat in the same turn, in the background, one log each:
`run.sh <worktree> <model> .council/brief-<seat>.md <doc>-council-<seat>`. Each writes
`.council/out-<seat>.md`. Done when every seat has exited and its output file exists; a seat that
died on a provider error is rerun once on a Plus model or dropped and named in the report.

## 3. Cluster

Merge every seat's findings into **clusters** C1…Cn, one per distinct issue, each listing which
seats raised it. Write `.council/clusters.md` with the finding text and cites but **no seat names**
(keep the seat map in `.council/seat-map.md`). Agreement across seats is evidence; a cluster raised
by one seat is not weaker for it. Done when every finding of every seat sits in exactly one cluster.

## 4. Verify

A background Claude subagent verifies `clusters.md` blind, from
[assets/verify-brief.md](assets/verify-brief.md). It saves the pre-council document, applies the
valid core of every CONFIRMED and PARTLY cluster, and lists for the chair everything that would
change an owner decision, add scope, add a write path or gate, or where seats conflict.

## 5. Chair

The verifier is a claim too. Re-read the code yourself for **every severe cluster and three others
picked at random**. If any verdict fails your check, send the whole set back for re-verification
with the failures named. A verifier that finds nothing WRONG across many clusters gets the full
re-check, not a pass.

Then rule each chair item. Put each one that changes scope or an owner decision to the owner as a
tappable question (AskUserQuestion, recommended option first, one-line trade-off, standalone
wording). Apply the rulings, then read the document once end to end for contradictions the edits
left. Done when no chair item is open and the document reads consistently.

## 6. Record

- Per seat, map clusters back through `seat-map.md` and set the benchmark:
  `record.sh set <id> role=review task=spec-review issue=<N> findings_total=… findings_real=…
  findings_severe=… findings_missed=… missed_severe=… group=<doc>-council`. `findings_missed` is real
  clusters other seats raised that this seat didn't.
- Write a dated verdict page where the project keeps its decision history (a wiki, a notes dir):
  commit, seats and cost, one verdict table per cluster with seats, counts per seat, chair
  spot-checks and their result, owner rulings.
- Report to the owner: counts per seat, cost per seat, the top changes, the open questions.

Post or merge the document only on the owner's explicit approval of the final text.
