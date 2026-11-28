# Secrets

Where every secret the PraiseLineup app needs is kept, how it reaches a build, and what must never leave the owner's Mac. This page names places and key names only. It never holds a value.

## The rule

- Every secret for the app (keys, tokens, client ids that the project treats as secret, signing or service credentials) is stored in **Infisical**, project `4629619f-7f76-42b5-b5e7-b1d139449c3d`, environment **`dev`**.
- Never commit a secret, never write one into a file under git, and never put one on a command line. The reader scripts pass the value straight from Infisical into a git-ignored file, and do not print it. They write only the value: when Infisical answers with anything but one line shaped like the id, such as the welcome it prints ahead of the value when it signs in again after its session expired, they write nothing and stop with a one-line message (`ios/Tools/infisical_id.sh`).
- The no-mistakes gate scans every push: `ios/Tools/secret_scan.py` fails a push that adds a key, token or password. The file `.secret-scan-allow` lists the few reviewed exceptions, which are test stand-ins.

## The app's secrets

| Infisical key | Project | Environment | What it is | Read by | Written to (git-ignored) | Used in |
|---|---|---|---|---|---|---|
| `GOOGLE_IOS_CLIENT_ID` | `4629619f-…` | `dev` | The Google OAuth client id for the iOS app | `ios/Tools/write_google_config.sh` | `ios/Config/Google.local.xcconfig` (as `PL_GOOGLE_CLIENT_ID`) | `Info.plist` key `PLGoogleClientID`, `Account/GoogleSignIn.swift` |
| `SPOTIFY_CLIENT_ID` | `4629619f-…` | `dev` | The Spotify app's client id (PKCE, no client secret) | `ios/Tools/write_spotify_config.sh` | `ios/Config/Spotify.local.xcconfig` (as `PL_SPOTIFY_CLIENT_ID`) | `Info.plist` key `PLSpotifyClientID`, `Listen/SpotifyAccount.swift` |
| `TELEMETRYDECK_APP_ID` | `4629619f-…` | `dev` | The TelemetryDeck app id | `ios/Tools/write_telemetrydeck_config.sh` | `ios/Config/TelemetryDeck.local.xcconfig` (as `PL_TELEMETRYDECK_APP_ID`) | `Info.plist` key `PLTelemetryDeckAppID`, `Analytics/Analytics.swift` |

- The three `.local.xcconfig` files are listed in `ios/.gitignore`. Their committed twins (`Google.xcconfig`, `Spotify.xcconfig`, `TelemetryDeck.xcconfig`) hold empty values and `#include?` the local file, so a clean copy of `main` still builds without them.
- The install scripts run the Google and Spotify writers before each device build (`ios/Tools/install_common.sh`). If Infisical cannot be read, the build leaves out Google sign-in or the Spotify player and says so. It does not stop. They do not write the TelemetryDeck id, so a device build from a clean copy of `main` sends no usage signals.
- `ios/Tools/release.py upload` runs all three writers before it archives a TestFlight build, and stops instead: it builds nothing when Infisical cannot give any one of the ids, and uploads nothing when the archived app's `PLGoogleClientID`, `PLSpotifyClientID` or `PLTelemetryDeckAppID` is empty ([RELEASING.md](RELEASING.md)). The written files stay in the working copy `upload` ran in, so later builds from that copy (Xcode, or an install script with `--this-copy`) carry the TelemetryDeck id and send signals while signed in; a device build from a clean copy of `main` sends none.
- The nightly full run (`ios/Tools/nightly_ui_tests.sh`) runs the same three writers in its own checkout before it makes its unsigned Release archive (`ios/Tools/check_archive.py build`), so the Mac that runs it needs `infisical` signed in. When Infisical is signed out or an id is empty, the run's `Release archive, unsigned` row fails with the writer's message; it never prints an id.
- To rotate one of these ids: create the new id in the provider's dashboard, change the `dev` value in Infisical, run the writer again, and rebuild.

**Not secrets, so they are not in Infisical:** bundle ids, the team id `GS774V78F4`, the App Group name, the server addresses, the Spotify redirect URI `praiselineup-spotify://callback`, the URL schemes, and the Infisical project id itself. They are written in the project files on purpose.

## Secrets kept on the device

| Secret | Where | Scope |
|---|---|---|
| The app's session token (from the server) | Keychain, through `KeychainSessionStorage` (`ios/PraiseLineup/Account/SessionStorage.swift`) | Signed-in account. The erase option clears it ([TECH-SPEC.md](TECH-SPEC.md) section 7). |
| Spotify access and refresh tokens | Keychain, marked "this device only" (`Listen/SpotifyAccount.swift`) | Never sent to the server ([TECH-SPEC.md](TECH-SPEC.md) section 8). |
| Apple's and Google's sign-in tokens | Used once, in the sign-in exchange with the server | The app does not keep them as a session. **Unverified** in code for every path. |

The app stores no signing key for the server.

## Secrets kept on the owner's Mac

| Secret | Where | Notes |
|---|---|---|
| Apple signing certificates and private keys | The Mac's login Keychain, created by Xcode's automatic signing | Not in the repository. If the Keychain is lost, Xcode can make new ones after you sign in to the Apple Account again. **Unverified** here what Apple lets you recover. |
| Apple Account password and two-factor codes | The owner | Never stored in the project. |
| The `infisical` login | The Infisical command-line tool, after `infisical login` | Local to the Mac. |
| GitHub sign-in | The owner's SSH key and `gh` sign-in (the one place plain `gh` stays: `gh-axi` reads gh's token) | Local to the Mac. |
| The no-mistakes review gate's settings | The owner's `~/.no-mistakes` folder | Local to the Mac; not in this repository. |

## Secrets that belong to the server

The backend holds its own secrets: its database connection, the Apple push key and the sign-in checks. They are kept in the backend's own store and documented in the backend repository, [praiselineup-backend](https://github.com/rojcarranza/praiselineup-backend). This page does not list them, so that nothing is repeated here that could go out of date.

## If a secret leaks

1. Revoke or rotate it at its provider (the dashboard on [SERVICES.md](SERVICES.md)).
2. Put the new value in Infisical under the same key, `dev` environment.
3. Re-run the writer scripts, and rebuild. Check the git history of the file that held it: if it was ever committed, remove it from history with the owner's approval, and tell the owner.
