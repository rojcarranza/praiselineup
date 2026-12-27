# PraiseLineup

PraiseLineup is the iPhone and iPad app for practising the songs you play next and playing them from a stage view that works offline.
It serves a person playing alone and a music team: a band, a church team or a teacher with students.
Read [VISION.md](VISION.md) for what it accepts and resists, and [docs/PRD.md](docs/PRD.md) for its features.

This repository is the **iOS app** (`ios/`).
Its server is a separate repository, [praiselineup-backend](https://github.com/rojcarranza/praiselineup-backend), a Swift server on Vapor, hosted on Google Cloud Run in the Netherlands.

## Technical documentation

| Page | What it covers |
|---|---|
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | The app's parts, its three targets, the state machines, the data on the phone, the server each build talks to, sign-in, sync, push, diagnostics, analytics, Apple frameworks and third-party code. |
| [docs/BUILD-PLAN.md](docs/BUILD-PLAN.md) | The pieces still to prove for the rules in the architecture document, and when a change has to wait for one. |
| [docs/SERVICES.md](docs/SERVICES.md) | Every outside service and account, with its dashboard, what the app uses it for and how to set it up. Includes Apple Developer, App Store Connect, TestFlight, Google sign-in, Spotify, TelemetryDeck, Infisical, GitHub and the baseline gate. |
| [docs/SECRETS.md](docs/SECRETS.md) | Where every secret is kept (Infisical project, environment and key name), what stays on the device and the Mac, and what to do if one leaks. Never values. |
| [docs/SETUP-FROM-ZERO.md](docs/SETUP-FROM-ZERO.md) | A walkthrough for setting up the app, its accounts and its release from nothing, step by step. |
| [docs/TECH-SPEC.md](docs/TECH-SPEC.md) | The full technical specification, section by section, with the as-built notes. |
| [docs/iphone-and-testflight.md](docs/iphone-and-testflight.md) | Putting the app on your own iPhone or iPad, and sending it to testers with TestFlight. |
| [docs/RELEASE.md](docs/RELEASE.md), [docs/RELEASING.md](docs/RELEASING.md) | The release runbook, and versions, the change log and What's New text. |
| [docs/CI-CD.md](docs/CI-CD.md) | The CI and release workflow as it runs today, with diagrams: from a task branch through a pull request and batched merges to the full run, the TestFlight upload and the server deploy. |
| [docs/app-store/](docs/app-store/) | The App Store listing, the privacy label and the screenshots. |
| [ios/README.md](ios/README.md) | Building the iOS app, running and picking its tests, and the simulators; each suite is described at the top of its test file. |
| [AGENTS.md](AGENTS.md) | Notes for the coding agent: build and test commands, the gate, and the simulators. `CLAUDE.md` holds one line that points to it. |
| [Backend documentation](https://github.com/rojcarranza/praiselineup-backend) | The server's routes, database, deploys, secrets and its own set-up. |

## At a glance

```mermaid
flowchart LR
  App["PraiseLineup app<br/>iPhone and iPad, iOS 27"] -->|"HTTPS JSON<br/>Cloud Run, europe-west4"| Server["praiselineup-backend<br/>Vapor, Postgres on Neon"]
  Server -->|"push"| APNs["Apple Push Notification service"]
  App -->|"sign-in"| Auth["Sign in with Apple, Google"]
  App -->|"Listen"| Music["Spotify SDK, Apple Music"]
  App -->|"timed lyrics"| LRC["LRCLIB"]
  App -->|"a recording and its tempo, by title or Spotify link"| Recco["ReccoBeats"]
  App -->|"anonymous counts"| TD["TelemetryDeck"]
  App -->|"build time"| Infisical["Infisical, dev environment"]
```

- **Two servers.**
  Debug builds from Xcode use the test server, `https://test.praiselineup.com`.
  TestFlight and App Store builds use the live server, `https://praiselineup.com`.
  The older `run.app` addresses keep serving app versions from before the switch (issue #314).
  See [ARCHITECTURE.md](docs/ARCHITECTURE.md).
- **Bundle and team.** `com.rojcarranza.praiselineup`, team `GS774V78F4`, automatic signing, iOS and iPadOS 27.0 minimum.
- **Secrets.**
  Kept in Infisical, never in git.
  See [SECRETS.md](docs/SECRETS.md).
  A TestFlight upload can run on its own login and an App Store Connect key, started by one tap on Infinitary's secret-approval card (`release.py upload --dry-run`, then `--confirm`).
- **Stage mode works offline.**
  The app reads its own store on stage, so a missing connection never blocks a set.

## Repository layout

```
ios/                 the iOS app, its extensions, tests and build and release scripts
  PraiseLineup/      the app target
  Packages/          local Swift packages, each with its own tests (swift test): ChordKit, ChordDiagrams, PracticeAudio and Domain
  PraiseLineupWidget/          the This Sunday widget and Live Activity
  PraiseLineupNotifications/   the reminder notification extension
  PraiseLineupShare/           the share extension that imports a chord page shared from Safari or Chrome
  PraiseLineupTests/           unit tests that need the app
  PraiseLineupUITests/         UI tests
  Tools/             build, install, test, release and secret-scan scripts
  Config/            git-ignored client ids, written from Infisical
design-system/       the design system export from Claude Design
docs/                the technical and product documents, linked above
proofs/              the rules proved in Lean or checked in TLA+, with what ties each to the app's code
scripts/             the stage and proof checks, and the push hook's tests
.githooks/           git hooks (the push guard for `main` and `release/*`, and the stage and proof checks)
.github/workflows/   the workflow that closes the issues of changes merged through a batch pull request
```

## Build and test

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
sh ios/Tools/install_on_iphone.sh     # build main and put it on your iPhone
```
To run them yourself, see [ios/README.md](ios/README.md) and [AGENTS.md](AGENTS.md).
To set up from nothing, follow [docs/SETUP-FROM-ZERO.md](docs/SETUP-FROM-ZERO.md).

## Reviewing the agent notes

`.backpassrc.json` configures [backpass](https://github.com/kunchenguid/backpass), which reads saved agent sessions and proposes quoted edits to [AGENTS.md](AGENTS.md) that a person accepts or rejects.
It is run on request, never in the gate: one pass costs about 3 million tokens of the Claude plan's allowance.
Run it from a scratch clone, limited to sessions newer than the last change to `AGENTS.md` (for example `backpass --since 69h`), and check each suggested edit's sessions against the date its rule was added: backpass judges old sessions against today's file.
The gate folder in the settings is specific to one Mac.

## Keeping this documentation current

Every change that affects the architecture, a service, an account, a capability, a secret, signing, the server addresses, the release path or the set-up steps updates the pages above in the same change.
[AGENTS.md](AGENTS.md) has the rule.
