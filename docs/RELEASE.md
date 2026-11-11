# PraiseLineup release runbook

How a change gets from `main` to people's phones: TestFlight first, then the App Store with a phased release. It follows the approved release plan (direction A: release from the owner's Mac, no hosted release pipeline).

Some steps depend on work that is planned but not built yet. Each is marked **(planned)** with what it needs. Treat an unmarked step as available today. Apple's pages win where they disagree with this file; the step-by-step for archiving and TestFlight setup is in [iphone-and-testflight.md](iphone-and-testflight.md), part 2.

## What ships, and where

| Piece | Where it lives | How it is released |
|---|---|---|
| iOS app | This repository, `ios/` | Archived in Xcode on the owner's Mac, uploaded to App Store Connect |
| Server | The backend repository (`praiselineup-backend`) | Deployed from the owner's Mac to Cloud Run (its own runbook, **planned**) |

There is no hosted CI for releases. Changes reach `main` only through the no-mistakes gate (see `CLAUDE.md`); a release is cut from a `main` that has passed it.

## Versions

- **Version** (`MARKETING_VERSION`, for example `0.2.0`): what people and the App Store see. Set it in the project's build settings for both configurations. Use `major.minor.patch`: raise minor for a release with new things, patch for a fix-only release.
- **Build number** (`CURRENT_PROJECT_VERSION`): must be higher than every build already uploaded for this app. **Distribute App** from Xcode's Organizer raises it automatically. Do not edit it by hand for an upload.
- The app sends its version to the server as `X-App-Version`. The server answers `426 Upgrade Required` with the oldest version it serves when the app is older than its minimum; the app shows an update message. Raise the server's minimum only after the new version is live in the App Store, and never above a version people can install.
- Tag every released commit `v<version>` (for example `v0.2.0`) and push the tag. The tag marks what was archived, so the change log and a rollback can name it.
- Server versions are tagged in the server repository. Record in the change log which server version a release needs; keep server changes to the database additive (new columns and tables, nothing dropped or renamed in the same release), so the previous server revision still works with the new schema and a rollback stays possible.

## Change log and What's New

- Keep `CHANGELOG.md` at the repository root **(planned: the version and change log task creates it and the first entry)**. One section per released version, newest first, with the date and short plain sentences under *New*, *Fixed* and *Changed*. Write for church musicians, not developers.
- The App Store **What's New** text is taken from that section, in English and Dutch, written for the same people. Keep it to what a person will notice. Both languages are required for each release that has the Dutch localization on the listing.
- TestFlight's **What to Test** text for external testers is a shorter, task-style version of the same section.

## Before any build goes out

1. `main` is up to date and the working copy is clean.
2. The unit tests pass (`ios/Tools/gate_unit_tests.sh`); the gate already ran them for each merged change.
3. Run the two tests `CLAUDE.md` requires before each TestFlight build: the stage mode UI test with networking off, and the onboarding UI test with an invite code.
4. Raise the version if this build starts a new release (see above) and add the change log section.
5. Write the Google client id into the build with `ios/Tools/write_google_config.sh` (it reads Infisical). Secrets stay in Infisical; never commit them.
6. Confirm which server the build talks to. Until the live server exists every build uses the test server. **(planned)** Release builds use the live server; Debug builds keep the test server. Never upload a build that points at the test server once the church pilot has moved to the live server.

## TestFlight

1. In Xcode choose **Any iOS Device**, then **Product > Archive**.
2. In the Organizer choose **Distribute App > TestFlight & App Store**. Xcode signs, numbers and uploads the build.
3. Wait for Apple's processing email. Check the build shows no *Missing Compliance* notice.
4. Internal group (the owner's church): builds arrive by automatic distribution. Install and run the manual checks from `docs/TECH-SPEC.md` section 16: two accounts in one church, and a real Sunday.
5. External group (interview churches): add the build, write *What to Test*, submit for TestFlight App Review. The first build of a version gets a full review.
6. A TestFlight build stops opening after **90 days**. While testers are active, upload a new build before then.

The church pilot (8 Sundays) runs on the live server, through TestFlight, before the public release. **(planned)** The first church build waits for the live server.

## App Store submission

Do these in order, once a TestFlight build has passed the church's use.

**Once, before the first submission** (the listing task covers the rest of the listing):

1. Public web address for the privacy policy and for support. App Store Connect requires both **(planned: the server's public pages task)**.
2. App privacy answers (the data the app collects), consistent with `ios/PraiseLineup/PrivacyInfo.xcprivacy`.
3. Age rating, category, price (free, with Plus as an in-app purchase), screenshots for each required device size, description and keywords, in English and Dutch.
4. Review notes: how to sign in (Sign in with Apple creates a church on the server) and where Plus is bought. App Review buys in-app purchases in Apple's test store; the live server must accept those purchases or Plus fails in review **(planned: backend follow-up PLS-314)**. Do not submit until that is fixed.

**Each release:**

1. Choose the uploaded build on the version page, paste the **What's New** text in each language, and set the release option to **Manually release this version** (so approval does not publish it by surprise) or *Automatically*, as you prefer.
2. Tick **Release update over 7-day period using phased release for automatic updates** for every update after the first release. Phased release applies to updates only; the first release goes to everyone.
3. **Add for Review**, then **Submit to App Review**. Apple does not promise a review time.
4. When approved, release the version.

## Phased release

Apple releases an update to automatic-update users in steps over 7 days: 1%, 2%, 5%, 10%, 20%, 50%, then 100% of them. People who update by hand from the App Store get it at once.

- Watch the first days: crash reports in Xcode's Organizer, and the server's `/diagnostics` crash reports and error alerts **(alerts planned)**.
- **Pause** the release in App Store Connect when something is wrong; the total pause time is at most 30 days. Fix, upload a new build, submit it, and release it as a new phased release.
- **Release to all users** is the way to skip the remaining steps when the build has proved itself.
- A shipped version cannot be recalled. The only fix is a newer version, so keep the server tolerant of the previous version and raise its minimum only when needed.

## Server release and rollback (planned)

The safe live deploy and rollback task defines the exact commands in the server repository. The outline this app's release depends on:

1. Back up the live database (the nightly backup also exists; take one before a schema change).
2. Deploy the new revision to Cloud Run with **no traffic**, run a health check against it, then move traffic to it.
3. Roll back by moving traffic to the previous revision in one command. This works because database changes are additive only.
4. Alerts (server down, error spikes, failed backup) go to email **(planned)**.

Order for a release that needs both: deploy the server first (it must keep serving the old app), then ship the app, then raise the minimum app version only if the old app can no longer work.

## After the release

1. Tag the commit and push the tag.
2. Move the change log entry's date to the release date.
3. Check the first crash reports and the server's alerts the next day, and again before phased release reaches 50%.
