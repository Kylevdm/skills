# Fog ledger

Fog is the dim view ahead of an active map: in-scope areas you can tell are coming but cannot yet phrase sharply enough to ticket. The map's **Not yet specified** section is the store for active-map fog. This ledger is the live index across maps and sessions.

Last swept: 2026-09-24.

## Where to put things

| It is… | It goes… |
| --- | --- |
| Unsharp and in scope for an active map | That map's **Not yet specified** |
| Sharp enough to state as a question | A ticket on its map, even if blocked |
| Already decided | The map's **Decisions so far**, linking the resolution |
| Past one map's destination but wanted and owned by no current map | **Deferred efforts** |
| Conditional, within a closing map's destination, unowned, and not triggered | Mark **CARRIED** on the map and index it under **Carried** |
| A random wanted idea with no source map or owner | **Deferred efforts** |

Closing a map requires marking every patch in **Not yet specified**:

- **ANSWERED** — current evidence resolved it; state and link the answer.
- **REHOMED** — another map, ticket, or scope owns it; link the owner.
- **CARRIED** — still within the destination, still unowned, and its trigger did not fire; preserve the human's rationale and index it below.

A patch that blocks the destination prevents closure. Work explicitly beyond the destination is never Carried.

Every live row states what it is, cites where it touches the build when applicable, and names the observable event that makes it ready for owned work. `Trigger: none yet` is valid.

## Carried

Live conditional fog from closed maps, grouped by the map that raised it.

<!--
### From [Map title](map link) (closed)

| Patch | Trigger |
| --- | --- |
| What remains unknown, with evidence such as `path:line` or a linked issue | Observable trigger, or none yet |
-->

## Triaged

Closed maps whose **Not yet specified** patches are all marked. Record maps with zero patches too.

<!-- - [Map title](map link) — triaged YYYY-MM-DD: 0 ANSWERED, 0 REHOMED, 0 CARRIED. -->

## Deferred efforts

Wanted work outside every current map's destination and owned by nobody. An idea that never came from a map belongs here too. Group into subject subsections once there are enough entries to scan; other entries then refer to them by name.

<!--
### Subject

- **What it is.** Where it already touches the build, with evidence, when applicable.
  Which maps rule it out of scope, and what raised it. Trigger: none yet.
-->

- **JEV as a routing classifier for chevron.** `jev-1.13-free` (OpenCode free tier, provider
  `opencode`, not configured in pi) is a judgment and classification model, not a code generator
  (https://docs.typesafe.ai/model-jaggedness/jev-1.13). It might label a ticket's task type and size
  for routing, or filter files relevant to a brief. Raised while grilling the chevron batch
  route, 2026-10-20; `chevron/SKILL.md` rules it out for delegation. Needs the user's call on
  sending private repo text to a free tier. Trigger: `bench.sh` shows task type or size changes which
  model wins, and labelling moves out of the orchestrator's context into something unattended.

### agy-jail

- **Open www.googleapis.com only while agy starts.** agy 1.6.7 checks the account at
  `oauth2/v2/userinfo` before each run and won't start without it, so the host is allowed
  for the whole run (`chevron/jail/agy-jail:20-22`). The proxy checks only the TLS name, so
  this opens every API on that host to the jail. In pi-bench runs the host was used once,
  in the first second. The proxy could close it after the first connection, or after a few
  seconds. Raised in pi-bench, 2027-01-01; the owner agreed to allow the host but hasn't
  decided on this. Trigger: none yet.
- **An inner jail, with no network, for the commands agy runs.** Today the commands agy
  runs have the same view as agy itself: the login copy in `~/.gemini` and the proxy
  socket. An inner bubblewrap, with no socket and no login, would keep a bad command away
  from both. First find out whether agy starts commands through `$SHELL`, and what its
  `--sandbox` flag does. Raised in pi-bench, 2027-01-01; not built. Trigger: none yet.
