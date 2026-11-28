# PraiseLineup: notes for Claude

The iOS app is in `ios/` (SwiftUI, iPhone and iPad, iOS 27). The app's name is PraiseLineup (bundle id `com.rojcarranza.praiselineup`). The Xcode project, module and targets are `PraiseLineup`, `PraiseLineupTests`, `PraiseLineupUITests`, `PraiseLineupWidget`, `PraiseLineupNotifications` and `PraiseLineupShare`; the design-system prefix is `PL`, the helpers are `pl` (such as `plText`), settings are `PL_` and simulators are `PL-`. The old names (Jubal, JB, the lower-case `pe` helpers, Praise Everywhere, Play Skillfully) must not come back: `ios/Tools/test_old_names.py` checks. Details of every test suite are in `ios/README.md`; the test layers are in `docs/TECH-SPEC.md` section 16.

Before you judge or build a change, read `VISION.md`: it says what PraiseLineup accepts and resists. A review that returns findings, a verdict or a risk assessment is a judgement too: read `VISION.md` before you write one, not only the diff and the tests.

## Feature switches

A large, risky or unfinished feature merges behind a switch read through `AppStatusModel.isEnabled`, off by default (`fallback: false`), turned on for the owner's group first, then removed within two releases once it is on for everyone. Never put stage mode's existing behaviour behind a switch. A feature for signed-out people uses a build-time switch. Describe every switched feature in the App Review notes. The rule is in `docs/TECH-SPEC.md` section 13.

## Branches and releases

`main` is the only long-lived branch. Each change is a task branch the gate checks and pushes, and its sender opens the pull request against `main`; the branch is deleted when the pull request merges, because the repository deletes head branches automatically. `release/X.Y` is cut only by the captain, from the newest `vX.Y.*` tag, for a fix to a released build that cannot wait; the fix merges to `main` first. Releases follow `docs/RELEASING.md` and `docs/RELEASE.md`.

## Keep the technical documentation current

Every change that affects the app's architecture, an outside service or account, a capability, a secret or where it is kept, signing, the server addresses, the release path or the set-up steps also updates, in the same change: `README.md`, `docs/ARCHITECTURE.md`, `docs/SERVICES.md`, `docs/SECRETS.md` and `docs/SETUP-FROM-ZERO.md` where they are affected, plus `docs/TECH-SPEC.md` where its stated facts change. Facts come from the code, the project files and the scripts, and each one is checked before it is written. Never write a secret value into a document; name where it is kept (Infisical project, environment and key name). Mark any fact you could not check as unverified.

Secrets live in Infisical, already set up on the Mac: read them from it when building or testing, and never commit one or put one on a command line.

The design lives in the PraiseLineup design system in Claude Design (now a design-system page in Claude, which the old design project points to): https://claude.ai/artifact/4atLavLEZ54F9rBxemXhqE. Design and UI changes start there; its export is `design-system/delivered/` (see `design-system/README.md`).

State machines: where one thing has a few named states, follow the four rules of `docs/state-machines/build-plan.md` and keep the list of machines in the `.architecture.json` map files (`ios/PraiseLineup/.architecture.json` for the app): (1) one value holds the state and one function makes every move (for a new machine, `after(_:)` for a pure step and `handle(_:)` when it returns effects; an existing machine keeps its name, such as `ChartEditSession.send` and `ChartFollow.send`); (2) the compiler refuses a write to that value from anywhere else (`private(set)`, or a private stored value behind the function); (3) a test first shows the fault, and tests pin only the moves the owner decided; (4) the same change adds or updates the machine in the map file.

## Build and test

Set the toolchain first: `export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.

Unit tests, as the gate runs them (`ios/Tools/gate_unit_tests.sh`), on a simulator of your own:

```sh
xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup \
  -destination 'platform=iOS Simulator,id=<udid>' -only-testing:PraiseLineupTests test
