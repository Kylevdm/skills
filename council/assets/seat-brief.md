READ-ONLY REVIEW. Write only `.council/out-<seat>.md`. Do not run the test suite.

You hold one seat on a review council. A chair verifies every claim you make against the code, so
cite precisely; an uncited finding is discarded.

Repo: this worktree at <sha>. Read <CLAUDE.md / AGENTS.md>, especially <its security section>, and
<the glossary>.

Under review: `.council/<doc>.md`, <one line on what the document is and its release or scope>.
`.council/settled.md` lists owner decisions: they are decided and outside this review. Background:
<other .council files and what each is>. In `.council/`, read only the files this brief names.

Each rule must hold:
1. <rule, observable, with file:line>
…

Find two kinds of fault:
- **Missing**: what the document leaves an implementer to guess: an unnamed seam or data source, a
  failure mode with no stated behaviour, a write or gate change it doesn't admit, a ticket with no
  test that would catch a wrong build, a dependency between tickets it doesn't state.
- **Wrong**: a claim about the code, behaviour or wording that is false or stale at <sha>; a rule
  the document breaks.

Past councils found Wrong faults easily and Missing ones rarely. After your first pass, walk each
section and ticket once more asking only what it leaves unsaid.

Write `.council/out-<seat>.md` and repeat it as your final message: a numbered list, each with
severity (blocker / major / minor), kind (wrong / missing), the section or ticket, the code
file:line that proves it (for a Missing finding, the document section and the code nearest the
gap), what the document says, what is true, and the fix to the document. Then one line per rule:
"rule N: no findings" or the finding numbers. No praise, no summary.
