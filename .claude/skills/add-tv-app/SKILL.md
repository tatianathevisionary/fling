---
name: add-tv-app
description: Add an app to the "On the TV" launcher (for example Apple TV, Twitch, Kick). Use when asked to add or fix a launcher button or an app launch link.
argument-hint: <app name>
---

# Add an app to the launcher

The whole change is one entry in `TVApp.catalog` in `Sources/FlingKit/TVApp.swift`: display name, launch link, Android package (used to highlight the foreground app).

## Choosing the link
1. Prefer a custom scheme, such as `netflix://` or `vnd.youtube.launch://`.
2. Use `https` only if the app verifies its domain on the TV (Tubi does).
3. Avoid `market://`. It opens nothing useful on TCL.
4. Find the Android package name and the app's real link form. Search the app's documentation before guessing.

## Steps
1. Read the existing catalog entries and match their style and ordering.
2. Add the entry. If the PR with localization (`tr()`) has merged, any new user-visible name goes through it.
3. Add or extend a test that pins the entry (name, link, package).
4. Run `/build-test`.
5. Mention in the PR that the link is unverified on hardware unless `/live-tv-test` was run with `FLING_LIVE_ATV_ACTION=app:<link>`.
6. Add a CHANGELOG line under unreleased.

Open question for any app: launching an app the TV doesn't have installed. Say what the TV did, or that it was not tested.
