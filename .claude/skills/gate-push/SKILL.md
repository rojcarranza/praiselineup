---
name: gate-push
description: The maintainer's side of PraiseLineup's no-mistakes gate beyond the push command - the issue a push needs, how batched merges close issues, a fix to a released build on release/X.Y, the gate's guard hooks and their tests, and what to do when the gate finds a conflict. Read before pushing a release fix, changing .githooks or the gate's set-up, or when a push or gate run is refused.
---

# Pushing

Infinitary's own review and checks replace the no-mistakes gate: never run `no-mistakes`.
AGENTS.md, "Pushing", holds the push command. `docs/CI-CD.md` describes the gate, the linked-issue rule and batched merges as they run; `docs/RELEASING.md` the release branches.

- The gate opens no pull request (`pr` is on the skip list), so its `Closes #<n>` line never exists and `-o no-mistakes.closes=<n>` is not sent (`axi run` refuses `--closes` together with a skip list that holds `pr`). Open an issue that describes the problem first, then put a plain `Closes #<n>` in the pull request's text, the story's project text and its Why, as GitHub reads a closing line anywhere in the description that merges. `.githooks/pre-receive` accepts a push whose `no-mistakes.skip` list holds `pr` and refuses any other push that names no issue.
- When Infinitary merges changes together through a batch pull request, it closes each change's own pull request unmerged with the note "This change merged as part of #N", and `.github/workflows/close-batched-issues.yml` then closes the issues that pull request named in its description; the job matches those words, so it stops if Infinitary changes them.
- A crew push is `git push origin <branch>`; no gate run comes first.
  A gate agent's run worktrees (where `NO_MISTAKES_GATE` is set) take their git hooks from the gate's own hooks folder, not from `.githooks`.
- `origin` accepts two kinds of push (`.githooks/pre-push`): a branch, and new `refs/tags/v*` tags, which `ios/Tools/release.py upload` makes after a successful upload. It refuses `main`, any `release/*` branch, a delete, any other ref and any other remote.
- The gate reads its commands and gates from `main`, so a change to `.no-mistakes.yaml` takes effect once it merges.
- A fix to a released build goes to `main` first, then onto `release/X.Y` (a branch `release.py fix-branch X.Y` makes on GitHub after the captain's yes on a card, never pushed), then `git push origin <branch>`. `release.py` builds only from `main` or `release/*`, and `release.py upload` only from a commit the nightly full run passed unless the captain types an override (`docs/RELEASING.md`, "A fix to a released build").
- Run `scripts/install-gate-guard.sh` once per Mac, and again after `no-mistakes init` or a change to `.githooks`. It copies `.githooks/pre-push`, `pre-commit` and `reference-transaction` into the gate's hooks folder, and `.githooks/pre-receive` there as `pre-receive.no-mistakes-user`, which the gate's own pre-receive hook runs.
- When the branch conflicts with `main`, bring it up to date in your own clone.
- To check the guards, run `python3 scripts/test-gate-guard.py` and `python3 scripts/test-gate-simulator-guard.py`, or run a hook directly and read its exit code. Never push to see whether a hook stops you.
