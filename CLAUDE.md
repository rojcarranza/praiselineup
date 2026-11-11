# PraiseLineup: notes for Claude

The iOS app is in `ios/` (SwiftUI, iPhone and iPad, iOS 27). The app's name is PraiseLineup (bundle id `com.rojcarranza.praiselineup`). Project and target names are still `Jubal` until the code rename (PLS-242; renamed in PLS-194 step 5; the design-system prefix is `JB`, settings are `JB_`, simulators are `JB-`). Details of every test suite are in `ios/README.md`; the test layers are in `docs/TECH-SPEC.md` section 16.

Before you judge or build a change, read `VISION.md`: it says what PraiseLineup accepts and resists.

The design lives in the PraiseLineup design system in Claude Design: https://claude.ai/design/p/3c886467-97fe-4bdc-a1f1-23ff9e4c0194?via=share. Design and UI changes start there; its export is `design-system/delivered/` (see `design-system/README.md`).

## Build and test

Set the toolchain first: `export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.

Unit tests, as the gate runs them (`ios/Tools/gate_unit_tests.sh`), on a simulator of your own:

```sh
xcodebuild -project ios/Jubal.xcodeproj -scheme Jubal \
  -destination 'platform=iOS Simulator,id=<udid>' -only-testing:JubalTests test
