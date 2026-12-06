# Fling

Fling is a macOS menu bar app that casts the current Chrome or Safari tab to a Chromecast or Google TV and drives the TV (power, apps, d-pad, volume, typing, voice). Swift package, macOS 14+, no third-party Swift dependencies. Casting shells out to the external `catt` CLI.

Maintainers: Tatiana (`@tatianathevisionary`), Vadim (`@orfixe`), Damion (`@damionrashford`). Remote: `tatianathevisionary/fling`.

## Layout

| Path | What |
|---|---|
| `Sources/Fling` | Presentation: status item, panel, remote UI, shortcuts (AppKit, SwiftUI) |
| `Sources/FlingKit` | State and integrations: `AppState`, casting, browser reading, process seam |
| `Sources/FlingKit/AndroidTVRemote` | From-scratch Android TV Remote v2 client (TLS, protobuf) |
| `Tests/FlingKitTests` | The test suite |
| `Scripts` | Bundling, installers, binary publishing, docs check |
| `bin/Fling` | Committed universal binary the installers serve. Generated, never hand-edited |
| `docs` | Architecture, protocol, casting, development, distribution |

Read `docs/architecture.md` before changing structure and `docs/remote-protocol.md` before touching `AndroidTVRemote`.

## Commands

```sh
swift build
swift test                                        # no TV, browser or network needed, a few seconds
swift build --scratch-path .build-<name>          # private build dir for parallel work
.build/debug/Fling --preview-panel                # render every panel state, stub I/O
./Scripts/check-docs.sh                           # docs must agree with the code
./Scripts/bundle.sh                               # signed .app in build/
./Scripts/publish-bin.sh                          # refresh bin/Fling (release step)
```

## Rules of the code

- `AppState` is the one `@MainActor` hub. All I/O runs off the main actor.
- Every subprocess goes through `ProcessRunning`. Branch on exit code and flags, never on output text.
- Failures are values and end in `AppState.lastError`. Protocol detail goes to `~/Library/Logs/Fling.log`.
- Tests are hermetic. Fake subprocesses with `FakeRunner` and the TV with `ATVTransporting`. A bug fix needs a regression test.
- Comments state constraints the code cannot show. No narration.
- Never send data to a third party. Never log or store pairing codes, keys, typed text, microphone audio or page content.
- Never edit `bin/Fling` by hand and never commit `Scripts/signing-identity.local`.

## Documentation must stay correct

`README.md`, `CHANGELOG.md` and `docs/` are checked against the code.

- Any change to behavior, commands, shortcuts, files, environment variables, supported apps or requirements updates the docs in the same PR.
- Run `./Scripts/check-docs.sh` before opening a PR. It checks links, mentioned paths, environment variables, the launcher app list, platform versions, the repo owner in URLs, and the changelog skeleton.
- State no number that changes (test counts, line counts, file counts). Say "the test suite".
- Describe only what the code does or what was verified on hardware. Mark anything untried as untried.
- `CHANGELOG.md` follows Keep a Changelog 1.1.0. Add user-visible changes under `[Unreleased]` in the same PR.

## Working with the maintainers

- Several PRs are stacked on each other. Check a PR's base branch and merge order before reviewing or rebasing.
- Do not push, merge, approve, comment or edit another person's branch unless a maintainer asked you to.
- Keep PRs small and focused. Describe what was tested and what was not, including hardware.
- Use documentation-only addresses (`192.0.2.x`) and demo names in tests, docs and issues.

## Claude Code

This file is the single source of project instructions. `AGENTS.md` imports it with `@CLAUDE.md` for other coding tools. Claude Code reads this file directly and ignores `AGENTS.md` while this file exists.

- Path-scoped rules are in `.claude/rules/` and project skills are in `.claude/skills/`: `/build-test`, `/add-tv-app`, `/live-tv-test`, `/pr-review`, `/release`.
- Verify before saying a change is done: run the test suite and `./Scripts/check-docs.sh`, and read the exit codes.
- Personal tool setup goes in the untracked `CLAUDE.local.md`.
