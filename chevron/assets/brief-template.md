# Task: <one line — issue #N title>

You are working in a git worktree of <repo> on branch <branch>, cut from <default branch>.
You cannot commit, push, use `gh`, install packages or reach the network; the orchestrator does
those. Leave your changes uncommitted in the working tree.

## Conventions
Read <AGENTS.md / CLAUDE.md / CONTRIBUTING.md> first and follow it. <Anything about this repo the
file doesn't say: test layout, naming, error-handling idiom.>

## The issue
<Paste the issue text verbatim. The jail can't fetch it.>

## Evidence you can't fetch
<Live payloads, API response shapes, log excerpts, the line numbers you already found. Say where
each came from. Omit the section if there is none.
Cite `file:line` for every statement about what the existing code does, after reading that line; a
statement you can't cite goes in as a question for the delegate to check.
For every wire layout, add up its bytes and write the total beside the frame's limit (8 for classic CAN);
a layout that doesn't fit goes in as an open question, with "leave it out" as the instruction.>

## Scope
- Change: <files/modules expected to change>.
- Do not touch: <files outside scope; protected paths are read-only anyway and writes will fail>.
- Out of scope: <related issues to leave alone, with numbers>.

## Safety properties you must preserve
<Name every existing fail-closed path, guard, refusal or validation the change sits next to,
with file:line. For each, say what "preserved" means: e.g. "`supply_guard.check()` still refuses
when the reading is stale (ha_spark/energy/supply_guard.py:88); do not add a fallback that
proceeds". If the fix seems to require relaxing one, stop and explain why in your final message
instead of relaxing it.>

## Edge cases to handle
<Keep the lines that fit the inputs this change reads, and say what should happen for each: which error
type, which fallback, or "can't occur, because …". Delete the rest. Hidden faults in otherwise passing
work have mostly been here.>
- Numbers: huge integers (`10**400` overflows a float), infinity, NaN, zero, negative, exact limits, rounding.
- Dates and times: extreme years, missing timezone, clock changes, the ends of a range.
- Wrong types and shapes: null, text where a number belongs, a list where an object belongs, a missing key.
- Empty input: an empty string, an empty flag value, no rows, sources that don't overlap.
- Interruption: cancelled or stopped part-way, twice in a row, between a delete and its replacement.

## Done means
- <Behaviour that must now hold.>
- Tests: add or update tests that pin the new behaviour AND the preserved safety properties and edge cases above.
  Do not delete or weaken existing assertions.
- Gates, all passing: `<lint cmd>`, `<typecheck cmd>`, `<test cmd>`.
- Checks the jail can't run, which the orchestrator runs instead: <each one, such as tests that need
  an environment the jail doesn't mount, or starting the app; or "none". Fill this in before picking
  pi: if the fix can only be proved by one of these, do the task yourself>.

## Final message
Summarise: what changed (files), why, the gate results with counts, anything you were unsure of,
and anything you deliberately left alone.
