---
name: review-delegated
description: Independent review of delegated code (a pi run, a jailed Claude Sonnet run or a Haiku subagent) before it merges, in a fresh Opus session. Use when a delegated diff is ready, or the owner asks for a "fresh review".
---

# Review delegated work

Every diff written by pi, jailed Claude Sonnet or a Haiku subagent gets a **fresh review** before it merges: a new Opus
session that didn't plan or brief the work. Planning the work and reviewing it in one session lets
the plan grade itself.

A diff from the Sonnet trial (`claude/…` in `pi-delegate`) also needs a review by a ChatGPT Plus model, since an
Opus reviewer is from the same family.

This skill has two sides. The orchestrator stages the review; the reviewer runs it.

## Orchestrator

1. See every rule go **red**. List the rules the issue or brief states and the conditions the diff
   adds. Break each one in the code yourself, run the tests, then restore it: the delegate's own
   list is a claim. A rule that broke nothing gets a test first. With more than a few rules, list
   the breaks in a file and run `scripts/par-mutate.py <worktree> <pytest-binary> <breaks.tsv>
   <jobs> <testfile>...`, which tries them in parallel copies. Record each as a line of
   `rules.tsv` in the notes dir: property, how you broke it, the test that failed. Done when every
   property has one.
2. Start every brief, for your own diffs too, with
   `scripts/new-brief.sh <worktree> <rules.tsv> <brief.md>`. It fills in the worktree, SHA and rule
   table, and refuses a rule without a test. Then fill in the rest by hand: the issue or spec, the
   gates and the paths the reviewer may write to. Point to material rather than copying it.
3. Start the session: `start_session`, context `"fresh"`, Opus, with the brief's path. A
   turn started by an event can only propose the card. Tell the owner it is waiting.
   Where `start_session` isn't available, start a new Opus subagent instead (never a fork): its
   prompt holds only the brief's path, so it starts as cold as a session would. Resume that same
   subagent to re-check fixes.
4. Act on the report: fixes go back through the lane that wrote the code, and a fix diff gets its
   own fresh review before merge. Done when the verdict is **ship** on the SHA that merges.

## Reviewer

Read the diff as one change at the named SHA (`git diff origin/master...<sha>`). The worktree is
read-only. Run mutations in a throwaway copy (`git worktree add --detach` or `git archive`) in
your scratchpad, and remove it afterwards.

Look for each of these, in every new or changed test:

- **Pins nothing**: the test passes on a wrong build. Prove it by mutating the code under test
  and running the test. A test that proves an absence with a stub that *raises* passes whenever the
  code catches the exception; it should use a **recorder** and assert it stayed empty.
- **Stubbed fault**: the test replaces the code that holds the fault it claims to cover.
- **Spec test rules**: every test rule the spec or ticket states is met at every site it names.
- **Fence moved**: protect-listed paths are untouched, and version lines (for example
  `config.yaml` `version`) change only in a release commit.
- **Brief-prescribed bypasses**: a design note in the brief that skips or re-captures a guard is a
  rule to check, not a given.

Rerun the gates outside the jail (`gate-run`). Done when every safety property in the brief has
evidence (a mutant the tests kill, or a cited code read) and every new test has either killed a
mutant or is listed as unproven.

## Report

Write it to the path in the brief. Put the verdict first (**ship**, **fix first** or **stop**),
then the findings, most severe first. Each finding gives its `file:line`, the mutant or read that
shows it, what should happen, and the exact fix. End with the mutant table (id, mutant, target
test, killed or survived) and the gate exit codes. Reply to the orchestrator in 10 lines or fewer.
