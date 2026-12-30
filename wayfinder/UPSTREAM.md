# Upstream

This skill is forked from `skills/engineering/wayfinder/SKILL.md` in
[mattpocock/skills](https://github.com/mattpocock/skills), at commit
`558baad362af1352fb24c7998d758ba15ed8d581` (2026-12-28).

## What changed

- Research tickets go to a jailed Vibe or OpenCode Go run on sources the session fetches first
  (`references/research.md`), not to Claude subagents, except for open-ended searching.
- "Next" is checked against the map's Destination when a ticket is chosen and again when the session ends; off-route
  work and a stale Destination are named to the user (the On-route section).
- `agents/openai.yaml` is upstream's, unchanged: it keeps Codex from starting the skill unasked.
- The rest is upstream's text, unchanged, so that later upstream changes are easy to compare.

## Taking upstream changes

```sh
gh api 'repos/mattpocock/skills/compare/558baad362af1352fb24c7998d758ba15ed8d581...main' \
  --jq '.files[] | select(.filename | test("wayfinder")) | .filename'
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
