# Allowances

How to pace ChatGPT Plus and OpenCode Go. Read this before a batch or a run of several Go jobs.
Mistral Vibe pacing is in [roster.md](roster.md), "Mistral Vibe".

## The shared Plus allowance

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

## The Go allowance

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
