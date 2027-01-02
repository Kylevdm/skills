---
name: chevron
description: Delegate coding work to cheaper models through pi inside pi-jail (or Mistral Vibe inside vibe-jail, or Claude Sonnet inside claude-jail), while Claude stays the orchestrator that plans, briefs, reviews every diff, runs the gates and commits. Use when the user says "delegate #N", "send #N to pi", "delegate to gpt/glm/kimi/vibe/sonnet", "bake off #N", "delegate spec #N" or a whole map's tickets, "pi-jail", "hold the PR", or asks to hand an issue, fix, test-writing job or second-opinion review to another model to save Claude usage. Also use when deciding unprompted whether a task should be delegated or done directly.
---

# chevron: pi delegation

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
| "delegate #N to vibe / mistral" | Same, with `vibe/mistral-5-0-flash`; see [references/roster.md](references/roster.md) |
| "delegate #N to sonnet" | Same, with `claude/claude-sonnet-5-6`; see [references/roster.md](references/roster.md) |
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
| Large tickets in a batch; second-opinion reviews | `openai/gpt-6.2-sol` (ChatGPT Plus quota) |
| Mechanical edits, writing tests, lint/type fix-ups | `opencode-go/deepseek-v4.1-flash` (Go, $100) |
| Single large (L), complex or design-heavy tickets, not high risk | `claude/claude-sonnet-5-6` until its five-ticket trial is done (see references/roster.md); gpt-6.2-sol is the fallback, and takes them all afterwards unless the user decides otherwise |
| High-risk or protect-listed tickets | gpt-6.2-sol, with an astra review |
| Cheap sweeps and extra reviews | `opencode-go/deepseek-v4.1-flash` (Go, $100) |
| Throwaway prototypes | `opencode-go/deepseek-v4.1-flash` (Go, $100) |

Hard rules (the reasons and dates are in [references/roster.md](references/roster.md)):

- **Never** `openai/gpt-6-sol`, `openai/gpt-6.1-sol`, `openai/gpt-6-astra` or `openai/gpt-6.2-astra`;
  `opencode-go/glm-5.2` (retired, returns 410); direct `deepseek/*` (paid credits; Go serves the same
  models); `opencode-go/deepseek-v4.1-flash-fast` (a $20 limit); any `*-contributor` Go model (the
  vendor trains on every prompt). The luna model runs only as `openai/gpt-6-luna`.
- **Avoid unless asked** any Go model with a $15 monthly limit (see
  [assets/go-limits.tsv](assets/go-limits.tsv)). `scripts/run.sh` refuses them;
  `PI_DELEGATE_ALLOW_LOW_LIMIT=1` overrides when the user asked. Qwen3.7 Plus stays off the roster.
  GLM-5.3 has a $200 promotion; when it ends, set it back to 15 in go-limits.tsv and give its row to
  `opencode-go/glm-5.3-flash`.
- **Nothing grades itself.** The primary safety reviewer is a Plus model that didn't write the code:
  `openai/gpt-6.3-astra` reviews gpt-6.2-sol's work; gpt-6.2-sol reviews astra's and the Go models'.
  `opencode-go/deepseek-v4.1-flash` is the cheap extra reviewer. Follow-up fixes from review go to
  sol or astra in a brief, unless the brief costs about as much as the fix or the code is protect-listed.
- **Two Plus accounts**, `openai` and `openai-plus2`, but `pi-jail` takes only `openai` for now: plus2's login
  hasn't been tested with its proxy (from the user, 2027-01-02). Once it is, alternate between runs, put parallel
  runs on different accounts, and keep at least half of plus2's window free.
- **Pace before you launch.** Go and Vibe runs: `scripts/bench.sh --window`, pace by the month, never by
  the run records. Plus batches: read both weekly windows first. The rules are in
  [references/allowances.md](references/allowances.md); Vibe's are in roster.md, "Mistral Vibe".
