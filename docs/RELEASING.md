# Versions, change log and release notes

This covers how the app gets its version, its build number, its change log, its What's New text and its tags.
The full release runbook (TestFlight to App Store) is [RELEASE.md](RELEASE.md).

## Branches

- **`main`** is the only branch that receives new work.
  Each change is a short task branch (`inf/...`, or `fm/...` for the fleet's tasks) that its sender pushes and opens as a pull request against `main`.
  The pull request is squashed into one commit on `main`.
- **`release/X.Y`** exists only while a released build needs a fix that cannot wait (see "A fix to a released build" below).
  `release.py fix-branch X.Y` makes it on GitHub from the newest App Store tag `vX.Y.Z` of the line (its newest TestFlight upload when the line never reached the App Store), after the captain's yes on a card (the fleet runs it; no step is the captain's).
  `release.py status` names a fix branch a newer version from `main` has replaced, and says to delete it.
- **Task branches are deleted when their pull request merges.**
  The GitHub setting "Automatically delete head branches" is on in both repositories (PLS-565 piece 6).
  Branches merged before the setting was on are removed once, by hand, after the captain's yes.
  A branch with an open pull request is never deleted.
- There is no `develop` branch.
  Work that is not ready for people goes behind a feature switch (`docs/TECH-SPEC.md` section 13), not into a long-lived branch.
- **Tags** name each upload (`vX.Y.Z-bN`) and each App Store build (`vX.Y.Z`).
  The server's tags (`live-YYYY-MM-DD-N`) are in its repository (`docs/RELEASE.md`).

## The rules

- **Version** `X.Y.Z`: `1.0.0` at the App Store launch (always typed by hand), then `1.0.1` for a fix, `1.1.0` for new features, `2.0.0` for a breaking change; before 1.0.0 a feature or a breaking change raises the middle number (`0.2.3` to `0.3.0`) and a fix the last (`0.3.1`), the same rule as after 1.0.0.
  It is the version the commit's project file holds: `release.py bump` changes it as an ordinary change through a pull request (with no argument it sets the proposed version), and `upload` builds the version the commit it takes already holds.
  The tool proposes the version from the commit subjects since the newest build tag, which `status` and `bump` show: a breaking change or a `feat` raises the middle number before 1.0.0, a `fix` or `perf` the last, and chores, docs, tests, refactors, the build-only scopes and commits that change no file the app is built from raise nothing (the same commits the change log draft leaves out, step 4).
  `upload` and `bump` refuse a version at or below the newest version tag, release or build, that the commit holds, a version at or below a tag of its `X.Y` line that the commit does not hold (an older commit, or a fix on `release/X.Y` beside a TestFlight upload of `main`), and a version below the proposal.
- **Build number**: one whole number, as in `0.3.0 (7)`.
  It counts every build made for TestFlight and keeps counting across versions (`0.3.0 (7)`, then `0.3.1 (8)`).
  `release.py upload` takes the next number, one above the highest build tag on any branch and the number the commit's project file holds; `--build` takes only a higher whole number that no tag holds.
  A tag from before whole numbers, such as `v0.2.3-b6.1`, counts as its first number (6), so the next build after it is 7. It never uses the commit count.
  Apple needs a build number that is unique and rising within a version, and takes whole numbers; this one never repeats.
  An upload that ended unclear leaves no tag: look in TestFlight; if the build arrived, tag the commit by hand (`git tag -a vX.Y.Z-bN <commit>`, then push the tag), otherwise run `upload` again with the same number.
- **Fix-build rule**: a build testers have received closes its version.
  A fix to it gets the next patch version and the next build number (`0.3.0 (7)`, fix `0.3.1 (8)`), each with its own What's New text.
  The same version uploads again only when Apple never received the build (no tag exists).
  After launch, an urgent fix to a released version stays on `release/X.Y` (see "A fix to a released build").
