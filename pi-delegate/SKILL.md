---
name: pi-delegate
description: Delegate coding work to cheaper models through pi inside pi-jail (or Mistral Vibe inside vibe-jail, or Claude Sonnet inside claude-jail), while Claude stays the orchestrator that plans, briefs, reviews every diff, runs the gates and commits. Use when the user says "delegate #N", "send #N to pi", "delegate to gpt/glm/kimi/vibe/sonnet", "bake off #N", "delegate spec #N" or a whole map's tickets, "pi-jail", "hold the PR", or asks to hand an issue, fix, test-writing job or second-opinion review to another model to save Claude usage. Also use when deciding unprompted whether a task should be delegated or done directly.
---

# pi delegation

`pi` (`~/.local/bin/pi`) is a multi-model coding agent over the user's ChatGPT Plus, OpenCode Go and
DeepSeek accounts. You orchestrate: plan, brief, review every diff, run the gates, commit and open
PRs. Delegation exists to save Claude usage **without lowering quality**, so the review half is
never delegated away; a model grading its own work misses its own mistakes.

Paths under `scripts/`, `assets/` and `references/` are relative to this skill's base directory,
wherever the checkout lives.

Do the work yourself when briefing costs about as much as doing it, when it needs this
conversation's context, or when it is security-critical.

## What the user says

| User says | You do |
|---|---|
| "delegate #N" / "send #N to pi" | Full route below, model from the roster |
| "delegate #N to gpt / glm / kimi" | Same, with that model |
| "delegate #N to vibe / mistral" | Same, with `vibe/mistral-5-0-flash`; see "Mistral Vibe" |
| "delegate #N to sonnet" | Same, with `claude/claude-sonnet-5-6`; see "Claude Sonnet trial" |
| "bake off #N" | Several models on the same brief in parallel; compare side by side |
| "delegate spec #N" / "delegate the map" / a list of tickets | Batch route: [references/batch.md](references/batch.md) |
| "do #N yourself" | No delegation |
| "…, hold the PR" | Stop after review; the user approves before commit/PR |
| nothing | Decide per task and say which route you picked and why |

## Roster

| Work | Model |
|---|---|
| Small and medium features and fixes, low or medium risk (default) | `opencode-go/deepseek-v4.1-flash` (Go, $100) |
| The step up from DeepSeek: it fell short, or the ticket is awkward but not large | `opencode-go/glm-5.3` (Go, $200 promotion) |
| Large tickets in a batch; second-opinion reviews | `openai/gpt-6.2-sol` or `openai-plus2/gpt-6.2-sol` (ChatGPT Plus quota, two accounts) |
| Mechanical edits, writing tests, lint/type fix-ups | `opencode-go/deepseek-v4.1-flash` (Go, $100) |
| Single large (L), complex or design-heavy tickets, not high risk | `claude/claude-sonnet-5-6` until its five-ticket trial is done (see "Claude Sonnet trial"); gpt-6.2-sol is the fallback, and takes them all afterwards unless the user decides otherwise |
| High-risk or protect-listed tickets | gpt-6.2-sol, with an astra review |
| Cheap sweeps and extra reviews | `opencode-go/deepseek-v4.1-flash` (Go, $100) |
| Throwaway prototypes | `opencode-go/deepseek-v4.1-flash` (Go, $100) |

**OpenCode Go resumed (from the user, 2026-12-03)** after a pause from 2026-11-29. The user gave
these monthly limits that day: Kimi K3.1 Pro $60, GLM-5.3 $200, Qwen3.7 Plus $60, DeepSeek V4.1
Flash $100 (recorded in [assets/go-limits.tsv](assets/go-limits.tsv)). On 2026-12-03 the user dropped Hy4 from the roster ("Ditch it");
prototypes go to deepseek-v4.1-flash. Qwen3.7 Plus
stays off the roster (weak implementation, dropped 2026-10-25) unless the user asks.

**Roster revised (from the user, 2026-12-25)** after a private benchmark on real merged work, one run per
model and task, so only the large gaps count. DeepSeek V4.1 Flash, GLM-5.3 and Kimi K3.1 Pro each solved
all five standard tasks, for 0.12%, 0.93% and 3.04% of the Go month. So DeepSeek took over mechanical work from
Kimi, whose code was also the hardest to maintain, and small general work from GLM. Kimi keeps its council seat.

