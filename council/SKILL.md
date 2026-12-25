---
name: council
description: Council review of a spec, ADR or plan by three or more pi models, with Claude as chair who verifies, rules and asks the owner. Use when the user says "council", "council review", or asks for several models to review a decision document.
---

# Council

A **council** is several models reviewing one decision document (a spec, ADR or plan) on the same
brief, independently, with you as **chair**. Seats find; a verifier checks every finding against the
code; you rule and put anything that changes scope or an owner decision to the owner. Code diffs are
not council work: they go through pi-delegate's review route.

Seats run through `pi-jail` with pi-delegate's scripts, in `../pi-delegate/scripts/` from this skill's base
directory (the two skills are installed side by side). Its safety
rules apply in full; read its "Safety: don't weaken" section if you haven't this session.

## 1. Stage

Pin the document to a commit and give every seat the same evidence.

- Worktree: `git -C <repo> fetch origin`, then
  `git -C <repo> worktree add --detach <wt-dir>/council-<doc> <ref>`, where `<ref>` is the commit
  the document describes (`origin/<default-branch>` unless it targets another branch). Record the
  commit; every verdict is "true at <sha>".
- `.council/` in that worktree holds: the document (`<doc>.md`), copied from its source path, which
  you record; **settled.md**, every owner decision the document carries, marked decided and outside
  review; and the **outside context**: everything the document cites or links that a seat can't
  reach from the jail (it hides `$HOME` and other checkouts, and blocks `gh`, `curl` and `wget`):
  the body and comments of each linked issue or PR
  (`gh issue view <n> --comments > .council/issues/<n>.md`), cited wiki, ADR or notes pages from
  other locations, research files. Every citation in the document must resolve to the worktree or
  `.council/`. Read everything you stage and redact secrets and tokens; what can't be shared with a
  delegate stays out, and you tell the owner the review lacks it.
- The **rules**: a numbered list of what must hold. Always: every code claim (file:line, name,
  behaviour) is true at the commit; tickets, where the document has them, are complete, ordered and
  independently testable, with acceptance criteria that would catch a wrong build; wording follows
  the repo's glossary, where it has one. Add each safety or security rule from the repo's
  CLAUDE.md/AGENTS.md that the document touches, stated as an observable rule with file:line.
- Brief: copy [assets/seat-brief.md](assets/seat-brief.md) to `.council/brief-<seat>.md` per seat and
  fill it.

Done when the worktree, the staged document, settled.md, the outside context, the rules and one
brief per seat exist.

## 2. Seat

Three seats by default: `openai/gpt-6.3-astra` and `opencode-go/deepseek-v4.1-flash` always, plus a
**rotating seat** among `openai/gpt-6.2-sol`, `opencode-go/glm-5.3` and `opencode-go/kimi-k3.1-pro`:
the model with the fewest council records until each has 3, then the highest score, the lower
median allowance breaking a tie within 0.05. `bench.sh --role review` shows records, score and
median allowance per model and task; council records are `task=spec-review`.

Check the Go window by pi-delegate's launch rule: `bench.sh --window` plus an estimate per Go seat
(its `spec-review` median allowance, or 5% without data) stays within the month's pace budget and the hard caps. A Go seat that doesn't
fit moves to `openai/gpt-6.2-sol` when sol isn't seated already, and otherwise waits.
If the DeepSeek seat is the one that doesn't fit, run it as `vibe/deepseek-v4-1-flash-1017` first.
There are two ChatGPT Plus accounts, `openai` and `openai-plus2` (see pi-delegate "Roster"): when
two Plus models sit, run them on different accounts, and a Plus seat that hits a rate limit moves
to the other account.

**Trial seat: `vibe/mistral-large-4-0`** (from the user, 2026-12-25). Add it as an extra seat, beside the
three and never in place of one, with the same brief and output file. It runs in `vibe-jail`, so
pi-delegate's "Mistral Vibe" rules apply: public repos only, and everything staged in `.council/`
goes to Mistral. Vibe seats run one at a time on a small host. Its findings are clustered, verified
and ruled on like any other. After 5 councils, show the user its counts beside the other seats' and
let them decide whether it joins the rotating seat.