- **One place**: `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `ios/PraiseLineup.xcodeproj/project.pbxproj`.
  The app and the widget both inherit them.
  `MARKETING_VERSION` is the version `main` builds toward and changes only through `release.py bump`.
  A release does not commit a build number: `release.py upload` stamps the build number (and the version) into a clean clone of the commit it builds, so the `CURRENT_PROJECT_VERSION` checked in on `main` stays where it was and only counts as a floor for the next build number.
  Never type either by hand.
- **Tags**: `v1.0.0-b9` for the upload of build 9 of 1.0.0, and `v1.0.0` on the build that goes to the App Store.
  Both name the commit the full run passed, which is the commit that was built.
  A version closes with its first upload, so `--release` works only on that upload; when the App Store build is chosen later from TestFlight, put `vX.Y.Z` on it by hand: `git tag -a vX.Y.Z vX.Y.Z-bN^{commit}`, then `git push origin refs/tags/vX.Y.Z`.
  `release.py upload` creates and pushes them after Apple accepts the build.
- **Two terms (PLS-822).**
  A *technical release* is an upload: a build made from a passed commit and sent through TestFlight or the App Store, whose new features ship switched off.
  A *feature release* is switching a feature on later in Owner admin; it needs no new build.
  A fixes-only upload is a technical release with nothing switched off.
  `release.py upload` lists the build's feature switches before the captain's yes and writes them into the tag's message, and `release.py notes-check` and `upload` refuse a switch with no text in `docs/app-store/review-notes.md`.
  The turn-on routine is in [RELEASE.md](RELEASE.md).
- **Server first**: the server ships before the app and keeps serving every app version at or above its minimum app version.

## Each release

A release is a passed commit.
No release commit or merge pause is needed: `main` keeps moving while the build is made.
Commands run from the repository root; the working copy may be on any branch and may hold uncommitted edits, because the build is made in a clean clone.

1. **Set the version.** `python3 ios/Tools/release.py status` proposes the version the commits since the last upload call for.
   `python3 ios/Tools/release.py bump` (or `bump 1.0.0` to type one) changes `MARKETING_VERSION` only; merge it through a pull request like any change.
   Every upload needs a version above the last uploaded one.
2. **Write the What's New text with the work.** `docs/release-notes/<version>/en.txt` and `nl.txt`: the App Store's What's New text, also used as TestFlight's What to Test.
   At most 4,000 characters each, plain words for a church team.
   They merge through a pull request like any other document, at any time before the upload; `python3 ios/Tools/release.py notes-check 1.0.0` checks both exist and fit, and that `docs/app-store/review-notes.md` has a `## <switch>` section for every feature switch in the code.
   `upload` reads them from the newest `origin/main` (or `origin/release/X.Y`), not from the commit it builds, so notes merged after the last passing run need no new run.
   `upload` refuses when they are missing.
3. **Upload.**
   First run the whole proof check from nothing on the commit to release ([RELEASE.md](RELEASE.md), "Before any build goes out").
   Check `latest/summary.md` in the nightly folder (see below) says `Nightly passed`, or, after a passing rerun, that the rerun's own `summary.md` in `runs/` does (`latest` stays on the failed full run); the full run is started by hand before the upload.
   `python3 ios/Tools/release.py upload` (add `--release` when this build goes to the App Store; `--commit <sha>` for a passed commit other than the default, the newest passed commit on `origin/main`) is the one upload step.
   It refuses a commit that is not passed, not on `origin/main` (or the matching `origin/release/X.Y`), without notes, or with a version at or below a tag or below the proposal, and a tag that already holds the build number.
   It makes a clean clone of the commit in a temporary folder, stamps the version and the next build number into the clone, and writes the Google and Spotify client ids and the TelemetryDeck app id from Infisical into the clone's git-ignored `ios/Config/Google.local.xcconfig`, `ios/Config/Spotify.local.xcconfig` and `ios/Config/TelemetryDeck.local.xcconfig` (the `ios/Tools/write_*_config.sh` writers), and stops, building nothing, if Infisical cannot give any one of them: sign in with `infisical login` if it is signed out, or set the key in Infisical if it is empty there ([SECRETS.md](SECRETS.md)), then run it again.
   It prints the feature switches the commit holds (refusing, before anything is built, one with no text in `docs/app-store/review-notes.md`), then asks `Type yes`, naming the version, the build and the commit's short id and subject; archives the clone into `~/Library/Developer/Xcode/Archives/<date>/` (kept for the Organizer and its dSYMs; the clone's derived data lives in the same temporary folder and goes with it), reads the archived app's Info.plist and refuses when `PLGoogleClientID`, `PLSpotifyClientID` or `PLTelemetryDeckAppID` is empty, removing that archive and uploading nothing, then uploads with `ios/ExportOptions.plist` and, only after `Upload succeeded`, tags the passed commit `vX.Y.Z-bN` (its message names the switches; plus `vX.Y.Z` with `--release`) and pushes just those tags to `origin`.
   `.githooks/pre-push` lets that push through because every ref is a `refs/tags/v*` tag; it refuses a branch push of `main` or `release/*`.
   A hand run uploads nothing without the captain's yes typed at that prompt, and `--yes` does not exist; the only other way is a login run's exact `--confirm` (3a).
   If the push fails the tag stays local and the script prints the `git push origin refs/tags/...` line.
   Nothing is written into the working copy.
