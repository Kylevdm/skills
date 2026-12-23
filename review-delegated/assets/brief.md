# Fresh review: <issue or batch>

Load the `review-delegated` skill and follow its Reviewer section.

- Worktree: `<absolute path>` (read-only)
- Branch and SHA: `<branch>` at `<sha>`
- Written by: `<pi model | Haiku>` from brief `<path>`
- What it should do: `<issue/spec URL or path>`; acceptance items `<list or pointer>`
- Safety properties to probe:
  1. `<property, e.g. "no hardware write when authority is unknown">`
  2. `<…>`
- Rules already seen red: `<rule: the test that failed with it broken>`; probe for what this list misses
- Gates: `<commands, or pointer to the project's gate reference>`
- Scratch area for mutants: your own scratchpad
- Report to: `<notes dir>/<name>-review.md`
