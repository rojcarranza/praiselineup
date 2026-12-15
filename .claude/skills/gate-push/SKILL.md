---
name: gate-push
description: PraiseLineup's push rules beyond the push command - the issue a push needs, how batched merges close issues, a fix to a released build on release/X.Y, the push guard hooks and their tests, and what to do when a branch conflicts. Read before pushing a release fix, changing .githooks, or when a push is refused.
---

# Pushing Infinitary's own review and `baseline gate` replace the no-mistakes gate: never run `no-mistakes`.

AGENTS.md, "Pushing", holds the push command.
`docs/CI-CD.md` describes the gate, the linked-issue rule and batched merges as they run; `docs/RELEASING.md` the release branches.

-
  Open an issue that describes the problem first, then put a plain `Closes #<n>` in the pull request's text, the story's project text and its Why, as GitHub reads a closing line anywhere in the description that merges.
- When Infinitary merges changes together through a batch pull request, it closes each change's own pull request unmerged with the note "This change merged as part of #N", and `.github/workflows/close-batched-issues.yml` then closes the issues that pull request named in its description; the job matches those words, so it stops if Infinitary changes them.
-
  A crew push is `baseline gate` on the committed tree, then `git push origin <branch>`; the hook refuses a branch whose tree has no gate record.
  A gate agent's run worktrees (where `NO_MISTAKES_GATE` is set) take their git hooks from the gate's own hooks folder, not from `.githooks`.
- `origin` accepts two kinds of push (`.githooks/pre-push`): a branch whose tree has a `baseline gate` record (a `tmp/` branch or a commit already on `origin`'s default branch needs none), and new `refs/tags/v*` tags, which `ios/Tools/release.py upload` makes after a successful upload.
  It refuses `main`, any `release/*` branch, a delete, any other ref and any other remote.
- The gate reads its commands and gates from `main`, so a change to `.no-mistakes.yaml` takes effect once it merges.
- A fix to a released build goes to `main` first, then onto `release/X.Y` (a branch `release.py fix-branch X.Y` makes on GitHub after the captain's yes on a card, never pushed), then `git push origin <branch>`.
  `release.py` builds only from `main` or `release/*`, and `release.py upload` only from a commit the nightly full run passed unless the captain types an override (`docs/RELEASING.md`, "A fix to a released build").
- Run `scripts/install-gate-guard.sh` once per Mac, and again after `no-mistakes init` or a change to `.githooks`.
  It copies `.githooks/pre-push`, `pre-commit` and `reference-transaction` into the gate's hooks folder, and `.githooks/pre-receive` there as `pre-receive.no-mistakes-user`, which the gate's own pre-receive hook runs.
- When the branch conflicts with `main`, bring it up to date in your own clone.
- To check the guards, run `python3 scripts/test-gate-guard.py` and `python3 scripts/test-gate-simulator-guard.py`, or run a hook directly and read its exit code.
  Never push to see whether a hook stops you.
