---
name: release
description: Prepare a Fling release: refresh bin/Fling, verify, and update the changelog. Use only when the user asks to release or refresh the binary.
disable-model-invocation: true
---

# Release

`main` is the release channel. Whatever is on `main` is what the installers serve, so pushing is the release. Do not push or merge without the user's explicit go-ahead, and agree it with the other owners first.

## Steps
1. Working tree is clean and on the intended commit. Pull `main` first.
2. `swift test --scratch-path .build-claude` passes (check the exit code).
3. `./Scripts/check-docs.sh` exits 0.
4. `./Scripts/publish-bin.sh` rebuilds a universal ad-hoc-signed `bin/Fling`. Never copy a binary in by hand.
5. Verify it: `codesign -dv bin/Fling` shows an ad-hoc signature and `file bin/Fling` shows both `arm64` and `x86_64`.
6. Make sure no personal signing identity or path was embedded: the binary must be ad-hoc only.
7. Move CHANGELOG `[unreleased]` entries under a version heading and update the compare links, which point at `tatianathevisionary/fling`.
8. Stage `bin/Fling`, CHANGELOG and any docs in one commit with the source change they belong to.
9. Stop and show the user the diff summary. They push.

## Reminder for the release notes
Every ad-hoc build is a new signature, so macOS asks again for Automation and Microphone consent after an update. This is documented in `docs/distribution.md`.
