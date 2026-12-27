---
name: gate-push
description: PraiseLineup's push rules beyond the push command - the issue a push needs, how batched merges close issues, a fix to a released build on release/X.Y, the push hook and its tests, and what to do when a branch conflicts. Read before pushing a release fix, changing .githooks, or when a push is refused.
---

# Pushing

Infinitary's own review and checks replace the no-mistakes gate: never run `no-mistakes`.

AGENTS.md, "Pushing", holds the push command.
`docs/CI-CD.md` describes the checks run by hand, the linked-issue rule and batched merges as they run; `docs/RELEASING.md` the release branches.

- Open an issue that describes the problem first, then put a plain `Closes #<n>` in the pull request's text, the story's project text and its Why, as GitHub reads a closing line anywhere in the description that merges.
- When Infinitary merges changes together through a batch pull request, it closes each change's own pull request unmerged with the note "This change merged as part of #N", and `.github/workflows/close-batched-issues.yml` then closes the issues that pull request named in its description; the job matches those words, so it stops if Infinitary changes them.
- A crew push runs the checks the change reaches by hand, then `git push origin <branch>`; no hook runs or asks for those.
- Once `main` or the pushed commit holds the stage check, scripts/plan-first.sh, the hook checks out the newest commit of each pushed branch and runs the stage check (guard against origin/main) and the proof check on it, using `main`'s copies; a refusal stops the push.
  The proof check also builds the app's store for the Mac: when it fails on a type it cannot find, a file in the app's `Store` or `Sync` folder uses a screen's type, and a stand-in in `proofs/cases/app/Sources/PraiseLineup/StandIns.swift` fixes it (`docs/ARCHITECTURE.md`, "Rules to prove").
  A fix branch cut from `release/X.Y` is judged against that release branch instead.
  Fetch first when the hook's answer looks out of date: it judges against the `origin/main` your clone has.
- `sh scripts/set-up-clone.sh`, run once in each clone, turns the hook on and keeps the connection to GitHub alive while the hook works, so a push needs no ssh setting of its own.
  When a push ends with exit 141 and "Connection to github.com closed by remote host" after the hook passed, its clone lacks that: run the script, then push again.
- `origin` accepts two kinds of push (`.githooks/pre-push`): a branch other than `main` and `release/*`, and new `refs/tags/v*` tags, which `ios/Tools/release.py upload` makes after a successful upload.
  It refuses `main`, any `release/*` branch, a delete, any other ref and any other remote.
- A fix to a released build goes to `main` first, then onto `release/X.Y` (a branch `release.py fix-branch X.Y` makes on GitHub after the captain's yes on a card, never pushed), then `git push origin <branch>`.
  `release.py` builds only from `main` or `release/*`, and `release.py upload` only from a commit the full run passed (or a rerun of it, `docs/RELEASING.md`, "Rerun what failed") unless the captain types an override (`docs/RELEASING.md`, "A fix to a released build").
- When the branch conflicts with `main`, bring it up to date in your own clone.
- To check the hook, run `python3 scripts/test_pre_push_hook.py`, or run the hook directly and read its exit code.
  Never push to see whether a hook stops you.
