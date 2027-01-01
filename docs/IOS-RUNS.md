# iOS builds and test runs: what they cost, and how another app uses these scripts

Builds of an app this size are cheap; simulator boots and a few slow tests take the Mac.
This page holds what was measured, what a run asks of the Mac's line for heavy runs, and the steps a new iOS project takes to use the same scripts.

## Measured costs

Measured on 25 December 2026 on an M2 Max MacBook Pro (12 cores, 64 GB) with Xcode 27.3 and iOS 27.3, builds at four jobs.
A processor-second is one core busy for one second.
The figures describe PraiseLineup on that Mac: measure again with `ios/Tools/run_cost.py` for another app.

| Run | Time | Processor-seconds | Cores | Memory |
| --- | --- | --- | --- | --- |
| Cold build of the app, its extensions, packages and tests | 72 to 106 s | 261 to 302 | | 3.7 to 5.4 GB at the peak |
| Build with nothing changed | 3 s | | | |
| Build after an edit to one screen | 30 s | 70 | | |
| Build after an edit to one package | 52 s | 157 | | |
| First boot of a newly created simulator | 85 s | 535 | 5 to 7 | |
| A later boot | 40 s | 280 | 6 to 8 | |
| A booted simulator that waits | | | 0.02 | 1.7 GB |
| A simulator while a UI test runs | | | | 2.3 GB |
| Package tests, no simulator | 184 s | 262 | | 3.9 GB at the peak |

What the app's unit tests cost with no simulator (`no_simulator_tests.sh`), measured on 29 December 2026 on a MacBook Air (10 cores, 24 GB), app already built, the second run of each:

| Run | Time | Processor-seconds | Cores | Memory |
| --- | --- | --- | --- | --- |
| On a booted simulator | 144 s | 262 | 6.8 at the peak | 3.6 GB at the peak |
| With no simulator | 226 s | 135, and about 110 of macOS's own | 6.1 at the peak | 0.8 GB at the peak |

- The gain is memory, no boot, and no wait for one of the places task simulators share: the run itself is slower than on a booted simulator and saves little processor time.
- The 110 are the Mac preparing its text recognition for the Neural Engine, which it does again for each new hidden app; `run_cost.py` counts them under `other`.
- From a clean start on the Mac of the first table, not quiet that day, the build took 45 s, 172 processor-seconds and 4.1 GB at the peak, and the tests 237 s, 207 processor-seconds and 0.8 GB.

What a simulator costs with every iOS service on (stock) and as `task_simulator.sh` boots it (slim), measured on 29 December 2026 on the Mac of the first table, an iPhone 18 Pro on iOS 27.3, not quiet that day:

| | Stock | Slim |
| --- | --- | --- |
| Memory while idle, after a first boot (average of 5) | 2.1 GB | 1.0 GB |
| Memory while idle, after a later boot (average of 6) | 1.6 GB | 0.8 GB |
| Memory in the full unit run (median) | 2.4 GB | 1.4 GB |
| Memory in six UI suites (median) | 2.7 GB | 1.6 GB |
| Processor-seconds until a first boot is quiet (average of 5) | 287 | 101 |
| Processor-seconds until a later boot is quiet (average of 5) | 200 | 75 |

- Every test gave the same result on both: 1,604 unit tests and 40 UI tests passed.
- The tests run no faster on a slim simulator; it saves memory and the processor time of its boots.

What follows from the first table, and what `ios/Tools/task_simulator.sh` does about each:

- A boot costs more processor time than most builds, so a run leaves its simulator booted for the next one.
- A waiting simulator holds memory, so only a few run at once, of all the apps that use the script on the Mac together, one that has waited is shut down, and every waiting one is while a run waits for processors or memory.
- A simulator that starts with no stored light or dark look ignores a UI test's first switch until its next start, so the script stores one before the boot (`store_look.sh`).
- A simulator that was never booted costs about twice a later boot the first time, so a new one is a copy of a settled base simulator.
- About 1 GB of a booted simulator's memory goes to services no test uses, so the script turns them off before each boot.

