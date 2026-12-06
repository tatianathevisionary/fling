# Privacy

- Fling sends nothing to any third party. No analytics service, crash reporter or remote logging.
- Local analytics or logging (epic #8, issue #10) must be opt-in, stay on the device, and be clearable by the user.
- Never write these to a log, database or fixture: pairing codes, private keys or certificates, typed text, microphone audio, page content, or URL query parameters.
- Tests and docs use documentation-only addresses (192.0.2.x) and demo names. No real IPs, TV names or personal data in the repo.
- The browser integration reads tab addresses only, never page content.