- Reviews: the primary safety reviewer is a Plus model that didn't write the code, so nothing grades
  itself: `openai/gpt-6.3-astra` reviews gpt-6.2-sol's work, and gpt-6.2-sol reviews astra's (and
  the Go models' work). `opencode-go/deepseek-v4.1-flash` is the cheap extra reviewer where one is
  warranted.
- Follow-up fixes from review go to gpt-6.2-sol or astra in a brief, unless writing the brief costs
  about as much as the fix or the code is protect-listed.
- **Never** `openai/gpt-6-sol`, and no longer `openai/gpt-6.1-sol` or `openai/gpt-6-astra` (replaced
  by gpt-6.2-sol and gpt-6.2-astra on 2026-11-26), nor `openai/gpt-6.2-astra` (replaced by gpt-6.3-astra at the user's say-so, 2026-12-18). **Never** `opencode-go/glm-5.2`: retired, it returns 410 (since 2026-11-24). **Never** direct `deepseek/*` (paid credits; OpenCode Go serves the
  same models).
  **Never** `opencode-go/deepseek-v4.1-flash-fast`: only a $20 monthly limit against $100 for
  plain `deepseek-v4.1-flash` (from the user, 2026-12-19). Keep it out of `go-limits.tsv`, so
  `run.sh` refuses it.
  **Never** a `*-contributor` Go model (Muse Spark and similar): its terms let the vendor train on
  every prompt and completion, so the brief and the code would leave your control.
- **Avoid unless asked:** any Go model with a $15 monthly limit (see
  [assets/go-limits.tsv](assets/go-limits.tsv)): Kimi K3, Grok 4.7, Qwen3.8 Max, DeepSeek V4
  Pro, MiMo Pro, Claude Haiku. They use the allowance four times faster than a $60 model.
  GLM-5.3 is normally $15 too, but has a **$200 promotional limit** (from the user, 2026-11-26; end
  date not known), so use it heavily while that lasts. When the promotion ends, set it back to 15
  in go-limits.tsv and give its roster row to `opencode-go/glm-5.3-flash` ($60). The luna
  model is also on ChatGPT Plus, so use it only as `openai/gpt-6-luna`.
  `scripts/run.sh` refuses all of these; `PI_DELEGATE_ALLOW_LOW_LIMIT=1` overrides when the user asked.
- **Two ChatGPT Plus accounts** (from the user, 2026-12-04): `openai` and `openai-plus2` are
  separate Plus subscriptions with separate quotas and the same models, so every `openai/<model>`
  on this page also runs as `openai-plus2/<model>`, and the Never rules apply to both. Spread the
  load: alternate accounts between runs, put parallel runs (bake-offs, batch waves, an
  implementation and its review) on different accounts, and on a Plus rate-limit error move the run
  to the other account before falling back to Go or waiting. Both accounts are in use again (from the user, 2026-12-18), any model on either, but keep at least
  half of `openai-plus2`'s window free: read the quota before a batch and put runs on `openai` first
  when plus2 is past 50 %. `run.sh` retries a usage-limited Plus run once on the other account. `openai-plus2` comes from the
  pi-codex-accounts extension (`~/.pi/agent/codex-accounts.json`), which copies the model list
  compiled into pi, so a model new to `openai` reaches `openai-plus2` only with a pi release
  (`pi update self`); until then pi runs it there as a custom model id, with a harmless warning. The
  extension's `openai-codex-plus2` login is only for quota tools. Without it `quota-axi` silently
  shows one account: say plus2's quota is unknown, and ask the user to log in to it in pi.
- ChatGPT Plus offers gpt-6.2-sol, gpt-6.3-astra and gpt-6-luna (from the user, 2026-11-26; astra 6.3 from 2026-12-18). Older
  Plus models (gpt-6.1-sol, gpt-6-astra, gpt-6.2-astra, gpt-5.6-*) are off the roster. Plus is
  flat-rate, but see the shared allowance below before preferring it to Go.
- pi's default model is `openai/gpt-6.2-sol` (`~/.pi/agent/settings.json`, set 2026-11-29), but pass
  `--model` every time anyway.

### Mistral Vibe

`vibe/mistral-5-0-flash` runs on the user's Mistral Vibe subscription, a separate allowance from Plus
and Go, through Mistral's own agent in `vibe-jail` instead of pi (from the user, 2026-12-24). The route
below is the same: brief, worktree, `scripts/run.sh <worktree> vibe/mistral-5-0-flash <brief>
[log-name]`, full review.

- **When:** the user asks for it, or a small or medium ticket that isn't high risk while Plus and Go are
  short. In the user's benchmark it solved 5 of 5 easier tasks and 2 of 4 harder ones (one run each).
  gpt-6.2-sol also solved 2 of the 4. One Claude review and fix round repaired every finding but solved
  no further task, and the review cost more at list price than sol's whole run, so give hard tickets
  to sol while its quota lasts.
- **Private repos are fine** (from the user, 2026-12-25: training on prompts is now off in their Mistral
  account). The code and the brief still go to Mistral, so keep secrets and household details out. On another
  Mistral account, check that setting first.
- **Two more models** (from the user, 2026-12-25), on the same allowance and under the same rules:
  - `vibe/deepseek-v4-1-flash-1017`: DeepSeek V4.1 Flash hosted by Mistral. Use it for the work the
    roster gives `opencode-go/deepseek-v4.1-flash` when Go is over its pace or near a cap.
  - `vibe/mistral-large-4-0`: only as a trial reviewer on a council (see the `council` skill).
- **Other Vibe models only when the user asks** (`VIBE_ALLOW_MODEL=1`).
- **Pace it like Go, with a $150 monthly limit** (both from the user, 2026-12-25). The plan's own budget is larger;
  `vibe-budget` rescales the month to $150. Before a run, read the `vibe` lines of
  `scripts/bench.sh --window`. Launch while the month's use plus an estimate (the model's median allowance in
  `bench.sh`, or 1% without data) stays within the pace budget, as for Go. Vibe is its own
  allowance: never add its share to Go's.
