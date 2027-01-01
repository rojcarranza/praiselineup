---
name: ios-tests
description: Running PraiseLineup's UI tests, the suites that need a local server or other set-up, the screenshot harnesses, crash failures, which UI suites a change needs as evidence, how to repeat a test, the tests before each TestFlight build, and how the per-task simulator script decides a simulator is in use. Read before running UI tests, photographing the app or changing ios/Tools/task_simulator.sh.
---

# iOS tests and simulators

AGENTS.md, "Build and test" and "Simulators per task", holds the commands every build and test needs.
This skill holds the rest.
What each test suite checks is in the comment at the top of its file in `ios/PraiseLineupTests` and `ios/PraiseLineupUITests`, and how to run them is in `ios/README.md`; the test layers are in `docs/TECH-SPEC.md` section 16.

## Running UI tests

Every UI test starts the app through `UITestCase.launch(LaunchScenario(...))`, never `XCUIApplication().launch()`: each test gets its own data root (UserDefaults suite and folder, `-plDataRoot`), a dead stand-in server unless the scenario names one, and the pinned date; a relaunch in the same test keeps the root, and `freshRoot: true` starts a new one.
Wait with `app.waitUntilIdle()` or `app.waitForSyncRound()` (the `pl-idle` element of Debug and Speed builds), never a fixed sleep over 10 seconds (`check_ui_waits.py` fails it).
Every launch reads the test's data root back from `pl-idle` and fails at once when the app runs without it, as when a Live Activity an earlier run left opened it; `task_simulator.sh run` removes the app before its program starts, which ends one.
So a run through it starts from a simulator without the app, and a program that needs the app installs it, as `xcodebuild` does.
Press a key with `press(_:modifiers:until:reached:)` (`KeyPresses.swift`), never `typeKey` (`check_ui_waits.py` fails it).
Wait for an element with `appears(within:)` (`ElementWait.swift`), which looks at once, never `waitForExistence` (`check_ui_waits.py` fails it); wait for one that has to go with `waitForNonExistence(timeout:)`, and check that one does not come up with `XCTAssertFalse(element.appears(within: 1))`.
Answer a question iOS itself asks (notifications, the microphone) with `answersQuestion(within:)` on its button (`ElementWait.swift`), never one `tap()`, which iOS drops while the question comes up.
The system's own state, such as the app icon, is not in the root: a test that picks an icon puts it back.

UI tests use the unit test command with `-only-testing:PraiseLineupUITests`, or one suite such as `-only-testing:PraiseLineupUITests/SettingsRowsUITests`, on an iPhone 18 Pro.

- The scheme's pre-actions stop the simulator's pasteboard link and keep the keyboard up; without them the UI results are wrong.
  A simulator `task_simulator.sh` did not make needs `ios/Tools/close_pasteboard_link.sh <udid>` and `ios/Tools/keep_keys_on_screen.sh <udid>` run by hand first.
  Before the first boot of a new one, also run `ios/Tools/store_look.sh <udid>`, or a test's switch to dark does nothing until the simulator starts again.
- `PlusTests` buy with the StoreKit test session's `buyProduct`, never `Product.purchase()`: on a new simulator, a purchase in the launch that first loads `Plus.storekit` asks to sign in to a sandbox Apple Account and waits, so the run never ends.
- Several simulators share the name `iPhone 18 Pro`.
  For a run outside `task_simulator.sh`, pick one with `xcrun simctl list devices available` and pass `platform=iOS Simulator,id=<udid>`, so parallel runs do not share a device.
  When another run brings its app to the front of the simulator the unit tests run on, `ScreenAwakeTests` finds this app in the background and fails.
- `TunerUITests` resets the app's microphone answer itself before it launches the app.
  A UI test that opens the Tuner without `-plState tuner=demo` answers the microphone question before it ends: XCTest's own handler answers a question left on screen with Allow in the next test, and an allowed microphone aborts the app on a Mac in a dark wake (`ios/README.md`).
