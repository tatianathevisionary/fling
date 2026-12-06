---
paths:
  - "Sources/**/*.swift"
---

# Swift code

- Package is `swift-tools-version: 6.0` with `swiftLanguageMode(.v5)` on every target. Don't change language mode in a feature PR.
- Comments state a constraint the code can't show. No narration, no changelog text in code.
- A shared magic number gets one named home (`AppState.seekStep`, `CastPlanner.resumeThreshold`, `ATVRemoteMessage.voiceChunkMinSize`). Don't repeat the literal.
- Ship gates and checks run on exit codes, never on grepping output.
- Anything that spawns a process takes a `ProcessRunning` so tests can substitute `FakeRunner` and the preview harness can stub it.
- Prefer the narrowest edit. Don't restructure surrounding code in a bug fix.
