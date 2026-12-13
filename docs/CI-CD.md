# CI and release workflow, as it runs today

This page draws the path a change takes from a task branch to a TestFlight build, and the server path that runs beside it.
It describes what happens now, read from the repository's scripts, hooks, workflows and release notes, not an ideal.

Every statement is marked:

- **Fact**: the file or command named next to it says so.
  Paths are repository-relative.
- **Inference**: the pieces fit together this way, but the code that does the step is outside this repository or was not checked here.
  Those steps are listed in [Not checked here](#not-checked-here).

## Summary

- **No hosted checks.** `.no-mistakes.yaml` sets `no_ci: true`, and GitHub runs no checks on pull requests here.
  The checks run on the owner's Mac, inside the no-mistakes gate, before the branch is pushed to GitHub.
  (Fact: `.no-mistakes.yaml`; `docs/TECH-SPEC.md` section 17.)
- **One GitHub workflow.** `.github/workflows/close-batched-issues.yml` closes the issues named by a change that merged through a batch pull request.
  It runs on comments, not on pushes.
  (Fact: the workflow file.)
- **Releases come from a Mac.** `ios/Tools/release.py` builds a clean clone of a passed commit and uploads it from the owner's Mac; no release commit is made.
  There is no release CI.
  (Fact: `docs/RELEASE.md`, "What ships, and where".)
- **A passed nightly run gates the upload.**
  The full UI run on `main` writes a `result` file, and `release.py upload` refuses to build a commit that has no passed result of its own, unless the owner types an override.
  (Fact: `docs/RELEASING.md`, "Build only from a passed nightly run".)
- **The server has its own gate and deploy scripts.**
  They live in the backend repository and are described in section 6 below.
  (Fact: the backend's `.no-mistakes.yaml` and `scripts/`, read in the backend clone; the backend has no `.github` folder.)

## 1. From a task branch through the gate

```mermaid
flowchart TD
    task["Task branch inf/... or fm/...<br/>one change"] --> quick["Quick check<br/>baseline lint ."]
    quick --> push["no-mistakes axi run --skip<br/>pr,document,ci,test,intent,review,push"]
    push --> hook{"pre-receive: does the push<br/>skip pr or name an issue?"}
    hook -- "no" --> refused["Refused: open the issue first"]
    hook -- "yes" --> steps["Gate checks on the owner's Mac, no AI step<br/>rebase, guard-tests, unit-tests, lint"]
    steps --> prepush{"pre-push: did the gate's newest run<br/>pass at this exact commit?"}
    prepush -- "no" --> fix["Refused: fix and run the gate again"]
    prepush -- "yes" --> branch["git push origin branch<br/>its sender opens the pull request"]
    branch --> closes["Pull request text carries<br/>Closes #N"]
    closes --> ghnochecks["GitHub runs no checks<br/>no_ci: true"]
    ghnochecks --> merge["Merged into main by the batch,<br/>squashed into one commit (section 3)"]
```

**Facts**

- The gate is `no-mistakes`, a remote in each clone. `.githooks/pre-push` refuses a push to any other remote except two kinds of push to `origin`: a branch other than `main` and `release/*` at the exact commit the gate's newest run for that branch checked, when the run passed with its lint and every `gate.*` step run, and a new `refs/tags/v*` tag.
  (Fact: `.githooks/pre-push`.)
- Every task copy on a Mac shares one git config, so one gate. no-mistakes finds a copy by its folder, so a copy it never registered answers `repo not initialized`; `python3 ios/Tools/gate_claim.py` points the gate's database row at the current copy (the move `no-mistakes init` makes only when the registered folder is gone) and refuses while a run of the gate is unfinished. `no-mistakes init` in a task copy makes a second gate and rewrites the shared remote.
  (Fact: `ios/Tools/gate_claim.py`, checked on a scratch `NM_HOME` with no-mistakes 1.111.0.)
- A crew push skips the gate's AI steps and its own push: `no-mistakes axi run --intent-file <file> --skip pr,document,ci,test,intent,review,push`, then `git push origin <branch>`.
  (Fact: `AGENTS.md`, "The no-mistakes gate".)
  The steps that still run are rebase, lint and the gates.
- The gate runs no AI review: its `gates` block has two entries after the `test` step, which a skip list never skips. `guard-tests` runs the guard tests (`scripts/test-gate-guard.py`, `scripts/test-gate-simulator-guard.py`, `scripts/test-gate-evidence.py`), `ios/Tools/test_task_simulator.py`, `ios/Tools/test_hot_reload.py`, `test_old_names.py`, `test_dutch_words.py`, `test_release.py`, `test_release_changelog.py` and `test_release_login.py`. The same 11 guard commands are also the `extra_tests` list in `.baseline/profile.json`, which `baseline gate` runs beside the picker once it reads that key; the `guard-tests` entry stays until the gate stops reading `.no-mistakes.yaml`. `unit-tests` runs `baseline tests`, which picks the unit test classes the change reaches and runs them with `ios/Tools/gate_unit_tests.sh` on a gate simulator, every class when the change touches shared set-up.
  (Fact: `.no-mistakes.yaml`, `.baseline/profile.json`.)
- The `lint` command is `baseline lint .`: swift-format against the findings listed in `.baseline-lint-known` (only new ones fail), shellcheck, the secret scan (`ios/Tools/secret_scan.py` and the baseline's own scan), the presentation check (`ios/Tools/check_presentations.py`, which fails a sheet or full-screen cover opened without `plSheet` or `plFullScreenCover`) and a file-size limit of 1000 lines (files over it are listed in `.baseline-long-files` and may not grow).
  (Fact: `.no-mistakes.yaml`, `.baseline/profile.json`.)
- The gate reads its commands and gates from `main`, so a change to `.no-mistakes.yaml` or the picker takes effect once it merges.
  (Inference: the baseline skill and no-mistakes' trusted configuration; not read in no-mistakes' code here.)
- The gate keeps test pictures off the pull request (`test.evidence` in `.no-mistakes.yaml`).
- The gate's agents may not commit or push: the git hooks in `.githooks/`, which `scripts/install-gate-guard.sh` copies into the gate's hooks folder, refuse both when `NO_MISTAKES_GATE` is set.
  (Fact: `scripts/install-gate-guard.sh`, `.githooks/pre-commit`, `.githooks/pre-push`.)
- The gate's agents may not stop processes they did not start.
  The test step's instructions say so, and the Claude Code hook `.claude/hooks/gate-agent-guard.py` refuses `killall`, `pkill` and `kill` of another process, as well as commits and pushes.
  (Fact: `.no-mistakes.yaml` `test.instructions`, `.claude/hooks/gate-agent-guard.py`, `.claude/settings.json`.)
- The gate checks the branch and pushes nothing; its sender pushes it, opens the pull request and writes its description.
  (Fact: `docs/SERVICES.md`, "no-mistakes gate and review", and `AGENTS.md`, "The no-mistakes gate".)

## 2. The linked-issue rule

```mermaid
flowchart LR
    issue["Open a GitHub issue<br/>that describes the problem"] --> flag["axi run, pr on the skip list,<br/>and Closes #N in the PR text"]
    flag --> guard{".githooks/pre-receive<br/>copied to the gate by<br/>install-gate-guard.sh"}
    guard -- "neither" --> no["Refused: names no issue"]
    guard -- "skip pr or closes" --> gate["Gate checks the branch;<br/>its sender pushes it"]
    gate --> pr["Sender opens the pull request;<br/>its Closes #N closes the issue on merge"]
```

**Facts**

- A push that updates a branch, skips no `pr` step (`no-mistakes.skip` list) and names no `no-mistakes.closes=<n>` option is refused before the gate takes it (`.githooks/pre-receive`).
  A push that only deletes a branch, or pushes a tag, is not checked.
- With `pr` on the skip list the gate writes no description; the sender puts a plain `Closes #<n>` in the pull request's text.
  When the gate does open a pull request it writes each issue in the Issues section, and puts any other issue reference in code formatting, where GitHub links nothing (`.githooks/pre-receive`, its comment).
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

## 4. Nightly full run on main

```mermaid
flowchart TD
    timer["launchd job once a night at 1:00 AM, --scheduled<br/>(or the script started by hand)<br/>on each nightly Mac, Interactive class"] --> check{"Newest origin/main already has a result on this Mac,<br/>or a run holds the lock?"}
    check -- "yes" --> idle["Stop: nothing to do"]
    check -- "no" --> ff["Fast-forward a clean clone of main"]
    ff --> claimed{"Claimed or finished on GitHub?<br/>(commit status nightly/full-run)"}
    claimed -- "yes" --> standdown["Stand down: another Mac has it"]
    claimed -- "no, and this Mac is busy" --> busy["Look again in 5 minutes;<br/>after 2 hours claim it anyway"]
    busy --> claimed
    claimed -- "no, and this Mac is free" --> claim["Claim it: a pending status<br/>Running on this Mac"]
    claim --> stages["Stages: live sync tests, two-person journey,<br/>speed stage, unsigned release archive,<br/>Thread Sanitizer stages, every UI suite on an iPhone and an iPad"]
    stages --> result["result file: passed or failed, with the commit<br/>summary.md in the run folder"]
    result --> notify["macOS notification, a comment on issue 690<br/>with the failing test ids and the commit range,<br/>and a commit status on the tested commit"]
    result --> upload["release.py upload --commit reads the result<br/>for the commit it builds"]
```

**Facts**

- `ios/Tools/nightly_install.sh` installs a launchd agent that runs `nightly_ui_tests.sh` once a night at 1:00 AM, the Mac's local time (`StartCalendarInterval`), as an Interactive process; before PLS-994 it ran every 900 seconds and so tested each new main commit. A night with no new commit runs nothing. `install` and `uninstall` refuse while the job is running, because unloading it stops the run it started (on 6 December 2026 an `install` mid-run stopped the server's Thread Sanitizer stage, and launchd's default 5 s exit timeout killed the run before it put its commit status); the job's `ExitTimeOut` of 120 s lets a run launchd stops for another reason post its result and clean up. (Fact: `nightly_install.sh`, `test_nightly_install.py`.) A run on request is the same script started by hand on the nightly Mac (`sh ios/Tools/nightly_ui_tests.sh`); it tests the newest main and skips a commit that already has a result unless given `--again`. `release.py upload` still defaults to the newest passed commit. (Fact: the script, `nightly_ui_tests.sh`.)
- The script stops when the newest `origin/main` already has a result, or when a run holds the lock. A full run tests the newest `origin/main` once, and merges made during a run wait for the next one (the script's header).
- More than one Mac may have the job (PLS-993); `install` writes it with `--scheduled`.
  Before a full run of `origin/main` that posts its result, the script claims the commit on GitHub with a pending commit status `nightly/full-run`, "Running on <Mac>, claim <id>", and stands down when a run on another Mac has claimed or finished the commit there; two claims in the same seconds agree on the oldest.
  At a `--scheduled` start a busy Mac (a simulator booted, a build tool running, under half the CPU idle, or memory short) claims nothing and looks again every 5 minutes, so a free Mac takes the night; after 2 hours with no claim it claims the commit busy or not.
  A claim lasts the run's total limit and half an hour; a run that ends without a result releases it with an `error` status.
  A scheduled start that cannot reach GitHub does not start; a run started by hand never waits and runs unclaimed when GitHub cannot be reached.
  `last-start` in the nightly folder holds what the newest start decided.
  (Fact: `nightly_pick.py`, `nightly_ui_tests.sh`, `nightly_install.sh`, `test_nightly_pick.py`.)
- The stages are listed in `docs/TECH-SPEC.md` section 16 ("Nightly full run" and the other rows): the live sync tests, the two-person journey, the speed stage, the unsigned release archive (`ios/Tools/check_archive.py build`: the upload's id writers, then checks that the three ids are not empty, the live server address, the privacy manifest, the three extensions, and that `Payments.releaseEnabled` and `LibraryHome.releaseEnabled` are false; PLS-813, part 3), both Thread Sanitizer stages, and every UI suite on an iPhone 18 Pro and an iPad Pro 11-inch, one simulator each by default (`PL_NIGHTLY_UI_WORKERS`).
- The run writes `result` (`passed <commit>` or `failed <commit>`) and `summary.md` in its folder under `~/Library/Application Support/PraiseLineup/nightly/runs`.
  It posts the summary to GitHub issue #690 (`PL_NIGHTLY_ISSUE`, default 690) and shows a macOS notification.
  (Fact: `nightly_ui_tests.sh`, `docs/RELEASING.md`.)
- The job posts with `gh-axi`, never plain `gh`; gh-axi runs `gh` underneath, so both must be on the job's PATH.
  Its PATH is the one `nightly_install.sh install` writes: the usual folders, then the folders where the shell that ran `install` found `infinitary-axi`, `infisical`, `gh-axi` and `gh`. `install` warns when that shell finds no `infisical`, because the release archive stage's id writers run it (PLS-868).
  That stage signs in to Infisical with the nightly's own login, a read-only machine identity kept in `infisical-identity` in the nightly folder, traded for a token each run; without the file it uses the Mac's own `infisical login` (`docs/SECRETS.md`).
  (Fact: `check_archive.py`.)
  A comment that fails writes its reason (gh-axi's `error:` and `code:` lines, which it prints on stdout) to the run log and to `not-posted` in the run folder, shows a notification, and `nightly_install.sh status` prints it.
  (Fact: `nightly_install.sh`, `nightly_ui_tests.sh`.)
- A run older than 14 days keeps only `result` and `summary.md`.
  (Fact: `nightly_ui_tests.sh`.)
- A fix starts within the hour of a failed run (PLS-813, part 1).
  The run writes `failures.tsv` in its folder: one line for each failing test (stage, the test id `Suite/testName()`, the message) and one line with `-` for the id for each failed stage that named no test.
  The comment on issue #690 lists those ids and, when the last passed run on that Mac is an ancestor, the commits since it (up to 20 subjects).
  A full run of `origin/main` or a `--ref` also puts the commit status `nightly/full-run` (`success` or `failure`) on the tested commit with `gh-axi api`, so the result is on GitHub beside the commit.
  A status that fails to post says why in the run log, in `not-posted` and in a notification.
  (Fact: `nightly_ui_tests.sh`, `nightly_summary.py`, `test_nightly_failures.py`.)
- A failed full run also puts a note in Infinitary's inbox with `infinitary-axi note` (source `praiselineup-nightly`, request id `nightly-failed-<commit>`, so a repeated run notes once): the commit and the failing ids.
  The inbox takes a source and a request id only as one word of letters, digits and `. _ : @ / + -`, at most 128 characters; until issue #1090 the source was `praiselineup nightly`, which it refused, so no failed night reached it.
  The inbox's rule in Infinitary listens to every note, with no filter, so the source only labels the note the first mate reads.
  The app hears of no new comment on a GitHub issue, but it wakes the first mate on an inbox note, and the first mate's standing direction starts one fix task for each failing test no open task owns. `nightly_install.sh install` puts the folder that holds `infinitary-axi` on the job's PATH, so run it where the command works.
  A Mac without the command, or with the inbox switched off, logs that no note was sent and, when the command fails, says why in `not-posted` and a notification.
  (Fact: `nightly_ui_tests.sh`, `nightly_install.sh`, `test_nightly_post.py`, which checks the note against the inbox's rule.
  Inference: that the note reaches the first mate on rojs-air was not checked there.)
- The nightly was moved to the Mac named rojs-air in the work tracked as PLS-684 (issue #716).
  The name comes from the owner's words recorded in `ios/Tools/test_nightly_stop.py`.
  Since PLS-993 the owner's other Mac may share the nights with it.
  Each Mac keeps the results of the runs it made, so `release.py` reads the other Macs' results from `PL_NIGHTLY_REMOTES` or the `remotes` file in the nightly folder (`docs/RELEASING.md`), and the commit range in a comment counts only the Mac's own passed runs.

**Inference**

- That the nightly runs on rojs-air today, and that rojs-air's `remotes` file is set, were not checked on that Mac.
- Which Macs have the job installed with `--scheduled` was not checked: a Mac whose job was installed before PLS-993 starts without it and claims the night at once, busy or not, until `nightly_install.sh install` runs there again.

## 5. Release the passed commit and TestFlight upload

```mermaid
flowchart TD
    notes["What's New text merged with the work<br/>docs/release-notes en.txt and nl.txt"] --> pick["Pick a commit the nightly run passed<br/>on origin/main or origin/release/X.Y"]
    pick --> passed{"Passed nightly run for exactly<br/>this commit?"}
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

- The steps, in order, are `bump` (a version-only change through the gate; every upload needs a version above the last uploaded one, which `release.py status` proposes), the notes files merged with the work, `upload` on a passed commit (default: the newest on `origin/main`), then `changelog` after the upload.
  There is no release commit.
  (Fact: `docs/RELEASING.md`, "Each release".)
- `upload` refuses unless the newest `origin/main` (or release branch) holds the notes, the version is above the newest version a tag the commit holds names and above every tag of its `X.Y` line that the commit does not hold, such as an older commit or a fix on `release/X.Y` beside a TestFlight upload of `main` (a build testers have received closes its version) and is not below the version `status` proposes, and no tag holds the build number, and takes the version from the commit's project file.
  It makes a clean clone of the commit, stamps the version and the next build number into it, writes the Google and Spotify client ids and the TelemetryDeck app id from Infisical into the clone and stops if it cannot, asks `Type yes`, archives the clone, refuses an archive whose app has an empty `PLGoogleClientID`, `PLSpotifyClientID` or `PLTelemetryDeckAppID`, uploads, and only after `Upload succeeded` tags the passed commit and pushes just those tags.
  (Fact: `docs/RELEASE.md` step 5, `docs/RELEASING.md`.)
- `upload` builds only a commit that a passed nightly run tested itself.
  A commit on top of a passed one is not covered, release files only or not; a failed run and a missing run refuse.
  (Fact: `docs/RELEASING.md`.)
- The override is typed at a second prompt, before `Type yes` (a login run names it in `--confirm` instead), and the tag's message records it.
  (Fact: `docs/RELEASING.md`.)
- `release.py upload` builds only a commit on `origin/main` or `origin/release/X.Y`, and refuses an `X.Y.Z` build of a `main` commit that is not on it while `origin/release/X.Y` exists. `release.py status` names a fix branch that a newer version has replaced.
  (Fact: `docs/RELEASING.md`.)
- The internal group gets builds by automatic distribution.
  An external group needs a build added and an App Review, and the first build of a version gets a full review.
  A TestFlight build stops opening after 90 days.
  (Fact: `docs/RELEASE.md`, "TestFlight".)
- The App Store step is separate and comes after TestFlight use.
  (Fact: `docs/RELEASE.md`, "App Store submission".)

**Inference**

- The change-log draft is the only commit a release now makes, and it goes through the gate like any change (`docs/RELEASING.md`, "Each release", step 4), so the gate's pre-receive issue rule applies to it.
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

- The backend's `.no-mistakes.yaml` runs `scripts/check-and-deploy.sh --check-only` as its test command, and `scripts/secret_scan.py` as its lint.
  Its `pr-agent-review` gate is the same kind of review gate.
  The backend has no `.github` folder, so GitHub runs no workflow there.
  (Fact: backend `.no-mistakes.yaml`, backend tree.)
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
| `inf/...`, `fm/...` | Task runner or owner | One change, pushed through the gate, deleted on merge | `docs/RELEASING.md` |
| `release/X.Y` | `release.py fix-branch X.Y` through GitHub's API, at the newest App Store tag `vX.Y.Z` of the line (its newest TestFlight upload when the line never reached the App Store), after the captain's yes on a card | A fix to a released build that cannot wait | `docs/RELEASING.md` |
| `vX.Y.Z-bN` | `release.py upload`, after `Upload succeeded` | One TestFlight upload | `docs/RELEASING.md` |
| `vX.Y.Z` | `release.py upload --release` on a version's first upload, or by hand (`git tag -a`, `git push`) on the build chosen later | The build that goes to the App Store | `docs/RELEASING.md` |
| `live-YYYY-MM-DD-N` (backend) | `scripts/deploy-prod.sh` | A live server revision | backend `scripts/deploy-prod.sh` |

`git ls-remote --tags origin 'v*'` lists the app's release tags on GitHub, and `git fetch --tags` brings them into a clone.

## What GitHub runs

- **Pull requests:** nothing, because `no_ci: true`.
  (Fact: `.no-mistakes.yaml`.)
- **Issues:** `close-batched-issues.yml`, on comments only.
  (Fact: the workflow.)
- **Branches and tags:** the pre-push hook lets a branch reach `origin` only at a commit the gate passed, and otherwise only new release tags.
  (Fact: `.githooks/pre-push`.)

## Not checked here

These are outside this repository, or were not read in full.
They are inference or unverified:

- **`baseline`.**
  The `baseline` program that runs the lint and picks the unit tests comes from the owner's dotfiles, not this repository.
- **The batch and queue.**
  The task runner that forms batches, orders approved changes and decides when a batch is ready is not in this repository.
  Only the workflow's header describes its effect on GitHub.
- **The gate's own steps and their order beyond the attestation.**
  Taken from one pull request's attestation, not from the gate's configuration.
- **Whether rojs-air runs the nightly today**, whether its `remotes` file is set, and which Macs have the job installed with `--scheduled`.
  Not checked on those Macs.
- **Apple's processing times and review times.**
  Apple does not promise them (`docs/RELEASE.md`).

## Keeping this page current

A change to a gate step, a workflow, a release script, a nightly stage or a deploy script updates this page in the same change, the same way `README.md` and `docs/RELEASE.md` are kept up to date (`AGENTS.md`, "Keep the technical documentation current").