- Some suites skip unless set up: `SyncLiveTests`, `FirstRunUITests`, `LineupServerGroupUITests`, `OwnerAdminUITests`, `LicensedCatalogUITests` and `TwoDeviceJourney` need a local server: run the test command inside `sh ios/Tools/with_local_server.sh ...`, which starts the backend's server on a throwaway Postgres database and sets their environment variables.
  It runs the backend at the commit `ios/Tools/backend-commit` pins, checked out into a scratch clone of its own, so the source clone's branch does not matter; raise the pin in the pull request that needs a newer backend.
  A new pin also needs the pretend server compared with it (`sh ios/Tools/with_local_server.sh sh proofs/cases/app/same-answers.sh`, which writes `proofs/cases/app/compared.txt`), or the push is refused.
  With `PL_BACKEND_DIR` set it uses that checkout as it is, and stops when it is on a branch behind its `origin/main`, since such a clone lacks routes the tests need: update the clone, or set `PL_ALLOW_STALE_BACKEND=1` to test it as it is.
  They never use the shared test server, which holds the church's songs.
  For `OwnerAdminUITests`, `LicensedCatalogUITests` and the catalog key test of `SyncLiveTests`, also set `TEST_RUNNER_PL_OWNER_ID=<test id>`: the script starts the server with `OWNER_APPLE_USER_ID=test:<test id>`.
  `PushDeliveryUITests` needs its environment variables, and `TwoDeviceJourney` needs its phases.
  Without them they skip, which is not a pass.
- Screenshot harnesses (`ChartStateScreenshots`, `SundayStageScreenshots`, `TeamToolsScreenshots`, `EditorScreenshots`) run in one of three modes: `PL_SHOTS_DIR=<folder>` to photograph each state once into that folder; `PL_SHOTS_BASELINES=check` to photograph each steady state in four looks (light and dark, default and largest text sizes) and compare with approved pictures in `ios/ShotBaselines`; `PL_SHOTS_BASELINES=record` to write new approved pictures there.
  Without one of these they skip.
  The full run's iPhone UI stage runs the check mode.
  For photography, point the folder at the task's evidence folder, never the repository.
- The Mac's crash reporter tells XCTest of a crash of the app on any of its simulators, so a crash failure can come from another run's simulator.
  Make every UI test case a `UITestCase`: it records another simulator's crash as a warning naming where it was, from the Mac's crash reports, from the app still running on the test's simulator, or, when neither places it (as after the test ended its own app), from the test simulator's own log, which shows the app ended there only on request.
  Before trusting any other crash failure, run `python3 ios/Tools/crash_reports.py` and check that the crash names your run's simulator; it reads the Mac's log too, since the Mac stops saving the app's crash reports once it holds its limit of them (`ios/README.md` has the details).

## When UI tests are the evidence

Unit tests prove the model and the rules.
They do not show a screen.
Run the UI suite that covers the screen you changed, and take the pictures from it, when a change:

- alters a page's layout, text size behaviour, navigation or the stage view: run its suite, and `StageModeUITests` for stage mode, on the iPhone 18 Pro.
  Add the iPad Pro 11 for the suites `ios/README.md` lists for it, and the iPhone Duo too when stage mode's layout changes;
