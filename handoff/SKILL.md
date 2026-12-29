---
name: handoff
description: End a session's job. Write a dated handoff note to the project's agent-memory wiki, point next-session at it, run a short check, and print the prompt for the next session. Use when a job is done and the session should stop, or when the owner says "handoff" or "hand over".
argument-hint: "What will the next session be used for?"
---

# Handoff

Forked from Matt Pocock's `handoff` ([UPSTREAM.md](UPSTREAM.md)). His version writes the note to the temp directory.
This one writes it to private memory, which syncs between machines, and closes the session's job properly.

One job per session: when the job is done, hand over and stop. Don't start a second job here.

If the owner passed an argument, it says what the next session is for. Shape the note for that.

## 1. Find the place

- **Project:** the repo the job was in, named after the main checkout (not a worktree's folder). Work across several
  repos, or on the workflow itself, goes to `portfolio`.
- **Folder:** `~/agent-memory/<project>/wiki/`. Read `~/agent-memory/AGENTS.md` first and follow it. If the project has
  no folder, ask the owner before creating one. If there is no `~/agent-memory` at all, fall back to `$TMPDIR` (else
  `/tmp`), and say in the final message that the note won't sync.
- **File:** `handoff-<YYYY-MM-DD>.md`, using today's UTC date. If that file is already there for another job, add a
  letter (`handoff-<date>b.md`). If it is there for the same job, write the new state into it in place.
- **Previous note:** find the job's last handoff (from the `next-session` memory or the wiki index). The new note
  supersedes it. Don't prepend "Update" paragraphs to the old one: a fresh note is cheaper for the next session to read.

## 2. Short check

Before writing the note, sweep the loose ends that a cleared session would lose. These are a subset of `check`
(`../check/SKILL.md`). Check each one against evidence, not memory of the session:

- **Unpublished work:** `git status` and unpushed commits in the main checkout and in every worktree the job used.
- **Running things:** background jobs, servers, watchers and tunnels this session started. Also files in scratch or
  `/tmp` that hold the only copy of something the note will point at: move them into the wiki or a worktree first.
- **Promises:** anything you told the owner you would do that hasn't happened.
- **Stale memory:** memory lines this session made wrong (a status that moved, a "next" that's done).

Report the loose ends in a short numbered list, each with its evidence and the action you propose, and fix what the
owner approves. If the owner isn't there to answer, fix nothing outward-facing. List the loose ends in the note under
"Loose ends" instead. A clean sweep gets one line: "Check: nothing loose".

## 3. Write the note

Start with the date and time written (UTC) and the machine it was written on. Then tell the next agent that every
claim was true then but may have moved on: check branches, PRs and issues before acting on them.

Then, in this order and briefly:

- **Supersedes:** a link to the previous note, if there is one.
- **State:** what is done, with PR numbers, commit SHAs and branch names. Say what was verified and how, and mark
  anything only assumed as assumed.
- **Next:** the first step, concrete enough to start without asking. Then what follows it, in order.
- **Waiting on the owner:** PRs, questions and approvals, each with its link.
- **Loose ends:** from step 2, if any were left.
- **Suggested skills:** which skills the next session should load.

Reference specs, plans, ADRs, issues, commits and diffs by path or URL. Don't copy them in. Keep the note a small
fraction of the conversation. Never write a password, token, key or other credential.

## 4. Update the pointers

- **`next-session` memory:** in the session's memory folder, change only this job's line. It should name the new note
  and the next step. Update the date in its description and its line in `MEMORY.md`. Leave other jobs' lines alone. If
  there is no such memory, create one with one line per job.
- **Standing plan:** if the job follows a numbered plan in a wiki note (a `handover-*.md`), mark the item done and say
  which item is next.
- **Wiki index:** if the project's wiki has an `index.md` that lists handoffs, add the new note.
- **Sync:** commit and push `~/agent-memory` as its `AGENTS.md` says.

## 5. Print the prompt and stop

End with a prompt the owner can paste into a fresh session, in a code block, naming the note by its full path and
the first step. For example:

```text
Read ~/agent-memory/<project>/wiki/handoff-<date>.md and do <first step>.
```

Then one line on what is waiting on the owner, if anything. Then stop.