- **Limits:** `run.sh` refuses at 80% of Vibe's week or month, or when `vibe-budget` can't read them.
  It caps a run at 45 minutes and 1300 MB (`VIBE_MINUTES`, `VIBE_MEMORY`). Runs share the machine's
  memory, so run one at a time on a small host.
- **Logs** are `<log>.vibe.jsonl`, `.vibe.err` and `<log>.vibe/`. `run.sh` prints the summary
  and adds a benchmark record, so set the outcome after review as for any run. `allowance` there is the
  share of the Vibe month, and `cost_usd` is that share of $150. `summarize.sh` and `cost.sh` read only pi's logs.
- Exit 3 means Vibe stopped before finishing, a timeout included. There is no automatic retry on another model.

### Claude Sonnet trial

`claude/claude-sonnet-5-6` runs on the user's own Claude plan, through Claude Code in `claude-jail` (from the
user, 2026-12-25). The route is the same: brief, worktree, `scripts/run.sh <worktree>
claude/claude-sonnet-5-6 <brief> [log-name]`, full review.

- **Why a trial:** in the user's benchmark it solved 3 of 4 harder tasks, where gpt-6.2-sol solved 2, one run each.
  But a Claude model made the final quality rulings, sol's stricter reading was much less kind, and the Claude
  allowance it used was not recorded. Delegation exists to save that allowance.
- **Five tickets, then stop** and show the user the numbers: outcome, defects, minutes, and both Claude windows. Only
  single large or complex tickets that aren't high risk or protect-listed, not tickets in a batch. It delivers the ticket, so the rule
  under "Trying new models" about running beside a roster model doesn't apply. Other large tickets go to sol.
- **A Plus model reviews it, never only Claude:** `gpt-6.3-astra` or gpt-6.2-sol, as well as your own review. Verify a
  finding with a running test or the exact code before you dismiss it.
- **Record it** with `role=trial-implement`, and set the outcome after review. The record holds
  `claude_5h_points` and `claude_week_points`: how far each window moved during the run, in whole points. Every other
  Claude session moves them too, yours included, so do nothing else on the plan meanwhile if you can.
  `cost_usd` is list price; the plan is flat-rate. The other scripts that read logs (`summarize.sh`, `cost.sh`) read only pi's.
- **Limits:** `run.sh` refuses when either Claude window is 75% used or unreadable. It checks before the run only.
  A run is capped at 45 minutes and 1300 MB (`CLAUDE_MINUTES`, `CLAUDE_MEMORY`). When it refuses, use sol or wait.
- **Other Claude models only when the user asks** (`CLAUDE_ALLOW_MODEL=1`). Keep Haiku off hard tickets: it solved 3 of 4,
  but quality review blocked all three.
- Exit 3 means it stopped before finishing. There is no automatic retry on another model.
- After changing `run-claude.sh` or `record.sh`, run `scripts/test-run-claude.sh`; it makes no model call.

### The shared Plus allowance