- changes Edit chart, its menus or a person's chord marks: run `ChartEditUITests`;
- changes a sign-in, invite or onboarding flow: run `FirstRunUITests` or `WelcomeSignInUITests`;
- changes the accessibility of a page: run the `AccessibilityAuditTests` tests that open that page, by name, never the whole class;
- changes what the tabs are handed or what draws them (`RootView`, `PhoneShell`, `PadShell`, `LineupStack`, `AppNav`): measure `testTabSwitches` and `testLibraryAt5000Songs`, with the command for speed journeys below.
  A hidden tab that every switch draws again shows in no picture, and a unit test that counts redraws cannot catch it: the Debug build did not draw the tab again where the Speed build did (issue #1492).

Run `LineupServerGroupUITests` only for a change to saving, syncing or sign-in.

While building, a change runs only the UI tests it adds or edits and its own screen's suite, on the iPhone 18 Pro and the iPad Pro 11.
Most of the full run's iPad failures were tests that broke at the change that edited them.
The rest of its list, the other UI tests this section asks of it, runs once on each device, after the code review passes and before it merges.
After a later fix, only the tests that fix can reach run again, by name.
A test run by name must pass on its own, not only after the other tests of its class.
An edited UI test runs three times in a row on each device, with no retries, not ten.
A speed journey in `PerformanceUITests` is not repeated this way.
A change that needs speeds as evidence measures only its own screen's journeys: `sh ios/Tools/nightly_ui_tests.sh --here --speed-journeys <test>,<test> --no-post`, with tests of `PerformanceUITests`; its values compare with the saved ones, and `ios/README.md` says what it leaves out.
The full run still runs every UI suite on both devices.

### The limit of 150 minutes

A change's UI and speed tests stop at 150 minutes in all, and the rest waits for the full run (`ios/Tools/ui_minutes.py`, issue #1298).

- `task_simulator.sh run` counts every `xcodebuild` its program starts that runs UI tests, in a script of your own too: the saved seconds of the tests it names on that device, times `-test-iterations`, and two minutes when it builds.
  Once a run has ended it counts what it took, its build included and its waits in line not.
  The speed stage a change runs by itself (`nightly_ui_tests.sh --here --only speed`) counts too, and with `--speed-journeys` only the journeys it lists.
- A run that would go over is refused with exit 3 before it waits for anything, or, from a script, when the script reaches it.
  The refusal names the tests that still fit, the ones your branch edits first and then in the order you named them, so name the changed screen's suite first.
  Run those; the rest waits for the full run.
  Never get round a refusal, as with an `xcodebuild` outside `run`: a later fix's tests are refused after 150 minutes too.
- The last line of a change's report is what `python3 ios/Tools/ui_minutes.py report` prints: the minutes planned and spent, and the tests left to the full run.
- A UI test that hangs is stopped after 10 minutes, fails, and the next one starts.
- The seconds are in `ios/Tools/ui_test_times.tsv`, one row a test.
  After adding, renaming or slowing a test, save them from the logs of its passing runs: `python3 ios/Tools/ui_minutes.py save iphone <log>...`, and `ipad` for the iPad's.
  A test over 60 seconds on a device needs a reason at the end of its row, and one that skips on both needs what it runs with; `python3 ios/Tools/check_ui_times.py` fails one without, a test with no row and a row with no test.
  Make a slow test faster before you write a reason.
- The tally is one file in the working copy's git folder and starts at nothing in a new working copy; a working copy that starts a second change deletes it (the top of `ui_minutes.py` names it).

When a scenario names a layout failure, such as a page scrolled past a box, a UI test that checks the frames is written with the first build.
It runs on the iPhone and the iPad, with the keyboard up, before the review.

The exact command, one suite at a time or the suites together with more `-only-testing` options; one test by name is `-only-testing:PraiseLineupUITests/<Suite>/<test>`:

```sh
sh ios/Tools/task_simulator.sh run --device "iPad Pro 11-inch (M5)" -- xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup -jobs 4 -destination 'platform=iOS Simulator,id={udid}' -only-testing:PraiseLineupUITests/<Suite> test
```

In the Mac's line, a run declares the figures of the table in AGENTS.md, "Build and test".

A suite that `ios/README.md` or its own file's top comment says runs only on an iPhone (for instance `ChartEditUITests`) stays on the iPhone.

Before each TestFlight build, run the stage mode test with networking off and the onboarding test with an invite code (`docs/TECH-SPEC.md` section 16).
A change that only touches the domain or import logic needs unit tests alone.

## Repeating tests

To repeat unit tests on a simulator, add these options to the unit test command (AGENTS.md, "Build and test"), with `-only-testing` naming what to repeat:

```sh
-test-iterations 10 -run-tests-until-failure -test-repetition-relaunch-enabled YES
```

Each XCTest round then starts a new app, and the first failed round ends the run.
Without the relaunch option every round runs in one app, which can keep what earlier rounds made and so get slower round by round.
A Swift Testing test runs ten times in each of those ten apps, 100 runs in all, and the first failure still ends the run.

Xcode refuses `-test-iterations 1` (exit 64), so a second copy beside the repeats asks for 2, or leaves all three options out and runs once.

Interface tests are not repeated this way: an edited one runs three times in a row on each device (below).

## Unit tests with no simulator

While building, run the unit tests with `ios/Tools/no_simulator_tests.sh` (AGENTS.md, "Build and test"): it waits for no simulator place.
The full unit command on a simulator still runs once before the merge.

- Read a failure first as your change's own.
  Only when the same test passes on a simulator is it the Mac's: add it to `tests.simulatorOnly` in `.simless.json` with the reason, and run `python3 ios/Tools/check_no_simulator.py`.
- A test on that list, a slow test and every UI test need the simulator, so a change to their code runs them there before you rely on it.
- `no_simulator_tests.sh results` prints the path of the last run's results, one status a test; `clean` stops the hidden apps and deletes this working copy's builds.

## The approved pictures

`ios/ShotBaselines` holds pictures of the app's screens, among them the chart, the stage view and the editors, and the full run compares the app with them.
A change that moves what they show fails that run, and so blocks an upload, until the pictures are recorded again.
Unit tests and the screen's own UI suite do not compare them.

A change to how a chart is drawn or fitted runs the check before it merges: the song page, the stage view, the chart editor, `ChordChart` and its layouts, `ChartFit`, chord diagrams, and the fonts, tokens and ChordKit parsing they draw with.
Run it after the code review passes, with the branch brought up to date with `main`, and again after a rebase that brings in another such change: two changes can each pass alone and fail together.

```sh
env PL_SHOTS_DIR=<evidence folder> sh ios/Tools/compare_screenshots.sh check --two ChartStateScreenshots EditorScreenshots SundayStageScreenshots
```

It builds once, then takes the light looks on the task's stock simulator and the dark looks on its second stock one, at the same time.
With a simulator's id in place of `--two`, take one from `task_simulator.sh run --stock`: the check refuses a slim one.
It takes both task simulator places and waits in the Mac's line itself, so never put it inside `task_simulator.sh run` or `infinitary-load-axi run`; with one place free, or while another task waits, the two halves run one after the other.
Shut down a simulator of your own that `up` holds first, such as a hot reload session's.
With both places free it took 27 minutes on a 12-core Mac, a build from nothing included; the same tests took 42 minutes one after the other on one simulator, without the build.
Its booted simulators keep the full run's speed stage waiting for a quiet Mac, so start it before or after that stage, and run `task_simulator.sh down --stock` and `task_simulator.sh down --stock --second` when it ends while a full run is going.
A change meant to move the layout looks at each failed picture in `<evidence folder>/failed`, records the states that moved (`PL_SHOTS_ONLY=<name>,<name>` with `record` in place of `check`), looks at the new pictures and commits them with the change.

The pictures are for the iOS version `ios/ShotBaselines/ios-version` names, and the check refuses a simulator on another one.
A Mac that also has an older runtime makes its simulators on that older one, so set `PL_SIM_RUNTIME` there; the full run picks the version for its iPhone UI stage by itself, and refuses to start on a Mac without it.
Moving the pictures to another iOS version changes that file and records all of them again.

## A hot reload session

A task may start a session when it expects five or more looks at one screen, and then checks every look in it before the final UI suite (AGENTS.md, "Hot reload"); the session is never evidence.

1. Start it in the background, as early as you know you want it, so the line wait and the build overlap other work: run this as a background command of your shell, and in the same command register its stop: `infinitary-stops-axi add --label "hot reload session" 'sh <working copy>/ios/Tools/hot_reload.sh stop' && sh ios/Tools/task_simulator.sh run --processors 8 --memory-mib 12000 --no-udid -- sh ios/Tools/hot_reload.sh start -- -plRoute <route>`.
   `run` waits for a simulator place before it takes the Mac's line, and the `up` inside `start` then keeps that simulator for the session.
   Its `ready:` line says the app is up; read the code meanwhile and make the first edit once it is.
   8 processors and 12,000 MiB is a cold start, the first of a working copy: a process sampler saw at most 7.5 cores and 7.3 GB of build processes, not counting the simulator, which `start` boots before stoke builds.
   The line's own peak line showed only 31 to 38 MiB for those starts, because Xcode's build service runs outside the run's process tree, so never size from it.
   A warm restart (after exit 2 or 3, or `stop`) builds only what changed: a sampler saw at most 1.5 cores and 1.8 GB of build processes, so give that `run` `--processors 2 --memory-mib 6000`, counting the simulator.
   `start` boots the task's simulator with `task_simulator.sh up`, so it stays booted until `stop` (`task_simulator.sh down`).
   For an iPad, give that `run` `--device "iPad Pro 11-inch (M5)"` too, so it waits for the iPad's place and boots no iPhone, and start inside it with `sh -c 'STOKE_DEVICE=$(sh ios/Tools/task_simulator.sh up --device "iPad Pro 11-inch (M5)") sh ios/Tools/hot_reload.sh start -- -plRoute <route>'`.
   That `up` keeps the iPad booted for the session, and `stop` does not shut it down: run `task_simulator.sh down --device "iPad Pro 11-inch (M5)"` afterwards.
2. Save, `hot_reload.sh wait <file> --check`, look with `hot_reload.sh shot <picture.png>`; run `start` again after exit 2 or 3.
   `--check` adds one JSON line per layout fault after an exit 0, and `hot_reload.sh tree` prints the screen's elements with their labels, identifiers and frames (AGENTS.md, "Hot reload").
3. `hot_reload.sh stop` and drop the stop as soon as the looks are done, then `hot_reload.sh totals` for the report's Hot session line (AGENTS.md, "Hot reload").
   The final pictures and UI suites come from a normal build: the hot build has `PL_HOT_RELOAD` on, and a reloaded app is not the app a person installs.

The first `start` of a release downloads it into `~/Library/Caches/praiselineup/stoke`; the session's build and files are in `.stoke/` in the working copy, which git ignores.
`python3 ios/Tools/test_hot_reload.py` tests the launcher: the pinned release, the checksum refusal, the simulator it runs on and `totals` leaving the simulator alone.

## How the per-task simulator script works

- For work between commands that needs the simulator booted, such as installing the app and photographing it by hand, `sh ios/Tools/task_simulator.sh up` boots it and prints its id, and `sh ios/Tools/task_simulator.sh down` shuts it down; run `down` as soon as that work is done.
  Between `run`s without `up`, another task may shut the simulator down to make room, so never do work by hand on one only `run` left booted.
- `run` leaves the simulator booted and records when it ended, in `~/Library/Caches/praiselineup/booted-simulators`.
  The next `run` or `up` of any task, another app's included, shuts down one that has waited 10 minutes, and one that finds both places taken shuts down the longest-waiting one at once.
  While a run with sizes waits in the Mac's line, it shuts down every simulator that only waits, its own too, from about 30 seconds after it joined, since each holds gigabytes that a waiting run needs (`ios/Tools/unused_simulators.sh`).
  It looks again every few seconds, so one whose run ends meanwhile goes too; one a build, test or `up` uses never does.
  A run put inside `infinitary-load-axi run` by hand, or a heavy run that uses no simulator, frees none while it waits.
  Otherwise only `expire`, which the full run's speed stage runs before it measures (`mac_quiet.py`), shuts down one that has waited that long, so the last one stays booted until the next start or such a look; `sweep` frees it.
  A booted simulator carries over what the last run left in it: when tests fail in a way that looks like that, run `down` and try again.
- One `run` at a time uses a simulator: a second one for it prints `waiting in line: another run is using` and its name, and starts once the first has ended, so it never removes the app the first is testing.
  It gives up its turn in the line for simulators meanwhile, and one with sizes leaves the Mac's line too.
  An `up`, and a `run` started inside a `run` on the same simulator, do not wait.
  An `xcodebuild` started outside `run` is not waited for.
- A new task simulator is a copy of `PL-base <runtime> <device>`, which the first such command on a Mac makes and leaves shut down; never run or test on it.
  `sweep` shuts down one left booted because its making was stopped, and the next new simulator makes it again.
- When the task finishes, leave its simulator: `run` and `up` first delete every `PL-<task id>` simulator whose task has no working copy in Infinitary's worktrees folders on this Mac and that no build or test is using, so the next task to start a simulator on this Mac deletes yours once your task closes.
  `delete` still removes the simulator at once.
  The script reads the task id from the working copy's folder name, else from an `fm/task-<id>` branch.
- A simulator counts as in use only while an xcodebuild, xctest or UI test runner program runs on it, or while a `task_simulator.sh run` holds it, from before its boot until the run ends, steps between programs included, or an `up` is still booting it, and the script never shuts down or deletes one that is.
  A run that only waits in a line does not count, though its command line already names the simulator, so `down` and `sweep` shut its simulator down.
- `run` and `up` also delete a `PL-<task id>` simulator that no `run` or `up` has used for 24 hours, though its task is still open, and print `deleted` with its name; its task's next run makes a new one from the base, about a minute's work.
  The time counts from when it last booted or shut down.
  They never delete one that is in use or that `up` booted, the simulator they are about to use, a base, a `PL-gate` or a stock simulator.
  So keep nothing in a simulator that a later day needs.
- When the script cannot read the simulator list, or the list leaves out a simulator the Mac's device set holds, `run`, `up`, `down` and `delete` stop with an error and change nothing: run the command again once the simulator service answers (`python3 ios/Tools/test_task_simulator.py` tests this).
- `expire` shuts down the simulators that runs left booted 10 minutes ago or longer; `mac_quiet.py` runs it before it counts the booted ones.
- `sweep` shuts down every booted `PL-<task id>` simulator that no run is using, and `list` shows them.
- `--second` names the task's second simulator of a device, `PL-<task id> <device> 2`; it takes a place like any other.
- Every task simulator boots without the iOS services `ios/Tools/slim_profile.json` leaves out (`docs/IOS-RUNS.md`, "Slim simulators"); `python3 ios/Tools/test_slim_simulators.py` tests this.
  `--stock` names one of the task's own with every service on, `PL-<task id> <device> stock`, also with `--second`, which `compare_screenshots.sh --two` uses.
  When a test fails, or a system screen does not come up, and you suspect a missing service, run it once with `--stock`.
- At most two task simulators run at once on a Mac, all tasks of all apps that use the script together (`docs/IOS-RUNS.md`); the simulators of `gate_unit_tests.sh` and the full run do not count.
  A third `run` or `up` that finds none waiting prints `waiting in line:` with the names of the running ones, waits first come, first served, and boots once one is free; one whose own simulator is already booted does not wait, unless another task does.
  One with others before it prints `waiting in line: 3 runs are ahead` when it joins, and again each time that number changes; a stopped command does not count.
- Put a time limit on the test, never around the wait.
  A wait can take many hours, and a limit on the whole command ends the run while it still stands in line, or seconds after its turn came.
  Start `run` in the background with your shell's longest limit, and limit the tests after the `--`: `-test-timeouts-enabled YES -default-test-execution-time-allowance <seconds>` ends a test that hangs, and a UI test has a limit of 10 minutes already.
- A run's end wakes the task that started it, so a look before then only finds that it still waits.
  Set one later look by the number of runs ahead, for the case that the line does not move, never repeated short ones, and do not report that a run still waits.
- A command stopped while it waits, as by a time limit after all, keeps its place for an hour: run it again for the same simulator, and it prints `taking back the place in the line` and stands ahead of everything that joined after it.
  Nobody waits for a stopped command meanwhile, so the ones behind may start before it is back.
  While a command of another task waits in that line, a task keeps one place: its next `run` joins the end of the line though the last one left its simulator booted, and a command for its second simulator prints `another task waits for a simulator, and this task has one` and goes back to the end each time a place comes free.
  A `run` on a simulator `up` booted, such as a hot reload session's, still starts at once, as the task has that place anyway.
  So a task that tests on two devices while others wait gets them one after the other; never start a run on a second simulator inside a run on the first.
  A `run` or `up` that stands inside the Mac's line, because it was put inside `infinitary-load-axi run` by hand or was started for another simulator of the task by a run with sizes, takes a place that is free, and otherwise ends at once with exit 75 and `refused to wait inside the Mac's line`, as that line's processors and memory would stay taken while it waits.
  Nothing was started then: start it again outside that line, as a `run` with sizes.
  For two copies side by side, build once, then start two `run`s with sizes beside each other, one with `--second`, as `compare_screenshots.sh --two` does: each waits without holding anything.
  `run --processors <n> --memory-mib <n>` waits there before it takes the Mac's line, and keeps its turn there until its simulator has booted, so the runs behind it wait for the Mac's line too.
  When its place was taken meanwhile, or another run uses its simulator, it leaves the Mac's line and waits again, for a place where it stood: the inner run exits with 75 and leaves a file in `booted-simulators` that only its own outer run reads, and 75 without that file is the program's own status.
  A simulator that does not boot, as on an overloaded Mac, is booted again while the command keeps its turn, `boot_tries` times in all; each time prints `did not boot (try`.
  After the last try it prints `did not boot in`, with how many tries, and ends with simctl's status: no program was started, and a simulator it had just made is deleted again, so run the command again once the Mac is quieter.
  A copy of the script in an older checkout still waits inside the Mac's line when it was put there by hand.
  A run with sizes that is ahead of one and still waits for the Mac's line gives up its turn after about 30 seconds, since each could wait for the other for good.
  A simulator booted with `up`, a hot reload session's included, keeps its place until `down`, so shut it down as soon as its work is done; a task that keeps one up while it starts another device can wait for itself, and waits behind every other task.
  A list that cannot be read does not end a wait: the command reads it again.
