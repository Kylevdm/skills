# Upstream

This skill is forked from `skills/productivity/handoff/SKILL.md` in
[mattpocock/skills](https://github.com/mattpocock/skills), at commit
`558baad362af1352fb24c7998d758ba15ed8d581` (2026-12-28).

## What changed

- The note goes to the project's `~/agent-memory/<project>/wiki/handoff-<date>.md`, which syncs between machines,
  not the temp directory, which doesn't. Temp is only the fallback when there is no `~/agent-memory`.
- A short `check` sweep (unpublished work, running things, promises, stale memory) runs before the note is written.
- The `next-session` memory, any standing plan and the wiki index are updated to point at the new note.
- It ends by printing a prompt for the next session, and the session stops there (one job per session).
- The note has a fixed order: supersedes, state, next, waiting on the owner, loose ends, suggested skills.
- The model may invoke it when a job is done: `disable-model-invocation` is dropped.
- Upstream's `agents/openai.yaml` isn't carried over.
- Kept from upstream: the dated header and its warning to check state before acting, suggested skills, references
  instead of copies, redaction, and the argument that says what the next session is for.

## Taking upstream changes

```sh
gh api 'repos/mattpocock/skills/compare/558baad362af1352fb24c7998d758ba15ed8d581...main' \
  --jq '.files[] | select(.filename | test("handoff")) | .filename'
```

Read what changed, take only what fits, then update the commit above.

## Licence

MIT License

Copyright (c) 2026 Matt Pocock

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