3a.
**Upload without typing (PLS-912).** `python3 ios/Tools/release.py upload --dry-run` runs every check, prints the line `0.3.0 (7) <commit>` that `--confirm` must repeat exactly, and builds nothing.
The release task then asks Infinitary's secret-approval card for the release login (below) for one run and starts `release.py upload --confirm "<that line>"`; the captain's tap on that card is the yes, and replaces the typed one.
With the login in its environment `upload` reads the three ids and the App Store Connect key from Infisical with that login alone, signs and uploads with the key (`-authenticationKeyPath`, `-authenticationKeyID`, `-authenticationKeyIssuerID`) instead of Xcode's Apple Account, and removes the key file when it ends.
A wrong `--confirm`, or none, is refused before the clone and before any Infisical call, so it builds nothing and reads no key; the dry run also prints the feature switches, which the tap card's reason names, and with `--override "reason"` the line ends in ` override: <reason>` and that text is the override's confirmation; `--confirm` without the login is refused.
Without the login a run is a hand run: the person's `infisical login`, Xcode's Apple Account and the typed yes.
A hand run still types `override` at a second prompt.
Choosing the version, uploading a commit whose full run failed, submitting to the App Store or to outside testers, and the device check stay the captain's.
The first run with a new key makes the "Created via API" development certificate in the Mac's login Keychain; the captain says yes to that once.
   **What the tap run's environment holds (PLS-953).**
   Infinitary starts the run with only the variables it keeps from its own environment (`PATH`, `HOME`, `USER`, `LOGNAME`, `LANG`, `LC_ALL`, `LC_CTYPE`, `LC_MESSAGES`, `TZ`, `TMPDIR` and `TERM`) and the three it injects: no `SSH_AUTH_SOCK` and no `DEVELOPER_DIR`.
   `upload` needs from them a `PATH` that reaches `python3`, `git`, `ssh`, `infisical` and `xcodebuild` (Infinitary's is the person's login-shell search path), `HOME` (the nightly folder and its `remotes` file, `~/.ssh` and Xcode's Archives folder), the full Xcode through `xcode-select -p` or a `DEVELOPER_DIR` the command sets, and an ssh agent that holds a key each Mac in `remotes` takes.
   With no `SSH_AUTH_SOCK`, `upload` uses the agent launchd keeps for the Mac's login session (`launchctl getenv SSH_AUTH_SOCK`) to read the other Macs' results and to push the tags, and says so in one line, so the injected command adds nothing for ssh.
   When launchd names no agent either, the other Mac's refusal is followed by `This run has no ssh agent`, and `upload` refuses as for a commit with no passing run.
   When the agent holds no key the other Mac takes, the refusal is ssh's own `Permission denied (publickey)`: add the key to the agent with `ssh-add` and ask again.
4. **Draft the change log after the upload.** `python3 ios/Tools/release.py changelog 1.0.0` drafts the `1.0.0` section of `CHANGELOG.md` from the `feat`, `fix`, `perf` and breaking (`!`) commit subjects between the newest tag of a lower version (an upload tag counts, so the draft starts where the testers' last build ended) and the uploaded build's tag, so a commit merged after the passed commit stays out.
   Chores, docs, tests, refactors and build-only scopes (`gate`, `ci`, `e2e`, `install`, `nightly`, `release`) stay out.
   A commit of any other scope, a breaking one included, counts only when it changes a file the app is built from: a folder of the app or its extensions, a local package's sources, or a target's Info.plist or entitlements (`APP_FILES` in `ios/Tools/release.py`).
   One that changes only the developer tools, tests, documents or build settings (the project file and `ios/Config`) stays out, so add by hand a build setting change that people would notice.
   Edit the draft in plain words and merge it through a pull request like any change.

`python3 ios/Tools/release.py status 0.2.2` lists that version's tags with their short commits and subjects, and the GitHub pages that browse each build and compare it with the build uploaded before it (see "Switch to a shipped build").
`python3 ios/Tools/release.py status` shows the version checked in, its build-number floor, the last release tag, the last build tag, the next build number (the same number `upload` would stamp) and the proposed version.
`ios/ExportOptions.plist` sets `manageAppVersionAndBuildNumber` to false, so Xcode keeps the number the clone holds; when you distribute from the Organizer, leave **Manage Version and Build Number** off.
Tests: `python3 ios/Tools/test_release.py`, `python3 ios/Tools/test_release_changelog.py` (the commits the change log draft and the proposed version read) and `python3 ios/Tools/test_release_login.py` (the release login); `PL_REAL_CLONE_ARCHIVE=1 python3 ios/Tools/test_release.py RealCloneArchiveTests` also archives a clean clone of this repository with the real Xcode (unsigned, no Apple services, a few minutes) and runs when `upload`'s clone path changes.

## Build only from a passed full run

`release.py upload` refuses a commit that the full run has not passed itself (PLS-565 option B, piece 4; PLS-813 part 2).
The full run (`ios/Tools/nightly_ui_tests.sh`), started by hand before an upload and never on a schedule, writes a `result` file, `passed <commit>` or `failed <commit>`, in its folder under `~/Library/Application Support/PraiseLineup/nightly/runs` for every full run of `origin/main` or of a `--ref`; a `--here` or `--only` trial writes none, and neither does a run whose `PL_NIGHTLY_UI_SELECTION` is narrower than the whole UI bundle.
`upload` accepts only a commit with a `passed` result of its own: a commit on top of a passed one is not covered, release files only or not.
The one other way to a `passed` result is a rerun of a failed full run with test-only fixes ("Rerun what failed" below), which passes the failed commit itself.
A failed run and a missing run refuse before anything is built.
A commit that already has a `result` is not run again, so to test a failed commit again run `nightly_ui_tests.sh --again` (`ios/README.md`).

- **A full run on another Mac.** `PL_NIGHTLY_REMOTES` (space-separated ssh destinations, such as `ci@build-mac`) names Macs whose `result` files `upload` also reads, over `ssh` with keys only (`BatchMode`) through the ssh agent (the one launchd keeps when the run has no `SSH_AUTH_SOCK`, step 3a), in the same folder (`~/Library/Application Support/PraiseLineup/nightly/runs/*/result`).
  Only a line `passed <full 40-character commit>`, or a rerun's `passed <commit> rerun <full run> <rerun>`, counts; a Mac that cannot be reached, a failed run or any other text covers nothing (`upload` prints why ssh failed, and the refusal names the Macs it read), and the usual refusal and override apply.
  When `PL_NIGHTLY_REMOTES` is not set, `release.py` reads the same destinations from the file `remotes` in the nightly folder (`~/Library/Application Support/PraiseLineup/nightly/remotes`, one or more destinations on a line, `#` comments and blank lines ignored), so the Mac you cut releases on keeps the other Mac's address without an exported variable and no computer name goes into the repository; a set `PL_NIGHTLY_REMOTES`, even empty, wins over the file.
  With neither, nothing is run over ssh.
  A run's folder keeps only its `result` and `summary.md` once it is 14 days old (derived data goes when the run ends), which still counts for an upload.
- **Override.** `release.py upload --override "reason"` builds anyway, only after the captain types `override` at a second prompt (before the usual `Type yes`), or, in a login run, when `--confirm` names it exactly (3a).
  The tag's message then reads `override by the captain, no passing full run on <commit>: <reason>`; a covered build's message names the passed commit instead, and after a rerun both runs.
  Read it with `git tag -n1 vX.Y.Z-bN`.
- **A fix branch** (`release/X.Y`) is tested by `nightly_ui_tests.sh --ref origin/release/X.Y`, which leaves the same `result` for the branch's newest commit; without it the upload needs the override.
- **Rhythm.**
  Releases and uploads can happen on any day, with no weekday limit, and merging never pauses.
  When a passed commit is the one to ship, run `release.py upload`.
  When the commit to ship has no passed run yet, start the full run on the Mac the release is cut from: `sh ios/Tools/nightly_ui_tests.sh`, about 7.5 to 8 hours by the December 2026 stage times, less about an hour since the UI tests look for an element at once (measured on 26 December 2026, issue #1293; the UI stages run one after the other, and the run stops at 9), or use the override.
  It tests the newest `main`; start it only once the fixes the upload is waiting for are merged.
  That Mac needs a simulator runtime of the iOS version `ios/ShotBaselines/ios-version` names: without it the run ends at its start, says how to install it and writes no result.

## Rerun what failed

When a full run finished and failed only because tests or approved pictures were wrong, merge the fix to `main`, then run the failed commit's own app code with the fix's tests, on the Mac that made the full run:

```sh
sh ios/Tools/nightly_ui_tests.sh --rerun <failed commit> --fix <fix commit on main> [--fix <another>]
```

- **What it builds.**
  The failed commit, plus each fix's own changes to test files (`ios/PraiseLineupTests` and `ios/PraiseLineupUITests`, not their `Support` folders) and to approved pictures (`ios/ShotBaselines`).
  A fix's changes to documents are left out.
  A test file main changed before the fix takes only the fix's own lines.
  The backend is the commit the full run tested against.
- **What it runs.**
  Every failed test, every test in a changed test file, and for a changed picture every test of the harness it belongs to, on the devices they belong to.
  The chart fit test that takes only a sample of the songs under the Thread Sanitizer also runs on every song without it, whenever its file changed.
  A changed `TwoDeviceJourney` or `PerformanceUITests` runs its whole stage.
- **When all pass.**
  It writes `passed <failed commit> rerun <full run> <rerun>` in its own folder, which `release.py upload` accepts for the failed commit and never for the fix's.
  The summary, the commit status and the upload's tag name both runs.
  A rerun that fails writes no result, so the commit stays failed.
- **When it refuses**, before anything is built, and asks for a whole run (`--again`):
  - a fix changes app code, a package, a project file, the run's own scripts, a shared test helper (a `Support` file, a test file with no test, a declaration other test files use, or tests another suite inherits), a document a test reads (`docs/PRIVACY-POLICY.md`), any other file that is no document, or deletes a test file;
  - the full run was cut short, or is from before the run could be rerun;
  - a stage failed without naming a test: the build, a server, the release archive, the Mac smoke check, the random orders, the pretend server against the real one, a speed measurement, a package test, a race report, or a test process that died;
  - a failed test's own code, the code around the tests in its file and its approved pictures are as they were when it failed, since nothing is retried;
  - no approved picture or test file changes, or the commit has passed already;
  - a fix renames or removes the chart fit test the run asks for by name.
- **What it does not check.**
  The planner reads Swift as text, not as the compiler does, and refuses when it cannot tell whether a declaration is shared.
  It does not check that Xcode, the simulators or the Mac's settings are as they were in the full run.
  The app's code is the failed commit's, but the run's own scripts are those of the clone it is started from, normally `main`'s newest.

## Switch to a shipped build

There is no standing branch per release: each upload's tag is the record of what shipped (PLS-851).
To look at or build from a shipped build:

1. `python3 ios/Tools/release.py status X.Y.Z` prints its tags, commits, subjects and the GitHub pages to browse it and compare it with the build before.
2. Make a worktree at the tag in the temporary folder, never in your home folder: `git worktree add --detach "$TMPDIR/pl-vX.Y.Z" vX.Y.Z-bN`.
   It opens in about a second and its project file reads the shipped version and build number.
3. Remove it when done: `git worktree remove --force "$TMPDIR/pl-vX.Y.Z"`.

If the build needs a fix, make `release/X.Y` from the line's App Store tag only then (next section); a branch made earlier would only add a second name for the tag's commit.

## A fix to a released build (`release/X.Y`)

Fixes go to `main` first and ship with the next version from `main`.
Cut a fix branch only when a released build needs a fix that cannot wait, because an iPhone fix takes days to reach phones and a build from `main` would carry every newer change.

1. Merge the fix to `main` through a pull request, as always.
2. Make the branch: ask the captain on a card for a yes naming `release/X.Y` and its tag, then run `python3 ios/Tools/release.py fix-branch X.Y` (`--dry-run` says what it would make and makes nothing).
   It first fetches `origin`'s tags, so it chooses from every tag `origin` holds, not only this clone's.
   It makes `release/X.Y` through GitHub's API (`gh-axi api POST repos/{owner}/{repo}/git/refs`) at the App Store tag `vX.Y.Z` (the newest of that line; when the line never reached the App Store, at its newest TestFlight upload), then fetches it.
   It refuses, making nothing, when `origin`'s tags cannot be fetched, when no tag names an `X.Y.Z`, when that tag is not on `origin`, when `origin/release/X.Y` already exists, or when a newer line has its App Store tag `vX.Y.Z` (that version from `main` has replaced it: fix forward on `main`).
   A TestFlight upload of a newer line replaces nothing, because App Store users still run the older one.
   `.githooks/pre-push` refuses a push of any `release/*` branch to `origin`, so the branch is made on GitHub rather than pushed, and the guard stays as it is.
3. Copy only the fix onto a task branch cut from `release/X.Y` (`git cherry-pick`), together with `release.py bump` to a version above the newest version of the line that has any tag, App Store or TestFlight (0.2.5 when 0.2.3 is on the App Store and `main` uploaded 0.2.4 to TestFlight, not 0.2.4; a build testers received closes its version, so a fix is the next patch version; `release.py bump` and `upload` refuse a version at or below a tag of the line that the branch does not hold; `upload` first fetches `origin`'s tags, so it sees a TestFlight upload `main` tagged from another clone, and refuses when it cannot fetch them) and the What's New text, then run the checks the fix reaches (`docs/CI-CD.md`, "Checks run by hand") and push the branch with `git push origin <branch>`.
   `.githooks/pre-push` judges such a branch against `release/X.Y`, not `main`, so fetch `origin` first; it runs no stage or proof check while neither `release/X.Y` nor the commit holds them.
   Open the pull request against `release/X.Y` instead of `main`, with `Closes #<issue number>` for the fix's issue in its text.
4. Run the full run on the branch's new commit once it merges: `nightly_ui_tests.sh --ref origin/release/X.Y` (`ios/README.md`).
   When it passes, `release.py upload --commit <that commit>` builds it and tags `vX.Y.Z-bN`, where `X.Y.Z` is the version step 3 bumped to.
   There is no release commit.
5. No features on the branch, only fixes already on `main`.
   Delete it on GitHub once a newer version from `main` has replaced it, which it does when its App Store tag `vX.Y.Z` exists (`release.py status` says so); a local `origin/release/X.Y` outlives a branch deleted on GitHub until `git fetch --prune origin`, so run that after deleting it, or `upload` keeps refusing `main`.
   While `origin/release/X.Y` exists, `release.py upload` refuses an `X.Y.Z` build of a `main` commit that is not on the branch and names `X.(Y+1).0`, the version `main` ships next (`release.py bump`); a commit of the branch itself still uploads.
   From the first App Store version, every fix to a released version takes this path.

`release.py upload` builds only a commit on `origin/main` or `origin/release/X.Y`, and for a branch `release/X.Y` it refuses a version outside `X.Y.Z`.
The upload number still counts from the highest build tag on any branch, so the two branches never repeat a build number.