```

UI tests use the same command with `-only-testing:PraiseLineupUITests`, or one suite such as `-only-testing:PraiseLineupUITests/SettingsRowsUITests`, on an iPhone 18 Pro. The gate runs each unit test run on its own copy of `PL-gate iPhone 18 Pro`, a simulator `ios/Tools/make_gate_simulator.sh` makes the first time.

- Run through the scheme, never a bare `-xctestrun`. The scheme's pre-actions stop the simulator's pasteboard link and keep the keyboard up. Without them the UI results are wrong. For per-task simulator setup, see "Simulators per task" below; for manual runs, a new simulator needs `ios/Tools/close_pasteboard_link.sh <udid>` and `ios/Tools/keep_keys_on_screen.sh <udid>` run by hand first. `PlusTests` buy with the StoreKit test session's `buyProduct`, never `Product.purchase()`: on a new simulator, a purchase in the launch that first loads `Plus.storekit` asks to sign in to a sandbox Apple Account and waits, so the run never ends.
- Several simulators share the name `iPhone 18 Pro`. For per-task development, the task simulator script picks one by id automatically. For manual runs, use `xcrun simctl list devices available` with `platform=iOS Simulator,id=<udid>`, so parallel runs do not share a device. Never pick `PL-gate iPhone 18 Pro` or a `PL-gate run` copy: the gate copies the first and deletes the copies, and when another run brings its app to the front of the simulator the unit tests run on, `ScreenAwakeTests` finds this app in the background and fails.
- `TunerUITests` expects the microphone permission undecided: run `xcrun simctl privacy <udid> reset microphone com.rojcarranza.praiselineup` first.
- Some suites skip unless set up: `SyncLiveTests`, `FirstRunUITests`, `LineupServerChurchUITests`, `OwnerAdminUITests`, `LicensedCatalogUITests` and `TwoDeviceJourney` need a local server: run the test command inside `sh ios/Tools/with_local_server.sh ...`, which starts the backend's server on a throwaway Postgres database and sets their environment variables. They never use the shared test server, which holds the church's songs. For `OwnerAdminUITests` and `LicensedCatalogUITests`, also set `TEST_RUNNER_PL_OWNER_ID=<test id>` and start the server with `OWNER_APPLE_USER_ID=test:<test id>`. `PushDeliveryUITests` needs its environment variables, and `TwoDeviceJourney` needs its phases. Without them they skip, which is not a pass.
- Screenshot harnesses (`ChartStateScreenshots`, `SundayStageScreenshots`, `TeamToolsScreenshots`, `EditorScreenshots`) run in one of three modes: `PL_SHOTS_DIR=<folder>` to photograph each state once into that folder; `PL_SHOTS_BASELINES=check` to photograph each steady state in four looks (light and dark, default and largest text sizes) and compare with approved pictures in `ios/ShotBaselines`; `PL_SHOTS_BASELINES=record` to write new approved pictures there. Without one of these they skip. For photography, point the folder at the task's evidence folder, never the repository.
- The Mac's crash reporter tells XCTest of a crash of the app on any of its simulators, so a crash failure can come from another run's simulator. Make every UI test case a `UITestCase`: it records another simulator's crash as a warning naming where it was. Before trusting any other crash failure, run `python3 ios/Tools/crash_reports.py` and check that the crash names your run's simulator; it reads the Mac's log too, since the Mac stops saving the app's crash reports once it holds its limit of them (`ios/README.md` has the details).

## When UI tests are the evidence

Unit tests prove the model and the rules. They do not show a screen. Run the UI suite that covers the screen you changed, and take the pictures from it, when a change:

- alters a page's layout, text size behaviour, navigation or the stage view: run its suite, and `StageModeUITests` for stage mode, on the iPhone 18 Pro. Add the iPad Pro 11 for the suites `ios/README.md` lists for it, and the iPhone Duo too when stage mode's layout changes;
- changes Edit chart, its menus or a person's chord marks: run `ChartEditUITests`;
- changes a sign-in, invite or onboarding flow: run `FirstRunUITests` or `WelcomeSignInUITests`;
- changes the accessibility of a page: run `AccessibilityAuditTests`.

Before each TestFlight build, run the stage mode test with networking off and the onboarding test with an invite code (`docs/TECH-SPEC.md` section 16). A change that only touches the domain, sync or import logic needs unit tests alone.

## Simulators per task

Each task runs on its own simulator, named `PL-<task id> <device>`, so parallel runs never share one. It is booted only while a build or test runs on it, since every booted simulator holds gigabytes of the Mac's memory. `ios/Tools/task_simulator.sh` does the work:

1. Run each build or test through `sh ios/Tools/task_simulator.sh run -- <command>`, writing `{udid}` where the command takes the simulator's id, as in `-destination 'platform=iOS Simulator,id={udid}'`. It creates the simulator the first time, boots it, runs the command with the id in place of each `{udid}`, shuts the simulator down when the command ends or is stopped, and exits with the command's status. For an iPad run, add `--device "iPad Pro 11-inch (M5)"` before the `--`, the iPad Pro 11 the suites above name. Steps that need the simulator together, such as a build and then its tests, go in one `run`: `run -- sh -c '<steps using "$1">' sh {udid}`.
2. A run that waits in a line for the Mac's processors and memory puts `task_simulator.sh run` inside the line's command, after its `--`, so the simulator boots only once the line lets the run start: `infinitary-load-axi run --processors <n> --memory-mib <n> -- sh ios/Tools/task_simulator.sh run -- xcodebuild ...`. The simulator's own programs run outside the run's process tree, so count its memory in the declaration. Never boot the simulator before a run that waits.
3. For work between commands that needs the simulator booted, such as installing the app and photographing it by hand, `sh ios/Tools/task_simulator.sh up` boots it and prints its id, and `sh ios/Tools/task_simulator.sh down` shuts it down; run `down` as soon as that work is done.
4. When the task finishes, leave its simulator: `run` and `up` first delete every `PL-<task id>` simulator whose task has no working copy in Infinitary's worktrees folders on this Mac and that no build or test is using, so the next task to start a simulator on this Mac deletes yours once your task closes. `delete` still removes the simulator at once. The script reads the task id from the working copy's folder name, else from an `fm/task-<id>` branch.

A simulator counts as in use only while an xcodebuild, xctest or UI test runner program runs on it, or while a `task_simulator.sh run` holds it, from its boot until its own shutdown, the steps between its programs included, and the script never shuts down or deletes one that is. A run that only waits in a line does not count, though its command line already names the simulator, so `down` and `sweep` shut its simulator down. When the script cannot read the simulator list, or the list leaves out a simulator the Mac's device set holds, `run`, `up`, `down` and `delete` stop with an error and change nothing: run the command again once the simulator service answers (`python3 ios/Tools/test_task_simulator.py` tests this). `sweep` shuts down every booted `PL-<task id>` simulator that no run is using, and `list` shows them. Never shut down, delete or run tests on `PL-gate iPhone 18 Pro` or the stock simulators.

In a no-mistakes gate run, `up`, `down` and `delete` give the run its own simulator, `PL-run <run id> <device>`, which every agent of that run shares: a run worktree is on no branch, so the script takes the run id from the worktree's folder. A gate agent passes xcodebuild the id `up` prints, not `run`'s `{udid}`, because the gate's guard counts only that id as the run's own simulator (the `gate-agent` skill). There the script refuses `--task` and `sweep`, because a gate agent that installs, tests or shuts down on a task's simulator ends that task's app mid-test. In a run worktree `up` also deletes the `PL-run` simulators of runs whose worktree the gate has removed.

## The no-mistakes gate

Push a branch through the gate with `no-mistakes axi run --intent-file <file> --skip pr` (add `--base-branch release/X.Y` for a release fix), never straight to `origin` and never with `git push -o ...`: `no-mistakes axi run` sends its own options and ignores the saved `push.pushOption`, so `--skip pr` must be on the command. The gate checks its own copy of the branch in a run worktree, commits what its agents fixed and pushes the branch to GitHub itself, but opens no pull request: its sender opens it. Its run worktrees take their git hooks from the gate's own hooks folder, not from `.githooks`. The one push `origin` accepts is release tags: `.githooks/pre-push` lets through a push whose every ref is a `refs/tags/v*` tag, which `ios/Tools/release.py upload` makes after a successful upload. A fix to a released build goes to `main` first, then onto `release/X.Y` (a branch the captain makes on GitHub, not pushes) through the gate with `no-mistakes axi run --base-branch release/X.Y --intent-file <file> --skip pr`; `release.py` builds only from `main` or `release/*`, and `release.py upload` only from a commit the nightly full run passed unless the captain types an override (a release can be uploaded on any day, from a passed nightly run; `docs/RELEASING.md`).

- The gate opens no pull request (`--skip pr`), so its `Closes #<n>` line never exists and `-o no-mistakes.closes=<n>` is not sent (`axi run` refuses `--closes` together with `--skip pr`). Open an issue that describes the problem first, then put a plain `Closes #<n>` in the pull request's text, the story's project text and its Why, as GitHub reads a closing line anywhere in the description that merges. `.githooks/pre-receive` accepts a push whose `no-mistakes.skip` list holds `pr` and refuses any other push that names no issue.
- When Infinitary merges changes together through a batch pull request, it closes each change's own pull request unmerged with the note "This change merged as part of #N", and `.github/workflows/close-batched-issues.yml` then closes the issues that pull request named in its description; the job matches those words, so it stops if Infinitary changes them.
- Run `scripts/install-gate-guard.sh` once per Mac, and again after `no-mistakes init` or a change to `.githooks`. It copies `.githooks/pre-push`, `pre-commit` and `reference-transaction` into the gate's hooks folder, and `.githooks/pre-receive` there as `pre-receive.no-mistakes-user`, which the gate's own pre-receive hook runs.
- A gate agent (`NO_MISTAKES_GATE` is set) follows the `gate-agent` skill, `.claude/skills/gate-agent/SKILL.md`, which holds its rules: read it before the first command or edit of a gate run.
- When you answer a gate finding with fix instructions, do not ask the agent to commit or give it a commit subject: it cannot commit.
- When the gate's CI step finds that the pull request conflicts with `main`, its agent cannot rebase. Bring the branch up to date in your own clone and push it through the gate again.
- To check the guards, run `python3 scripts/test-gate-guard.py` and `python3 scripts/test-gate-simulator-guard.py`, or run a hook directly and read its exit code. Never push to see whether a hook stops you.
