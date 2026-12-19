# Set up PraiseLineup from zero

A walkthrough for setting up the iPhone and iPad app, its accounts and its release on a Mac, one step at a time, without help from anyone else.
It assumes nothing is installed yet.
Each step names the page with the detail.

Steps marked **(unverified)** have not been checked against the current tools or dashboards for this page.
Check them on screen and correct this page when they differ.

Plan on a day for the accounts, and longer for Apple's review of the first TestFlight build.

## 0. What you need before you start

- A Mac that runs the current macOS, with Xcode 27.1 or newer.
- An iPhone and, if you use one, an iPad, both on iOS or iPadOS 27 or later.
- A paid **Apple Developer Program** membership, with the Apple Account that holds it.
- A **GitHub** account with access to `rojcarranza/praiselineup` and `rojcarranza/praiselineup-backend`.
- Access to the **Infisical** project `4629619f-7f76-42b5-b5e7-b1d139449c3d`.
- A **Google** account for the Google Cloud console, and a **Spotify** account (Premium for playing a recording in the app).
- Optional: a **TelemetryDeck** account for the anonymous counts.
- Optional: a **Neon** and **Google Cloud** account if you run the backend yourself.
  The backend's own documentation covers that.

## 1. Join the Apple Developer Program

1. Go to [developer.apple.com/account](https://developer.apple.com/account) and enrol, or sign in to the existing membership.
2. Note the **Team ID**.
   For this project it is `GS774V78F4`.
   A new team has a different id, see section 2.
3. Check the renewal date.
   TestFlight and App Store builds need an active membership.

## 2. Register the app's identifiers

If you are starting a new team, the bundle ids and the team id change in the project files too.
Changing them is a code change, see [SERVICES.md](SERVICES.md), Apple Developer Program.

1. In **Certificates, Identifiers & Profiles**, register the App ID `com.rojcarranza.praiselineup`.
2. Register `com.rojcarranza.praiselineup.widget`, `com.rojcarranza.praiselineup.notifications` and `com.rojcarranza.praiselineup.share` as App IDs of their own.
3. Enable on the app's App ID: **Sign in with Apple**, **Push Notifications**, **App Groups**, **Associated Domains** and **MusicKit**.
4. Create the App Group `group.com.rojcarranza.praiselineup` and add it to all four App IDs.
5. Add the associated domains once the server hosts exist (step 12): `test.praiselineup.com` and `praiselineup.com`.

**(unverified)** The exact names of the portal's sections and buttons change with Apple's site.

## 3. Create the App Store Connect app record

1. Go to [appstoreconnect.apple.com](https://appstoreconnect.apple.com).
   Under **Business**, accept any waiting agreement.
   The Account Holder must accept the latest one.
2. Under **Apps**, add a new iOS app.
   Name it PraiseLineup, use bundle id `com.rojcarranza.praiselineup`, choose a SKU you will not reuse, and give it Full Access.
3. Fill in the **Test Information** on the TestFlight tab: a beta description and a feedback email.
4. Keep the App Privacy answers in step with [app-store/privacy-label.md](app-store/privacy-label.md).

Plus (the in-app purchase) is **not** set up.
Payment work is on hold, see [SERVICES.md](SERVICES.md), StoreKit.

## 4. Install Xcode and sign in

1. Install Xcode 27.1 or newer from the Mac App Store or [developer.apple.com/xcode](https://developer.apple.com/xcode/).
2. Open Xcode, then **Xcode > Settings > Apple Accounts**, and add the Apple Account that holds the membership.
3. Open the project once to let Xcode download the Swift package (Spotify's SDK, version 5.0.1).

## 5. Install the command-line tools

1. Install Git, Python 3 and the `infisical` command-line tool.
   **(unverified)** the install commands; use the official pages for each tool.
2. Install the GitHub command-line tool `gh` and `gh-axi` if you use GitHub from a terminal, and sign in with `gh auth login`.
   Everything else goes through `gh-axi`, which runs `gh` underneath and reads its sign-in; `gh auth` is the one plain `gh` command.
3. Install the no-mistakes gate and its review gate from the owner's dotfiles (**unverified** here).
   It is the path every change takes to `main`, see [SERVICES.md](SERVICES.md), no-mistakes gate.

## 6. Get access to the secrets

1. Sign in to Infisical with `infisical login`.
   Make sure you can read the project `4629619f-7f76-42b5-b5e7-b1d139449c3d`.
2. Check that the `dev` environment holds the three keys `GOOGLE_IOS_CLIENT_ID`, `SPOTIFY_CLIENT_ID` and `TELEMETRYDECK_APP_ID`.
   [SECRETS.md](SECRETS.md) lists them.
   Their values are never printed or pasted anywhere.

## 7. Create the provider settings the app needs

### 7a. Google sign-in

1. In the [Google Cloud console](https://console.cloud.google.com), create or choose a project.
2. Configure the **OAuth consent screen**.
   Keep it in **Testing**, and add the Google accounts of the owner and of each tester as test users.
3. Create an OAuth client of type **iOS** for the bundle id `com.rojcarranza.praiselineup`.
4. Put the client id into Infisical as `GOOGLE_IOS_CLIENT_ID`, `dev` environment.

### 7b. Spotify

1. In the [Spotify developer dashboard](https://developer.spotify.com/dashboard), create an app.
2. Add the redirect URI `praiselineup-spotify://callback`.
3. Put the client id into Infisical as `SPOTIFY_CLIENT_ID`, `dev` environment.
   Development mode allows five accounts.

### 7c. TelemetryDeck (optional)

1. Create a TelemetryDeck app and copy its app id.
   **(unverified)** the dashboard address.
2. Put it into Infisical as `TELEMETRYDECK_APP_ID`, `dev` environment.

## 8. Write the local settings and clone the code

1. Clone the repository:

   ```sh
   mkdir -p ~/Dev/github.com/rojcarranza
   git clone git@github.com:rojcarranza/praiselineup.git ~/Dev/github.com/rojcarranza/praiselineup
   cd ~/Dev/github.com/rojcarranza/praiselineup
   ```

2. Write the two client ids from Infisical into the git-ignored files.
   The scripts read them straight from Infisical:

   ```sh
   sh ios/Tools/write_google_config.sh
   sh ios/Tools/write_spotify_config.sh
   ```

3. If you use TelemetryDeck, write its app id from Infisical the same way with `sh ios/Tools/write_telemetrydeck_config.sh`.
   `release.py upload` runs all three before each TestFlight build.
4. Install the gate's guard hooks once, so the gate's own copies of the hooks are the ones that run, including the one that refuses a push naming no issue for its pull request to close:

   ```sh
   sh scripts/install-gate-guard.sh
   ```

   Run it again after `no-mistakes init` or a change to `.githooks`.

## 9. Open the app in Xcode and check signing

1. Open `ios/PraiseLineup.xcodeproj`.
2. Click the blue **PraiseLineup** project, then the **PraiseLineup** target, then **Signing & Capabilities**.
3. Keep **Automatically manage signing** on, with team `GS774V78F4` (or your own team).
4. Check that the capabilities listed in step 2 appear.
   Xcode adds the App Group and the associated domains from the entitlements files.
5. For the Mac smoke check (`python3 ios/Tools/mac_smoke.py`, `ios/README.md`), use an Apple silicon Mac registered as a device of the team, with an Apple Development certificate in its login keychain and a wildcard development profile (Xcode makes both when it signs a test app for that Mac).
   To let the nightly run do it there, create the empty file `mac-smoke-signing` in `~/Library/Application Support/PraiseLineup/nightly`.

## 10. Run the app on a simulator

Simulators are for checks and tests.
The per-task simulator script creates one for each task and boots it only for the run, see [AGENTS.md](../AGENTS.md), "Simulators per task".
It needs an iOS simulator runtime of iOS 27.0 or later in Xcode, and makes each simulator on the lowest installed one that can make the device.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
sh ios/Tools/task_simulator.sh run -- xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup \
  -destination 'platform=iOS Simulator,id={udid}' -only-testing:PraiseLineupTests test
```

Debug builds talk to the **test** server.
The test sign-in only works in debug builds.

## 11. Put the app on your phone

Follow [iphone-and-testflight.md](iphone-and-testflight.md), part 1. In short:

1. Pair the phone, over Wi-Fi or with a cable, in Xcode's **Device Hub**.
2. Turn on **Developer Mode** on the phone.
3. Run `ios/Tools/install_on_iphone.sh` (or the iPad script, or the one for both).
   It builds `main` from GitHub and installs it.

## 12. Check the server

The server is a separate project.
Set it up from its own documentation: [praiselineup-backend](https://github.com/rojcarranza/praiselineup-backend).

Check the two hosts the app uses:

- Test server: `https://test.praiselineup.com`
- Live server: `https://praiselineup.com`

Each should answer its health route.
**(unverified)** the health route's path; the backend's documentation names it.

## 13. Send a build to testers with TestFlight

Follow [iphone-and-testflight.md](iphone-and-testflight.md), part 2, and [RELEASE.md](RELEASE.md):

1. Set up an internal group with automatic distribution, and add yourself.
2. Make sure the What's New text for the version the project file holds is merged to `main` ([RELEASING.md](RELEASING.md)) and that a nightly run passed the commit to ship: Xcode no longer numbers the build and no release commit is merged.
   Every upload needs a version above the last uploaded one: run `python3 ios/Tools/release.py status`, merge `release.py bump` through a pull request when it proposes a higher version, and merge the version's What's New text.
   Then, after the captain's yes, run `python3 ios/Tools/release.py upload` (the newest passed commit on `origin/main`, or `--commit <that commit>`): it makes a clean clone of the commit, stamps the version and the next build number there, writes the Google and Spotify client ids and the TelemetryDeck app id from Infisical into the clone (sign in with `infisical login` first), archives the clone, refuses the archive if any of them is empty in it, uploads with `ios/ExportOptions.plist` and, only after Xcode reports `Upload succeeded`, creates the build's `v*` tags and pushes them to `origin`.
   (If the upload step fails after the archive, distribute from the Organizer the archive `upload` already made (kept in `~/Library/Developer/Xcode/Archives/<date>/`, with **Manage Version and Build Number** off), then tag the passed commit with `git tag -a <tag> <commit>` and push `refs/tags/<tag>` to `origin`.
   Never archive a working copy.)
   To upload without a person at the terminal, set up the release login and the App Store Connect key once ([SECRETS.md](SECRETS.md), "The release login and the App Store Connect key"); then `release.py upload --dry-run` prints the `--confirm` text.
   Without them, run `upload` by hand as described here.
3. Check the build shows no **Missing Compliance** notice.
4. Add an external group when you want other testers.
   The first build of a version gets a full TestFlight App Review.

## 14. Check your set-up

Run these from the repository root.
Each one should pass.

```sh
python3 ios/Tools/test_old_names.py
python3 ios/Tools/test_dutch_words.py
python3 ios/Tools/secret_scan.py
python3 ios/Tools/check_presentations.py
python3 ios/Tools/test_release.py
python3 ios/Tools/test_release_changelog.py
python3 ios/Tools/test_release_login.py
```

Run the quick check, `baseline lint .`, commit, run `baseline gate`, then push with `git push origin <branch>`; `.githooks/pre-push` refuses a branch with no gate record for its tree, `main`, `release/*` and every other ref but a branch or a new `v*` tag.
Open the pull request yourself with `Closes #<issue number>` in its text.

## 15. Run the nightly full run on a Mac (optional)

The full run (`ios/Tools/nightly_ui_tests.sh`, see `ios/README.md`) needs a Mac with Xcode, the iOS simulator runtime, Docker with Postgres for the backend's tests, `gh` signed in to GitHub and `gh-axi` installed (the nightly post uses it, and it runs `gh` underneath), a clone of the backend at `~/Dev/github.com/rojcarranza/praiselineup-backend` (or `PL_BACKEND_DIR`), and about 24 GB of memory for the two simulators it uses at most at once.
Keep this clone clean and on `main`: the job fast-forwards it before each check and runs the scripts in it.
Its release archive stage writes the Google, Spotify and TelemetryDeck ids from Infisical, so the Mac also needs the `infisical` command and the nightly's own Infisical login ([SECRETS.md](SECRETS.md), "The nightly's own Infisical login"); without them every run's `Release archive, unsigned` row fails.

The nights can be shared by more than one Mac: do these steps on each.
Each Mac's job claims the newest `main` on GitHub before it runs, as a commit status, so a night runs once, on the first Mac that is free (`ios/README.md`); the `gh` sign-in on each must be able to put commit statuses on the repository.

1. In the clone, run `sh ios/Tools/nightly_install.sh install` from a shell where `gh-axi`, `infinitary-axi` and `infisical` work: the job finds `gh-axi`, `gh`, `infinitary-axi` (the command that notes a failed full run in Infinitary's inbox) and `infisical` in the folders this shell finds them in.
   It warns when this shell finds no `infisical`.
   While the job is running a night it refuses and changes nothing, since reloading the job would stop that run: run it again once `status` shows the job not running.
   It loads a launchd job that starts a run once a night at 1:00 AM when `origin/main` has a commit with no result and no other Mac has claimed it.
   `status` shows it, what its newest start decided and the newest run's result; `uninstall` removes it.
   A job installed before the nights could be shared starts without `--scheduled` and claims the night busy or not: run `install` again.
2. Make the nightly's own Infisical login and write its client id and client secret into `~/Library/Application Support/PraiseLineup/nightly/infisical-identity`, as [SECRETS.md](SECRETS.md) shows.
3. Keep the Mac awake (the job does not run while it sleeps) and signed in to its user account.
4. Record the speed baseline on this Mac before relying on its speed stage (with two Macs there is still one baseline file, which every night is compared against): `sh ios/Tools/nightly_ui_tests.sh --here --save-speed-baseline` on a quiet Mac, then commit `ios/Tools/speed_baseline.json`.
5. On the Mac you cut releases on, `release.py upload` reads this Mac's results over ssh: put its ssh destination in `~/Library/Application Support/PraiseLineup/nightly/remotes` (or `PL_NIGHTLY_REMOTES`), with an ssh key that logs in to this Mac without a prompt: one the releasing Mac's ssh agent holds (`ssh-add -l` there lists it), which a one-tap upload reaches through launchd, or one with no passphrase (`docs/RELEASING.md`, step 3a).

## When a step fails

- **Xcode will not sign:** check that the Apple Account is signed in under Xcode > Settings > Apple Accounts, and that the App IDs and App Group exist (steps 2 and 9).
- **The build leaves out Google or Spotify:** the writer scripts could not read the id from Infisical.
  Sign in with `infisical login` if it is signed out, or set `GOOGLE_IOS_CLIENT_ID` or `SPOTIFY_CLIENT_ID` if it is empty there ([SECRETS.md](SECRETS.md)), and run them again.
  `release.py upload` stops with the same cause instead of leaving them out, and does the same for `TELEMETRYDECK_APP_ID`.
- **A writer script says Infisical printed more than the value:** Infisical's session had expired, so it signed in again first and printed its welcome on the same output.
  The writer wrote nothing; run it, or `release.py upload`, again.
- **The nightly's `Release archive, unsigned` row says Infisical refused the nightly's own login:** its client secret was deleted or replaced in Infisical, or the file holds a wrong value.
  Add a new client secret to the identity and put it in the file ([SECRETS.md](SECRETS.md)).
  When the row says the Mac has no `infisical-identity`, make the login (step 2 of section 15).
- **The phone does not show up:** [iphone-and-testflight.md](iphone-and-testflight.md) lists the fixes in order.
- **A nightly summary does not reach the results issue:** `sh ios/Tools/nightly_install.sh status` prints why under the newest run's result.
  When `gh-axi` is not on PATH, run `install` again from a shell where `gh-axi` works; when gh's sign-in no longer works, run `gh auth login` on that Mac (the one plain `gh` command).
- **The gate refuses a push:** read which check failed.
  A secret in a file triggers the secret scan, see [SECRETS.md](SECRETS.md).
