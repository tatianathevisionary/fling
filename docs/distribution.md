# Distribution

Fling ships outside the App Store with no paid developer account. The design
goal: install and update in one command, with zero Gatekeeper friction.

## How the install works

The repo itself is the distribution channel. `bin/Fling` is a committed
universal binary (Apple Silicon + Intel), **ad-hoc signed so it carries no
personal identity**. Two installers assemble the app from it:

| Installer | Command |
|---|---|
| curl | `curl -fsSLO https://raw.githubusercontent.com/tatianathevisionary/fling/main/Scripts/get-fling.sh && bash get-fling.sh` |
| npx / bunx | `npx github:tatianathevisionary/fling` |

Both download `bin/Fling` + `Resources/Info.plist` over HTTPS, assemble
`/Applications/Fling.app`, sign it ad-hoc locally, install the Cast engine
(`uv` → `catt`) if missing, and launch. Re-running either updates in place.

**Why there is no Gatekeeper prompt**: quarantine is applied to *browser*
downloads. `curl`, `npx`, and `fetch` downloads carry no quarantine
attribute, so the assembled app opens like any local build. This is the
documented macOS behavior, not a bypass of anything.

## The trade-offs, honestly

- **Permission prompts return after updates.** macOS keys Automation and
  Microphone consent to the code signature; every ad-hoc build is a new
  signature. One approval per update is the cost of shipping unsigned. On
  macOS 14 the remote's private key is in the keychain, which is keyed to the
  signature too, so it also asks for your Mac password (click **Always
  Allow**). On macOS 15 and later the key is loaded from its file and never
  asks.
- **No silent auto-update.** Re-running the one-liner *is* the update
  mechanism. Fling checks `main`'s `Resources/Info.plist` at most once a day
  (a plain GET, no identifiers; off under **Check for Updates
  Automatically**) and, when it is newer, shows a ↓ in the panel footer that
  runs the same installer when the user chooses to.
- **The clean fix exists**: an Apple Developer Program membership
  (Developer ID + notarization) would give double-clickable downloads,
  stable permission grants, and Sparkle-style updates. Deliberately not
  purchased yet.

## Releasing a change

```sh
./Scripts/publish-bin.sh     # rebuild the universal binary into bin/
git add bin/Fling && git commit && git push
```

Whatever is on `main` is what the installers serve — there is no separate
release artifact. Keep `bin/Fling` in lockstep with the sources in the same
push.

## What never ships

`Scripts/signing-identity.local` (personal identity), build products, and
all local tooling directories are gitignored. The committed
binary is scrubbed by construction: ad-hoc signatures embed no certificate
identity.
