# PraiseLineup: notes for Claude

The iOS app is in `ios/` (SwiftUI, iPhone and iPad, iOS 27).
The app's name is PraiseLineup (bundle id `com.rojcarranza.praiselineup`).
The Xcode project, module and targets are `PraiseLineup`, `PraiseLineupTests`, `PraiseLineupUITests`, `PraiseLineupWidget`, `PraiseLineupNotifications` and `PraiseLineupShare`; the design-system prefix is `PL`, the helpers are `pl` (such as `plText`), settings are `PL_` and simulators are `PL-`.
The old names (Jubal, JB, the lower-case `pe` helpers, Praise Everywhere, Play Skillfully) must not come back: `ios/Tools/test_old_names.py` checks.
What each test suite checks is in the comment at the top of its file in `ios/PraiseLineupTests` and `ios/PraiseLineupUITests`, and how to run them is in `ios/README.md`; the test layers are in `docs/TECH-SPEC.md` section 16.
Unit test files sit in folders that mirror the top folders of `ios/PraiseLineup` and the four packages in `ios/Packages` (`PraiseLineupTests/Sync` tests `PraiseLineup/Sync`, `PraiseLineupTests/ChordKit` tests `Packages/ChordKit`); shared helpers sit in `Support`; `Contract`, `Fixtures` and `PushPayloads` stay where the tests read them.
A test that needs only a package and the packages below it goes in that package's own test target (`ios/Packages/Domain/Tests/DomainTests`), which `swift test` runs on the Mac with no simulator; only a test that needs the app stays in `PraiseLineupTests`.
A new unit test is written in Swift Testing, with `@Test(arguments:)` where cases repeat, when its code needs no main actor.
Main-actor code is tested in XCTest or in a `.serialized` Swift Testing suite, because Swift Testing starts tests together and each time limit runs while a test waits for the main actor.
`ios/Tools/check_test_actors.py` fails a new unit test file that uses XCTest with no main-actor test; the files that predate it are on `ios/Tools/known_findings.tsv`.
The app's folders have an order, lowest first (`docs/ARCHITECTURE.md`, "Folder order"): a folder uses only folders below it, and `ios/Tools/check_folder_order.py` fails a new reference to a folder above; `ChordKit`, `ChordDiagrams`, `PracticeAudio` and `Domain` are local Swift packages in `ios/Packages/`, which the compiler holds to use nothing above them, and `Domain` imports no UI framework.

Before you judge or build a change, read `VISION.md`: it says what PraiseLineup accepts and resists.
A review that returns findings, a verdict or a risk assessment is a judgement too: read `VISION.md` before you write one, not only the diff and the tests.

