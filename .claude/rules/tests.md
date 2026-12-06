---
paths:
  - "Tests/**/*.swift"
---

# Tests

- The suite is hermetic: no TV, no browser, no network, about 3 seconds. Keep it that way.
- Fake subprocesses with `FakeRunner` (via `ProcessRunning`) and the TV transport with `ATVTransporting`.
- Protocol bytes are pinned by golden tests derived from the proto field numbers. Change a message and update its golden bytes in the same commit.
- A behavior verified on real hardware carries its expectation in a test (catt argv shapes, TCL launch-ack tolerance).
- `LiveATVTests` and `LiveBrowserTests` are gated by env vars and must do nothing without them.
- Every bug fix gets a regression test that fails before the fix.