```

UI tests use the same command with `-only-testing:JubalUITests`, or one suite such as `-only-testing:JubalUITests/SettingsRowsUITests`, on an iPhone 18 Pro. The gate runs each unit test run on its own copy of `JB-gate iPhone 18 Pro`, a simulator `ios/Tools/make_gate_simulator.sh` makes the first time.

- Run through the scheme, never a bare `-xctestrun`. The scheme's pre-actions stop the simulator's pasteboard link and keep the keyboard up. Without them the UI results are wrong. For per-task simulator setup, see "Simulators per task" below; for manual runs, a new simulator needs `ios/Tools/close_pasteboard_link.sh <udid>` and `ios/Tools/keep_keys_on_screen.sh <udid>` run by hand first. `PlusTests` buy with the StoreKit test session's `buyProduct`, never `Product.purchase()`: on a new simulator, a purchase in the launch that first loads `Plus.storekit` asks to sign in to a sandbox Apple Account and waits, so the run never ends.
- Several simulators share the name `iPhone 18 Pro`. For per-task development, the task simulator script picks one by id automatically. For manual runs, use `xcrun simctl list devices available` with `platform=iOS Simulator,id=<udid>`, so parallel runs do not share a device. Never pick `JB-gate iPhone 18 Pro` or a `JB-gate run` copy: the gate copies the first and deletes the copies, and when another run brings its app to the front of the simulator the unit tests run on, `ScreenAwakeTests` finds this app in the background and fails.
- `TunerUITests` expects the microphone permission undecided: run `xcrun simctl privacy <udid> reset microphone com.rojcarranza.praiselineup` first.
- Some suites skip unless set up: `SyncLiveTests`, `FirstRunUITests`, `LineupServerChurchUITests` and `TwoDeviceJourney` need a local server: run the test command inside `sh ios/Tools/with_local_server.sh ...`, which starts the backend's server on a throwaway Postgres database and sets their environment variables. They never use the shared test server, which holds the church's songs. `PushDeliveryUITests` needs its environment variables, and `TwoDeviceJourney` needs its phases. Without them they skip, which is not a pass.
- Screenshot harnesses (`ChartStateScreenshots`, `SundayStageScreenshots`, `TeamToolsScreenshots`, `EditorScreenshots`) run in one of three modes: `JB_SHOTS_DIR=<folder>` to photograph each state once into that folder; `JB_SHOTS_BASELINES=check` to photograph each steady state in four looks (light and dark, default and largest text sizes) and compare with approved pictures in `ios/ShotBaselines`; `JB_SHOTS_BASELINES=record` to write new approved pictures there. Without one of these they skip. For photography, point the folder at the task's evidence folder, never the repository.
- The Mac's crash reporter tells XCTest of a crash of the app on any of its simulators, so a crash failure can come from another run's simulator. Make every UI test case a `UITestCase`: it records another simulator's crash as a warning naming where it was. Before trusting any other crash failure, run `python3 ios/Tools/crash_reports.py` and check that the crash names your run's simulator; it reads the Mac's log too, since the Mac stops saving the app's crash reports once it holds its limit of them (`ios/README.md` has the details).

## When UI tests are the evidence

Unit tests prove the model and the rules. They do not show a screen. Run the UI suite that covers the screen you changed, and take the pictures from it, when a change:

- alters a page's layout, text size behaviour, navigation or the stage view: run its suite, and `StageModeUITests` for stage mode, on the iPhone 18 Pro. Add the iPad Pro 11 for the suites `ios/README.md` lists for it, and the iPhone Duo too when stage mode's layout changes;
- changes Edit chart, its menus or a person's chord marks: run `ChartEditUITests`;
- changes a sign-in, invite or onboarding flow: run `FirstRunUITests` or `WelcomeSignInUITests`;
- changes the accessibility of a page: run `AccessibilityAuditTests`.

Before each TestFlight build, run the stage mode test with networking off and the onboarding test with an invite code (`docs/TECH-SPEC.md` section 16). A change that only touches the domain, sync or import logic needs unit tests alone.

## Simulators per task

Each task runs on its own simulator, named `JB-<task id> <device>`, so parallel runs never share one. None stays booted on the Mac when idle. `ios/Tools/task_simulator.sh` does the work:

1. Before a build or test, run `sh ios/Tools/task_simulator.sh up`. It creates the simulator the first time, boots it and prints its id. Pass that id as `-destination 'platform=iOS Simulator,id=<udid>'`. For an iPad run, add `--device "iPad Pro 11-inch (M5)"`, the iPad Pro 11 the suites above name.
2. When the run is done, run `sh ios/Tools/task_simulator.sh down`. The next `up` boots it again.
3. When the task finishes, before its final report, run `sh ios/Tools/task_simulator.sh delete`.

The script refuses to shut down or delete a simulator while a build or test run is using it. When it cannot read the simulator list, or the list leaves out a simulator the Mac's device set holds, `up`, `down` and `delete` stop with an error and change nothing: run the command again once the simulator service answers (`python3 ios/Tools/test_task_simulator.py` tests this). `sweep` shuts down every booted `JB-<task id>` simulator that no run is using, and `list` shows them. Never shut down, delete or run tests on `JB-gate iPhone 18 Pro` or the stock simulators.

In a no-mistakes gate run the same three steps give the run its own simulator, `JB-run <run id> <device>`, which every agent of that run shares: a run worktree is on no branch, so the script takes the run id from the worktree's folder. There it refuses `--task` and `sweep`, because a gate agent that installs, tests or shuts down on a task's simulator ends that task's app mid-test. In a run worktree `up` also deletes the `JB-run` simulators of runs whose worktree the gate has removed.

## The no-mistakes gate

Push a branch through the gate (`git push no-mistakes <branch>`), never straight to `origin`. The gate checks its own copy of the branch in a run worktree, commits what its agents fixed and pushes the branch to GitHub itself. Its run worktrees take their git hooks from the gate's own hooks folder, not from `.githooks`.

- Run `scripts/install-gate-guard.sh` once per Mac, and again after `no-mistakes init` or a change to `.githooks`. It copies `.githooks/pre-push`, `pre-commit` and `reference-transaction` into the gate's hooks folder.
- A gate agent (`NO_MISTAKES_GATE` is set) never pushes and never writes to GitHub. In its run worktree it does not commit, rebase or merge, except to finish a merge or rebase the gate started, and does not change git config or remotes or turn git's hooks off (`git -c core.hooksPath=...`), which only `.claude/hooks/gate-agent-guard.py` can refuse, since the git hooks do not run then. The gate commits its edits as `fix(<step>): <summary>`. `.claude/hooks/gate-agent-guard.py` and the three hooks refuse the rest. It also refuses any write to the gate's own hook files (`reference-transaction`, `pre-commit`, `pre-push`) or the run worktree's `config.worktree` — by shell redirection, writer commands (cp, mv, tee, sed, dd, install, ln, truncate, rm, unlink, shred, chmod, chown, touch), also behind a wrapper such as `env` or `nice`, a sed script's `w`, `W` or `e` command, awk code that prints to a file or runs a command, interpreter code (python, node, ruby, perl) inline, in a heredoc or piped in, a `find` that selects one (`-delete`, `-exec rm {} \;`), a path `xargs` reads from a pipe (`echo <hook> | xargs rm`), a shell `-c` script given one as a positional parameter (`sh -c 'rm "$1"' _ <hook>`), a loop, variable or array that holds one (`while read f; do rm "$f"; done <<< <hook>`, `a=(<hook>)`, `mapfile`), a function's arguments, `set --` or a script `sh -s` reads with its arguments that give one (`f() { rm "$1"; }; f <hook>`, `echo 'rm "$1"' | sh -s <hook>`), a variable that holds the writer's own name (`c=rm; $c -f <hook>`, the same through `eval` or behind a wrapper such as `env $c`), or the Write, Edit, MultiEdit or NotebookEdit file tools (`.claude/settings.json` runs the guard on those too) — so the git hooks keep guarding HEAD for this run and every later run that shares the gate's hooks folder. To look at another commit, such as the change's parent, it uses `git show`, `git diff` or a worktree of its own (`git worktree add --detach <folder> <commit>`). If it moves HEAD, it puts HEAD back where the gate left it (`git checkout --detach <commit>`; `.githooks/reference-transaction` lets HEAD return to any commit it has held), because the gate stops a run whose HEAD is not at the reviewed change. The hook refuses HEAD or a branch on a commit stacked on the change, such as another task's branch built on it, because the gate would push that commit; when it refuses a checkout or reset, it puts back HEAD's files and keeps the agent's own edits. It also refuses moving the run worktree's HEAD from another worktree, by its name (`worktrees/<run id>/HEAD`) or through the branch it has checked out, and it keeps its own list of the commits HEAD has held, so editing HEAD's reflog changes nothing.
- A gate agent writes the output of its commands, such as an xcodebuild log, a result bundle or derived data, outside the run worktree, for example in `/tmp`. The gate commits every file in the run worktree that `git status` shows. `.gitignore` leaves out logs, `.xcresult` bundles, `build/` and `DerivedData/`, but not a probe test or script, so the agent deletes those before it finishes.
- When you answer a gate finding with fix instructions, do not ask the agent to commit or give it a commit subject: it cannot commit.
- A gate agent stops only processes it started. Gate runs and tasks build and test on this Mac at the same time, so the hook refuses `killall`, `pkill` by name or pattern, and `kill` with a process id that is not the agent's own, such as one from `ps aux | grep xcodebuild`. When you answer a gate finding, do not ask the agent to stop stray builds or simulators.
- A gate agent builds, installs and tests only on its own run's simulator, which `sh ios/Tools/task_simulator.sh up` makes and boots ("Simulators per task"). The hook refuses an xcodebuild `-destination` by name, by another simulator's id or with no id (a build alone takes `generic/platform=iOS Simulator`); a `simctl` command on `booted`, `all` or another simulator; another simulator passed to `close_pasteboard_link.sh`, `keep_keys_on_screen.sh` or `compare_screenshots.sh`; and `task_simulator.sh --task` or `sweep`. A simulator id in a variable counts as the run's own only when the same command sets it from `$(sh ios/Tools/task_simulator.sh up)`. `.claude/hooks/gate_simulators.py` holds these rules, and `python3 scripts/test-gate-simulator-guard.py` tests them.
- When the gate's CI step finds that the pull request conflicts with `main`, its agent cannot rebase. Bring the branch up to date in your own clone and push it through the gate again.
- To check the guards, run `python3 scripts/test-gate-guard.py` and `python3 scripts/test-gate-simulator-guard.py`, or run a hook directly and read its exit code. Never push to see whether a hook stops you.
