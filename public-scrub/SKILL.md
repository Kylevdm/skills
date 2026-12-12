---
name: public-scrub
description: Scrub household and identifying details from text or code before it leaves private hands. Use before posting an issue, PR, comment, commit or release notes to a public repo, or sending a brief to a free-tier model.
---

# Public scrub

Anything posted to a public repo is public for good: GitHub keeps edit history, and free-tier
models may keep prompts. Scrub before it goes, not after.

## 1. Check the destination

`gh repo view <owner/repo> --json visibility -q .visibility`. A `PUBLIC` repo, or a free-tier
model, needs the sweep. Treat a repo you can't check as public.

## 2. Sweep

Check the draft, every file it points to, and for code, the diff, for each of these:

- household device names, companion-app and notify service names (`mobile_app_<name>`)
- meter MPANs and serials, supplier device GUIDs, charger and inverter serials, including inside
  entity ids
- IP addresses and hostnames: LAN, Tailscale, gateways
- the owner's name, email and address
- tokens, API keys, anything from `.env`

The real values live only in private memory (`~/agent-memory`). Grep the draft for them by
reading them from there. Never copy them into the skill, the draft or a command that is logged
publicly. A quick pattern pass catches the shapes:

```bash
grep -nE '([0-9]{1,3}\.){3}[0-9]{1,3}|\b[0-9]{13}\b|[0-9a-f]{8}-[0-9a-f]{4}-|mobile_app_[a-z0-9_]+' <file>
```

## 3. Replace

Use placeholders: `mobile_app_<device>`, `<gateway-ip>`, MPAN `1000000000001`, a fake GUID. In tests,
use fake values that keep the real shape.

Done when the grep against every private value and the pattern pass both return nothing you can't
explain.

## Already public

A comment, issue or PR body that went out with a detail: delete it and post a clean one rather
than editing it, since an edit leaves the old text in history. A detail in pushed git history:
stop and tell the owner. A history rewrite and force-push is the owner's call.
