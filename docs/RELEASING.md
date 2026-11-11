# Versions, change log and release notes

This covers how the app gets its version, its build number, its change log, its What's New text and its tags. The full release runbook (TestFlight to App Store) is a separate task (PLS-311 plan A, task 6).

## The rules

- **Version** `X.Y.Z`: `1.0.0` at the App Store launch, `1.0.1` for a fix, `1.1.0` for new features, `2.0.0` for a breaking change.
- **Build number**: a whole number that rises with every upload to App Store Connect. `release.py bump` sets it to the commit count, or one above the current build when that is higher, so each build traces to one commit and never goes backwards.
- **One place**: `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `ios/PraiseLineup.xcodeproj/project.pbxproj`. The app and the widget both inherit them. Never type them by hand.
- **Tags**: `v1.0.0-b9` for the upload of build 9 of 1.0.0, and `v1.0.0` on the build that goes to the App Store. The script never pushes a tag.
- **Server first**: the server ships before the app and keeps serving every app version at or above its minimum app version.

## Each release

All commands run from the repository root, on `main`, with a clean working copy.

1. `python3 ios/Tools/release.py bump 1.0.0` sets the version and a new build number.
2. `python3 ios/Tools/release.py changelog` drafts the `1.0.0` section of `CHANGELOG.md` from the `feat`, `fix`, `perf` and breaking (`!`) commit subjects since the last `vX.Y.Z` tag. Chores, docs, tests, refactors and build-only scopes (`gate`, `ci`, `e2e`, `install`, `nightly`, `tools`) stay out. Edit the draft in plain words.
3. Write `docs/release-notes/1.0.0/en.txt` and `nl.txt`: the App Store's What's New text, also used as TestFlight's What to Test. At most 4,000 characters each, plain words for a church team. `python3 ios/Tools/release.py notes-check` checks both exist and fit.
4. Commit as `chore(release): 1.0.0 (9)` through the gate, and merge.
5. `python3 ios/Tools/release.py tag` (add `--release` when this build goes to the App Store) refuses unless the notes, the change log section and a clean working copy are ready, then tags the commit and prints the push command.

`python3 ios/Tools/release.py status` shows the current version, build number and last release tag. Tests: `python3 ios/Tools/test_release.py`.
