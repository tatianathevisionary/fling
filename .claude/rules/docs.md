---
paths:
  - "README.md"
  - "CHANGELOG.md"
  - "CLAUDE.md"
  - "AGENTS.md"
  - "docs/**"
---

# Documentation

The docs are checked against the code. Wrong docs are a bug.

- Before writing a factual claim, find it in the code or in a hardware test. If you can't, don't write it.
- Describe only what the code does. Mark anything untried on hardware as untried.
- Never hardcode a number that changes: test counts, file counts, line counts.
- Keep README, `docs/` and `CLAUDE.md` consistent. A command, path, shortcut, environment variable or supported app changes in all of them at once.
- After editing, run `./Scripts/check-docs.sh`. It must exit 0. It checks links, mentioned paths, environment variables, the launcher app list, platform versions, the repo owner in URLs and the changelog skeleton, and nothing more. Behavioral claims still need reading against the code.
