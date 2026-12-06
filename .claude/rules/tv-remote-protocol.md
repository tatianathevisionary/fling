---
paths:
  - "Sources/FlingKit/AndroidTVRemote/**"
  - "Tests/FlingKitTests/AndroidTV*.swift"
  - "docs/remote-protocol.md"
---

# Android TV remote protocol

Port 6467 is one-shot pairing and port 6466 is the long-lived session. Both use TLS with a self-signed client certificate as the identity. Full detail: `docs/remote-protocol.md`.

- Every await is bounded by `withATVDeadline`. Never add an unbounded wait.
- One connect at a time: concurrent callers join the in-flight connect. A superseded connect must never tear down its replacement.
- Exactly one `.disconnected` reaches subscribers per lost session.
- A command aimed at a different TV than the connected one reconnects. Two TVs must never cross-fire.
- Pre-TLS failures (TV off, network blip) never trigger or latch the voice fallback.
- Voice is 16-bit PCM mono 8 kHz, chunks padded to at least 8 KB and split at 20 KB. Outside that the TV drops the connection.
- Power state from the TV is service availability, not screen state. TCL sets stay reachable in standby.
- Text edits land only when a text field is focused on the TV.
- Launch links: custom schemes work, `https` only for apps that verify their domain, and `market://` opens nothing on TCL.
- Never log pairing codes, keys or typed text. Wire diagnostics go to `~/Library/Logs/Fling.log`.