Rules needed only for some work are in project skills: `ios-tests` (UI tests, suites that need set-up, screenshot harnesses, crash failures, which UI suites a change needs, the per-task simulator script's details), `gate-push` (the issue a push needs, batched merges, release fixes, the push hook and its tests).

## Feature switches

A large, risky or unfinished feature merges behind a switch read through `AppStatusModel.isEnabled`, off by default (`fallback: false`), turned on for the owner's group first, then removed within two releases once it is on for everyone.
Never put stage mode's existing behaviour behind a switch.
A feature for signed-out people uses a build-time switch.
Describe every switched feature in the App Review notes.
The rule is in `docs/TECH-SPEC.md` section 13.

## Branches and releases

`main` is the only long-lived branch.
Each change is a task branch its sender pushes after Infinitary's review and checks, and its sender opens the pull request against `main`; the branch is deleted when the pull request merges.
`release/X.Y` is made only with `ios/Tools/release.py fix-branch X.Y`, by the fleet and only after the captain's yes on a card naming the branch, for a fix to a released build that cannot wait; the fix merges to `main` first.
Releases follow `docs/RELEASING.md` and `docs/RELEASE.md`.

## Keep the technical documentation current

Every change that affects the app's architecture, an outside service or account, a capability, a secret or where it is kept, signing, the server addresses, the release path or the set-up steps also updates, in the same change: `README.md`, `docs/ARCHITECTURE.md`, `docs/SERVICES.md`, `docs/SECRETS.md` and `docs/SETUP-FROM-ZERO.md` where they are affected, plus `docs/TECH-SPEC.md` where its stated facts change.
Facts come from the code, the project files and the scripts, and each one is checked before it is written.
Never write a secret value into a document; name where it is kept (Infisical project, environment and key name).
Mark any fact you could not check as unverified.
A document points to where a number, a list or a name lives (the file, the setting, the script) rather than restating it.
A list the code owns (the launch arguments, the UI suites) sits in a generated block between `<!-- generated:... -->` markers, which `python3 ios/Tools/doc_blocks.py --write` writes and `python3 ios/Tools/doc_blocks.py` checks; `ios/Tools/check_doc_facts.py` fails a code span that names a path, a test, a `-pl` launch argument or a `PL_` setting the tree lacks, and a finding left on purpose goes on `ios/Tools/known_findings.tsv`.

Secrets live in Infisical, already set up on the Mac: read them from it when building or testing, and never commit one or put one on a command line.

The design lives in the PraiseLineup design system in Claude Design (now a design-system page in Claude, which the old design project points to): https://claude.ai/artifact/4atLavLEZ54F9rBxemXhqE.
Design and UI changes start there; its export is `design-system/delivered/` (see `design-system/README.md`).

State machines: where one thing has a few named states, follow the four rules of `docs/state-machines/build-plan.md` and keep the list of machines in the `.architecture.json` map files (`ios/PraiseLineup/.architecture.json` for the app, `ios/Packages/.architecture.json` for the three local packages): (1) one value holds the state and one function makes every move (for a new machine, `after(_:)` for a pure step and `handle(_:)` when it returns effects; an existing machine keeps its name, such as `ChartEditSession.send` and `ChartFollow.send`); (2) the compiler refuses a write to that value from anywhere else (`private(set)`, or a private stored value behind the function); (3) a test first shows the fault, and tests pin only the moves the owner decided; (4) the same change adds or updates the machine in the map file.

## Build and test

Set the toolchain first: `export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.

Unit tests, on a simulator of your own:

```sh
TEST_RUNNER_PL_SLOW_TESTS="$(python3 ios/Tools/slow_tests.py)" sh ios/Tools/task_simulator.sh run -- \
  xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup -jobs 4 \
  -destination 'platform=iOS Simulator,id={udid}' -only-testing:PraiseLineupTests test
```

The slowest unit tests run only when the branch changes the code they cover, and in every full run: `ios/Tools/slow_tests.py` lists each group's paths (`chart`, `tuner`, `imports`, `pages`) and names the groups your branch touches against `origin/main`; a run without `TEST_RUNNER_PL_SLOW_TESTS` skips them all.
To run one by name, or all of them, set `TEST_RUNNER_PL_SLOW_TESTS=all`.
A new slow test takes `try SlowTests.<group>.skipUnlessAsked()`, and its code's paths go in that script.

While building, run the unit tests on the Mac with no simulator, all of them or those named:

```sh
infinitary-load-axi run --processors 4 --memory-mib 6000 -- sh ios/Tools/no_simulator_tests.sh test [PraiseLineupTests/<Suite>[/<test>]]
```

It waits for no simulator place and takes about a quarter of the memory, but is no faster than a booted simulator (`docs/IOS-RUNS.md`), and `ios/README.md`, "Unit tests with no simulator", says how it works.
It never replaces the simulator: the whole unit command above still runs before a merge, and `.simless.json`, `tests.simulatorOnly`, lists the tests this run leaves out, each with its reason.
When a test passes on the simulator and fails here for a reason of the Mac's, add it to that list with the reason; `ios/Tools/check_no_simulator.py` checks the list.
When a test passes here and fails on the simulator, the simulator is right: list the test and say so in the report.
UI tests do not run this way.

UI tests use the same command with `-only-testing:PraiseLineupUITests`, or one suite, on an iPhone 18 Pro; read the `ios-tests` skill before running them.
An edited UI test runs three times in a row on each device, with no retries, not ten.
A speed journey in `PerformanceUITests` is not repeated this way.
While building, a change runs only the UI tests it adds or edits and its own screen's suite, on the iPhone 18 Pro and the iPad Pro 11: `sh ios/Tools/task_simulator.sh run --device "iPad Pro 11-inch (M5)" -- xcodebuild -jobs 4 ... -only-testing:PraiseLineupUITests/<Suite> test`.
The rest of its list runs once on each device after the code review passes and before it merges, and after a later fix only the tests that fix can reach run again, by name.
A change's UI and speed tests stop at 150 minutes in all, every device, repeat and build counted, and the rest waits for the full run: `task_simulator.sh run` refuses a run that would go over (exit 3) and names the tests that still fit, so run the changed screen's and the edited tests first.
Never get round a refusal; the last line of the report, after any Hot session line, is what `python3 ios/Tools/ui_minutes.py report` prints: the minutes planned and spent and the tests left to the full run.
A UI test you add, rename or slow down gets its seconds saved in `ios/Tools/ui_test_times.tsv` (`ui_minutes.py save`), and one over 60 seconds on a device needs a reason there; `ios/Tools/check_ui_times.py` checks.
A change to a page's layout, navigation, the stage view, Edit chart, a sign-in or onboarding flow, or accessibility needs its UI tests and pictures from them as evidence; the skill names them, and for accessibility they are tests by name, never the whole class.
A change to how a chart is drawn or fitted also passes the approved-picture check before it merges, on the branch brought up to date with `main` (the `ios-tests` skill, "The approved pictures").
A task's check runs the UI suites and tests the `ios-tests` skill names for what it changed, never whole stages of the full run (`nightly_ui_tests.sh --only phones` or `--only ipad`).
The full run runs every stage, started by hand before a TestFlight upload; nothing schedules it.
A plan that needs a whole stage before merge says why and how many hours it takes.
The full run does the Mac smoke check, `python3 ios/Tools/mac_smoke.py`, on an Apple silicon Mac.
A change to the check itself, or a task chasing a failed Mac row of the full run, runs it by hand: it signs with the Mac's development certificate, so ask the owner first (`ios/README.md`, "The Mac smoke check").

A heavy run that waits in the Mac's line declares its size from this table, with `infinitary-load-axi run`, or with the same two options of `task_simulator.sh run` when it runs on a simulator ("Simulators per task"):

| Run | `--processors` | `--memory-mib` |
| --- | --- | --- |
| A build with `-jobs 4` | 4 | 6000 |
| A test run on a simulator that is already booted | 2 | 4000 |
| A run that boots a simulator | 4 | 4000 |
| Package tests (`python3 ios/Tools/package_tests.py`) | 4 | 4000 |

- A run that does more than one of these asks for the largest figure in each column, not their sum: the unit test command above boots, builds and tests, so it asks for 4 processors and 6000 MiB.
- No row asks for more than half of the most the line can give on the smaller Mac (10 cores, 24 GB: 8 processors and about 22,000 MiB).
  The one exception is the cold start of a hot reload session, whose own figures are in the `ios-tests` skill.
- Size a run with a process sampler that adds up the build processes and the simulator's.
  Never size it from the line's `peak memory` line, which misses Xcode's build service and the simulator.

- A checkout's app builds stay in its own `DerivedData/`, so removing the checkout removes them: the scripts that build run `ios/Tools/build_in_checkout.sh`, which sets that for the checkout.
  Before a bare `xcodebuild` in a checkout where none of them has run, run it yourself; without it the build goes to `~/Library/Developer/Xcode/DerivedData`, where nothing removes it.
- Run through the scheme, never a bare `-xctestrun`: the scheme's pre-actions set the simulator up, and without them the UI results are wrong.
- Never pick `PL-gate iPhone 18 Pro` or a `PL-gate run` copy: `ios/Tools/gate_unit_tests.sh` runs on its own copy of the first (`ios/Tools/make_gate_simulator.sh`) and deletes the copy.

## Simulators per task

Each task runs on its own simulator, named `PL-<task id> <device>`, so parallel runs never share one.
The prefix, devices and other names the scripts use are in `ios/Tools/ios_project.sh`; measured costs and the steps another app takes are in `docs/IOS-RUNS.md`.
It runs without the iOS services no test needs, which `ios/Tools/slim_profile.json` leaves out and [SimSlim](https://github.com/MobAI-App/simslim) turns off before each boot (`docs/IOS-RUNS.md`, "Slim simulators").
`--stock` takes a simulator of the task's own with every service on, for the approved pictures, and to ask of a failure whether the missing services cause it: a test that fails only on the slim one is a fault of the profile, so report it.
The approved-picture check's `compare_screenshots.sh --two` uses two stock ones, which count toward the two below.
It stays booted after a run, since a boot costs several cores for most of a minute and a booted simulator that waits costs almost no processor time, though it holds its memory.
The next `run` or `up` of any task, or the full run's speed stage before it measures, shuts down a simulator that has waited 10 minutes, and a run that waits in the Mac's line for processors or memory shuts down every simulator that only waits after about 30 seconds.
A task simulator that no `run` or `up` has used for 24 hours is deleted at the next `run` or `up` of any task, though its own task is open; that task's next run makes a new one.
At most two task simulators run at once on a Mac, those of other apps that use these scripts included: a third `run` or `up` shuts down the one that has waited longest, or, when none waits, waits in line.
While another task waits in that line, a task keeps one simulator, and its next run joins the end of the line even when its simulator is still booted.
`ios/Tools/task_simulator.sh` does the work:

1. Run each build or test through `sh ios/Tools/task_simulator.sh run -- <command>`, writing `{udid}`, always in quotes, where the command takes the simulator's id, as in `-destination 'platform=iOS Simulator,id={udid}'`.
   zsh drops an unquoted `{udid}` before a redirect such as `> log`, so `run` refuses a command that holds none before it waits for anything (exit 2); for a command that needs no id, add `--no-udid` before the `--`.
   It creates the simulator the first time, as a copy of this Mac's settled `PL-base <runtime> <device>` simulator (made once, never used for tests), boots it unless it is still booted, removes the app an earlier run left, runs the command, leaves the simulator booted when the command ends or is stopped, and exits with the command's status.
   For an iPad run, add `--device "iPad Pro 11-inch (M5)"` before the `--`.
   Steps that need the simulator together, such as a build and then its tests, go in one `run`: `run -- sh -c '<steps using "$1">' sh '{udid}'`.
2. A run that needs the Mac's processors and memory line gives `run` its sizes, and is never put inside `infinitary-load-axi run` itself: `sh ios/Tools/task_simulator.sh run --processors <n> --memory-mib <n> -- xcodebuild ...`.
   The script waits for a simulator place first and only then in the line, so it holds no memory there while another task has the place.
   The sizes are those of the table in "Build and test", which count the simulator.
   Put a time limit on the test, never around the wait: give the shell command that holds `run` its longest limit, in the background, and limit the tests after the `--` (`-test-timeouts-enabled YES -default-test-execution-time-allowance <seconds>`).
   A run's end wakes the task, so do not look again and again: a waiting run prints how many live runs are ahead, and one later look, set by that number, is enough.
3. Leave the simulator when the task finishes; it goes once it has waited 10 minutes and another run starts or the full run measures a speed, and a later task deletes it.
   The script never shuts down or deletes a simulator a build or test is using, and never shuts down one `up` booted to make room: run `down` when the work by hand is done.
   Never shut down, delete or run tests on `PL-gate iPhone 18 Pro` or the stock simulators.

## Hot reload

A task may start a hot reload session when it expects five or more looks at one screen.
It starts the session in the background, as early as it knows it wants one, so the line wait and the build overlap other work.
In a session, every look before the final UI suite happens in it: save, `wait`, then `shot` or `tree`, never a rebuild and relaunch.
The session is for iterating only: the final pictures and UI suites come from a normal build, never from the hot build.

Hot reload is [stoke](https://github.com/rojcarranza/stoke): a saved Swift edit is swapped into the app running on the task's simulator, with no rebuild (simulator only; nothing is linked into the app).
`.stoke.json` pins the release and names the app's facts; `ios/Tools/hot_reload.sh` downloads that release, refuses one whose checksum differs, picks the task's simulator and runs it.

1. `sh ios/Tools/hot_reload.sh start -- -plRoute settings` builds the app in hot reload mode, boots the task's simulator and launches the app; the words after `--` are its launch arguments.
   Run it in the background inside the Mac's line and register `sh <working copy>/ios/Tools/hot_reload.sh stop` as the task's stop; the `ios-tests` skill gives the command and what to reserve.
2. Save a Swift file, then `sh ios/Tools/hot_reload.sh wait <file>`: exit 0 reloaded, 1 compile errors as `file:line:column: error:`, 2 rebuild needed (it says why), 3 stale or no answer.
   `sh ios/Tools/hot_reload.sh wait <file> --check` also prints, after an exit 0, one JSON line per layout fault on the screen: a tap target under 44 pt, a control with no accessibility label, overlapping controls.
   A fault does not change the exit status, so read the lines.
   `sh ios/Tools/hot_reload.sh tree` prints the screen's accessibility elements, one line each: role, label, identifier and frame in points.
   `sh ios/Tools/hot_reload.sh shot <picture.png>` photographs the simulator without the status pill.
   After exit 2 or 3, run `start` again.
3. `sh ios/Tools/hot_reload.sh stop` when done, then `sh ios/Tools/hot_reload.sh totals`, which adds up this working copy's starts, reloads and failed waits for the report line below.

The report of a task that ran a session ends with one line, so whether stoke saves time can be counted:

```
Hot session: ran[, in the background]. Start <s> s, waited <s> s; <n> looks, median <s> s; <k> restarts, <s> s; rebuild loop <b> s per look; saved about <x> min.
```

`totals` gives the rest: start is the first start's seconds (the cold one), looks are the reloads with their median, and restarts are the other starts with their seconds.
Waited is how long the task sat idle waiting for the first start, 0 when it was ready before the first edit.
The rebuild loop is the time one look takes without stoke as this file runs it, on the simulator the last run left booted: the kept-on figure `ios/README.md` gives (11 to 13 s), never its booting one.
Saved is looks x (rebuild loop - median reload) - (waited + restarts), in minutes, and may be negative.

Reloads: bodies of computed properties and functions on non-generic top-level types, `private` ones included, so values, colors and text in a view, added and removed modifiers, conditions and view model logic.
Needs a rebuild (exit 2): stored properties (design tokens among them), enum cases, new or nested types, added or removed members, signatures, generics, top-level code, new files and any file of a package in `ios/Packages` (`Domain`'s models and rules among them).
Assets, string catalogs and project settings are not reloaded: run `start` again after changing one.
After a reload the app goes back to the launched route and closes open sheets; launch on the screen you need.

## Pushing

Infinitary's own review and checks replace the no-mistakes gate: never run `no-mistakes` (its init, gate or daemon) and never push with `--no-verify`.
Run the checks your change reaches by hand before a push (`docs/CI-CD.md`, "Checks run by hand"): the hook runs none of those.
Once the project holds the stage check, scripts/plan-first.sh, the hook runs that stage check and the proof check on the newest commit of each branch you push, and refuses the push when either does not pass.
Then commit and `git push origin <branch>`; `.githooks/pre-push` lets `origin` take a branch other than `main` and `release/*`, and new `v*` release tags.
Open an issue that describes the problem first; the pull request's text carries a plain `Closes #<n>`.
No code file over 1,000 lines.
The `gate-push` skill has the rest.

## Plan first

This project is planned before it is built, one stage at a time: `VISION.md`, `docs/PRD.md`, `docs/ARCHITECTURE.md`, `docs/BUILD-PLAN.md`.
A project whose `VISION.md` says `Size: small` has that one document.

- Run `sh scripts/plan-first.sh status` before you start. It names the open stage. Do that stage, then stop.
- A stage is approved when its document says `Status: approved <date>` on the main branch. The project owner approves it by merging the pull request that says so. Never merge it yourself, and never read a yes in a chat as the approval.
- Until the build plan is approved, write no product code, scaffold nothing, add no dependency or build file, and open no task or pull request for the build. Prototype and spike code stays in `docs/prototype/` and is thrown away.
- If asked to build before then, refuse, and name the document that is missing or not approved.
- A piece is done when its row in the build plan is marked `[x]`, its check passes, and `sh scripts/proofs.sh` accepts every rule it names. Never claim more than that output shows.
- A project whose `VISION.md` has a `Joined:` line had code before this plan. There a fix or a feature needs no piece, unless it touches code that `Covers` names for a rule no finished piece names. That change waits for the rule's proof.
- Only the owner drops or changes a rule to prove, by merging a pull request with documents alone.
- Never edit this section, `scripts/plan-first.sh`, `scripts/proofs.sh` or `.githooks/pre-push` to get past a refusal.
