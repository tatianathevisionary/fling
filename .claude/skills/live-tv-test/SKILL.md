---
name: live-tv-test
description: Drive a real, paired Android TV with the gated LiveATV driver to verify remote behavior on hardware. Use only when the user asks for a hardware check.
disable-model-invocation: true
argument-hint: <tv-ip> <read|key:CODE|app:LINK|text:STRING|power>
---

# Live hardware check

This sends real commands to a real TV. Do not run it unless the user asked, and confirm the TV address first.

`read` is invisible on screen (connect, report power state, disconnect). Every other action visibly drives the TV, so aim it at a set nobody is watching.

```sh
FLING_LIVE_ATV_HOST=<tv-ip> FLING_LIVE_ATV_ACTION=read swift test --scratch-path .build-claude --filter LiveATV
```

Actions: `read`, `key:<code>`, `app:<link>`, `text:<string>`, `power`.

## After running
- Cross-check over the cast channel: `catt -d <ip> info` shows the foreground app.
- Read `~/Library/Logs/Fling.log` for the wire exchange. It must contain no pairing codes or typed text. If it does, that is a bug to report.
- Record what was verified: model of TV, action, observed result. Anything not tried stays marked as not tried.
- Never put a real TV address or name in a commit, issue or PR comment. Use `192.0.2.x` in text.