**Claude seat (optional).** Add a background Claude subagent as an extra seat only when the
document turns on context that can't be copied into `.council/` (live system data, a judgement
across the whole tracker), and say why in the report. It takes the same brief and output shape,
and runs on a different Claude model from the one that drafted the document where one is available.
It is a seat, never the verifier.

Launch every seat in the same turn, in the background, one log each, with the brief's absolute
path: `run.sh <worktree> <model> <worktree>/.council/brief-<seat>.md <doc>-council-<seat>`. Each
writes `.council/out-<seat>.md`. A seat that exits non-zero, exits without its output file, or is
still running after 60 minutes (stop it) is rerun once on a Plus model under a new log name
(`<doc>-council-<seat>-r2`), or dropped and named in the report. If `run.sh` exits 4, stop and tell
the owner (pi-delegate's "Running pi-jail from Claude Code"). Done when every seat has its output
file or is dropped.

## 3. Cluster

Merge every seat's findings into **clusters** C1…Cn, one per distinct issue. Write
`.council/clusters.md` with the finding text and cites but **no seat names**, and
`.council/seat-map.md` with, per cluster, each seat and finding number that raised it. Agreement
across seats is evidence; a cluster raised by one seat is not weaker for it. Read each seat's
per-rule lines too, and list in seat-map.md every rule some seat gave no line. Done when every
finding of every seat sits in exactly one cluster and the uncovered rules are listed.

## 4. Verify

Copy [assets/verify-brief.md](assets/verify-brief.md) to `<worktree>/.council/verify-brief.md`, fill
it with absolute paths, and launch a background Claude subagent on it. It verifies blind: it gets
no seat-map.md and no `out-*.md`. Wait for its exit notification. Done when the pre-council copy
exists and the verdict page holds one row per cluster and the numbered chair items.

## 5. Chair

The verifier is a claim too. Read its verdict page, then re-read the code yourself for **every
severe cluster, up to three others picked at random** (name them on the page) and every rule
listed as uncovered in step 3. If any verdict fails your check, send the whole set back for one
re-verification with the failures named. A verifier that finds nothing WRONG or OVERREACH across
10 or more clusters gets the full re-check, not a pass. You rule any disagreement left after that.

Then rule each chair item. Put each one that changes scope or an owner decision to the owner as a
tappable question (AskUserQuestion, recommended option first, one-line trade-off, standalone
wording). Apply the rulings, then read the document once end to end for contradictions the edits
left. Done when no chair item is open and the document reads consistently.

## 6. Record

- Per seat, from `seat-map.md`, set the benchmark: `record.sh set <id> role=review task=spec-review
  findings_total=… findings_real=… findings_severe=… findings_missed=… missed_severe=…
  group=<doc>-council-<sha7>`, plus `issue=<N>` when the document has one. Count clusters:
  `findings_total` the clusters this seat raised; `findings_real` those upheld (CONFIRMED or PARTLY
  after your check); `findings_severe` the upheld ones that would have broken a safety property or a
  Never-change item (pi-delegate's meaning, not the verifier's priority); `findings_missed` the
  upheld clusters this seat didn't raise, whoever found them (another seat, you, a later review);
  `missed_severe` those of them that are safety-severe. Add later finds with `record.sh set`.
- A Vibe seat has no benchmark record, because `record.sh` reads only pi's logs. Put the same counts,
  with the wall time and Vibe allowance `run.sh` printed, on the verdict page.
- Complete the verdict page, which lives where the project keeps its decision history (a wiki, a
  notes dir; ask the owner where when there is none): commit, seats, cost and Go allowance per seat
  (`cost.sh` on the seat logs), seats per cluster, counts per seat, your spot-checks and their
  result, owner rulings.
- Report to the owner: counts, cost and allowance per seat, the top changes, the open questions.

Done when every seat's record is set, the verdict page is complete and the owner has the report.

On the owner's explicit approval of the final text, copy `.council/<doc>.md` back to the source
path and post or merge it from there; copy the `out-*.md`, `clusters.md` and `seat-map.md` files
beside the verdict page; then remove the worktree (`git worktree remove --force`,
since `.council/` is untracked).
