---
name: pr-review
description: Review a Fling pull request locally and draft feedback. Use when asked to review, check or prepare comments on a PR.
disable-model-invocation: true
argument-hint: <pr-number>
---

# Review a PR

Remote repo is `tatianathevisionary/fling`. The owners are Tatiana, Vadim (`@orfixe`) and Damion. Be specific, kind and professional.

**Never post a comment or review, approve, merge, push, or edit another person's branch unless the user explicitly says to.** Produce drafts for the user to approve.

## 1. Understand it
```sh
gh pr view $ARGUMENTS --json title,body,baseRefName,headRefName,additions,deletions,statusCheckRollup,reviews,comments
gh pr diff $ARGUMENTS --name-only
```
Note the base branch. Stacked PRs target another PR's branch, so merge order matters. Check what is already merged to `main`.

## 2. Test-merge, build and test without a second checkout
There is one checkout of this repo. Never create a worktree, clone or second checkout, and never switch the user's branch.

Merge the PR head onto `main` as git objects only. A stacked PR's head already contains its base PR, so this tests the whole stack:
```sh
git fetch origin
git merge-tree --write-tree --name-only origin/main origin/<headRefName>
```
Exit 0 prints the merged tree id. Exit 1 lists the conflicting files: report them, and say who rebases.

On a clean merge, export the tree as plain files (not a repo) to a temporary folder outside the repo, then build and test there:
```sh
DIR=$(mktemp -d)
git archive <tree-id> | tar -x -C "$DIR"
swift build --package-path "$DIR" --scratch-path "$DIR/.build" && swift test --package-path "$DIR" --scratch-path "$DIR/.build"
```
Remove `$DIR` after step 3.
Report counts from the exit code. If CI shows "account locked due to a billing issue", it never ran, so say so rather than treating it as a failing build.

## 3. Check against the rules
Read the diff against `.claude/rules/`. In particular:
- Subprocesses go through `ProcessRunning`, no I/O on the main actor, errors land in `lastError`.
- No new dependency, no network call to a third party, nothing sensitive logged or stored.
- Every new behavior has a hermetic test, and bug fixes have a regression test.
- User-visible strings go through `tr()` and have a Russian entry (once the localization PR has merged).
- `bin/Fling` and the bundle ID are untouched unless the PR says why.
- Docs, README and CHANGELOG updated. Run `bash "$DIR/Scripts/check-docs.sh"` on the exported files before removing them, and read the claims the PR adds against the code.

## 4. Overlap
List the files that overlap with other open PRs. Say which merge order avoids conflicts and who rebases.

## 5. Output for the user
- Verdict: ready, ready with small changes, or needs work.
- What was verified (build, tests, which hardware) and what was not.
- Draft review comments, each tied to a file and line, in a collaborative tone.
- A short suggested summary comment for the PR thread.
