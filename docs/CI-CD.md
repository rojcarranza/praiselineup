# CI and release workflow, as it runs today

This page draws the path a change takes from a task branch to a TestFlight build, and the server path that runs beside it.
It describes what happens now, read from the repository's scripts, hooks, workflows and release notes, not an ideal.

Every statement is marked:

- **Fact**: the file or command named next to it says so.
  Paths are repository-relative.
- **Inference**: the pieces fit together this way, but the code that does the step is outside this repository or was not checked here.
  Those steps are listed in [Not checked here](#not-checked-here).

## Summary

- **No hosted checks.**
  GitHub runs no checks on pull requests here.
  Infinitary's own review and checks come first, `.githooks/pre-push` keeps `main` and `release/*` from being pushed to, and once the project holds the stage and proof checks it runs them on the newest commit of each pushed branch.
  (Fact: `.github/workflows` holds one workflow, which runs no check.)
- **One GitHub workflow.** `.github/workflows/close-batched-issues.yml` closes the issues named by a change that merged through a batch pull request.
  It runs on comments, not on pushes.
  (Fact: the workflow file.)
- **Releases come from a Mac.** `ios/Tools/release.py` builds a clean clone of a passed commit and uploads it from the owner's Mac; no release commit is made.
  There is no release CI.
  (Fact: `docs/RELEASE.md`, "What ships, and where".)
- **A passed full run gates the upload.**
  The full run on `main`, started by hand before an upload, writes a `result` file, and `release.py upload` refuses to build a commit that has no passed result of its own, unless the owner types an override.
  (Fact: `docs/RELEASING.md`, "Build only from a passed full run".)
- **The server has its own gate and deploy scripts.**
  They live in the backend repository and are described in section 6 below.
  (Fact: the backend's `scripts/`, read in the backend clone; the backend has no `.github` folder.)

## 1. From a task branch to a pull request

```mermaid
flowchart TD
    task["Task branch inf/... or fm/...<br/>one change"] --> checks["The checks the change reaches,<br/>run by hand"]
    checks --> prepush{"pre-push: a branch other than main and release/*?"}
    prepush -- "no" --> fix["Refused"]
    prepush -- "yes" --> proofs{"stage and proof checks pass,<br/>once the project has them?"}
    proofs -- "no" --> fix
    proofs -- "yes" --> branch["git push origin branch<br/>its sender opens the pull request"]
    branch --> closes["Pull request text carries<br/>Closes #N"]
    closes --> ghnochecks["GitHub runs no checks"]
    ghnochecks --> merge["Merged into main by the batch,<br/>squashed into one commit (section 3)"]
```

**Facts**

- `.githooks/pre-push` refuses a push to any remote other than `origin`, and takes two kinds of push to `origin`: a branch other than `main` and `release/*`, and a new `refs/tags/v*` tag.
  (Fact: `.githooks/pre-push`.)
- Once `main` or the pushed commit holds the stage check, scripts/plan-first.sh, the hook checks out the newest commit of each pushed branch, unless `main` already holds it, and runs the stage check (guard against origin/main) and the proof check on it, with `main`'s copies of both, and refuses the whole push when either does not pass.
  The proof check reads the rules and pieces from the pushed commit (`NEW_PROJECT_PLAN`), so a committed `.gitattributes` cannot have the checkout hide a finished piece.
  The proof check builds the Lean proofs, runs the TLA+ specs of the finished rules and builds, for their cases, the app's store for the Mac (`proofs/cases/app/`), so a push takes a minute or more, and the first one on a computer also downloads Lean and the TLA+ tools.
  A Lean proof or spec that passed in this clone is reused while nothing it depends on has changed; the replays and cases always run, and `sh scripts/proofs.sh --fresh` runs everything ([ARCHITECTURE.md](ARCHITECTURE.md#rules-to-prove)).
  The app's Mac build is kept between pushes, in up to three folders so that pushes at the same time each have their own ([ARCHITECTURE.md](ARCHITECTURE.md#rules-to-prove)); the first push on a computer, the first one beside another, or one after a tool update builds it from nothing.
  It also plays random orders of two people's changes on that store (`proofs/cases/app/random-orders.sh`), the same ones on each push.
  It refuses a push that changes their pretend server or `ios/Tools/backend-commit` until `sh ios/Tools/with_local_server.sh sh proofs/cases/app/same-answers.sh` has compared the two servers again and written `proofs/cases/app/compared.txt`.
  It refuses a push when a file that build links, such as a new one in the app's `Store` or `Sync` folder, uses a type from a screen: add a stand-in for the type to `proofs/cases/app/Sources/PraiseLineup/StandIns.swift` ([ARCHITECTURE.md](ARCHITECTURE.md#rules-to-prove)).
  The earlier commits of a branch are not checked: a squash merge keeps the newest one's files alone.
  A fix branch cut from `release/X.Y` is judged against that release branch in place of `main`.
  It judges against the `origin/main` the clone has, and a clone with the hook turned off runs nothing.
  (Fact: `.githooks/pre-push`.)
- Git opens its connection to GitHub before the hook runs and sends nothing until the hook ends, and GitHub closes a connection that stays silent for some minutes.
  On a busy Mac the checks can take longer than that: they pass, but the push ends with exit 141 and "Connection to github.com closed by remote host", and the branch is not sent.
  `sh scripts/set-up-clone.sh`, run once in each clone, turns the hook on and has ssh keep the waiting connection alive, so nobody sets anything for a push.
  A clone whose hook was turned on by hand needs the script run once too.
  The setting is git's `core.sshCommand`, so it covers an `origin` reached over ssh, and a `GIT_SSH_COMMAND` in the shell takes its place.
  (Fact: `scripts/set-up-clone.sh`, which holds the measured times.)
- Nothing runs the checks below before a push or a merge: the sender runs the ones the change reaches, from the repository root, then `git push origin <branch>`.
  (Fact: `AGENTS.md`, "Pushing".)

### Checks run by hand

Lint:

- `xcrun swift-format lint --strict --parallel --recursive ios`
- `git ls-files -z -- '*.sh' | xargs -0 shellcheck --format=gcc`
- `npx --yes @biomejs/biome@2.6.8 lint --error-on-warnings --diagnostic-level=warn --max-diagnostics=500 ios/PraiseLineupShare/SharePage.js docs/prototype/screens.js docs/prototype/flows.js`
- `python3 ios/Tools/secret_scan.py`
- `python3 ios/Tools/check_presentations.py`
- `python3 ios/Tools/check_test_actors.py`
- `python3 ios/Tools/check_test_fanout.py`
- `python3 ios/Tools/check_folder_order.py`
- `python3 ios/Tools/check_doc_facts.py`
- `python3 ios/Tools/doc_blocks.py`
- `python3 ios/Tools/check_ui_waits.py`
- `python3 ios/Tools/check_ui_times.py`
- `python3 ios/Tools/check_lazy_lists.py`
- `python3 ios/Tools/check_settings_reads.py`
- `python3 ios/Tools/check_no_simulator.py`
- `python3 ios/Tools/check_specs.py`, which runs the specs of `docs/state-machines` and `proofs/tla`, when the change touches code a TLA+ spec covers ([state-machines/specs.md](state-machines/specs.md))

The `shellcheck` command also reports findings that were in the tree before this list; compare with `main`.
The `biome` command lints the hand-written JavaScript and fails on any error or warning; it hides Biome's style suggestions, which the frozen prototype has many of.
The design tool's export in `design-system/delivered` is generated and not linted.
The test actors, folder order, doc facts and settings reads checks pass the findings in `ios/Tools/known_findings.tsv`.

Tests of the scripts:

- `python3 scripts/test_pre_push_hook.py`
- `python3 scripts/test_proof_cases_sandbox.py`, on a Mac and outside any sandbox
- `python3 scripts/test_proof_reuse.py`
- `python3 ios/Tools/test_task_simulator.py`
- `python3 ios/Tools/test_store_look.py`
- `python3 ios/Tools/test_compare_screenshots.py`
- `python3 ios/Tools/test_booted_simulators.py`
- `python3 ios/Tools/test_one_place_per_task.py`
- `python3 ios/Tools/test_unused_simulators.py`
- `python3 ios/Tools/test_slim_simulators.py`
- `python3 ios/Tools/test_simulator_stand_ins.py`
- `python3 ios/Tools/test_run_without_udid.py`
- `python3 ios/Tools/test_project_settings.py`
- `python3 ios/Tools/test_run_cost.py`
- `python3 ios/Tools/test_old_names.py`
- `python3 ios/Tools/test_check_archive.py`
- `python3 ios/Tools/test_dutch_words.py`
- `python3 ios/Tools/test_known_findings.py`
- `python3 ios/Tools/test_check_test_actors.py`
- `python3 ios/Tools/test_check_test_fanout.py`
- `python3 ios/Tools/test_check_folder_order.py`
- `python3 ios/Tools/test_check_ui_waits.py`
- `python3 ios/Tools/test_check_ui_times.py`
- `python3 ios/Tools/test_ui_minutes.py`
- `python3 ios/Tools/test_nightly_ui_minutes.py`
- `python3 ios/Tools/test_slow_proxy.py`
- `python3 ios/Tools/test_check_lazy_lists.py`
- `python3 ios/Tools/test_check_settings_reads.py`
- `python3 ios/Tools/test_check_specs.py`
- `python3 proofs/cases/app/test_build.py`, the kept proof builds
- `python3 proofs/cases/app/test_random_orders.py`, how the random orders are shared out and refused
- `python3 proofs/cases/app/test_same_answers.py`, how the pretend server is compared with the real one
- `python3 ios/Tools/test_release.py`
- `python3 ios/Tools/test_release_changelog.py`
- `python3 ios/Tools/test_release_login.py`
- `python3 ios/Tools/test_hot_reload.py`
- `python3 ios/Tools/test_no_simulator_tests.py`, on a Mac
- `python3 ios/Tools/test_gate_unit_tests.py`
- `python3 ios/Tools/test_sanitizer_crash.py`
- `python3 ios/Tools/test_nightly_uncounted_crash.py`
- `python3 ios/Tools/test_nightly_chart_fit.py`
- `python3 ios/Tools/test_nightly_pictures_ios.py`
- `python3 ios/Tools/test_nightly_rerun.py`
- `python3 ios/Tools/test_nightly_rerun_run.py`
- `python3 ios/Tools/test_nightly_speed_journeys.py`
- `python3 ios/Tools/test_build_in_checkout.py`
- `python3 ios/Tools/test_mac_smoke.py`
- `python3 ios/Tools/test_check_doc_facts.py`
- `python3 ios/Tools/test_doc_blocks.py`

- `python3 ios/Tools/test_slow_tests.py`

The app and package tests: the unit test command in `AGENTS.md`, "Build and test", and `python3 ios/Tools/package_tests.py --changed` for the local packages the branch touches.
That command skips the slowest unit tests unless the branch changes the code they cover: `ios/Tools/slow_tests.py` holds each group's paths and names the groups to run, and `ios/Tools/tsan_unit_tests.sh`, the full run's unit run, takes all of them.

- A task's sender pushes the branch, opens the pull request and writes its description.
  (Fact: `AGENTS.md`, "Pushing".)

## 2. The linked-issue rule

```mermaid
flowchart LR
    issue["Open a GitHub issue<br/>that describes the problem"] --> push["git push origin branch"]
    push --> pr["Sender opens the pull request with Closes #N in its text;<br/>it closes the issue on merge"]
```

**Facts**

- No hook asks for an issue any more: no hook checks the pull request for a closing line.
  The sender puts a plain `Closes #<n>` in the pull request's text.
- Recent pull requests show this: the body of the licensed-catalog pull request ends with `Closes #749` in its Issues section.
  (Fact: pull request body, read through the GitHub API.)

## 3. Batched pull requests and the merge to main

```mermaid
sequenceDiagram
    actor Owner as Owner
    participant Q as Task runner (outside this repository)
    participant GH as GitHub
    participant WF as close-batched-issues.yml
    Owner->>Q: merge click on an approved change
    Q->>GH: one batch pull request for the approved changes
    GH->>GH: batch merges into main, squashed
    Q->>GH: each change's own pull request closed unmerged,<br/>comment "This change merged as part of #N"
    GH->>WF: issue_comment created
    WF->>GH: close the open issues the change's pull request named
```

**Facts**

- `close-batched-issues.yml` runs only on a new comment on a pull request.
  It acts only when the comment's author is the repository owner and the comment starts with `This change merged as part of #`.
  It then checks that the batch pull request merged into the default branch, reads the change's `closingIssuesReferences`, and closes each open issue.
  The job installs `gh-axi` from npm, at the version and dependency versions the workflow pins, and makes every GitHub call through it (the workflow's own comments and steps; `python3 ios/Tools/test_close_batched_workflow.py` runs the script with a stand-in).
- The workflow's header says the app that ships the project merges several approved changes through one batch pull request, closes each change's own pull request without merging it, and posts that note.
  (Fact: the workflow header.)
- The batch pull request does not carry the `Closes #<n>` lines of the pull requests it merges, so the workflow closes those issues.
  (Fact: the workflow header.)
- Pull requests are squashed into one commit on `main`.
  (Fact: `docs/RELEASING.md`, "Branches".)
- Task branches are deleted when their pull request merges, because GitHub's "Automatically delete head branches" is on.
  (Fact: `docs/RELEASING.md`.)

**Inference**

- The batch is formed and merged by the task runner, which is not in this repository.
  The "one commit for each change" shape comes from the delivery rules the fleet works under, not from code here.
- The batch's checks are not GitHub checks, because none run here.
  What decides a batch is passing is outside this repository (see [Not checked here](#not-checked-here)).

## 4. Full run on main, before an upload

```mermaid
flowchart TD
    start["Started by hand before a TestFlight upload,<br/>on the Mac the release is cut from"] --> check{"Newest origin/main already has a result on this Mac,<br/>or a run holds the lock?"}
    check -- "yes" --> idle["Stop: nothing to do"]
    check -- "no" --> ff["Fast-forward a clean clone of main"]
    ff --> ios{"A simulator runtime of the<br/>approved pictures' iOS version?"}
    ios -- "no" --> refuse["Stop: name the version and<br/>how to install it, write no result"]
    ios -- "yes" --> stages["Stages: live sync tests, two-person journey,<br/>speed stage, unsigned release archive,<br/>Mac smoke check, random orders, pretend server against the real one, Thread Sanitizer stages, the chart fit on every song without the sanitizer,<br/>every UI suite on an iPhone and an iPad"]
    stages --> result["result file: passed or failed, with the commit<br/>summary.md in the run folder"]
    result --> notify["macOS notification, a comment on issue 690<br/>with the failing test ids and the commit range,<br/>and a commit status on the tested commit"]
    result --> upload["release.py upload reads the result<br/>for the commit it builds"]
```

**Facts**

- Nothing schedules the run: it is `nightly_ui_tests.sh` started by hand (`sh ios/Tools/nightly_ui_tests.sh`).
  The script's name, its folder, the commit status and the summary's "Nightly" words date from when it ran every night.
  (Fact: the script's header.)
- It tests the newest `origin/main` once: it stops when that commit already has a result (unless given `--again`), or when a run holds the lock.
  Merges made during a run are not in it.
  (Fact: the script, `test_nightly_stop.py`.)
- Its iPhone UI stage runs on the iOS version `ios/ShotBaselines/ios-version` names, the only one the approved pictures are compared on; a Mac without that simulator runtime is refused before anything is built, with status 4 and no result.
  (Fact: `ios/Tools/pictures_runtime.sh`, `test_nightly_pictures_ios.py`.)
- The stages are listed in `docs/TECH-SPEC.md` section 16 ("Full run" and the other rows): the live sync tests, the two-person journey, the speed stage, the unsigned release archive (`ios/Tools/check_archive.py build`: the upload's id writers, then checks that the three ids are not empty, the live server address, the privacy manifest, that the ChordDiagrams resource bundle holds both chord shape files and their licence and the StarterSongs bundle the starter songs, the three extensions, that `Payments.releaseEnabled` is false, and that neither the binary nor its dSYM holds the name of a test seed or stand-in such as `seedTwoGroups` or `FakeStorefront`; PLS-813, part 3), the Mac smoke check (`ios/Tools/mac_smoke.py`, on a Mac whose nightly folder holds `mac-smoke-signing`), the random orders of a new seed (`proofs/cases/app/random-orders.sh`), their pretend server against the real one (`proofs/cases/app/same-answers.sh`), both Thread Sanitizer stages, the chart fit on every song without the sanitizer (the one test that takes a sample of them under it), and every UI suite on an iPhone 18 Pro and an iPad Pro 11-inch, one simulator each by default (`PL_NIGHTLY_UI_WORKERS`).
- A finished full run that failed only in tests can be rerun on the same app code with test-only fixes from `main` (`--rerun <commit> --fix <commit>`): only the failed and changed tests run, and when all pass the failed commit is passed by both runs.
  What refuses it is in `docs/RELEASING.md`, "Rerun what failed".
  (Fact: `nightly_rerun.py`, `test_nightly_rerun.py`, `test_nightly_rerun_run.py`.)
- The run writes `result` (`passed <commit>` or `failed <commit>`; a passing rerun writes `passed <commit> rerun <full run> <rerun>`) and `summary.md` in its folder under `~/Library/Application Support/PraiseLineup/nightly/runs`.
  It posts the summary to GitHub issue #690 (`PL_NIGHTLY_ISSUE`, default 690) and shows a macOS notification.
  (Fact: `nightly_ui_tests.sh`, `docs/RELEASING.md`.)
- The run posts with `gh-axi`, never plain `gh`; gh-axi runs `gh` underneath, so both must be on the PATH of the shell that starts it, with `infisical`, which the release archive stage's id writers run (PLS-868).
  That stage signs in to Infisical with the nightly's own login, a read-only machine identity kept in `infisical-identity` in the nightly folder, traded for a token each run; without the file it uses the Mac's own `infisical login` (`docs/SECRETS.md`).
  (Fact: `check_archive.py`.)
  A comment that fails writes its reason (gh-axi's `error:` and `code:` lines, which it prints on stdout) to the run log and to `not-posted` in the run folder and shows a notification.
  (Fact: `nightly_ui_tests.sh`.)
- A run older than 14 days keeps only `result` and `summary.md`.
  (Fact: `nightly_ui_tests.sh`.)
- A fix starts within the hour of a failed run (PLS-813, part 1).
  The run writes `failures.tsv` in its folder: one line for each failing test (stage, the test id `Suite/testName()`, the message) and one line with `-` for the id for each failed stage that named no test.
  The comment on issue #690 lists those ids and, when the last passed run on that Mac is an ancestor, the commits since it (up to 20 subjects).
  A full run of `origin/main` or a `--ref` also puts the commit status `nightly/full-run` (`success` or `failure`) on the tested commit with `gh-axi api`, so the result is on GitHub beside the commit.
  A status that fails to post says why in the run log, in `not-posted` and in a notification.
  (Fact: `nightly_ui_tests.sh`, `nightly_summary.py`, `test_nightly_failures.py`.)
- A failed full run also puts a note in Infinitary's inbox with `infinitary-axi note` (source `praiselineup-nightly`, request id `nightly-failed-<commit>`, so a repeated run notes once): the commit and the failing ids.
  The inbox takes a source and a request id only as one word of letters, digits and `. _ : @ / + -`, at most 128 characters; until issue #1090 the source was `praiselineup nightly`, which it refused, so no failed run reached it.
  The inbox's rule in Infinitary listens to every note, with no filter, so the source only labels the note the first mate reads.
  The app hears of no new comment on a GitHub issue, but it wakes the first mate on an inbox note, and the first mate's standing direction starts one fix task for each failing test no open task owns.
  `infinitary-axi` must be on the PATH of the shell that starts the run.
  A Mac without the command, or with the inbox switched off, logs that no note was sent and, when the command fails, says why in `not-posted` and a notification.
  (Fact: `nightly_ui_tests.sh`, `test_nightly_post.py`, which checks the note against the inbox's rule.)
- Each Mac keeps the results of the runs it made, so `release.py` reads another Mac's results from `PL_NIGHTLY_REMOTES` or the `remotes` file in the nightly folder (`docs/RELEASING.md`), and the commit range in a comment counts only the Mac's own passed runs.

## 5. Release the passed commit and TestFlight upload

```mermaid
flowchart TD
    notes["What's New text merged with the work<br/>docs/release-notes en.txt and nl.txt"] --> pick["Pick a commit the full run passed<br/>on origin/main or origin/release/X.Y"]
    pick --> passed{"Passed full run for exactly<br/>this commit?"}
    passed -- "no" --> over{"Owner types override<br/>with a reason?"}
    over -- "no" --> refuse["upload refuses before building"]
    over -- "yes" --> clone
    passed -- "yes" --> clone["Clean clone of the commit<br/>version, build number and ids stamped there only"]
    clone --> yes["Owner types yes at the prompt<br/>(a login run: --confirm names the build exactly)"]
    yes --> archive["Archive the clone into Xcode Archives"]
    archive --> send["Upload with ios/ExportOptions.plist"]
    send --> tag["After Upload succeeded: tag the passed commit vX.Y.Z-bN<br/>push only tags to origin"]
    tag --> cl["release.py changelog drafts the section<br/>from the uploaded build, merged as a docs change"]
    tag --> processing["Apple processing, then the notice<br/>that the build is ready"]
    processing --> internal["Internal TestFlight group<br/>automatic distribution"]
    internal --> external["External group after<br/>TestFlight App Review"]
```

**Facts**

- The steps, in order, are `bump` (a version-only change through a pull request; every upload needs a version above the last uploaded one, which `release.py status` proposes), the notes files merged with the work, `upload` on a passed commit (default: the newest on `origin/main`), then `changelog` after the upload.
  There is no release commit.
  (Fact: `docs/RELEASING.md`, "Each release".)
- `upload` refuses unless the newest `origin/main` (or release branch) holds the notes, the version is above the newest version a tag the commit holds names and above every tag of its `X.Y` line that the commit does not hold, such as an older commit or a fix on `release/X.Y` beside a TestFlight upload of `main` (a build testers have received closes its version) and is not below the version `status` proposes, and no tag holds the build number, and takes the version from the commit's project file.
  It makes a clean clone of the commit, stamps the version and the next build number into it, writes the Google and Spotify client ids and the TelemetryDeck app id from Infisical into the clone and stops if it cannot, asks `Type yes`, archives the clone, refuses an archive whose app has an empty `PLGoogleClientID`, `PLSpotifyClientID` or `PLTelemetryDeckAppID`, uploads, and only after `Upload succeeded` tags the passed commit and pushes just those tags.
  (Fact: `docs/RELEASE.md`, "Before any build goes out", `docs/RELEASING.md`.)
- `upload` builds only a commit that a passed full run tested itself, or a failed one whose rerun passed.
  A commit on top of a passed one is not covered, release files only or not; a failed run with no passing rerun and a missing run refuse.
  (Fact: `docs/RELEASING.md`.)
- The override is typed at a second prompt, before `Type yes` (a login run names it in `--confirm` instead), and the tag's message records it.
  (Fact: `docs/RELEASING.md`.)
- `release.py upload` builds only a commit on `origin/main` or `origin/release/X.Y`, and refuses an `X.Y.Z` build of a `main` commit that is not on it while `origin/release/X.Y` exists.
  `release.py status` names a fix branch that a newer version has replaced.
  (Fact: `docs/RELEASING.md`.)
- The internal group gets builds by automatic distribution.
  An external group needs a build added and an App Review, and the first build of a version gets a full review.
  A TestFlight build stops opening after 90 days.
  (Fact: `docs/RELEASE.md`, "TestFlight".)
- The App Store step is separate and comes after TestFlight use.
  (Fact: `docs/RELEASE.md`, "App Store submission".)

**Inference**

- The change-log draft is the only commit a release now makes, and it goes through a pull request like any change (`docs/RELEASING.md`, "Each release", step 4).
  Whether `rojs-air` can sign and upload was not checked.

## 6. Server deploy that gates a release

```mermaid
flowchart TD
    bpr["Backend change through the same kind of gate<br/>praiselineup-backend"] --> cad["scripts/check-and-deploy.sh --check-only<br/>the gate's test command"]
    cad --> full["scripts/check-and-deploy.sh<br/>tests, compat check, then deploy"]
    full --> tests{"Every test passes?"}
    tests -- "no" --> stop["Nothing built or deployed"]
    tests -- "yes" --> build["Cloud Build image named by the commit"]
    build --> bk["Backup job runs first"]
    bk --> test["Deploy the test server, /health checked"]
    test --> captain["Owner decides to go live"]
    captain --> prod["scripts/deploy-prod.sh<br/>the test server must already serve the same image"]
    prod --> live["Backup, deploy with no traffic,<br/>/health, test sign-in absent, traffic moved,<br/>live address checked"]
    live --> tag["Tag live-YYYY-MM-DD-N and push the tag"]
```

**Facts (backend repository)**

- The backend's checks are `scripts/check-and-deploy.sh --check-only` (tests) and `scripts/secret_scan.py` (lint).
  The backend has no `.github` folder, so GitHub runs no workflow there.
  (Fact: backend tree.)
- `check-and-deploy.sh` runs the gate guard tests, the test runner, the deploy tests, the name check, the compatibility check (`scripts/check-compat.py`, which fails a removed or retyped saved answer field, a removed route or a dropping migration since the newest `live-*` tag), and `tofu.sh check`.
  Only if every test passes does it build, back up, and deploy the test server, then check `/health`.
  (Fact: `scripts/check-and-deploy.sh`.)
- Tests run on a Linux build machine when it answers, and otherwise on the owner's Mac (`scripts/run-tests.sh`).
  (Fact: the script's header.)
- `deploy-prod.sh` refuses unless the test server serves the same commit's image.
  It backs up the live database, deploys the new revision with no traffic, checks `/health` and that the test-only sign-in is absent, moves traffic, checks the live address, and rolls traffic back if that check fails.
  Then it tags the commit `live-YYYY-MM-DD-N` and pushes the tag.
  (Fact: `scripts/deploy-prod.sh`.)
- The deploy changes what people use, so it runs only when the owner has said so.
  (Fact: `scripts/deploy-prod.sh` header.)
- Live tags are on the backend's `origin`; `git ls-remote --tags origin 'live-*'` in the backend lists them.
  (Fact: `git ls-remote --tags` on the backend.)
- The rule is server first: the server ships before the app, and database changes stay additive so the previous server revision still works.
  (Fact: `docs/RELEASE.md`, "Versions, change log and What's New" and "Server release and rollback".)

**Inference**

- Nothing in the app's release command waits for the server deploy.
  The order is a written rule, which the owner follows by hand.

## 7. Branches and tags

| Name | Made by | Used for | Fact source |
|---|---|---|---|
| `main` | GitHub | The only long-lived branch; every change is squashed into it | `docs/RELEASING.md` |
| `inf/...`, `fm/...` | Task runner or owner | One change, pushed with `git push origin`, deleted on merge | `docs/RELEASING.md` |
| `release/X.Y` | `release.py fix-branch X.Y` through GitHub's API, at the newest App Store tag `vX.Y.Z` of the line (its newest TestFlight upload when the line never reached the App Store), after the captain's yes on a card | A fix to a released build that cannot wait | `docs/RELEASING.md` |
| `vX.Y.Z-bN` | `release.py upload`, after `Upload succeeded` | One TestFlight upload | `docs/RELEASING.md` |
| `vX.Y.Z` | `release.py upload --release` on a version's first upload, or by hand (`git tag -a`, `git push`) on the build chosen later | The build that goes to the App Store | `docs/RELEASING.md` |
| `live-YYYY-MM-DD-N` (backend) | `scripts/deploy-prod.sh` | A live server revision | backend `scripts/deploy-prod.sh` |

`git ls-remote --tags origin 'v*'` lists the app's release tags on GitHub, and `git fetch --tags` brings them into a clone.

## What GitHub runs

- **Pull requests:** nothing: the one workflow runs on comments only.
  (Fact: `.github/workflows`.)
- **Issues:** `close-batched-issues.yml`, on comments only.
  (Fact: the workflow.)
- **Branches and tags:** the pre-push hook lets a task branch reach `origin`, after the stage and proof checks once the project has them (section 1), and otherwise only new release tags.
  (Fact: `.githooks/pre-push`.)

## Not checked here

These are outside this repository, or were not read in full.
They are inference or unverified:

- **The batch and queue.**
  The task runner that forms batches, orders approved changes and decides when a batch is ready is not in this repository.
  Only the workflow's header describes its effect on GitHub.
- **Whether a full run has completed on the Mac releases are cut from.**
- **Apple's processing times and review times.**
  Apple does not promise them (`docs/RELEASE.md`).

## Keeping this page current

A change to a check, a workflow, a release script, a full run stage or a deploy script updates this page in the same change, the same way `README.md` and `docs/RELEASE.md` are kept up to date (`AGENTS.md`, "Keep the technical documentation current").