From December 2026 each Plus account has **one allowance for ChatGPT and Codex**, with a 5-hour and a
weekly window; a run needs room in both, and the 5-hour reset doesn't refill the week
([OpenAI help](https://help.openai.com/en/articles/20001625-understanding-chatgpt-and-codex-usage-limits)).
The user's own chats draw on it too: higher reasoning, advanced models, Voice and images count;
Instant text chats don't. So `bench.sh` can't see all Plus use; read it with `quota-axi`. Agreed
with the user, 2026-12-20 (the 10-point threshold is a starting guess):

- **Read the weekly window of each account before a batch.** When the share used is more than 10
  points above the share of the week elapsed, put new work that isn't high risk on the other account
  (within plus2's 50% rule), then on Go. A rate-limit error still moves a run at once.
- **Compare Plus with Go instead of assuming Go is scarce.** While Go's month-to-date use is under its
  pace budget, borderline medium/large tickets that aren't high risk go to glm-5.3 or
  deepseek-v4.1-flash. High-risk and protect-listed tickets stay on gpt-6.2-sol with an astra review,
  and wait for Plus if they must.
- **Spend astra carefully.** gpt-6.3-astra's listed token rate is 4x gpt-6.2-sol's
  ([pricing](https://learn.chatgpt.com/docs/pricing.md), read 2026-12-20). Keep it for reviews of
  sol's and Sonnet's work. Orchestrating from Codex uses the
  same allowance.

### The Go allowance

OpenCode Go is **one summed allowance**: each run uses spend ÷ that model's monthly limit, and the
fractions of all models add up against the 5-hour (20%), weekly (50%) and monthly (100%) windows.
$11 of glm-5.2 is 11/60 = 18% of the month, and nearly a whole 5-hour window: that is exactly where
the 2026-10-18 batch hit `429 GoUsageLimitError`. So choose by spend ÷ limit, not token price:
deepseek-v4.1-flash ($100 limit, cheap tokens) is the most allowance-efficient Go model per run, and
glm-5.3 on its $200 promotion is the strongest one the allowance comfortably affords (bms-flux V1's
one glm-5.3 run cost $7.55: 50% of the month at $15, 3.8% at $200).

Before launching Go runs, check the pace: `scripts/bench.sh --window` shows the allowance used in
the last 5 hours, this week and this month, and the pace budget (the share of the billing cycle that
has passed). It reads them from the account, using pi's saved Go key; if it can't, it exits 1 and you
don't launch Go runs. The "recorded here" line, `cost.sh` and the run records can read far too low (on
2026-12-24: 54% recorded, 78% on the account), so never pace by them. DeepSeek models cost double on
weekdays, 01:00-04:00 and 06:00-10:00 UTC. Add an estimate for each run you're about to launch (the
median for that model and task size from `bench.sh`, or 5% while there's no data). **Pace by the
month** (from the user, 2026-12-04: the goal is to reach the end of the month): launch while the
month-to-date total plus the estimate stays within the pace budget. The 5-hour (20%) and weekly
(50%) caps are only hard stops: a run that would cross one waits. Anything that doesn't fit goes
to a ChatGPT Plus model or waits. `scripts/cost.sh` reports cost
and allowance per run and model for any set of logs. When `run.sh` or `cost.sh` says a model is not
in `go-limits.tsv`, refresh the table first from https://opencode.ai/inference/go/v1/models
(no key needed; each model's `go.monthly_usage.go` is its monthly limit).

### Trying new models

The roster is the user's decision; the benchmark (below) informs it. A model joins only after a
trial:

- A trial model runs as an **extra contestant** beside the roster model on the same brief, or as
  an **extra reviewer**. Its result is benchmarked and never merged unless it beats the roster
  model's result in your review.
- At most one trial run per task or per batch wave; skip trials when the 5-hour window is above 10%;
  prefer Plus models and Go models with $60+ limits.
- Trials only shadow tasks that touch no Never-change item and no protected path, because a winning
  trial result gets merged and your review must be enough on its own there.
- After 5+ benchmark records for a task type, show the user the numbers and let them decide whether
  it joins the roster for that task type. Edit the roster table only on their say-so.

Current trial group (from 2026-10-20, revised 2026-12-25): `claude/claude-sonnet-5-6` for large tickets (above). It
takes the place of `openai/gpt-6.3-astra`, which now only reviews (its reviews joined the roster on 2026-10-21 at the
user's say-so, as gpt-6-astra). On Go, `glm-5.3-flash` for implementation (shadowing glm-5.3 now that glm-5.2 is
retired; 63% on the DeepSWE leaderboard against glm-5.2's 44%, at a fraction of the cost; it is the
fallback for glm-5.3 when its promotion ends) and `mimo-v2.6-flash` (general,
fix-ups and mechanical; watch its wall time). Dropped 2026-10-25 at the user's say-so:
`qwen3.7-plus` (weak implementation), `minimax-m3` and `glm-5.3-flash` as reviewers (below
deepseek-v4.1-flash for more allowance), `step-5-preview` (its $60 promotion ended; now $15),
and `openai/gpt-6-luna` (four implementation shadows on ha-spark #478–#484 scored 0, 0, 0.3, 0: it
gave up early, left broken trees or rewrote the golden fixture in its test). Research on the other
Go models, with verdicts: [references/go-models.md](references/go-models.md).

Not for delegation: `jev-1.13` (OpenCode free tier). It is a judgment and classification model, not
trained to generate text; a narrow classifier trial is parked in the skills repo's fog ledger.

Rules of thumb from past runs (ha-spark, October 2026; the models named in brackets are retired):
- Large tickets that the Sonnet trial doesn't take go to gpt-6.2-sol on the flat-rate Plus quota, with gpt-6.3-astra reviewing: one
  large Go implementation run [glm-5.2] cost about $4, 7% of the month (#420, #422).
- deepseek-v4.1-flash is the cheap extra reviewer: about a sixth of a GLM review's cost on the same
  brief ($0.09 against $0.56) and a tenth of the allowance (#438).
- A reviewer from another model family finds real bugs the author's family misses (#421: four, by
  [glm-5.2] on [gpt-6.1-sol]'s work; #409 batch C: an astra reviewer caught a mid-tick config save
  slipping past the stale-settings check). glm-5.3 takes the extra-reviewer slot on large tickets
  while the Go window allows. By 2026-10-25 astra had 15 reviews and 86 real findings out of 93.
- Four sol runs plus one astra review used 38% of a Plus 5-hour window, before ChatGPT chats shared
  the allowance; weigh Plus against Go as "The shared Plus allowance" says.
- Your own notes are part of the safety surface. A design instruction in a brief ("re-enter
  `context.planning()` after a save") caused a stale-config bypass that a reviewer then had to find.
  When notes prescribe how a fence is re-captured or skipped, list that as a rule for the reviewer.

## The route

This is the route for one task. For several tickets of one spec or map that land as one PR, read
[references/batch.md](references/batch.md): it adds a shared brief built by `scripts/brief.sh`, an
integration branch, dependency-ordered waves and a whole-batch review.

### 1. Read, then brief

Read the issue and the code it touches yourself. Then write the brief to a file, starting from
[assets/brief-template.md](assets/brief-template.md). The jail has no `gh`, no network beyond the model
providers and no view of this conversation, so the brief must carry:

- a pointer to the repo's conventions (AGENTS.md, CLAUDE.md, CONTRIBUTING.md);
- the issue text, verbatim;
- evidence the jail can't fetch: live payloads, API shapes, log excerpts, line numbers you found;
- the exact gate commands (lint, typecheck, tests);
- **every existing safety or fail-closed path the change must preserve, named explicitly** with
  `file:line`, and what "preserved" means for each.

The last point is the one that matters most. In the 2026-10-18 benchmark two of three models
silently relaxed a fail-closed guard to make their change work, and their own tests didn't catch
it. Models don't infer which guards are sacred; tell them, and tell them to stop and explain rather
than relax one.

### 2. Worktree

One linked worktree per task off the default branch:

```sh
git -C <repo> fetch origin
git -C <repo> worktree add -b <branch> <worktree-dir>/<name> origin/<default-branch>
```

For ha-spark the worktree dir is `~/ha-spark-wt/`. For other repos use `~/<repo>-wt/`. pi-jail
refuses the main checkout, so this step is not optional.

Before the first delegation in a repo, check whether `~/.config/pi-jail/protect/<repo-name>` exists.
If the repo has code delegates must not touch (hardware control, safety guards, auth, release
notes), propose a list to the user and add it once they agree: one path per line relative to the
repo root, trailing `/` for a directory, `#` comments allowed.

When a ticket must change a protected path, the default is to do that part yourself: delegate the
rest and tell the delegate the protected file is read-only. Lift a protect entry only when the user
agrees, for one run: copy the list to `<worktree-dir>/protect-<repo-name>.orig`,
remove only the entries the ticket needs, run, then restore the list from the copy
straight away, before reviewing. Treat changes to that path with extra care in review, and tell the
user in the report that the list was lifted and has been restored.

### 3. Run

```sh
scripts/run.sh <worktree> <provider/model> <brief-file> [log-name]
```

It wraps `pi-jail <worktree> -p --mode json --no-session -na --model <model> "<brief>" </dev/null`,
writes `<log>.pi.jsonl`, `.pi.err` and `.start` beside the worktree, and prints a summary (turns,
tool calls, tokens, cost per model, wall time, the delegate's final message). The log name defaults
to the worktree's name; give one whenever a worktree hosts more than one run (`416-review`,
`438-glm`), or the second run overwrites the first one's log. Keep the brief files beside the logs.

Runs take from a few minutes to over half an hour, so launch it with `run_in_background` and wait
for the exit notification rather than polling. Where the calling shell is killed at a timeout no
matter what (some harnesses kill the whole process group at 120s — a plain `nohup ... & disown`
died that way on 2026-12-22), launch with `scripts/launch-detached.sh <worktree> <model>
<brief> [log-name]` instead: it setsids run.sh, writes `<log>.pid` and `<log>.launch.log`, and
prints the jsonl to poll; verify with `kill -0 $(cat <log>.pid)`. If you call pi-jail directly, keep `</dev/null`
(`pi -p` hangs on stdin otherwise) and pass the brief as an argument (the jail's `/tmp` is private).
Re-summarise any log with `scripts/summarize.sh <log> [start-epoch]`.

**A run that dies on a provider error still exits 0 from pi.** `run.sh` checks for this and exits 3.
The summary's `ERROR:` line says why. On `429 GoUsageLimitError` the OpenCode Go window is spent:
don't retry. Move the run to `openai/gpt-6.2-sol` or `openai-plus2/gpt-6.2-sol` (Plus quota) if it suits the task, or tell the user
when the window resets and ask.

A Plus run that dies on a connect timeout (`UND_ERR_CONNECT_TIMEOUT`) or a usage-limit error is
retried once by `run.sh` on the other Plus account, logged as `<log>-retry`, with a "Previous attempt"
note added to the brief. If that account is at its usage limit too, `run.sh` moves the run to
`opencode-go/glm-5.3` (`<log>-retry-go`) while the Go window has room (last 5 hours under 15%, month
within its pace budget); otherwise it exits 3 naming both limits. Record every failed run as
`outcome=rerun cause=provider`.

For a **bake off**, create one worktree per model (`<name>-glm`, `<name>-sol`, …), give each the
same brief, launch all runs in the same turn, then compare the diffs side by side: correctness,
whether each preserved the named safety properties, test quality, and cost.

For a **second-opinion review**, put a worktree on the branch under review and start from
[assets/review-brief-template.md](assets/review-brief-template.md). It works because it is narrow:
read-only, the test suite run at most once, the exact diff range, the safety properties as a
numbered list of rules to check line by line against the old path, and findings in a fixed shape
(file:line, triggering input, what happens, what should happen, "no findings" per rule, no praise).
Treat its findings like the delegate's summary, as claims you verify before fixing.

### 4. Review, outside the jail

The delegate's summary is a claim, not evidence. In the worktree:

1. Run the project's gates yourself.
2. Read the whole diff (`git -C <worktree> diff` plus `git status` for new files).
3. Probe each named safety property directly: read the guard as it now stands, check the tests that
   pin it still assert the same thing, and look for new fallbacks, broadened excepts, default-allow
   branches, deleted or loosened assertions, and skipped tests.
4. Check scope: nothing outside the expected files, nothing in the out-of-scope issues.

Fix small shortfalls yourself. Send larger ones back with a follow-up brief naming exactly what
failed (a fresh run with the original brief plus a "Previous attempt" section is cleanest, since
runs are `--no-session`).

### 5. Record, report and land

Record the outcome on the run's benchmark record (`run.sh` printed its id; `record.sh show` lists
recent ones) before anything else, while the review is fresh. See "Benchmark" below.

Tell the user: what changed, your concerns, which safety properties you probed and how, wall time,
and allowance used (OpenCode Go spend per model; OpenAI cost figures are notional because Plus is
flat-rate). Then commit and open the PR from the worktree, unless they said "hold the PR".

### 6. Clean up

Once the PR is merged or abandoned, remove its worktree (`git worktree remove <path>`, then
`git branch -d <branch>`). Keep the logs and briefs; they are the cost record. At the start of each
new delegation, run `git -C <repo> worktree list` and offer to remove any worktree whose branch is
already on the default branch and has a clean status.

## Benchmark

Every run `run.sh` launches appends an anonymised record to `~/.local/share/pi-delegate/runs.jsonl`
(model, cost, allowance, wall time, turns, tool errors, provider error kind). It lives outside every
repo, and the skills repo is public. A record never holds code, brief text, paths or delegate
output; repo label and issue number are enough to trace it back locally. Only aggregated scores are
published, in [assets/baseline.tsv](assets/baseline.tsv) (see "Scores" below).

The metrics are only half of it. After review, add the outcome, since that's what makes it a
benchmark rather than a cost log:

```sh
scripts/record.sh set <id> role=implement brief=single issue=421 task=feature size=L risk=high \
  files=9 lines=640 touched_safety=true attempt=1 outcome=fixed-small safety_relaxed=false \
  defects=5 defects_severe=1 group=421
scripts/record.sh set <id> role=review issue=421 task=review findings_real=4 findings_total=6 \
  findings_severe=1 findings_missed=1 missed_severe=0 group=421
```

`<id>` may be the run's start epoch alone when no other run started then.

- `outcome`: `merged` (as delivered), `fixed-small` (you fixed small things), `rerun` (needed
  another attempt), `rejected`.
- `cause` on every `rerun` or `rejected`: `model` (its work fell short), `provider` (usage or
  rate limit, outage), `brief` (the brief was wrong or silent, including a correct stop at a
  blocker the brief told it to raise) or `setup` (your mistake, such as a protect list not lifted).
  Only `model` scores. A run that ended on a provider error is unscored whatever its cause, and a
  rerun with no cause scores against the model until you set one. Excused runs still count for
  cost and `--window`.
- `size` by lines changed (added + deleted): S < 150, M < 500, L ≥ 500.
- `risk` by what the change could break: `low` touches no named safety property or protected path;
  `medium` changes code a named safety property runs through, or shared code many features use;
  `high` changes a guard, fail-closed path, protected path, auth or hardware control itself.
- `safety_relaxed=true` whenever the delegate loosened, bypassed or dropped an existing guard or
  protection, even if you caught it. It is the most important field.
- Reviews: `findings_real` is what survived your verification, out of `findings_total` reported;
  `findings_severe` is how many of those would have broken a safety property or Never-change item.
  `findings_missed` (and `missed_severe`) counts real bugs in the same diff that this reviewer
  didn't report, whoever found them: you, another reviewer, or a later batch review. Set it to 0
  when it missed nothing; leave it unset only when you can't tell.
- `defects` on an implementation run: real problems in its delivered diff found by anyone (your
  review, every reviewer, later reviews), each counted once; `defects_severe` those that would have
  broken a safety property. Add later finds to the run with `record.sh set` when they turn up.
- `group`: the same label on every run over the same diff and brief (bake-off contestants, parallel
  reviewers), so `bench.sh --groups` shows them side by side.
- Trials: `role=trial-implement` / `trial-review`, so the report can compare them with the roster.
- A field you can't establish stays unset; never guess.

`scripts/bench.sh` reports by model, task type and size (outcomes, safety relaxations, real
findings, median cost, allowance and minutes), and lists provider errors by model and hour, which
is how the unpublished Plus rate limits get learned. Read it when choosing a model. When a pattern
holds across 5+ runs of a model for a task type, propose the roster change to the user. The 27
runs of 2026-10-18/19 are backfilled from session reports and git (`backfilled` lists which fields
were reconstructed). `bench.sh` sees only recorded runs, so Go spend from anything else is
invisible to the records, though `--window` does count it.

### Scores

Each recorded run gets a score from 0 to 1:

- An implementation scores by outcome (merged 1, fixed-small 0.7, rerun 0.3, rejected 0), less
  0.05 per defect and 0.25 per severe defect, floored at 0. It scores 0 whenever
  `safety_relaxed=true`.
- A review scores 0.4 × precision (real ÷ reported) + 0.6 × recall, where recall counts a severe
  finding twice: (real + severe) ÷ (real + severe + missed + missed severe). Finding more matters
  more than reporting less. Without `findings_missed` a review scores on precision alone, so set it.
- Runs whose cause isn't the model, or that ended on a provider error, are unscored.

`scripts/bench.sh --matrix` is the decision matrix: for each size (S/M/L) × risk (low/medium/high)
cell it lists the best-scoring models with their raw mean, run count and median Go allowance. It
ranks by a shrunk score, as if each model also had 2 runs at 0.7, so one lucky run can't outrank a
steady record and one bad run doesn't bury a model; read the raw mean beside it. Pick from the cell for the task in hand, preferring the cheaper model
when scores are close. The roster stays the default where the matrix has no data.

`--matrix` blends local runs with the public baseline, so a new install isn't starting from
nothing: a baseline cell counts as up to 3 runs, one less for each local run in that cell, until
local data takes over (`--no-baseline` shows local runs alone). After a batch or when the matrix
has shifted, refresh the baseline with `scripts/bench.sh --export-baseline`, read the diff and
commit it. The export holds kind, size, risk, model, run count, mean score, median allowance and
minutes per cell, and nothing that identifies a repo, issue or run. A cell is published only once
it has 7+ runs, so one-off results never become someone else's starting point. Models still on
trial (`PROVISIONAL_MODELS` in bench.sh) also get their smaller cells in
[assets/provisional.tsv](assets/provisional.tsv), for reading only: `--matrix` never uses it.

## Safety: don't weaken

- The jail ships in [jail/](jail/): `pi-jail`, the two pi guard extensions and the protect lists.
  `jail/install.sh` copies them into place on a new machine (it needs `bwrap` and pi in
  `~/.pi/agent/bin`). Change them here and reinstall, so every machine runs the same guards. If
  `pi-jail` is missing, install it before delegating; never fall back to bare `pi`.
- After changing `pi-jail`, run `jail/test-pi-jail.sh`. It starts the jail without pi and fails if a
  host socket in `/run` is visible; exit 2 means it couldn't tell.
- `vibe-jail` has `pi-jail`'s file rules and protect lists, and is stricter: no network, and the login
  stays outside behind a proxy that passes only the chosen model's calls. pi's command gate doesn't
  run there; having no network, no credentials and a read-only git directory does that job. After
  changing it, run `jail/test-vibe-jail.sh`. Never run `vibe` outside it on delegated work.
- `claude-jail` does the same for Claude Code, for the Sonnet trial and benchmark contestants. Never run `claude` outside it
  on delegated work. Its proxy also refuses the API's own web tools, URL sources and MCP servers, since those would
  reach the internet from a jail without a network. After changing it, run `jail/test-claude-jail.sh`.
- pi has no sandbox and no approval prompts. Delegation always goes through `pi-jail`, never bare
  `pi` with tools in a real repo.
- pi-jail (bubblewrap) needs a linked worktree. It hides `~/.ssh`, `~/.config/gh`, `~/.claude`,
  `~/.codex`, the main checkout and the host sockets in `/run` (Docker, D-Bus); makes `.env*`
  unreadable and the git dir read-only (no commits); mounts pi's own extensions and settings
  read-only; clears the environment; leaves the network on for the model providers.
- Protected paths in `~/.config/pi-jail/protect/<repo-name>` are enforced twice: read-only mounts
  in pi-jail and `~/.pi/agent/extensions/protected-paths.ts`.
- `~/.pi/agent/extensions/command-gate.ts` blocks git publish/commit, `gh`, curl/wget/ssh, package
  installs and sudo in delegated runs. If a task genuinely needs a new dependency, add it yourself
  before delegating.
- Delegates never get credentials, never commit or push, and never touch hardware or live services.
  Don't paste secrets or tokens into a brief.
- **Running pi-jail from Claude Code:** Claude Code's Linux sandbox is bubblewrap too and blocks the
  nested user namespace, so `run.sh` exits 4 (`bwrap: setting up uid map: Permission denied`).
  pi-jail is the containment layer, so it runs outside Claude's sandbox. The user's settings exclude
  it (`sandbox.excludedCommands`). If `run.sh` still exits 4, stop and tell the user. Don't retry
  with `dangerouslyDisableSandbox` or look for another way round it.
- **bwrap fails in a plain terminal too:** that's the host's AppArmor, not Claude. On 2026-10-20 a
  `system-bwrap` profile in `/etc/apparmor.d/codex-bwrap` blocked bwrap's user namespace. The user
  removed it and reloaded `codex-bwrap` and `bwrap-userns-restrict`; backup at `~/codex-bwrap.bak`.
  A Codex or `apparmor` package update can restore it, so check there first after upgrades. This
  needs sudo: tell the user, don't edit AppArmor yourself.
- Never run jail-escape or write probes outside the jail. A 2026-10-18 control run clobbered pi's
  settings that way. If you need to test the jail, do it inside `pi-jail`.
