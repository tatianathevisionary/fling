# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- A small ↓ in the panel's bottom row when a newer Fling is out, with
  **Update to Fling …** there and in the right-click menu. It runs the
  installer. Fling checks GitHub at most once a day; **Check for Updates
  Automatically** in the right-click menu turns that off.

## [1.1.0] - 2026-12-08

### Added

- Apple TV in the app launcher (#7).
- Mac keyboard as the TV remote while the panel is open: arrows or W A S D,
  Return, Delete, Home, + / − volume, Space, ⌘V to type the clipboard on the
  TV, Esc to close the panel. Before pairing, a key either reaches a TV that
  still trusts this Mac or the panel says to pair (#3, #5).
- A slider for the TV's own volume when the TV reports it (#3).
- Russian alongside English, switched from the panel or the right-click
  menu (#3).
- Remote pages under the app grid: Arrows (the d-pad), Touchpad (drag for
  arrows, click = OK, right-click = Back, middle-click = Home), Numbers
  (digits, channel ±, Input, Guide, Info, Settings; the Mac's digit keys
  type digits while it is open) and Media (previous / rewind / play-pause /
  fast-forward / next, stop, subtitles, audio track, colour buttons). The
  choice is remembered (#4).
- Favourite apps per TV: right-click a chip to move, rename or remove it;
  "+" adds the app open on the TV, a catalog app or a package, or restores
  the default set. Apps without a known app link are marked, and when the
  TV doesn't open one the panel says so (#4).
- Scenes: named steps (turn on, open an app, TV volume, a remote button,
  wait, sleep timer, turn off, optionally "switch to this TV first") with an
  editor window; run them from the remote's "⋯" menu or the menu-bar icon's
  right-click menu (#4).
- Sleep timer (15 min – 2 h) with a "the TV turns off in N min" strip, and
  explicit Turn on / Turn off using the one-way WAKEUP / SLEEP keys (#4).
- The chosen TV and the known TVs survive a restart; a failed TV search
  keeps them, a chosen TV missing from a search stays chosen (shown
  offline), and a TV the router moved is followed with its pairing (#5).

### Changed

- On macOS 15 and later the TV remote's key is loaded from its file in
  Application Support into memory instead of the login keychain, so updates
  no longer ask for your Mac password before the remote connects. macOS 14
  keeps the keychain (#25).
- While the TV is paired, ← / → move on the TV; seeking a cast moved to
  ⇧← / ⇧→ (#3).
- Typing on the TV is behind a keyboard button and shows letters on the TV
  as you type; Send on Return is still available from its right-click
  menu (#3).
- The footer dot is a real reachability check (green / red / grey), and when
  the TV in use is offline while another known TV answers, the footer offers
  a one-click switch (#5).
- **Set Up TV Power…** is now **Pair with TV** (#5).
- The remote's errors are in plain words (raw network / certificate details
  go to `~/Library/Logs/Fling.log`); errors are red, progress notes grey (#5).

### Fixed

- When macOS refused Fling its remote key in the keychain, every press waited
  15 s and the panel said "The TV didn't answer in time". Fling now checks the
  key before connecting and says macOS didn't let it use the key (#25).
- A TV stopped trusting this Mac ("pair again") whenever another copy of
  Fling paired with it, because every install identified itself to the TV
  with the same certificate name. Each install now gets its own. An existing
  install switches the next time you pair, and then needs pairing once with
  each of its TVs (#6).
- After pairing again, "The TV has forgotten this Mac" stayed in the panel
  until the next remote button press. It now clears once pairing succeeds or
  the remote connects (#6).
- The panel message when a TV rejects this Mac now says the TV no longer
  trusts it and names another device pairing as Fling as one cause, and the
  log describes each rejection in plain words instead of raw TLS errors (#22).
- ⌘⇧C from other apps did nothing unless Fling happened to be allowed under
  Privacy & Security › Accessibility, which macOS requires before it passes
  other apps' keystrokes on. The panel and the right-click menu now offer
  **Allow ⌘⇧C in other apps…**, it works as soon as it's allowed, and it
  works on any keyboard layout.
- TV remote: when the TV no longer trusts this Mac's certificate (TLS
  alert such as -9825 arriving after the handshake), the panel now says so
  and offers to pair again instead of "Couldn't reach the TV" (#6).
- A paired TV that refuses the remote's TLS handshake (common right after it
  wakes up or restarts) is retried after 2, 4 and 6 s before Fling decides the
  TV forgot this Mac; no second round for a TV that refused in the last
  minute. Presses during the wait are dropped instead of arriving late, and
  choosing another TV or starting a pairing stops the wait (#5).
- When the TV really has forgotten this Mac, the pairing mark is dropped and
  the panel shows **Pair with TV** with a plain explanation; if the TV turns
  out to trust the Mac after all, the next successful connect restores
  it (#5).
- Switching TVs no longer shows the previous TV's power state, foreground
  app or volume, and nothing aimed at the previous TV (a volume change, a
  pairing in progress, voice search) reaches the new one.
- Install: the one-line installers and the README pointed at a repository
  address that no longer exists, so installing and updating failed. They now
  use tatianathevisionary/fling (#13).

## [1.0.0] - 2026-08-29

### Added

- Menu bar panel that casts the current Chrome or Safari tab to a
  Chromecast / Google TV, with playback controls, artwork, progress, and a
  debounced stream-volume slider.
- System-wide ⌘⇧C shortcut that casts the frontmost browser tab.
- Clipboard URL casting.
- Resume-from-position casting: an in-page probe reads the tab's actual
  player and the cast starts where the video left off; blob-based players
  are cast via their sniffed HLS/DASH manifest.
- Full TV remote over a dependency-free Android TV Remote protocol v2
  implementation: one-time PIN pairing, power, d-pad with Back/Home,
  instant volume and mute, and typed text into the TV's focused field.
- App launcher with hardware-verified deep links (YouTube, Netflix,
  Prime Video, Disney+, Spotify, Plex, Tubi) and foreground-app highlighting.
- Voice search: the Mac microphone streams to the TV's voice input.
- Scroll-to-navigate: trackpad and mouse-wheel gestures over the open panel
  drive the TV's d-pad, with momentum ignored and steps rate-limited.
- CEC "One Touch Play" wake that powers the TV on without pairing.
- Multi-TV support with per-device pairing and a device switcher.
- One-command installers — a curl script and `npx github:tatianathevisionary/fling`
  — that assemble the app from the repo-served universal binary with no
  Gatekeeper prompts.
- Session diagnostics log at `~/Library/Logs/Fling.log`.

[unreleased]: https://github.com/tatianathevisionary/fling/compare/v1.1.0...HEAD
[1.1.0]: https://github.com/tatianathevisionary/fling/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/tatianathevisionary/fling/releases/tag/v1.0.0
