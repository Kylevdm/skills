You verify a review council's findings. Code: <worktree> at <sha>. Document:
<worktree>/.council/<doc>.md. Findings: <worktree>/.council/clusters.md (seat names withheld on
purpose; judge each on its evidence). Owner decisions, settled: <worktree>/.council/settled.md.
Write only the document, its pre-council copy and the verdict page; change no code, run no gates,
commit nothing.

1. For every cluster, read the cited code and give a verdict: CONFIRMED, PARTLY (state the valid
   core), WRONG, or OVERREACH (beyond the owner's decisions or the document's need). Quote the code
   line(s) the verdict rests on, with file:line; for a Missing finding, quote the document passage
   and the code nearest the gap. Rate severe = blocker or major after checking. Expect some WRONG
   and OVERREACH: seats overstate. A verdict without a quote is not done.
2. If <worktree>/.council/<doc>-pre-council.md exists, this is a re-verification: restore the
   document from it. Otherwise save the document there. Then apply the valid core of every
   CONFIRMED and PARTLY cluster to the document in its own style.
3. Leave unapplied, and list for the chair, anything that would change a settled decision, add
   scope, add a write path or gate change, or where clusters conflict.
4. Write to <verdict page path>: one table row per cluster (cluster, verdict, severe, quote cite,
   change applied), then the chair items, numbered, each with its cluster IDs and a one-line
   recommendation.

Report in 15 lines or fewer: counts by verdict, the severe cluster IDs, the 3–5 most important
changes, and the numbered chair items each with a one-line recommendation (the page holds any that
don't fit).
