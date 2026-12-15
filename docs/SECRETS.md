# Secrets

Where every secret the PraiseLineup app needs is kept, how it reaches a build, and what must never leave the owner's Mac.
This page names places and key names only.
It never holds a value.

## The rule

- Every secret for the app (keys, tokens, client ids that the project treats as secret, signing or service credentials) is stored in **Infisical**, project `4629619f-7f76-42b5-b5e7-b1d139449c3d`, environment **`dev`**.
- Never commit a secret, never write one into a file under git, and never put one on a command line.
  The reader scripts pass the value straight from Infisical into a git-ignored file, and do not print it.
  They write only the value: when Infisical answers with anything but one line shaped like the id, such as the welcome it prints ahead of the value when it signs in again after its session expired, they write nothing and stop with a one-line message (`ios/Tools/infisical_id.sh`).
- `baseline lint .` scans for secrets: `ios/Tools/secret_scan.py` fails a change that adds a key, token or password.
  The file `.secret-scan-allow` lists the few reviewed exceptions: test stand-ins and one sentence of prose in this file.

## The app's secrets

| Infisical key | Project | Environment | What it is | Read by | Written to (git-ignored) | Used in |
|---|---|---|---|---|---|---|
| `GOOGLE_IOS_CLIENT_ID` | `4629619f-…` | `dev` | The Google OAuth client id for the iOS app | `ios/Tools/write_google_config.sh` | `ios/Config/Google.local.xcconfig` (as `PL_GOOGLE_CLIENT_ID`) | `Info.plist` key `PLGoogleClientID`, `Account/GoogleSignIn.swift` |
| `SPOTIFY_CLIENT_ID` | `4629619f-…` | `dev` | The Spotify app's client id (PKCE, no client secret) | `ios/Tools/write_spotify_config.sh` | `ios/Config/Spotify.local.xcconfig` (as `PL_SPOTIFY_CLIENT_ID`) | `Info.plist` key `PLSpotifyClientID`, `Listen/SpotifyAccount.swift` |
| `TELEMETRYDECK_APP_ID` | `4629619f-…` | `dev` | The TelemetryDeck app id | `ios/Tools/write_telemetrydeck_config.sh` | `ios/Config/TelemetryDeck.local.xcconfig` (as `PL_TELEMETRYDECK_APP_ID`) | `Info.plist` key `PLTelemetryDeckAppID`, `Analytics/Analytics.swift` |

- The three `.local.xcconfig` files are listed in `ios/.gitignore`.
  Their committed twins (`Google.xcconfig`, `Spotify.xcconfig`, `TelemetryDeck.xcconfig`) hold empty values and `#include?` the local file, so a clean copy of `main` still builds without them.
- The install scripts run the Google and Spotify writers before each device build (`ios/Tools/install_common.sh`).
  If Infisical cannot be read, the build leaves out Google sign-in or the Spotify player and says so.
  It does not stop.
  They do not write the TelemetryDeck id, so a device build from a clean copy of `main` sends no usage signals.
- `ios/Tools/release.py upload` runs all three writers into a clean clone before it archives a TestFlight build, and stops instead: it builds nothing when Infisical cannot give any one of the ids, and uploads nothing when the archived app's `PLGoogleClientID`, `PLSpotifyClientID` or `PLTelemetryDeckAppID` is empty ([RELEASING.md](RELEASING.md)).
  `upload` writes them into its clean clone, which it removes when it ends, so they never reach the working copy; a device build from a copy of `main` sends no signals unless its own writers ran there.
- The nightly full run (`ios/Tools/nightly_ui_tests.sh`) runs the same three writers in its own checkout before it makes its unsigned Release archive (`ios/Tools/check_archive.py build`), so the Mac that runs it needs the `infisical` command and a way into Infisical: the nightly's own login (below) when the nightly folder holds it, or else the Mac's own `infisical login`.
  When neither works or an id is empty, the run's `Release archive, unsigned` row fails with the writer's or Infisical's message; it never prints an id, the login's secret or its token.
- To rotate one of these ids: create the new id in the provider's dashboard, change the `dev` value in Infisical, run the writer again, and rebuild.

## The nightly's own Infisical login

A person's `infisical login` session is never renewed: it ends after the session length the Infisical server sets (10 days by default; **unverified** for Infisical Cloud), and then `infisical` waits for a sign-in in a browser that nobody gives at night.
So each Mac that runs the nightly signs in with a login of its own: an Infisical machine identity with Universal Auth, added to the project `4629619f-…` with the read-only Viewer role.

| What | Where | Notes |
|---|---|---|
| Its client id and client secret | The file `~/Library/Application Support/PraiseLineup/nightly/infisical-identity` on each Mac that runs the nightly, mode 600, outside every checkout. The owner also keeps both in Infinitary's Secrets as `Infisical nightly client id` and `Infisical nightly client secret`. | Two lines: `INFISICAL_UNIVERSAL_AUTH_CLIENT_ID=<client id>` and `INFISICAL_UNIVERSAL_AUTH_CLIENT_SECRET=<client secret>`. Never in git, and on no Mac that does not run the nightly. |
| The access token it is traded for | Only in the memory of the archive stage, for that stage | `check_archive.py build` runs `infisical login --method=universal-auth` against `https://eu.infisical.com` with the two values in its environment, never on its command line, and gives the writers only the token, as `INFISICAL_TOKEN`. Neither is printed. |

- The Viewer role can read every value in the project and change none.
  The `dev` environment holds the three ids above and nothing else (seen in Infisical on 29 November 2026).
  **Unverified:** whether `staging` or `production` hold anything.