- **Mistral Vibe** (`vibe/…`) runs in `vibe-jail`, and the **Claude Sonnet trial**
  (`claude/claude-sonnet-5-6`) in `claude-jail`: five tickets, each reviewed by a Plus model too, then
  stop and show the user the numbers. Read their sections in roster.md before a run on either.
- **Gemini** (`agy/…`, Google's Antigravity CLI in `agy-jail`) is not on the roster: only when the user asks for it.
  Read roster.md, "Gemini trial", first.
- **New models** join only after a trial and on the user's say-so: roster.md, "Trying new models".
  Research on the other Go models: [references/go-models.md](references/go-models.md).
- Pass `--model` every time.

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

Every repo needs a protect list; without one no jail starts and `run.sh` exits 2. `pi-jail --policy <checkout>` prints
the list in use, or names the file that is missing: `~/.config/pi-jail/protect/<owner>/<repo>` in lower case, from the GitHub
address of `origin`, so moved, renamed and fresh checkouts share it. For a new repo, propose a list to the user (hardware
control, safety guards, auth, release notes) and write it once they agree: one path per line relative to the repo root,
trailing `/` for a directory, `#` comments allowed. If nothing needs protecting, it says `none`; never write that without asking.
The list must be a plain file, not a link, and the worktree one that its repo knows (after moving one: `git worktree repair`).

When a ticket must change a protected path, the default is to do that part yourself: delegate the
rest and tell the delegate the protected file is read-only. Lift a protect entry only when the user
agrees, for one run: copy the list (`pi-jail --policy` names it) to `<worktree-dir>/protect-<repo>.orig`,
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
don't retry. Move the run to `openai/gpt-6.2-sol` (Plus quota) if it suits the task, or tell the user
when the window resets and ask.

A Plus run that dies on a connect timeout (`UND_ERR_CONNECT_TIMEOUT`) or a usage-limit error is
retried once by `run.sh` on the other Plus account, logged as `<log>-retry`, with a "Previous attempt"
note added to the brief. `run.sh` skips an account that `pi-jail --check` refuses, which for now is always `openai-plus2`. When no Plus account
is left after a usage limit (not a timeout), it moves the run to
`opencode-go/glm-5.3` (`<log>-go`, or `<log>-retry-go` after a retry) while the Go window has room (last 5 hours under 15%, month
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

1. Run the project's gates yourself, with `TMPDIR=/tmp` (a long temp path fails Unix-socket tests).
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
recent ones) before anything else, while the review is fresh. See "Benchmark" below and [references/benchmark.md](references/benchmark.md).

Tell the user: what changed, your concerns, which safety properties you probed and how, wall time,
and allowance used (OpenCode Go spend per model; OpenAI cost figures are notional because Plus is
flat-rate). Then commit and open the PR from the worktree, unless they said "hold the PR".

### 6. Clean up

Once the PR is merged or abandoned, remove its worktree (`git worktree remove <path>`, then
`git branch -d <branch>`). Keep the logs and briefs; they are the cost record. At the start of each
new delegation, run `git -C <repo> worktree list` and offer to remove any worktree whose branch is
already on the default branch and has a clean status.

## Benchmark

Every run `run.sh` launches appends an anonymised record to `~/.local/share/pi-delegate/runs.jsonl`.
After review, set the outcome with `scripts/record.sh set <id> …`; the fields (`outcome`, `cause`,
`size`, `risk`, `safety_relaxed`, `defects`, the review `findings_*`, `group`), the scores and
`bench.sh --matrix` are in [references/benchmark.md](references/benchmark.md). Read it before you
record a run. A field you can't establish stays unset; never guess. `safety_relaxed=true` whenever the
delegate loosened, bypassed or dropped a guard, even if you caught it.

## Safety: don't weaken

- The jail ships in [jail/](jail/): the four jails, the `jail_files.py` they share, the two pi guard extensions and some protect lists.
  `jail/install.sh` copies them into place on a new machine (it needs `bwrap` and pi in
  `~/.pi/agent/bin`). Change them here and reinstall, so every machine runs the same guards (`--force` replaces
  the programs, but only adds to a machine's protect lists). If
  `pi-jail` is missing, install it before delegating; never fall back to bare `pi`.
- After changing `pi-jail`, run `jail/test-pi-jail.sh`. It looks around inside the jail, then runs pi there with fake
  logins and a stand-in provider; exit 2 means it couldn't tell. Run it after a pi update too: it fails if pi's requests
  no longer fit the proxy.
- `vibe-jail` has `pi-jail`'s file rules, protect lists, closed network and proxy. pi's command gate doesn't
  run there; having no network, no credentials and a read-only git directory does that job. After
  changing it, run `jail/test-vibe-jail.sh`. Never run `vibe` outside it on delegated work.
- `claude-jail` does the same for Claude Code, for the Sonnet trial and benchmark contestants. Never run `claude` outside it
  on delegated work. Its proxy also refuses the API's own web tools, URL sources and MCP servers, since those would
  reach the internet from a jail without a network. After changing it, run `jail/test-claude-jail.sh`.
- `agy-jail` does it for Google's Antigravity CLI, with one difference: the login is inside. Google bars other software from
  using an Antigravity login, so don't "fix" this with a proxy that adds the token. It uses its own sign-in, and its only way
  out is a tunnel to four Google hosts (www.googleapis.com among them, which agy needs for an account check before each run). Never run `agy` outside it on delegated work. After changing it, run `jail/test-agy-jail.sh`.
- pi has no sandbox and no approval prompts. Delegation always goes through `pi-jail`, never bare
  `pi` with tools in a real repo.
- pi-jail (bubblewrap) needs a linked worktree. It starts from an empty machine and adds `/usr` and a short list of `/etc` files
  (`ETC` in `jail/jail_files.py`), read-only: no `/var`, `/opt`, `/snap` or `/sys`. If a tool is missing something, add that one file there, not
  its folder. A run can still read the repo's whole git history, and seats that share a worktree can read each other's files. It hides `~/.ssh`, `~/.config/gh`, `~/.claude`,
  `~/.codex`, the main checkout and the host sockets in `/run` (Docker, D-Bus); makes `.env*`
  unreadable and the git dir read-only (no commits); mounts pi itself, its extensions and settings
  read-only, and gives each run a new agent folder; clears the environment.
- **No network and no login in pi-jail.** A proxy outside adds the login and passes only calls for the one model
  chosen at the start, so `/model` can't switch. A local model (provider `ollama` in
  `~/.pi/agent/models.json`) goes only to the server at `127.0.0.1:18099`, with no login. pi, run outside by the proxy, renews
  the ChatGPT login. `pi-jail --check <provider/model>` says whether a model is taken. Calls and refusals, without
  content, are in `~/.cache/pi-jail/proxy.log`: look there when a run ends on a `pi-jail:` error.
- **Limits** in pi-jail: 2 GB of memory, 512 processes, and 45 minutes unless it is interactive (exit 124). Raise one
  for a run with `PI_JAIL_MEMORY=4G`, `PI_JAIL_TASKS` or `PI_JAIL_MINUTES`. They need a systemd user session; without it nothing starts.
- All four jails refuse (exit 2) a worktree where a protected path or `.env*` file has a second way in: the path is or runs through a symlink, or the file (also one inside a protected folder) has a hard link. So `.env` linked to `.env.example` is refused too. Not hidden: `.env*` files under `node_modules`, and the target of an `.env*` symlink that leads out of the worktree, if the jail shows that file anyway. Look at what put it there before removing it.
  The check, like all file rules, is in `jail/jail_files.py`. After changing that file, run all four jail tests and `jail/test-policy.sh`.
- Protected paths are enforced twice: read-only mounts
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
