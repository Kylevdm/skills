# Roster notes

The reasons, dates and finer rules behind the roster table in [SKILL.md](../SKILL.md). The hard rules
are repeated there; this file is the record behind them.

## Changes from the user

**OpenCode Go resumed (from the user, 2026-12-03)** after a pause from 2026-11-29. The user gave
these monthly limits that day: Kimi K3.1 Pro $60, GLM-5.3 $200, Qwen3.7 Plus $60, DeepSeek V4.1
Flash $100 (recorded in [assets/go-limits.tsv](../assets/go-limits.tsv)). On 2026-12-03 the user dropped Hy4 from the roster ("Ditch it");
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
  [assets/go-limits.tsv](../assets/go-limits.tsv)): Kimi K3, Grok 4.7, Qwen3.8 Max, DeepSeek V4
  Pro, MiMo Pro, Claude Haiku. They use the allowance four times faster than a $60 model.
  GLM-5.3 is normally $15 too, but has a **$200 promotional limit** (from the user, 2026-11-26; end
  date not known), so use it heavily while that lasts. When the promotion ends, set it back to 15
  in go-limits.tsv and give its roster row to `opencode-go/glm-5.3-flash` ($60). The luna
  model is also on ChatGPT Plus, so use it only as `openai/gpt-6-luna`.
  `scripts/run.sh` refuses all of these; `PI_DELEGATE_ALLOW_LOW_LIMIT=1` overrides when the user asked.
- **For now `pi-jail` takes only `openai`** (from the user, 2027-01-02): plus2's login hasn't been tested with the jail's
  proxy. The plus2 rules below apply again once it has.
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
  flat-rate, but see [allowances.md](allowances.md) before preferring it to Go.
- pi's default model is `openai/gpt-6.2-sol` (`~/.pi/agent/settings.json`, set 2026-11-29), but pass
  `--model` every time anyway.


## Mistral Vibe

`vibe/mistral-5-0-flash` runs on the user's Mistral Vibe subscription, a separate allowance from Plus
and Go, through Mistral's own agent in `vibe-jail` instead of pi (from the user, 2026-12-24). The route
in SKILL.md is the same: brief, worktree, `scripts/run.sh <worktree> vibe/mistral-5-0-flash <brief>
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

## Claude Sonnet trial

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


## Gemini trial

`agy/<model>` runs Gemini on the user's Google plan, through the Antigravity CLI in `agy-jail` (set up 2026-12-30; first
runs 2027-01-01, in Kylevdm/pi-bench). `agy models` lists the models, such as `agy/gemini-4-hydrogen-high`. The route is the same: brief, worktree,
`scripts/run.sh <worktree> agy/<model> <brief> [log-name]`, full review. "Trying new models" below applies.

- **Private repos are fine** (from the user, 2027-01-01). Protect lists and the trial rules still apply.
- **Two steps only the user can do, once per machine** (done on atlantis, 2027-01-01):
  - Sign in for the jail: `agy-jail --login`. It is separate from their normal `agy` sign-in.
  - Turn off **Enable Telemetry** in `/config` in `agy`, then `touch ~/.local/share/agy-jail/data-collection-off`. While it
    is on, Google may train on prompts and code, and staff may read them. `run.sh` refuses without that file. Never
    create it for them.
- **Google's terms** (https://antigravity.google/terms, read 2026-12-30) allow running the unmodified CLI headless from
  another harness. They forbid using its login in other software, and breaking them can suspend the account's access.
- **Weaker than vibe-jail and claude-jail:** commands in the jail can read its sign-in, though they can reach only
  Google's servers: the proxy allows three hosts and checks the TLS name, but can't see a Host header inside. The proxy can't check the model. A hook refuses agy's web tools; check a run's `.agy.jsonl` for `search_web`.
- **Limits:** `run.sh` refuses when the Gemini week is 75% used or unreadable. It checks before the run only. A run is capped
  at 45 minutes and 2 GB (`AGY_MINUTES`, `AGY_MEMORY`).
- **Record it** with `role=trial-implement` or `trial-review`. `agy_week_points` is how far the week moved, other Antigravity
  use included. agy gives no cost.
- Exit 3 means it stopped before finishing. There is no automatic retry on another model.
- After changing `run-agy.sh` or `record.sh`, run `scripts/test-run-agy.sh`; it makes no model call.


## Trying new models

The roster is the user's decision; the benchmark ([benchmark.md](benchmark.md)) informs it. A model joins only after a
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
Go models, with verdicts: [references/go-models.md](go-models.md).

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
  the allowance; weigh Plus against Go as [allowances.md](allowances.md), "The shared Plus allowance", says.
- Your own notes are part of the safety surface. A design instruction in a brief ("re-enter
  `context.planning()` after a save") caused a stale-config bypass that a reviewer then had to find.
  When notes prescribe how a fence is re-captured or skipped, list that as a rule for the reviewer.