## Slim simulators

`ios/Tools/slim_simulators.sh` turns off iOS's background services in a task simulator with [SimSlim](https://github.com/MobAI-App/simslim), except those `ios/Tools/slim_profile.json` keeps: what push, StoreKit, widgets, Live Activities, links, the photo and file pickers, the calendar and Apple sign-in need.
SimSlim itself keeps Game Center's service on, without which each launch in a UI test takes about 10 seconds longer.
It sets this in the simulator's own settings while it is shut down, and at every boot, as a copy of a simulator does not carry it.

- `.simslim.json` pins the release and the SHA-256 of the program inside its archive.
  The first boot on a Mac downloads it into `~/Library/Caches/praiselineup/simslim`; a program with another SHA-256 never runs, and a boot whose services could not be turned off starts nothing.
- `task_simulator.sh run --stock` and `up --stock` take a simulator of the task's own with every service on, `PL-<task id> <device> stock`.
  `compare_screenshots.sh` and `app_store_screenshots.sh` use those.
  The base simulators, `gate_unit_tests.sh` and the full run, its speed stage included, stay stock.
- A feature that needs a service the profile turns off fails or does nothing on a slim simulator only.
  Try it with `--stock`; when it works there, add the service's label to `keep` in the profile (`simslim profiles <category>` lists the labels, and `simslim doctor <udid> --requires <feature>` checks a feature).
- To move to another release, change both values in `.simslim.json`, then run the unit tests and a UI suite on a stock and a slim simulator: they must give the same results.

## What a run asks of the line

A heavy run declares its processors and memory before it starts, so the Mac admits only what fits.
This is PraiseLineup's table; `AGENTS.md`, "Build and test", owns it and has the rules under it.

<!-- generated:line-requests by ios/Tools/doc_blocks.py; run it with --write -->
| Run | `--processors` | `--memory-mib` |
| --- | --- | --- |
| A build with `-jobs 4` | 4 | 6000 |
| A test run on a simulator that is already booted | 2 | 4000 |
| A run that boots a simulator | 4 | 4000 |
| Package tests (`python3 ios/Tools/package_tests.py`) | 4 | 4000 |
<!-- /generated:line-requests -->

A run that does more than one of these asks for the largest figure in each column, not their sum.
Ask for no more than half of what the line can give on the smallest Mac that runs it, or the run waits for an empty Mac and holds up those behind it.

## Measuring a run

```sh
python3 ios/Tools/run_cost.py --match "$PWD" -- <program> [arguments]
```

It adds up processor time and memory for the build tools and for each simulator's processes while the program runs, and prints one line per group.
It reads every process on the Mac, so measure on a quiet one.
The comment at its top says what each group holds; `python3 ios/Tools/test_run_cost.py` tests it.
Size a line request from it, not from the line's peak-memory reading, which misses Xcode's build service and the simulator.

## Using the scripts in another app

The scripts need Xcode, `python3` and macOS's `lockf`, and find the checkout two folders above themselves.

1. Copy these files from `ios/Tools/` into the new project's `ios/Tools/`, unchanged: `task_simulator.sh`, `one_place_per_task.sh`, `simulator_line.sh`, `unused_simulators.sh`, `slim_simulators.sh`, `build_in_checkout.sh`, `remove_app.sh`, `store_look.sh`, `close_pasteboard_link.sh`, `keep_keys_on_screen.sh`, `settle_simulator.py`, `run_cost.py`, `test_run_cost.py` and `ios_project.sh`.
   Leave `ui_minutes.py` and `limited/` out: they hold a change of this app to its limit of UI test minutes, and without them `run` counts none.
   For slim simulators copy `slim_profile.json` too, and `.simslim.json` to the checkout's root, then keep in the profile the services that app needs; without `.simslim.json` the simulators stay stock.
2. Edit `ios_project.sh`, the one file that names the app: each setting says what it is in the comment above it.
   Give every app its own `prefix`.
   The Xcode project can sit anywhere in the checkout; `project` is its path from the root.
