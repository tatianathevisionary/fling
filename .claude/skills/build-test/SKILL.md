---
name: build-test
description: Build Fling, run its test suite, or render the panel in the preview harness. Use when asked to build, test, verify a change, or look at the UI without a TV.
allowed-tools: Bash(swift build *) Bash(swift test *) Bash(.build*/debug/Fling --preview-panel)
---

# Build, test and preview

Use a private scratch path so parallel work never contends for the default `.build` lock (all `.build*/` is gitignored). Pick a name for this workstream, for example `$ARGUMENTS` or `claude`.

```sh
swift build --scratch-path .build-claude
swift test  --scratch-path .build-claude                  # hermetic, about 3 s
swift test  --scratch-path .build-claude --filter <Name>  # one suite
```

The suite needs no TV, browser or network. A failure is a real failure.

## See the panel without a TV

```sh
.build-claude/debug/Fling --preview-panel                 # all panel states, stub I/O
FLING_PREVIEW=hero .build-claude/debug/Fling --preview-panel
```

Nothing spawns and no device is contacted. Run it as a background task and stop it when done. Screenshot the window to check UI changes.

## Report

State the test count and result from the exit code, not from grepping output. If the build or tests were not run, say so.
