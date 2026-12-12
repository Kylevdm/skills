---
name: show-preview
description: Show the owner a page served from a headless machine (prototype, mockup, UI preview) over Tailscale, and stop the server afterwards. Use when the owner should look at something running locally.
---

# Show a preview

The dev machine has no screen; the owner looks from another device over Tailscale.

## 1. Address

Run `tailscale ip -4` every time. The address changes, so one remembered from an earlier session
can be wrong. Pick a free port (`ss -ltn`).

## 2. Serve

Bind to the Tailscale address only, in a `run_in_background` call:

- Static files: `python3 -m http.server <port> --bind <ts-ip> --directory <dir>`
- An app that binds `127.0.0.1` only: forward it with
  `socat TCP-LISTEN:<port>,bind=<ts-ip>,reuseaddr,fork TCP:127.0.0.1:<app-port>`

Done when `curl -sI http://<ts-ip>:<port>/` from this machine returns 200.

## 3. Send

Give the owner the link. Also send the file itself with `SendUserFile`, so it reaches their phone
when Remote Control is on. A tall mockup sheet is hard to send to a phone: split anything over
about 8000 px into several images.

## 4. Stop

Note the server in the session's promises. Stop it (and any `socat`) once the ticket is resolved
or before the session clears. Done when `ss -ltn` no longer shows the port.