3. Add `DerivedData/` to `.gitignore`, so the checkout's own builds stay out of commits.
4. Set `DEVELOPER_DIR` to the Xcode to use, then run a build or test through the script, writing `{udid}`, always in quotes, where the command takes the simulator's id (a command that holds none is refused, unless `--no-udid` stands before the `--`):

   ```sh
   sh ios/Tools/task_simulator.sh run -- xcodebuild -project <project> -scheme <scheme> -jobs 4 \
     -destination 'platform=iOS Simulator,id={udid}' test
   ```

5. To cover runs from Xcode or a bare `xcodebuild` too, add to the scheme two test pre-actions that run `close_pasteboard_link.sh` and `keep_keys_on_screen.sh` with `$TARGET_DEVICE_IDENTIFIER`, as PraiseLineup's scheme does.
6. Give the project's instructions its own line request table, started from the one above and then measured.

`keep_keys_on_screen.sh` also sets a PraiseLineup setting in the simulator that another app can ignore, or read in its debug build the same way.

### What to know before adopting

- A task id is eight hex digits, taken from `--task`, else from the name of an Infinitary working copy's folder, else from a `fm/task-<id>` branch.
- The script deletes the simulators of closed tasks: one of its prefix whose id names no working copy in Infinitary's worktrees folders.
  Another app's run shuts such a simulator down, and its own app's next run deletes it.
  A project that names tasks some other way loses its idle simulators on a Mac that has those folders, those `up` booted included.
- The limit on simulators running at once (`most_running` in `task_simulator.sh`) is one for the Mac: the task simulators of every app that uses the script count, and all apps' runs wait in one line.
  Each app's copy shares the line and its records in one folder, `~/Library/Caches/praiselineup`, whatever the app, and adds its prefix to `simulator-apps` there the first time it boots a simulator.
  So never change that folder in a copy: it would have a limit of its own again.
- While a run of another task waits in the line, a task keeps one place: its next run joins the end of the line, though the last one left its simulator booted, and its run on a second simulator lets the others go first.
  With no other task waiting, a task may use both places.
  A copy older than this rule still skips the line and keeps both.
- A command stopped while it waits in the line, as by its own time limit, keeps its place: the next run or `up` for the same simulator takes it back if it comes within `kept_limit` seconds (`ios/Tools/simulator_line.sh`).
  Nobody waits for the stopped one meanwhile.
  A copy older than this deletes the kept place of a stopped command that it stood behind.
- A simulator that does not boot, as when the Mac is so loaded that launchd does not answer in time, is booted again while the run keeps its turn, `boot_tries` times in all with `<prefix>_SIM_BOOT_PAUSE` seconds between (both in `task_simulator.sh`).
  Then the run ends with simctl's status and has started nothing; a program that did start is never repeated.
- One run at a time uses a simulator: a second run of the same task and device waits until the first ends.
  Give a run that must go beside it `--second`, and start it beside the first, not inside it.
- A `run` or `up` inside the Mac's line, put there by hand or started by a run that holds it, is refused with exit 75 when it would have to wait for its simulator, as that line's processors and memory would stay taken meanwhile.
  Give `run` its sizes instead, and it waits for the simulator first.
- A run that needs a place shuts down the simulator that has waited longest, also when it is another app's, and one that waited too long or whose task is closed goes the same way.
  It never shuts down one that a build or test is using or that `up` booted for an open task, and never deletes another app's.
- While a run with sizes waits in the Mac's line for processors or memory, it shuts down every simulator that only waits, another app's and its own too.
- An app's own task simulator that no run or `up` has used for `unused_limit` seconds (`ios/Tools/unused_simulators.sh`) is deleted at the next run or `up` of any of that app's tasks, though its task is open.
  Its next run makes a new one from the base.
- An app whose copy is older than the shared limit counts only its own simulators, so copy the scripts again in every app when `task_simulator.sh` changes.
- `python3 ios/Tools/test_project_settings.py`, in this repository, tests that the settings file alone moves the scripts to another app.
