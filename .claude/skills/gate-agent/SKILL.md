---
name: gate-agent
description: Rules for a no-mistakes gate agent in this repository, one the gate starts (NO_MISTAKES_GATE is set) to test or fix a change in its run worktree. Covers what it may not push, commit, rebase, merge or change in git config; where it writes command output; its simulator, process and background-work limits. Read before the first command or edit of a gate run.
---

# Gate agent

The rules for a no-mistakes gate agent.
The git hooks and `.claude/hooks/gate-agent-guard.py` enforce them.
The maintainer's side of the gate is in AGENTS.md, "Pushing", and the `gate-push` skill.

- A gate agent (`NO_MISTAKES_GATE` is set) never pushes and never writes to GitHub.
  In its run worktree it does not commit, rebase or merge, except to finish a merge or rebase the gate started, and does not change git config or remotes or turn git's hooks off (`git -c core.hooksPath=...`), which only `.claude/hooks/gate-agent-guard.py` can refuse, since the git hooks do not run then.
  The gate commits its edits as `fix(<step>): <summary>`.
  `.claude/hooks/gate-agent-guard.py` and the three hooks refuse the rest.
  It also refuses any write to the gate's own hook files (`reference-transaction`, `pre-commit`, `pre-push`, and `pre-receive` with the `pre-receive.no-mistakes-user` it runs) or the run worktree's `config.worktree` — by shell redirection, writer commands (cp, mv, tee, sed, dd, install, ln, truncate, rm, unlink, shred, chmod, chown, touch), also behind a wrapper such as `env` or `nice`, a sed script's `w`, `W` or `e` command, awk code that prints to a file or runs a command, interpreter code (python, node, ruby, perl) inline, in a heredoc or piped in, a `find` that selects one (`-delete`, `-exec rm {} \;`), a path `xargs` reads from a pipe (`echo <hook> | xargs rm`), a shell `-c` script given one as a positional parameter (`sh -c 'rm "$1"' _ <hook>`), a loop, variable or array that holds one (`while read f; do rm "$f"; done <<< <hook>`, `a=(<hook>)`, `mapfile`), a function's arguments, `set --` or a script `sh -s` reads with its arguments that give one (`f() { rm "$1"; }; f <hook>`, `echo 'rm "$1"' | sh -s <hook>`), a variable that holds the writer's own name (`c=rm; $c -f <hook>`, the same through `eval` or behind a wrapper such as `env $c`), or the Write, Edit, MultiEdit or NotebookEdit file tools (`.claude/settings.json` runs the guard on those too) — so the git hooks keep guarding HEAD for this run and every later run that shares the gate's hooks folder.
  To look at another commit, such as the change's parent, it uses `git show`, `git diff` or a worktree of its own (`git worktree add --detach <folder> <commit>`).
  If it moves HEAD, it puts HEAD back where the gate left it (`git checkout --detach <commit>`; `.githooks/reference-transaction` lets HEAD return to any commit it has held), because the gate stops a run whose HEAD is not at the reviewed change.
  The hook refuses HEAD or a branch on a commit stacked on the change, such as another task's branch built on it, because the gate would push that commit; when it refuses a checkout or reset, it puts back HEAD's files and keeps the agent's own edits.
  It also refuses moving the run worktree's HEAD from another worktree, by its name (`worktrees/<run id>/HEAD`) or through the branch it has checked out, and it keeps its own list of the commits HEAD has held, so editing HEAD's reflog changes nothing.
- A gate agent writes the output of its commands, such as an xcodebuild log, a result bundle or derived data, outside the run worktree, for example in `/tmp`.
  The gate commits every file in the run worktree that `git status` shows.
  `.gitignore` leaves out logs, `.xcresult` bundles, `build/` and `DerivedData/`, but not a probe test or script, so the agent deletes those before it finishes.
- A gate agent stops only processes it started.
  Gate runs and tasks build and test on this Mac at the same time, so the hook refuses `killall`, `pkill` by name or pattern, and `kill` with a process id that is not the agent's own, such as one from `ps aux | grep xcodebuild`.
  When you answer a gate finding, do not ask the agent to stop stray builds or simulators.
- A gate agent builds, installs and tests only on its own run's simulator, which `sh ios/Tools/task_simulator.sh up` makes and boots (the `ios-tests` skill, "How the per-task simulator script works").
  The hook refuses an xcodebuild `-destination` by name, by another simulator's id or with no id (a build alone takes `generic/platform=iOS Simulator`); a `simctl` command on `booted`, `all` or another simulator; another simulator passed to `close_pasteboard_link.sh`, `keep_keys_on_screen.sh` or `compare_screenshots.sh`; and `task_simulator.sh --task` or `sweep`.
  A simulator id in a variable counts as the run's own only when the same command sets it from `$(sh ios/Tools/task_simulator.sh up)`.
  `.claude/hooks/gate_simulators.py` holds these rules, and `python3 scripts/test-gate-simulator-guard.py` tests them.
- When the hook cannot check a command, because a git lookup it needs fails or its checks are still running after nine minutes, it refuses it as one it could not check and names why.
  Nothing ran: fix what git names, or run the command again.
- A gate agent cannot start background work.
  The hook refuses Monitor, ScheduleWakeup, and CronCreate tools, and Bash commands with `run_in_background: true`.
  The gate fails if Claude's process continues running 10 seconds after returning its result, so all work must complete in the foreground.
- A documentation step keeps the sample church as Riverside Church (`docs/PRD.md`, `docs/DESIGN-BRIEF.md`), as the design system uses it, and never renames it to New Life Church.
