# PraiseLineup release runbook

How a change gets from `main` to people's phones: TestFlight first, then the App Store with a phased release.
It follows the approved release plan (direction A: release from the owner's Mac, no hosted release pipeline).

Some steps depend on work that is planned but not built yet.
Each is marked **(planned)** with what it needs.
Treat an unmarked step as available today.
Apple's pages win where they disagree with this file; the step-by-step for archiving and TestFlight setup is in [iphone-and-testflight.md](iphone-and-testflight.md), part 2.

## What ships, and where

| Piece | Where it lives | How it is released |
|---|---|---|
| iOS app | This repository, `ios/` | Archived in Xcode on the owner's Mac, uploaded to App Store Connect |
| Server | The backend repository (`praiselineup-backend`) | Deployed and rolled back from the owner's Mac with scripts in that repository (backend PR #100) |

There is no hosted CI for releases.
Changes reach `main` only as a pull request (see `AGENTS.md`); a release is cut from a `main` the full run passed (or one a rerun passed, `docs/RELEASING.md`, "Rerun what failed").

## Versions, change log and What's New

[RELEASING.md](RELEASING.md) owns these; `ios/Tools/release.py` does them (`status`, `bump`, `notes-check`, `upload`, then `changelog` after the upload). Do not type the build number by hand (it is one whole number, such as `0.3.0 (7)`, and a version above the last uploaded one is proposed by `status`), and do not upload a build before `release.py notes-check` passes. This runbook adds the rules around it:

- The app sends its version to the server as `X-App-Version`.
  The server answers `426 Upgrade Required` with the oldest version it serves when the app is older than its minimum; the app shows an update message.
  Raise the server's minimum only after the new version is live in the App Store, and never above a version people can install.
- `release.py upload` writes the Google and Spotify client ids and the TelemetryDeck app id from Infisical into a clean clone of the passed commit, stamps the version and the build number there, archives the clone (keeping the archive in Xcode's Organizer, `~/Library/Developer/Xcode/Archives`), checks the archived app carries all three ids, uploads and, after `Upload succeeded`, tags the passed commit and pushes the tag (see [RELEASING.md](RELEASING.md)).
- Server versions are tagged in the server repository: `scripts/deploy-prod.sh` tags each revision it makes live as `live-YYYY-MM-DD-N` and pushes the tag.
  `git ls-remote --tags origin 'live-*'` in the server repository lists them.
  Note in `CHANGELOG.md` which server version a release needs.
  Keep server changes to the database additive (new columns and tables, nothing dropped or renamed in the same release), so the previous server revision still works with the new schema and a rollback stays possible.
- Releases are cut from `main`.
  A fix that cannot wait for the next version goes on `release/X.Y`, which `release.py fix-branch X.Y` makes from the newest App Store tag `vX.Y.Z` of the line (its newest TestFlight upload when the line never reached the App Store) after the captain's yes on a card (see [RELEASING.md](RELEASING.md)); `release.py upload` accepts a commit on `origin/main`, or on `origin/release/X.Y` for a version `X.Y.Z`, only, and refuses an `X.Y.Z` from a `main` commit that is not on it while that branch exists.
- The App Store **What's New** text comes from `docs/release-notes/<version>/en.txt` and `nl.txt`.
  TestFlight's **What to Test** uses the same text (shortened if you like) for external testers.

## Before any build goes out

1. Pick a commit on `origin/main` that the full run passed (`latest/summary.md`), or that a rerun of it passed (the rerun's own `summary.md` in `runs/`); start the full run by hand when none has.
   `main` may move on: the passed commit itself is built, in a clean clone.
2. Run the whole proof check from nothing on that commit, so nothing kept from an earlier push can pass it.
   A fresh clone and a new, empty `PL_PROOF_BUILD` folder leave no earlier build to reuse, and no saved proof either, since each is tied to the clone it ran in:

   ```sh
   clean="$(mktemp -d)"
   git clone -q . "$clean/repo" && git -C "$clean/repo" checkout -q <commit> &&
     (cd "$clean/repo" && NEW_PROJECT_PLAN=<commit> PL_PROOF_BUILD="$clean/build" sh scripts/proofs.sh)
   ```

   It must end with `ok: every proof asked for holds.`; a `Refused` line stops the release.
   Then `rm -rf "$clean"`.
   A commit that holds no `scripts/proofs.sh`, such as one on a fix branch cut from a release made before the check, has no proof check to run, so skip this step for it.
3. The unit tests pass (`ios/Tools/gate_unit_tests.sh`).
4. Run the two tests `docs/TECH-SPEC.md` section 16 requires before each TestFlight build: the stage mode UI test with networking off, and the onboarding UI test with an invite code.
5. Run the release steps in [RELEASING.md](RELEASING.md): the What's New text is already merged to `main` (`notes-check`), then `upload` on a passed commit; the change log is drafted after the upload.
6. Check that Infisical is signed in on this Mac (`infisical login`), or that the upload runs with the release login ([SECRETS.md](SECRETS.md), "The release login"), which needs no sign-in.
   `release.py upload` writes the Google and Spotify client ids and the TelemetryDeck app id from it into the build (`ios/Tools/write_google_config.sh`, `write_spotify_config.sh` and `write_telemetrydeck_config.sh`) and stops before the yes if any cannot be read.
   After the archive it reads the archived app's `PLGoogleClientID`, `PLSpotifyClientID` and `PLTelemetryDeckAppID`, and uploads nothing when any is empty: a build without them has no Sign in with Google, no in-app Spotify player or no anonymous usage signals.
   Secrets stay in Infisical; never commit them.
7. Confirm which server the build talks to.
   Release builds use the live server and Debug builds keep the test server (PR #282).
   Never upload a build that points at the test server once the church pilot has moved to the live server.
8. Read the feature switches `release.py upload` lists before its yes (`docs/TECH-SPEC.md` section 13).
   Each one needs a section in [app-store/review-notes.md](app-store/review-notes.md), which `release.py notes-check` and `upload` enforce; paste that file into Notes for Review when you submit.
   A switch that the review should see on is turned on for the review account's group before submitting (see "Turning a feature on").

## TestFlight

1. Run `python3 ios/Tools/release.py upload` (the newest passed commit on `origin/main`; `--commit <sha>` for another) after the captain's yes.
   It archives a clean clone of that commit, uploads and tags the commit.
   (If the upload step fails after the archive, distribute from the Organizer the archive `upload` already made, with **Manage Version and Build Number** off; then tag the passed commit yourself with `git tag -a <tag> <commit>` and push the tags with `git push origin refs/tags/<tag>`.)
2. Xcode signs and uploads the build with the number `upload` stamped into the clone.
3. Wait for Apple's processing email.
   Check the build shows no *Missing Compliance* notice.
4. Internal group (the owner's church): builds arrive by automatic distribution.
   Install and run the manual checks from `docs/TECH-SPEC.md` section 16, including the device check below.
5. External group (interview churches): add the build, write *What to Test*, submit for TestFlight App Review.
   The first build of a version gets a full review.
6. A TestFlight build stops opening after **90 days**.
   While testers are active, upload a new build before then.

The church pilot (8 Sundays) runs on the live server, through TestFlight, before the public release.

## Turning a feature on (the feature release)

An upload is a technical release (the terms are in [RELEASING.md](RELEASING.md)): its new features ship switched off.
A feature released this way needs no new build.
For a remote switch (`release.py upload` lists them as `remote`):

1. Check the build that holds the feature is installed on the owner's group's phones and, for the public, that it passed App Review with the feature described in the review notes.
2. In Owner admin, Feature switches, turn the switch on for the owner's own group.
3. Use it for one Sunday.
   If nothing goes wrong, turn it on for everyone (the global switch).
   If something does, turn it off again: that needs no new build either.
4. Optionally post an announcement in Owner admin saying what is new.
5. A switch that has been on for everyone for two releases is removed with its checks (`docs/TECH-SPEC.md` section 13).
   Each release names such a switch, and its task files the removal.

A build-time switch (`Type.releaseEnabled`) is turned on by changing the constant in a later build, never by the server; payments are one (Apple's guideline 2.5.19), and stay off (PLS-320).

## Device check on each TestFlight build (about 10 minutes)

Some things only a real device proves: sound and its timing, Spotify and Apple Music really playing, Sign in with Apple and invite links, push through Apple, the camera and microphone, haptics, a Bluetooth pedal and headphones, and real speed, battery and heat.
Simulators cover the rest, so this check runs once on each TestFlight build, not before each merge (PLS-835).

**Before you start:** the owner's iPad is paired with this Mac and in Developer Mode, Spotify Premium is signed in on the iPad (the account must be one of the 5 accounts PraiseLineup's Spotify app allows), and Apple Music has a subscription.
Only the owner can sign in to these.

**The fleet's part, on this Mac (the iPad replaces its TestFlight app with a test copy that talks to the test server):**

1. Check that the iPad is paired and available: `xcrun devicectl list devices` lists it as `available (paired)`.
2. Run the stage mode UI test on it, with the iPad's identifier from that list in place of `<ipad-id>`:

   ```sh
   export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
   xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup \
     -destination 'platform=iOS,id=<ipad-id>' -derivedDataPath <temporary folder> \
     -allowProvisioningUpdates CODE_SIGN_STYLE=Automatic CODE_SIGN_IDENTITY="Apple Development" \
     DEVELOPMENT_TEAM=GS774V78F4 -only-testing:PraiseLineupUITests/StageModeUITests test
   ```

   The three overrides are needed because the UI test targets are set to ad-hoc signing with no team, which a device refuses; they apply to this run only.
   The onboarding test (`FirstRunUITests`) needs the local server, so it runs inside `sh ios/Tools/with_local_server.sh ...`.
   Whether the iPad can reach a server started on this Mac's localhost is not yet verified, so its run on the iPad is not yet part of this check.

**The owner's check, on the TestFlight build.**
Run it after the fleet's part: the fleet's test run replaces the TestFlight app with a test copy, so first delete PraiseLineup from the iPad (an install over the test copy keeps its data and sign-in), then open TestFlight and tap **Install** beside PraiseLineup.

1. **Sound and timing:** start the metronome; the click and the count-in come on time.
2. **Spotify:** open a song's Listen pick, play it, pause, resume and stop from the player bar.
3. **Apple Music:** the same steps on a song with an Apple Music pick.
4. **Sign in and invites:** on that fresh install, sign in with Apple, then open an invite link.
5. **Microphone, camera and haptics:** the tuner asks for the microphone and shows a note when you play; in Library, **Add song** > **Import a chord sheet** > **Scan with the camera** opens the camera, and a scanned page comes in as a song; a tap on a control gives a haptic buzz.
6. **Tuner sound and tap:** on an iPhone beside a real guitar, on the speaker with Silent Mode on and then on headphones, tune two strings: each plays one bell loud enough to hear and taps the phone twice, and the tuner does not take the bell for a string.
7. **Bluetooth pedal and headphones:** pair the pedal, press it once, and listen through the headphones.
8. **Push:** a notification from a published lineup arrives on the iPad.
9. **Speed, battery and heat:** after about 10 minutes of use the iPad is not hot and the battery has dropped by a normal amount.

Tell the first mate the result of each item.
An item that fails is a bug report, not a reason to hold the build without a note.

**If the fleet's part ran after the owner's check, put the TestFlight build back.**
Only in that case is the test copy still on the iPad.
Only the owner can finish this: open TestFlight on the iPad and tap **Install** beside PraiseLineup.

## App Store submission

Do these in order, once a TestFlight build has passed the church's use.

**Once, before the first submission** (the listing task covers the rest of the listing):

1. Public web address for the privacy policy and for support.
   App Store Connect requires both **(planned: the server's public pages task)**.
2. App privacy answers (the data the app collects), consistent with `ios/PraiseLineup/PrivacyInfo.xcprivacy`.
3. Age rating, category, price (free, with Plus as an in-app purchase), screenshots for each required device size, description and keywords, in English and Dutch.
   The listing's words are in `docs/app-store/`; take the screenshots with `sh ios/Tools/app_store_screenshots.sh` and upload them as `docs/app-store/screenshots.md` says.
4. Review notes: how to sign in (Sign in with Apple creates a church on the server) and where Plus is bought.
   Payments are off in every shipped build for now (`Payments.releaseEnabled`), so there is nothing to buy in review.
   If payments are switched on, App Review buys Plus in Apple's test store, and the live server counts that purchase only for the accounts named in its `PLUS_REVIEW_ACCOUNTS` setting.
   Before submitting: make a demo account (a Google account used only for review), add it as a test user on the OAuth consent screen (which stays in Testing, where only listed test users can sign in), sign in with it once, copy its account id from `GET /me`, add the id to `PLUS_REVIEW_ACCOUNTS` in Infisical prod (comma-separated, keeping the ids already there), deploy the backend, and then tell App Review in the review notes to sign in with that demo account before buying Plus.

**Each release:**

1. Choose the uploaded build on the version page.
   A version closes with its first upload, so unless that upload used `release.py upload --release`, put `vX.Y.Z` on the chosen build by hand (`git tag -a vX.Y.Z vX.Y.Z-bN^{commit}`, then `git push origin refs/tags/vX.Y.Z`); `release.py fix-branch` and `status` read that tag.
   Paste the **What's New** text in each language, and set the release option to **Manually release this version** (so approval does not publish it by surprise) or *Automatically*, as you prefer.
2. Tick **Release update over 7-day period using phased release for automatic updates** for every update after the first release.
   Phased release applies to updates only; the first release goes to everyone.
3. **Add for Review**, then **Submit to App Review**.
   Apple does not promise a review time.
4. When approved, release the version.

## Phased release

Apple releases an update to automatic-update users in steps over 7 days: 1%, 2%, 5%, 10%, 20%, 50%, then 100% of them.
People who update by hand from the App Store get it at once.

- Watch the first days: crash reports in Xcode's Organizer, and the server's `/diagnostics` crash reports and error alerts **(alerts planned)**.
- **Pause** the release in App Store Connect when something is wrong; the total pause time is at most 30 days.
  Fix, upload a new build, submit it, and release it as a new phased release.
- **Release to all users** is the way to skip the remaining steps when the build has proved itself.
- A shipped version cannot be recalled.
  The only fix is a newer version, so keep the server tolerant of the previous version and raise its minimum only when needed.

## Server release and rollback

The server repository owns the commands (backend PR #100).
In outline:

1. Back up the live database (the nightly backup also exists; take one before a schema change).
2. Deploy the new revision to Cloud Run with no traffic, run the health check against it, then move traffic to it.
   The deploy output names the revision serving before the switch ("Serving now:") and ends with the rollback line.
3. Roll back with `scripts/rollback-prod.sh <revision>`, naming the earlier revision from that deploy output.
   It moves all traffic to that revision, rebuilds nothing, does not touch the database, and checks `/health` afterwards.
   This works because database changes are additive only.
   Restoring the database from a backup is a separate, deliberate step (backend `docs/TECH-SPEC.md` section 12b).
4. Alerts (server down, error spikes, failed backup) go to email **(planned)**.

Order for a release that needs both: deploy the server first (it must keep serving the old app), then ship the app, then raise the minimum app version only if the old app can no longer work.

## After the release

1. Check the tags `release.py upload` pushed are on GitHub (`v0.3.0-b7` style; `vX.Y.Z` for the App Store build is pushed by `upload --release`, or put there by hand as above).
2. Check the first crash reports and the server's alerts the next day, and again before phased release reaches 50%.
