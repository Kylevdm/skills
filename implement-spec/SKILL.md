---
name: implement-spec
description: Implement a spec and its tickets on one integration branch, with every ticket built through pi-delegate's lanes and reviewed fresh before it merges. Run after /to-spec and /to-tickets.
disable-model-invocation: true
---

# Implement a spec

Forked from Matt Pocock's `implement-spec` ([UPSTREAM.md](UPSTREAM.md)). His version builds with Claude subagents; this
one keeps his task graph and sends the building through `pi-delegate`.

The goal is the entire spec implemented on a single **integration branch**, with every ticket closed by the PR that
merges it. You orchestrate: read, route, brief, review, land. Delegates build.

The tickets are a **task graph**, not a list: their "Blocked by" links and sub-issues say what waits on what. A ticket
is on the **frontier** when everything it is blocked by has landed on the integration branch. Keep the frontier
moving: launch a ticket as soon as it joins the frontier, rather than waiting for a whole wave.

Communicate through **context pointers**: to the spec, the tickets, the notes directory and earlier commits. A brief
points at material; it copies only what the jail can't fetch.

The mechanics (layout, `brief.sh`, `run.sh`, `land.sh`, carry-forward, the allowance) live in `pi-delegate`'s
[references/batch.md](../pi-delegate/references/batch.md). Read it, and `pi-delegate`'s SKILL.md, before step 1. The
steps below say what this skill adds to it.

## Steps

1. **Map the graph.** Read the spec and every ticket from GitHub (`gh issue view`, with sub-issues and "Blocked by").
   Pick a lane for each ticket with `route-work`, then show the owner the graph and the lanes once. That is the only
   confirmation before the first launch. Done when every ticket has a lane, a model and its blockers listed, and the
   owner has answered.

2. **Explore once, for everyone.** Where the tickets need code reading or outside docs, send one read-only exploration
   run to `vibe/mistral-5-0-flash` in `vibe-jail` (it may read private repos), writing its findings to the batch's
   `<spec>-notes/explore.md`. Each ticket's `notes-<N>.md` then points at it. Skip this when the tickets already carry
   the evidence. Done when every fact a brief needs is in the notes directory or the ticket.

3. **Open the integration branch**, as batch.md section 1. After the first ticket lands, open a draft PR from it with
   `Closes #<N>` for the spec and every ticket, so the owner can follow progress from any device. With "hold the PR",
   leave the PR until the owner approves.

4. **Build the frontier.** For each frontier ticket: worktree from the integration branch tip, brief from the batch
   preamble (it requires red-green-refactor), then run it in its lane. Run as many in parallel as the allowances and
   the host allow: on a host short of memory, one at a time. Hands-on work, debugging included, goes to the lane. You fix a gap
   yourself only when it is smaller than its brief.

5. **Land each ticket.** Review it as batch.md section 3, then land it with `land.sh`, which merges and gates. Done
   for a ticket when it is merged on the integration branch with its gates at exit 0 and its benchmark record has an
   outcome. Then recompute the frontier and go back to step 4 for any ticket that joined it.

6. **Review the whole branch.** When every ticket has landed, run batch.md section 4's two reviews of
   `git diff origin/<default>...<integration branch>`, then a fresh review of the same SHA with `review-delegated`.
   Fixes go back through the lane that wrote the code, and the fix diff gets its own fresh review. Done when the fresh
   review says **ship** on the SHA that will merge.

7. **Hand it over.** Rewrite the draft PR body with the closing lines kept: what changed, per-ticket model and cost,
   what the reviews found and how it was fixed. Add the review reports as PR comments, mark the PR ready and tell the
   owner. Merging is the owner's call.

8. **Clean up**, as batch.md section 5, once the PR is merged or abandoned.
