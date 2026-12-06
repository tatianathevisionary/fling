---
paths:
  - "bin/**"
  - "Scripts/**"
  - "Resources/**"
  - "docs/distribution.md"
---

# Release artifacts

- `bin/Fling` is a committed universal binary and the only thing the installers serve. Never edit or replace it by hand. It is produced by `Scripts/publish-bin.sh` and signed ad-hoc so it carries no personal identity.
- `main` is the release channel. Keep `bin/Fling` in lockstep with the sources in the same push. Don't refresh it in a feature PR unless the owners agreed.
- `Scripts/signing-identity.local` is personal and untracked. Never read it into output, commit it, or add its contents anywhere.
- Changing the bundle ID in `Resources/Info.plist` resets saved settings and macOS permissions for every installed copy. Treat it as a breaking change.
- The installers (`get-fling.sh`, `install.mjs`) and README install commands must name the same repo: `tatianathevisionary/fling`.
