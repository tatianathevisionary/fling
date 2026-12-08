# Remote Protocol

`Sources/FlingKit/AndroidTVRemote/` is a from-scratch Swift implementation of
the Android TV Remote protocol v2 — the protocol the Google TV mobile app and
physical remotes speak. No dependencies: hand-rolled protobuf, Network.framework
TLS, Security.framework certificates. Semantics were ported from the
field-tested reference implementation
([tronikos/androidtvremote2](https://github.com/tronikos/androidtvremote2))
and verified byte-for-byte with golden tests.

## Two channels

| Port | Purpose | Lifetime |
|---|---|---|
| 6467 | Pairing (the "polo" protocol) | One-shot, per Mac × TV |
| 6466 | Remote session (keys, apps, IME, voice, state) | Long-lived, reconnects on demand |

Both are TLS with a **self-signed client certificate** as the identity. The
certificate is generated once (RSA-2048 via `openssl`, stored in
`~/Library/Application Support/Fling/`) and is what the TV remembers at
pairing time. On macOS 15 and later Fling loads it from that file into memory
only (`kSecImportToMemoryOnly`), so the keychain is not involved and an update
or a local build needs no keychain approval. macOS 14 has no public API for
that, so there it is imported into the login keychain as "Fling Android TV
Remote", and every new code signature has to be allowed to use it. Before
connecting, Fling signs a few bytes with the key, so a refused key is
reported as such instead of stalling the TLS handshake.

The TV keeps one pairing per certificate subject, so each install's subject
is `CN=Fling` plus a random 8-character suffix (for example
`CN=Fling 1A2B3C4D`). Installs made before that all used plain `CN=Fling`, so
any other Fling pairing with the TV replaced this Mac's pairing. An identity
with that shared subject is replaced the next time the user starts a pairing;
every paired-TV mark goes with it, since no TV trusts the new certificate yet.

## Pairing (port 6467)

```
client                                  TV
  ── PairingRequest ──────────────────▶
  ◀─ ack ──────────────────────────────
  ── PairingOption (hex, 6, input) ───▶
  ◀─ PairingOption ────────────────────
  ── PairingConfiguration ────────────▶
  ◀─ ConfigurationAck ─────────────────      TV displays 6-char PIN
  ── PairingSecret ───────────────────▶      SHA-256 over both certs' RSA
  ◀─ SecretAck ────────────────────────      numbers + PIN nonce
```

The secret hashes the client and server RSA public-key numbers
(big-endian magnitudes, DER sign-padding stripped) plus the last four PIN
characters; the first two PIN characters are a checksum validated client-side
before anything is sent — a mistyped PIN fails locally, instantly.

## Session (port 6466)

The server speaks first:

```
  ◀─ RemoteConfigure (code1 = TV's feature bits)
  ── RemoteConfigure reply (our features ∩ TV's, device info) ─▶
  ◀─ RemoteSetActive
  ── RemoteSetActive (active = negotiated bits) ─▶
  ◀─ RemoteStart (started)          ← power state, pushed again on change
```

After the handshake: `RemoteKeyInject` (any Android keycode, `ATVKeyCode`),
`RemoteAppLinkLaunchRequest` (app links — see hardware notes below),
`RemoteImeBatchEdit` (whole-string text commit into the focused field),
`RemoteVoice{Begin,Payload,End}` (mic streaming), plus ping/pong keepalives
answered automatically. `RemoteImeKeyInject` carries the foreground app's
package, surfaced as the `.appChanged` event. `RemoteSetVolumeLevel`
(field 50) is pushed on connect and on every change with the TV's own
`volume_level`, `volume_max` and `volume_muted`, surfaced as
`.volumeChanged`. The protocol has no "set level" message, so the panel's
slider walks the TV there with VOLUME_UP / VOLUME_DOWN, one press per answer
from the TV (`TVVolumeWalk`).

### Feature negotiation and the voice fallback

We request `PING|KEY|IME|POWER|VOLUME|APP_LINK` and, when voice is enabled,
`VOICE`. The reference library defaults voice off, so voice-negotiating
clients are rare in the wild; if a TV kills the session *after TLS but before
RemoteStart*, the client retries once without the voice bit and remembers.
Pre-TLS failures (TV off, network blip) never trigger or latch the fallback.
Live verification: TCL Google TV accepts the voice bit (`active=0x26f`).

### Voice

16-bit PCM, mono, 8 kHz. Chunks are padded to ≥8 KB and split at 20 KB — 
outside those bounds the TV drops the connection. `beginVoice` performs the
KEYCODE_SEARCH → `RemoteVoiceBegin` handshake (2 s deadline) with the
continuation registered *before* the key is sent, matching the reference's
ordering. Mac-side capture (`VoiceCapture`) converts any input format to the
wire format and emits exact-size chunks so mid-utterance padding never
injects silence.

## Lifecycle guarantees

- **One connect at a time**: concurrent callers join a single in-flight
  connect task; a superseded connect can never tear down its replacement.
- **Host switches reconnect**: commands aimed at a different TV than the
  connected one tear down and re-handshake — two-TV households can't
  cross-fire.
- **Exactly one `.disconnected`** reaches subscribers per lost session.
- **Deadlines are real**: every await is bounded (`withATVDeadline` cancels
  the transport on expiry and reports `connectionTimeout` deterministically).
- **A refused handshake isn't a verdict at once**: a TV that has just woken
  up can abort the first TLS handshakes, which looks exactly like a TV that
  forgot the certificate. For a paired TV, `AndroidTVRemote` retries after
  2, 4 and 6 s; only then does it drop the pairing mark (the panel shows
  **Pair with TV**). No second round for a TV that refused in the last
  minute. While a retry waits, new commands throw `reconnecting`, and the
  command that waited throws `commandDropped` — presses are dropped, never
  delivered seconds late. Choosing another TV or starting a pairing stops
  the wait (`superseded`). A dropped mark still gets an attempt when a key is
  pressed, at most once a minute while Fling runs (it isn't kept across a
  restart); if the TV accepts the certificate after all, the mark is
  restored. A TLS error counts as a refusal only before the TV has sent
  anything; once it has spoken, the certificate was accepted and a TLS error
  is a dropped session.

## Diagnostics

Every session writes to `~/Library/Logs/Fling.log`:

```
2026-08-30T00:24:35.412Z [remote] connect 192.0.2.10:6466 requesting features=0x26f
2026-08-30T00:24:35.598Z [conn] 192.0.2.10:6466 tls established
2026-08-30T00:24:35.601Z [remote] recv RemoteConfigure code1=0x27f; send reply active=0x26f
2026-08-30T00:24:35.610Z [remote] handshake complete active=0x26f isOn=true
```

## Hardware notes (verified on TCL Google TV)

- **App links**: custom schemes (`netflix://`, `vnd.youtube.launch://`,
  `spotify://`) launch directly; `https` links work only when the app has
  verified its domain (Tubi); `market://launch?id=…` opens nothing useful on
  TCL. The catalog in `TVApp.swift` records the verified forms. Favourites
  added by package have only the `market://` form, so after launching one
  Fling checks the foreground app the TV reports and explains when it
  didn't open.
- **Power state is a lie on standby-networked sets**: TCL's Quick
  Start/Network Standby keeps the remote service running, so `RemoteStart`
  reports started even with the panel dark. The power key works; the state
  flag reflects service availability, not electrons
  ([HA integration notes](https://www.home-assistant.io/integrations/androidtv_remote/)).
  So the explicit Turn on / Turn off and the sleep timer send the one-way
  `KEYCODE_WAKEUP` / `KEYCODE_SLEEP` instead of toggling `POWER` (not yet
  verified on hardware).
- **IME text** lands only when a text field is focused on-screen; the TV
  silently drops edits otherwise.
