# Versions, change log and release notes

This covers how the app gets its version, its build number, its change log, its What's New text and its tags. The full release runbook (TestFlight to App Store) is [RELEASE.md](RELEASE.md).

## Branches

- **`main`** is the only branch that receives new work. Each change is a short task branch (`inf/...`, or `fm/...` for the fleet's tasks) that the no-mistakes gate pushes and opens as a pull request against `main`. The pull request is squashed into one commit on `main`.
- **`release/X.Y`** exists only while a released build needs a fix that cannot wait (see "A fix to a released build" below). The captain makes it on GitHub from the newest `vX.Y.*` tag. Delete it once a newer version from `main` has replaced it.
- **Task branches are deleted when their pull request merges.** The GitHub setting "Automatically delete head branches" is on in both repositories (PLS-565 piece 6). Branches merged before the setting was on are removed once, by hand, after the captain's yes. A branch with an open pull request is never deleted.
- There is no `develop` branch. Work that is not ready for people goes behind a feature switch (`docs/TECH-SPEC.md` section 13), not into a long-lived branch.
- **Tags** name each upload (`vX.Y.Z-bU.A`) and each App Store build (`vX.Y.Z`). The server's tags (`live-YYYY-MM-DD-N`) are in its repository (`docs/RELEASE.md`).

## The rules

- **Version** `X.Y.Z`: `1.0.0` at the App Store launch, `1.0.1` for a fix, `1.1.0` for new features, `2.0.0` for a breaking change.
- **Build number**: `upload.attempt`, as in `0.2.0 (1.1)`. The upload counts every build made for TestFlight, from 1 at the reset to 0.2.0, and keeps counting across versions (`0.2.0 (1.1)`, `0.2.0 (2.1)`, then `0.3.0 (3.1)`). The attempt is always `1`. `release.py bump` sets the next upload number, counted from the highest build tag on any branch; `--build` takes only a higher `U.1` that no tag holds. It never uses the commit count, and it refuses a version below the current one and the current version while it still holds a whole-number build (`0.1.0`). Builds 1 and 352 stay under 0.1.0. Apple needs a build number that is unique and rising within a version; the upload number never repeats.
- **One place**: `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `ios/PraiseLineup.xcodeproj/project.pbxproj`. The app and the widget both inherit them. Never type them by hand.
- **Tags**: `v1.0.0-b9.1` for the upload of build 9.1 of 1.0.0, and `v1.0.0` on the build that goes to the App Store. `release.py upload` creates and pushes them after Apple accepts the build; `release.py tag` only tags locally.
- **Server first**: the server ships before the app and keeps serving every app version at or above its minimum app version.

## Each release

All commands run from the repository root, on `main` (or on `release/X.Y` for a fix to a released build, below), with a clean working copy.

1. `python3 ios/Tools/release.py bump 1.0.0` sets the version and the next build number (the same version again gives the next upload).
2. `python3 ios/Tools/release.py changelog` drafts the `1.0.0` section of `CHANGELOG.md` from the `feat`, `fix`, `perf` and breaking (`!`) commit subjects since the last `vX.Y.Z` tag. Chores, docs, tests, refactors and build-only scopes (`gate`, `ci`, `e2e`, `install`, `nightly`, `tools`) stay out. Edit the draft in plain words.
3. Write `docs/release-notes/1.0.0/en.txt` and `nl.txt`: the App Store's What's New text, also used as TestFlight's What to Test. At most 4,000 characters each, plain words for a church team. `python3 ios/Tools/release.py notes-check` checks both exist and fit.
4. Commit as `chore(release): 1.0.0 (9.1)` through the gate, and merge.
5. (Rhythm and the nightly rule are in "Build only from a passed nightly run" below.) `python3 ios/Tools/release.py upload` (add `--release` when this build goes to the App Store) is the one upload step. It refuses unless the notes, the change log section and a clean working copy are ready and no tag holds the build number, asks `Type yes`, archives into `~/Library/Developer/Xcode/Archives/<date>/` (kept for the Organizer and its dSYMs), uploads with `ios/ExportOptions.plist` and, only after `Upload succeeded`, tags the commit `vX.Y.Z-bU.A` (plus `vX.Y.Z` with `--release`) and pushes just those tags to `origin`. `.githooks/pre-push` lets that push through because every ref is a `refs/tags/v*` tag; any branch push to `origin` stays refused. Nothing uploads without the captain's yes typed at that prompt; there is no option that skips it. If the push fails the tag stays local and the script prints the `git push origin refs/tags/...` line. `release.py tag` still tags without uploading.

## Build only from a passed nightly run

`release.py upload` refuses a commit that the nightly full run has not passed (PLS-565 option B, piece 4). The nightly run (`ios/Tools/nightly_ui_tests.sh`) writes a `result` file, `passed <commit>` or `failed <commit>`, in its folder under `~/Library/Application Support/PraiseLineup/nightly/runs` for every full run of `origin/main` or of a `--ref`; a `--here` or `--only` trial writes none. `upload` accepts the commit being built when it is a passed commit, or sits on top of one with only release files changed since (the version in `project.pbxproj`, `CHANGELOG.md`, `docs/release-notes/`), which is what the release commit does. Any product change after the passed commit, a failed run and a missing run all refuse before anything is built. The scheduled run skips a commit that already has a `result`, so to test a failed commit again run `nightly_ui_tests.sh --again` (`ios/README.md`).

- **A nightly run on another Mac.** `PL_NIGHTLY_REMOTES` (space-separated ssh destinations, such as `ci@build-mac`) names Macs whose nightly `result` files `upload` also reads, over `ssh` with keys only (`BatchMode`), in the same folder (`~/Library/Application Support/PraiseLineup/nightly/runs/*/result`). Only a line `passed <full 40-character commit>` counts, and the commit must still be HEAD or an ancestor with only release files changed since; a Mac that cannot be reached, a failed run or any other text covers nothing (`upload` prints why ssh failed, and the refusal names the Macs it read), and the usual refusal and override apply. When `PL_NIGHTLY_REMOTES` is not set, `release.py` reads the same destinations from the file `remotes` in the nightly folder (`~/Library/Application Support/PraiseLineup/nightly/remotes`, one or more destinations on a line, `#` comments and blank lines ignored), so the Mac you cut releases on keeps the other Mac's address without an exported variable and no computer name goes into the repository; a set `PL_NIGHTLY_REMOTES`, even empty, wins over the file. With neither, nothing is run over ssh. A nightly run's folder keeps only its `result` and `summary.md` once it is 14 days old (derived data goes when the run ends), which still counts for an upload. A trial nightly on the other Mac must have passed before the nightly moves there.
- **Override.** `release.py upload --override "reason"` builds anyway, only after the captain types `override` at a second prompt (before the usual `Type yes`). The tag's message then reads `override by the captain, no passing nightly full run on <commit>: <reason>`; a covered build's message names the passed commit instead. Read it with `git tag -n1 vX.Y.Z-bU.A`.
- **A fix branch** (`release/X.Y`) is tested by `nightly_ui_tests.sh --ref origin/release/X.Y`, which leaves the same `result`; without it the upload needs the override.
- **Rhythm.** Releases and uploads can happen on any day, with no weekday limit. Before the upload, check `latest/summary.md` says `Nightly passed` for the commit you release from, bring the release commit (version, change log, notes) in through the gate on top of that commit, then `release.py upload`. A fix whose commit has no passed nightly run yet uses the fix branch above or an override.

## A fix to a released build (`release/X.Y`)

Fixes go to `main` first and ship with the next version from `main`. Cut a fix branch only when a released build needs a fix that cannot wait, because an iPhone fix takes days to reach phones and a build from `main` would carry every newer change.

1. Merge the fix to `main` through the gate, as always.
2. Make the branch on GitHub at the newest `vX.Y.*` tag (for example `release/0.2` at `v0.2.0`): `gh api repos/{owner}/{repo}/git/refs -f ref=refs/heads/release/X.Y -f sha="$(git rev-parse 'vX.Y.Z^{commit}')"`, then `git fetch origin release/X.Y`. This is the captain's step. `.githooks/pre-push` refuses every branch push to `origin`, so the branch is made on GitHub rather than pushed, and the guard stays as it is.
3. Copy only the fix onto a task branch cut from `release/X.Y` (`git cherry-pick`), then push it through the gate against that branch, naming the fix's issue: `no-mistakes axi run --base-branch release/X.Y --closes <issue number>`. The gate opens its pull request against `release/X.Y` instead of `main`.
4. On `release/X.Y`, `release.py bump X.Y.Z+1`, the change log, the notes, the release commit through the gate (again against `release/X.Y`), then `release.py upload`, which tags `vX.Y.Z+1-bU.A`.
5. No features on the branch, only fixes already on `main`. Delete it once a newer version from `main` has replaced it. From the first App Store version, every fix to a released version takes this path.

`release.py bump`, `tag` and `upload` run on `main` or `release/X.Y` and refuse any other branch; on `release/X.Y` they refuse a version outside `X.Y.Z`. The upload number still counts from the highest build tag on any branch, so the two branches never repeat a build number.

`python3 ios/Tools/release.py status` shows the current version, build number and last release tag, such as `PraiseLineup 0.2.0 (1.1)`. Every TestFlight build starts with a merged release commit that takes the next number: an uncommitted bump would repeat a number and Apple would refuse the upload. `ios/ExportOptions.plist` sets `manageAppVersionAndBuildNumber` to false, so Xcode keeps the number the project holds; when you distribute from the Organizer, leave **Manage Version and Build Number** off. Tests: `python3 ios/Tools/test_release.py`.
