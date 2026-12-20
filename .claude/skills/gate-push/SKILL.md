---
name: gate-push
description: PraiseLineup's push rules beyond the push command - the issue a push needs, how batched merges close issues, a fix to a released build on release/X.Y, the push hook and its tests, and what to do when a branch conflicts. Read before pushing a release fix, changing .githooks, or when a push is refused.
---

# Pushing

Infinitary's own review and `baseline gate` replace the no-mistakes gate: never run `no-mistakes`.

AGENTS.md, "Pushing", holds the push command.
`docs/CI-CD.md` describes the gate, the linked-issue rule and batched merges as they run; `docs/RELEASING.md` the release branches.

- Open an issue that describes the problem first, then put a plain `Closes #<n>` in the pull request's text, the story's project text and its Why, as GitHub reads a closing line anywhere in the description that merges.
- When Infinitary merges changes together through a batch pull request, it closes each change's own pull request unmerged with the note "This change merged as part of #N", and `.github/workflows/close-batched-issues.yml` then closes the issues that pull request named in its description; the job matches those words, so it stops if Infinitary changes them.
- A crew push is `baseline gate` on the committed tree, then `git push origin <branch>`; the hook refuses a branch whose tree has no gate record.
- `origin` accepts two kinds of push (`.githooks/pre-push`): a branch whose tree has a `baseline gate` record (a `tmp/` branch or a commit already on `origin`'s default branch needs none), and new `refs/tags/v*` tags, which `ios/Tools/release.py upload` makes after a successful upload.
  It refuses `main`, any `release/*` branch, a delete, any other ref and any other remote.
- A fix to a released build goes to `main` first, then onto `release/X.Y` (a branch `release.py fix-branch X.Y` makes on GitHub after the captain's yes on a card, never pushed), then `git push origin <branch>`.
  `release.py` builds only from `main` or `release/*`, and `release.py upload` only from a commit the nightly full run passed unless the captain types an override (`docs/RELEASING.md`, "A fix to a released build").
- When the branch conflicts with `main`, bring it up to date in your own clone.
- To check the hook, run `python3 scripts/test_gate_guard_clone.py` (it runs in `baseline gate` as an `extra_tests` entry), or run the hook directly and read its exit code.
  Never push to see whether a hook stops you.
