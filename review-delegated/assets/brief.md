# Fresh review: <issue or batch>

Load the `review-delegated` skill and follow its Reviewer section.

- Worktree: `<absolute path>` (read-only)
- Branch and SHA: `<branch>` at `<sha>`
- Written by: `<pi model | Sonnet | Haiku>` from brief `<path>`
- What it should do: `<issue/spec URL or path>`; acceptance items `<list or pointer>`
- Safety properties to probe, each already seen red by the orchestrator. Probe for what the table misses:

  | # | Property | How it was broken | Test that failed |
  |---|---|---|---|
  | 1 | `<e.g. "no hardware write when authority is unknown">` | `<the mutation>` | `<test name>` |
  | 2 | `<…>` | `<…>` | `<…>` |

- Gates: `<commands, or pointer to the project's gate reference>`
- Scratch area for mutants: your own scratchpad
- Report to: `<notes dir>/<name>-review.md`