- To set it up on a new Mac: in Infisical, open the project's **Access Control**, then **Machine Identities**, and add an identity with the role **Viewer**; open it and press **Add Client Secret** under Universal Auth.
  Write the two lines into the file with a text editor and run `chmod 600` on it.
- To rotate the secret, or when it may have leaked: add a new client secret to the identity in Infisical, replace the second line of the file, then delete the old client secret in Infisical.
  Deleting the identity stops the nightly's archive stage at once.

**Not secrets, so they are not in Infisical:** bundle ids, the team id `GS774V78F4`, the App Group name, the server addresses, the Spotify redirect URI `praiselineup-spotify://callback`, the URL schemes, and the Infisical project id itself.
They are written in the project files on purpose.

## Secrets kept on the device

| Secret | Where | Scope |
|---|---|---|
| The app's session token (from the server) | Keychain, through `KeychainSessionStorage` (`ios/PraiseLineup/Account/SessionStorage.swift`) | Signed-in account. The erase option clears it ([TECH-SPEC.md](TECH-SPEC.md) section 7). |
| Spotify access and refresh tokens | Keychain, marked "this device only" (`Listen/SpotifyAccount.swift`) | Never sent to the server ([TECH-SPEC.md](TECH-SPEC.md) section 8). Erasing the phone removes them (section 7). |
| Apple's and Google's sign-in tokens | Used once, in the sign-in exchange with the server | The app does not keep them as a session. **Unverified** in code for every path. |

The app stores no signing key for the server.

## The release login and the App Store Connect key

`release.py upload` can run without a person at the terminal (PLS-912).
It then uses a login of its own, so a tap on Infinitary's secret-approval card is the only step that gives a run the means to upload.

| What | Where it is kept | Notes |
|---|---|---|
| The release login: an Infisical machine identity with Universal Auth, role Viewer on the app's project and on the App Store Connect key's project | Client id and client secret in Infinitary's Secrets (names to be chosen when the captain adds them) | A separate identity from the nightly's. Never on disk on any Mac and never on a command line: `infinitary-secrets-axi inject` hands them to one run as `INFISICAL_UNIVERSAL_AUTH_CLIENT_ID` and `INFISICAL_UNIVERSAL_AUTH_CLIENT_SECRET`. |
| The App Store Connect key's Infisical project id | Infinitary's Secrets too, injected as `PL_ASC_INFISICAL_PROJECT_ID` | Not a secret, but the run needs it with the login. |
| The App Store Connect team key (Admin role): the `.p8` text, key id and issuer id | A new, separate Infisical project, environment `prod`, keys `ASC_API_KEY_P8`, `ASC_API_KEY_ID` and `ASC_API_ISSUER_ID` | The project is not the app's, so the nightly's login cannot read it. The `.p8` is downloadable from Apple only once. **Unverified** until the first upload: that Apple takes an Admin key for cloud signing and that App Manager would not. |
| The `.p8` file during a run | A mode 600 file in the upload's own temporary folder | Written after `--confirm` matched, removed when the run ends, never printed. |

- The run also logs in to the nightly Mac and to GitHub with the owner's SSH key, through the ssh agent launchd keeps for the Mac's login session, since Infinitary passes it no `SSH_AUTH_SOCK` ([RELEASING.md](RELEASING.md), step 3a).
  The agent signs for the run and never hands it the key.
- The login's token lives in memory for the run.
  The key id and issuer id appear on the `xcodebuild` command line; they are identifiers, not secrets, and the `.p8` is passed by path.
- To make it from zero: in App Store Connect, **Users and Access > Integrations > Team Keys**, make a key with the Admin role and download its `.p8`; in Infisical, make the new project with those three keys in `prod`; make a machine identity, give it Viewer on both projects, and add a client secret (Infisical can set it never to expire); add the two values and the project id with Infinitary's Add secret card.
  To rotate or revoke, delete the client secret in Infisical, or revoke the key in App Store Connect.
- The free Infisical plan allows 5 identities; how many exist now is **unverified**.

## Secrets kept on the owner's Mac

| Secret | Where | Notes |
|---|---|---|
| Apple signing certificates and private keys | The Mac's login Keychain, created by Xcode's automatic signing | Not in the repository. If the Keychain is lost, Xcode can make new ones after you sign in to the Apple Account again. **Unverified** here what Apple lets you recover. The Mac smoke check (`ios/Tools/mac_smoke.py`) signs its test copy with the development certificate here and a wildcard development profile Xcode keeps in `~/Library/Developer/Xcode/UserData/Provisioning Profiles`. |
| Apple Account password and two-factor codes | The owner | Never stored in the project. A hand run of `release.py upload` signs with Xcode's Apple Account; a run with the release login signs with the App Store Connect key instead (above). |
| The `infisical` login | The Infisical command-line tool, after `infisical login` | Local to the Mac. The Mac that runs the nightly uses its own login instead (above). |
| GitHub sign-in | The owner's SSH key and `gh` sign-in (the one place plain `gh` stays: `gh-axi` reads gh's token) | Local to the Mac. |
| The no-mistakes review gate's settings | The owner's `~/.no-mistakes` folder | Local to the Mac; not in this repository. |

## Secrets that belong to the server

The backend holds its own secrets: its database connection, the Apple push key and the sign-in checks.
They are kept in the backend's own store and documented in the backend repository, [praiselineup-backend](https://github.com/rojcarranza/praiselineup-backend).
This page does not list them, so that nothing is repeated here that could go out of date.

## If a secret leaks

1. Revoke or rotate it at its provider (the dashboard on [SERVICES.md](SERVICES.md)).
2. Put the new value in Infisical under the same key, `dev` environment.
3. Re-run the writer scripts, and rebuild.
   Check the git history of the file that held it: if it was ever committed, remove it from history with the owner's approval, and tell the owner.
