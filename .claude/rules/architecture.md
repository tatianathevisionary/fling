# Architecture

Three layers in one dependency-free Swift package (system SDKs plus the external `catt` CLI). Full detail: `docs/architecture.md`.

- `Sources/Fling` is presentation (AppKit and SwiftUI). `Sources/FlingKit` is state and integrations. UI calls into FlingKit, never the reverse.
- `AppState` is the single `@MainActor ObservableObject`. Every published property and user action lives there.
- All I/O stays off the main actor: subprocesses and network sessions run in detached tasks or actors, then hop back to publish.
- Every subprocess goes through `ProcessRunning` and returns a `ProcessResult`. Branch on exit code, stdout, stderr and the timed-out flag, never on substrings of output.
- Failures are values. A user-visible failure ends in `AppState.lastError`. Remote-protocol detail goes to `~/Library/Logs/Fling.log`.
- A user choice (switching TV or browser) bumps `interactionGeneration`. Any refresh started before the bump must discard its results.
- Add no third-party Swift dependency without the owners' agreement.
