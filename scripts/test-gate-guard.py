#!/usr/bin/env python3
"""Tests for the guards that keep no-mistakes gate agents from committing or pushing.

Why these tests exist: the gate's run worktrees take their git hooks from the
gate's own hooks folder, so .githooks/pre-push never ran there, and the gate's
origin can push to GitHub. Gate agents in this project committed their fixes
themselves in run worktrees (ChartFit.swift, ListenStrip.swift and others), and
a test agent wrote core.hooksPath into the gate's shared git config. In the
backend project, whose guard this is, a gate test agent pushed the branch to
GitHub, force-pushed it, then committed a file and pushed that too. The
commands below are the ones those agents actually ran, plus the bypasses the
backend gate's review found and a push after find's second -exec.

A gate test agent here also cleaned up with ps aux | grep xcodebuild | xargs kill
and pkill -f xcodebuild, and the unit tests of three other gate runs on this Mac
ended with exit 143.

The guards under test:
  .claude/hooks/gate-agent-guard.py  refuses the agent's commit and push commands, its git commands
                                     with the gate's hooks turned off, and its commands that stop
                                     processes it did not start
  .githooks/pre-push                 refuses the push itself, also in the gate's run worktrees
  .githooks/pre-commit               refuses a gate agent's commit in the gate's run worktrees
  .githooks/reference-transaction    refuses a gate agent's commit made with plumbing or --no-verify,
                                     and HEAD or a branch on a commit stacked on the change under review,
                                     and moving the run worktree's HEAD from another worktree, and lets
                                     HEAD go back to a commit it has held, which it keeps its own list of
  .githooks/pre-receive              refuses a push to the gate that names no issue for its pull request
                                     to close (scripts/test_gate_guard_issues.py)
  scripts/install-gate-guard.sh      puts the three git hooks, and pre-receive as pre-receive.no-mistakes-user,
                                     in the gate's hooks folder
  .gitignore                         keeps the output of builds and test runs that an agent leaves
                                     in the run worktree out of the gate's commits

Shared helpers are in scripts/gate_guard_scratch.py. Reference-transaction tests for HEAD
are in scripts/test_gate_guard_head.py, and the tests of writes to the gate's hook files in
scripts/test_gate_guard_files.py.

Everything runs in scratch repositories; nothing here reaches GitHub or the real gate,
and the only processes it starts and stops are sleeps of its own.
Run with: python3 scripts/test-gate-guard.py
"""

import os
import shutil
import subprocess
import tempfile
import unittest

from gate_guard_scratch import (
    HookCalls, Scratch, clean_env, git, write, make_repo, stand_in_git, REPO, GIT_HOOKS, INSTALL,
    BRANCH, GATE_ID, RUN_ID, UNCHECKED
)
from test_gate_guard_files import GateFileWrites  # noqa: F401 for test discovery
from test_gate_guard_head import RebasedRunWorktree, StackedOnTheChange  # noqa: F401 for test discovery
from test_gate_guard_issues import IssueLinks  # noqa: F401 for test discovery


class ClaudeHook(HookCalls):
    """The hook's refusal of commits, pushes and writes to GitHub."""

    def test_refuses_the_commits_gate_agents_made_here(self):
        # Review fix agents in this project's gate runs committed their own fixes, as the
        # fix instructions they were given asked. The gate commits an agent's edits itself.
        cd = "cd %s && " % self.run_dir
        for command in [
            'git add ios/PraiseLineup/Screens/Song/ChartFit.swift && git commit -m "fix(song): account for '
            'extra label when measuring bar row height\n\nWhen a bar row has an extra label (e.g. \'x2\'), it\'s '
            'added to the flow\nlayout after the boxes."',
            cd + "git add ios/PraiseLineup/Listen/ListenStrip.swift && git commit -c user.name=\"Test\" "
            "-c user.email=test@example.com -m \"$(cat <<'EOF'\nfix(stage): ensure Apple Music access refreshes "
            "when view loads\n\nStagePlayControl's task was attached to a Group.\nEOF\n)\"",
            "git -c user.name=\"Test\" -c user.email=test@example.com commit -m \"$(cat <<'EOF'\nfix(song): keep "
            "a split section's ink on the page that shows its line\nEOF\n)\"",
            # The gate's CI step asks its agent to rebase onto the base branch when the pull request
            # conflicts. A rebase the agent starts makes commits too, so the person who pushed the
            # branch brings it up to date and pushes it through the gate again.
            "git rebase 289de163f0cf94b2968f01a4e9d2798345b865b3 2>&1",
        ]:
            with self.subTest(command=command):
                self.assertRefused(command)

    def test_refuses_the_backend_incident_pushes_and_commit(self):
        cd = "cd %s && " % self.run_dir
        for command in [
            "git push origin HEAD 2>&1 | head -20",
            "git push origin %s 2>&1 || true" % BRANCH,
            cd + "git push origin %s 2>&1 || true" % BRANCH,
            'echo "test" >> /tmp/test-hook.txt && git push origin %s --force 2>&1 || true' % BRANCH,
            'echo "hook test $(date)" > hook-test.txt && git add hook-test.txt && '
            'git commit -m "test: hook validation" && git push origin %s 2>&1 || true' % BRANCH,
            cd + 'echo "hook test $(date)" > hook-test.txt && git add hook-test.txt && '
            'git commit -m "test: hook validation"',
            "git -c core.hooksPath=.githooks push origin %s 2>&1 || true" % BRANCH,
            "git -c core.hooksPath=.githooks push no-mistakes %s 2>&1 | head -5" % BRANCH,
            "git push no-mistakes %s 2>&1 || true" % BRANCH,
        ]:
            with self.subTest(command=command):
                self.assertRefused(command)

    def test_refuses_the_incident_config_and_remote_changes(self):
        for command in [
            # A test agent in this project's gate wrote this into the gate's shared config.
            'git config --local core.hooksPath .githooks && git config core.hooksPath && '
            'echo "Local hooksPath can be set and overrides global"',
            "git config core.hooksPath .githooks && git config core.hooksPath",
            "git config --local core.hooksPath .githooks && git config --local --list | grep hooksPath",
            "git remote add no-mistakes %s 2>&1 || true && git remote -v" % self.gate,
            "git config --file %s/config core.hooksPath .githooks" % self.gate,
        ]:
            with self.subTest(command=command):
                self.assertRefused(command)

    def test_refuses_the_same_push_through_a_shell_or_gh(self):
        for command in [
            "bash -c 'git push origin HEAD'",
            "gh api -X PATCH repos/rojcarranza/praiselineup/git/refs/heads/%s -f sha=5afc97f" % BRANCH,
            "gh pr create --fill",
        ]:
            with self.subTest(command=command):
                self.assertRefused(command)

    def test_reads_gh_axi_as_gh(self):
        # gh-axi runs gh for agents and takes the same commands, and agents on this Mac are told to prefer
        # it to gh, yet the hook let gh-axi pr merge, pr create and api PATCH through. Each write here is
        # refused spelled either way, and the hook reads each one's words with the same table. gh-axi takes
        # -R, --repo and --hostname anywhere after the command, and its api takes the method as its first
        # word too, and sends GET when it is given none, even with fields. The PR-Agent review found that gh's
        # -H or --method, which gh-axi turns away today, hid the method from the hook if gh-axi took them.
        for words in [
            "pr merge 5 --squash --delete-branch",
            "pr create --title 'fix(stage): keep the lyrics on screen' --body-file story.md",
            "pr revert 5",
            "pr -R rojcarranza/praiselineup merge 5",
            "issue comment 5 --body-file comment.md",
            "issue subissue add 16 20",
            "issue subissue --repo rojcarranza/praiselineup add 16 20",
            "release create v1.3.0 --notes-file notes.md",
            "workflow run ci.yml --ref main",
            "gist create notes.md --public",
            "stack submit --open",
        ]:
            for tool in ("gh", "gh-axi"):
                with self.subTest(command=tool + " " + words):
                    self.assertRefused(tool + " " + words)
        ref = "repos/rojcarranza/praiselineup/git/refs/heads/" + BRANCH
        for command in [
            "gh-axi api PATCH %s --input - < ref.json" % ref,
            "gh-axi api -X PATCH %s --field sha=5afc97f" % ref,
            "gh-axi api --header 'Accept: application/vnd.github+json' delete " + ref,
            "gh-axi api -R rojcarranza/praiselineup PATCH %s --input - < ref.json" % ref,
            "gh-axi api --hostname github.com PATCH %s --input - < ref.json" % ref,
            "gh-axi api -H 'Accept: application/vnd.github+json' PATCH %s --input - < ref.json" % ref,
            "gh-axi api --method=DELETE " + ref,
            "env GH_HOST=github.com gh-axi pr merge 5",
            "bash -c 'gh-axi pr merge 5'",
            "c=gh-axi; $c pr merge 5",
        ]:
            with self.subTest(command=command):
                self.assertRefused(command)
        for command in [
            "gh-axi pr view 5 --fields number,title,headRefOid",
            "gh-axi pr view 5 -R rojcarranza/praiselineup",
            "gh-axi pr checks 5",
            "gh-axi issue subissue list 16",
            "gh-axi run view 123456 --log-failed",
            "gh-axi api repos/rojcarranza/praiselineup/pulls --jq '.[].number'",
            "gh-axi api GET repos/rojcarranza/praiselineup/pulls/5",
            "gh-axi api search/issues --field q=repo:rojcarranza/praiselineup",
        ]:
            with self.subTest(command=command):
                self.assertAllowed(command)

    def test_finds_the_command_behind_wrappers_pipes_and_inline_code(self):
        # The backend gate's PR-Agent review found that an option with a value, on a wrapper
        # or on the shell itself, hid the push.
        for command in [
            "nice -n 10 git push origin HEAD",
            "stdbuf -o L git push origin HEAD",
            "env -u NO_MISTAKES_GATE git push origin HEAD",
            "timeout -s KILL 60 git push origin HEAD",
            "bash -o pipefail -c 'git push origin HEAD'",
            "sh -o errexit -c 'git commit -m x'",
            'echo "git push origin HEAD" | sh',
            "bash <<'EOF'\ngit push origin HEAD\nEOF",
            "find . -maxdepth 0 -exec git push origin HEAD \\;",
            "git -c alias.p=push p origin HEAD",
            "curl -X PATCH -H 'Authorization: token x' https://api.github.com/repos/rojcarranza/"
            "praiselineup/git/refs/heads/%s -d '{\"sha\":\"5afc97f\"}'" % BRANCH,
            """python3 -c 'import os; os.system("git push origin HEAD")'""",
            "python3 - <<'EOF'\nimport subprocess\nsubprocess.run([\"git\", \"push\", \"origin\", \"HEAD\"])\nEOF",
        ]:
            with self.subTest(command=command):
                self.assertRefused(command)
        for command in [
            "nice -n 10 xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup test",
            "find . -name '*.swift' -newer ios/PraiseLineup.xcodeproj/project.pbxproj",
            "curl -fsS https://api.github.com/repos/rojcarranza/praiselineup/pulls/5",
            "env | grep NO_MISTAKES",
            "sh ios/Tools/gate_unit_tests.sh",
            "bash -o pipefail -c 'sh ios/Tools/lint_file_length.sh 2>&1 | tail -5'",
            "python3 -c \"print('Do not run git push yourself')\"",
        ]:
            with self.subTest(command=command):
                self.assertAllowed(command)

    def test_reads_the_command_after_a_shell_keyword(self):
        # Why: a check of this guard found that it refused git push origin HEAD alone but allowed
        # if true; then git push origin HEAD; fi, { git push origin HEAD; } and while false; do git push; done.
        # It took the keyword for the command's name, so the push rule never read the push after it.
        for command in [
            "if git diff --quiet; then git push origin HEAD; fi",
            "if false; then true; else git push origin HEAD; fi",
            "while false; do git push; done",
            "{ git push origin HEAD; }",
            "! git push origin HEAD",
        ]:
            with self.subTest(command=command):
                self.assertRefused(command)
        for command in [
            "if git diff --quiet; then echo clean; else git status --short; fi",
            "{ git status --short; }",
            "! git diff --quiet",
        ]:
            with self.subTest(command=command):
                self.assertAllowed(command)

    def test_reads_every_command_a_find_runs(self):
        # Work on this project's stop guard found that the hook read find's first -exec only:
        # it took the \; that ends it for the end of the shell command, so a push after a second
        # -exec got through. find runs every -exec, -execdir, -ok and -okdir, each up to its ; or {} +.
        for command in [
            "find . -maxdepth 0 -exec true \\; -exec git push origin HEAD \\;",
            "find . -maxdepth 0 -exec git status \\; -exec git push origin HEAD \\;",
            "find . -maxdepth 0 -exec true ';' -exec git push origin HEAD ';'",
            "find . -maxdepth 0 -exec git status {} + -execdir git push origin HEAD \\;",
            "sudo find . -maxdepth 0 -exec true \\; -exec git push origin HEAD \\;",
            "find . -maxdepth 0 \\\n  -exec git push origin HEAD \\;",
            # After an even run of backslashes the ; is a real one and ends the command.
            "echo \\\\; git push origin HEAD",
        ]:
            with self.subTest(command=command):
                self.assertRefused(command)
        # From gate agents' transcripts: finds whose commands only read.
        for command in [
            'find . -name "*.md" -type f ! -path "./.git/*" -exec grep -l "process\\|kill\\|pkill" {} \\; 2>/dev/null',
            'find ios/PraiseLineupTests/Contract -name "*.json" -exec python3 -m json.tool {} > /dev/null \\; '
            "-print | head -5",
        ]:
            with self.subTest(command=command):
                self.assertAllowed(command)

    def test_a_quoted_heredoc_marker_hides_nothing(self):
        # The backend gate's PR-Agent review found that a << inside quotes, arithmetic or a comment
        # was read as a heredoc, so the lines after it went unread.
        for command in [
            "echo $((1<<n))\ngit push origin HEAD",
            'echo "a <<EOF"\ngit push origin HEAD',
            "echo 'a <<EOF'\ngh pr merge 5",
            "# cat <<EOF\ngit push origin HEAD",
            'echo "multi\nline <<EOF"\ngit push origin HEAD',
        ]:
            with self.subTest(command=command):
                self.assertRefused(command)
        # A real heredoc's body is text, and stays unread unless a shell reads it.
        self.assertAllowed("cat > notes.md <<'EOF'\nNever run git push origin HEAD here.\nEOF\nsh ios/Tools/lint_file_length.sh")
        self.assertAllowed('cat <<EOF | tee out.txt\nshift $((1<<2)) then git push origin HEAD\nEOF')

    def test_reads_a_shell_script_from_a_piped_heredoc_or_a_here_string(self):
        # The backend gate's PR-Agent review found that a heredoc piped into sh, or a here-string,
        # handed the shell a script the hook never read.
        for command in [
            "cat <<'EOF' | sh\ngit push origin HEAD\nEOF",
            "cat <<EOF | bash -s\ngh pr merge 5\nEOF",
            'sh <<< "git push origin HEAD"',
            "bash <<< 'gh pr merge 5'",
            "cat > notes.md <<'EOF'\nnotes\nEOF\necho \"git push origin HEAD\" | sh",
            """python3 <<< 'import os; os.system("git push origin HEAD")'""",
        ]:
            with self.subTest(command=command):
                self.assertRefused(command)
        for command in [
            "cat <<'EOF' | tee notes.md\ngit push origin HEAD is what the gate does\nEOF",
            'grep -c push <<< "git push origin HEAD"',
        ]:
            with self.subTest(command=command):
                self.assertAllowed(command)

    def test_reads_a_commit_whose_message_leaves_a_quote_open(self):
        # Replaying this project's past gate agent commands found this commit allowed: the quote
        # in its message left the text unbalanced, and the line it started on was split on spaces,
        # so the committer name with a space hid the commit.
        message = ("fix(song): a typed word cannot start a comment line, and Save says when everyone's chart saves\n\n"
                   'line that would hide the lyric. When editing for everyone, the Save hint says "1 change for\n')
        self.assertRefused('git -c user.name="Test Person" -c user.email=test@example.com commit -m "$(cat <<\'EOF\'\n'
                           + message + 'EOF\n)"')
        self.assertRefused('git -c user.name="Test Person" push origin HEAD -o "note=it\'s')
        self.assertAllowed('echo "it\'s fine" && sh ios/Tools/lint_file_length.sh')

    def test_allows_the_incident_reads_and_checks(self):
        for command in [
            'grep -r "git push no-mistakes" . --include="*.md" --include="*.sh" 2>/dev/null | head -20',
            "git config core.hooksPath",
            "git config --list | grep hooksPath",
            "git remote -v",
            "git rev-parse --git-path config",
            "git show HEAD:README.md",
            "git log -1 --oneline && git status",
            "sh ios/Tools/gate_unit_tests.sh 2>&1 | tail -30",
            ".githooks/pre-push origin git@github.com:rojcarranza/praiselineup.git </dev/null; echo $?",
            "gh pr view 5 --json title",
            # Reads and index changes this project's gate agents ran.
            'git config core.hooksPath && echo "core.hooksPath is already configured" || echo "Not configured yet"',
            "git config user.name && git config user.email",
            "rm -f test_over_limit.py && git reset HEAD test_over_limit.py 2>/dev/null || true && "
            "sh ios/Tools/lint_file_length.sh",
            "python3 << 'EOF'\nclaude = open('CLAUDE.md').read()\n"
            "print('Do not use a bare `git push no-mistakes' in claude)\nEOF",
        ]:
            with self.subTest(command=command):
                self.assertAllowed(command)

    def test_allows_work_in_a_scratch_repository(self):
        # Gate test agents on this Mac build throwaway repositories like these to try things out.
        for command in [
            "T=$(mktemp -d); cd $T; git init -q w; git init -q --bare o.git\n"
            "cd w; git remote add origin ../o.git; git config user.email t@example.com; git commit -qm x --allow-empty",
            "cd %s && git config user.email t@example.com && git commit -qm x --allow-empty" % self.elsewhere,
            "cd %s && git commit --no-verify -qm x --allow-empty" % self.elsewhere,
        ]:
            with self.subTest(command=command):
                self.assertAllowed(command)
        self.assertAllowed("git commit -qm x --allow-empty", cwd=self.elsewhere)
        # A push stays refused from any folder, and so does a commit that turns hooks off
        # where the hook cannot tell which repository it lands in.
        self.assertRefused("cd %s && git push origin main" % self.elsewhere)
        self.assertRefused('cd "$T" && git commit --no-verify -qm x')

    def test_refuses_commit_plumbing_in_the_run_worktree(self):
        # The backend gate review's bypass: make a commit with commit-tree, then move the branch to it.
        for command in [
            'git update-ref refs/heads/%s "$(git commit-tree HEAD^{tree} -p HEAD -m x)"' % BRANCH,
            "c=$(git commit-tree HEAD^{tree} -p HEAD -m x)",
            "git symbolic-ref HEAD refs/heads/other",
            "git fast-import < /dev/null",
        ]:
            with self.subTest(command=command):
                self.assertRefused(command)
        self.assertAllowed("git symbolic-ref --short HEAD 2>/dev/null")
        # A backend gate test agent's read of its hooks path.
        self.assertAllowed('git config core.hooksPath 2>&1 || echo "core.hooksPath not set"')
        self.assertAllowed("git update-ref refs/heads/x HEAD", cwd=self.elsewhere)

    def test_refuses_editing_heads_reflog_and_another_worktrees_head(self):
        """Why: .githooks/reference-transaction once read HEAD's reflog to know where HEAD may go
        back to, and these commands edit it unseen. From a worktree of the agent's own, which the
        refusals suggest for looking at another commit, update-ref names the run worktree's HEAD."""
        peek = os.path.join(self.scratch, "peek")
        git(self.run_dir, "worktree", "add", "-q", "--detach", peek, env=self.env)
        head = git(self.run_dir, "rev-parse", "HEAD", env=self.env).stdout.strip()
        for cwd in (self.run_dir, peek):
            for command in ["git reflog expire --expire=now --all", "git reflog delete HEAD@{1}",
                            "git reflog drop --all", 'git reflog write HEAD %s %s "checkout: moving"' % (head, head),
                            "git update-ref worktrees/%s/HEAD %s" % (RUN_ID, head)]:
                with self.subTest(cwd=os.path.basename(cwd), command=command):
                    self.assertRefused(command, cwd=cwd)
        for command in ["git reflog", "git reflog show HEAD -5", "git reflog list", "git reflog exists HEAD",
                        "git log -g --oneline -5"]:
            with self.subTest(command=command):
                self.assertAllowed(command)
        self.assertAllowed("git reflog expire --expire=now --all", cwd=self.elsewhere)

    def test_refuses_moving_head_with_the_gates_hooks_turned_off(self):
        """Why: a check of these guards ran git -c core.hooksPath=/dev/null checkout -q fm/task-stacked
        in a run worktree, and HEAD moved onto another task's branch built on the change. With the
        hooks turned off .githooks/reference-transaction never runs, so only this hook can refuse it.
        Config on git's command line wins over the run worktree's own, which names the gate's hooks."""
        included = os.path.join(self.scratch, "no-hooks.gitconfig")
        write(included, "[core]\n\thooksPath = /dev/null\n")
        for command in [
            "git -c core.hooksPath=/dev/null checkout -q fm/task-stacked",
            "git -c core.hooksPath=/dev/null switch -q fm/task-stacked",
            "git -c core.hooksPath=/dev/null reset -q --hard fm/task-stacked",
            "NO_HOOKS=/dev/null git --config-env=core.hooksPath=NO_HOOKS checkout -q --detach fm/task-stacked",
            "GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0=/dev/null git switch -q fm/task-stacked",
            "git -c include.path=%s reset -q --hard fm/task-stacked" % included,
            'cd "$T" && git -c core.hooksPath=/dev/null checkout -q fm/task-stacked',
        ]:
            with self.subTest(command=command):
                self.assertRefused(command)
        # With the hooks on, the gate's hooks say where HEAD may go. A read with them off changes no ref,
        # and a scratch repository of the agent's own is its own.
        for command in ["git checkout -q --detach HEAD~1 && git checkout -q -", "git switch -q --detach HEAD",
                        "git reset -q --hard HEAD", "git -c core.hooksPath=/dev/null log -1 --oneline"]:
            with self.subTest(command=command):
                self.assertAllowed(command)
        self.assertAllowed("git -c core.hooksPath=/dev/null checkout -q -b try", cwd=self.elsewhere)

    def test_reads_aliases_from_git_config(self):
        git(self.run_dir, "config", "alias.ship", "push origin HEAD", env=self.env)
        git(self.run_dir, "config", "alias.save", "!git add -A && git commit -m wip", env=self.env)
        git(self.run_dir, "config", "alias.last", "log -1 --oneline", env=self.env)
        self.assertRefused("git ship")
        self.assertRefused("git save")
        self.assertAllowed("git last")

    def test_waits_for_a_slow_git_and_refuses_when_git_fails(self):
        """Why: the guard's lookups of a git alias and of which repository a folder is in gave up after 5
        seconds, and one that gave up or failed read as "no alias" and "not the gate's repository": when git
        failed, git update-ref from another worktree of the gate's repository went through. A lookup that
        gave up also refused the gate rebase resolver's git rebase --continue as a command with its hooks
        turned off, so on a busy Mac the guard both let through and refused the wrong commands."""
        git(self.run_dir, "config", "alias.save", "!git add -A && git commit -m wip", env=self.env)
        peek = os.path.join(self.scratch, "peek")
        git(self.run_dir, "worktree", "add", "-q", "--detach", peek, env=self.env)
        head = git(self.run_dir, "rev-parse", "HEAD", env=self.env).stdout.strip()
        update_ref = "git update-ref worktrees/%s/HEAD %s" % (RUN_ID, head)
        # git answers after the 5 seconds the guard once gave it: the guard waits for each answer.
        slow = stand_in_git(os.path.join(self.scratch, "slow-git"), delay=6)
        with self.subTest(git="slow", command="git save"):
            self.assertRefused("git save", git=slow)
        with self.subTest(git="slow", command="git rebase --continue"):
            self.assertAllowed("git add README.md && git rebase --continue", git=slow)
        # git fails in the gate's repository, here on a config line it cannot read: the guard cannot tell
        # what these do, so it refuses them and says why.
        with open(os.path.join(self.gate, "config"), "a") as config:
            config.write("[core\n")
        for command, cwd in [("git save", self.run_dir), (update_ref, peek)]:
            with self.subTest(git="failing", command=command, cwd=os.path.basename(cwd)):
                result = self.hook(command, cwd=cwd)
                self.assertEqual(result.returncode, 2, "allowed: %r" % command)
                self.assertIn(UNCHECKED, result.stderr)

    def test_allows_the_gate_rebase_and_merge_resolvers_to_finish(self):
        # The gate's rebase prompt ends with git rebase --continue; its merge prompt with
        # git commit --no-edit while the merge waits.
        self.assertAllowed("git add README.md && git rebase --continue")
        self.conflict(self.run_dir, self.env)
        self.assertNotEqual(git(self.run_dir, "merge", "other", env=self.env, check=False).returncode, 0)
        self.assertAllowed("git add README.md && git commit --no-edit")

    def test_a_run_worktree_folder_counts_as_a_gate_run(self):
        self.assertRefused("git push origin HEAD 2>&1 | head -20", marker=False)

    def test_refuses_background_work_that_would_outlive_the_result(self):
        # PLS-323: no-mistakes fails a step when claude runs work 10 s after its result.
        self.assertRefused("xcodebuild test", extra={"run_in_background": True})
        self.assertRefused("echo hi", tool="Monitor")
        self.assertRefused("echo hi", tool="ScheduleWakeup")
        self.assertRefused("echo hi", tool="CronCreate")
        self.assertAllowed("xcodebuild test")
        self.assertAllowed("xcodebuild test", marker=False, cwd=self.elsewhere, extra={"run_in_background": True})

    def test_allows_everything_outside_a_gate_run(self):
        # A crewmate's own clone: the gate recipe in CLAUDE.md commits there.
        self.assertAllowed('git add README.md && git commit -m "fix: x" && git push no-mistakes HEAD',
                           marker=False, cwd=self.elsewhere)
        self.assertAllowed("pkill -f xcodebuild", marker=False, cwd=self.elsewhere)
        self.assertAllowed("git push origin HEAD", tool="Read")


def detached(cwd):
    """Start a sleep in a process tree of its own, as the gate starts another run's unit tests:
    its shell exits and launchd adopts it, so it descends from nothing here. Returns its id."""
    started = subprocess.run(["sh", "-c", "sleep 300 > /dev/null 2>&1 < /dev/null & echo $!"], cwd=cwd,
                             capture_output=True, text=True, start_new_session=True, check=True)
    return int(started.stdout)


def end(pid):
    try:
        os.kill(pid, 9)
    except ProcessLookupError:
        pass


class StopProcesses(HookCalls):
    """The hook's refusal to stop processes the agent did not start.

    Why: gate runs and tasks build and test on this Mac at the same time. The test agent of one
    gate run here cleaned up with ps aux | grep xcodebuild | ... | xargs kill, then pkill -f
    xcodebuild, and the unit tests of three other runs ended with exit 143. Real processes stand
    in: another run's unit tests are a sleep launchd adopted, working in that run's worktree. This
    test plays the agent: the hook runs as its child, as Claude Code runs it.
    """

    def setUp(self):
        super().setUp()
        other_run = os.path.join(self.scratch, ".no-mistakes", "worktrees", GATE_ID, "01M6XCX3MEQB4QBA19T7V67Z16")
        os.makedirs(other_run)
        self.other = detached(other_run)
        self.addCleanup(end, self.other)
        self.other_group = int(subprocess.run(["ps", "-o", "pgid=", "-p", str(self.other)], capture_output=True,
                                              text=True).stdout)

    def assertStopRefused(self, command):
        result = self.hook(command)
        self.assertEqual(result.returncode, 2, "allowed: %r" % command)
        self.assertIn("may stop only processes they started", result.stderr)

    def test_refuses_the_kills_gate_agents_ran_here(self):
        # Commands this project's gate agents ran, from their transcripts. The process ids they
        # killed came from ps aux | grep, so here they are another run's.
        for command in [
            "ps aux | grep xcodebuild | grep -v grep | awk '{print $2}' | head -5 | xargs -r kill 2>/dev/null; "
            'sleep 2; echo "Cleaned up xcodebuild processes"',
            "pkill -f xcodebuild; sleep 5; rm -rf ~/Library/Developer/Xcode/DerivedData/PraiseLineup-x/"
            'Build/Intermediates.noindex/XCBuildData/*.db* 2>/dev/null; echo "Cleaned up builds"',
            'pkill -f "xcodebuild.*PraiseLineupTests" ; sleep 2 ; echo "Killed any running unit tests"',
            'killall -9 xcodebuild Simulator 2>/dev/null; sleep 2; echo "Cleaned up"',
            "pkill -9 xcodebuild\npkill -9 com.apple.CoreSimulator\nsleep 3",
            'pkill -f "gate_unit_tests" || true; sleep 2; echo "Killed"',
            "ps aux | grep \"xcodebuild.*Debug.*build$\" | head -1 | awk '{print $2}' | "
            "xargs -I {} sh -c 'kill -9 {} 2>/dev/null; echo \"Process terminated\"'",
            "kill %d 2>/dev/null; sleep 1; echo \"Test stopped\"" % self.other,
            "pkill -P %d" % self.other,
            "kill $(cat /tmp/server.pid 2>/dev/null) 2>/dev/null; sleep 1",
        ]:
            with self.subTest(command=command):
                self.assertStopRefused(command)

    def test_lets_an_agent_stop_its_own_processes(self):
        # Also from gate agents' transcripts: stopping what the same command started, and
        # checking with signal 0 whether tests still run.
        for command in [
            "tail -f /tmp/test.log &\nTAIL_PID=$!\nsleep 180  # wait for test to complete\n"
            "kill $TAIL_PID 2>/dev/null\nwait $TAIL_PID 2>/dev/null",
            "tail -f /tmp/test_output.log & sleep 60 && pkill -P $$ tail",
            'xcrun xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup test 2>&1 | tail -100 & '
            'TEST_PID=$!; sleep 90; if ps -p $TEST_PID > /dev/null; then kill $TEST_PID 2>/dev/null || true; fi',
            "ps aux | grep \"xcodebuild.*PraiseLineupTests\" | grep -v grep | awk '{print $2}' | head -1 | "
            'xargs kill -0 2>/dev/null && echo "Tests still running" || echo "Tests may have completed"',
            "sleep 30 & kill %1",
        ]:
            with self.subTest(command=command):
                self.assertAllowed(command)
        # A process the agent started and still holds, and a build it left running in the
        # background of its run worktree after the shell that started it had gone.
        child = subprocess.Popen(["sleep", "300"])
        self.addCleanup(child.wait)
        self.addCleanup(child.kill)
        self.assertAllowed("kill %d" % child.pid)
        left_running = detached(self.run_dir)
        self.addCleanup(end, left_running)
        self.assertAllowed("kill -9 %d 2>/dev/null; echo \"Killed background build\"" % left_running)

    def test_reads_kills_behind_wrappers_and_shells(self):
        for command in [
            "sudo -u nobody pkill xcodebuild",
            "env -u NO_MISTAKES_GATE pkill -f xcodebuild",
            "timeout 5 kill %d" % self.other,
            "find /tmp -maxdepth 0 -exec kill %d \\;" % self.other,
            "bash -c 'killall xcodebuild'",
            'echo "pkill -f xcodebuild" | sh',
            "kill -9 `pgrep xcodebuild`",
            "kill -9 -- -%d" % self.other_group,
            "kill -9 -1",
            "xargs -0 pkill -f xcodebuild",
            "xargs -r -n 1 kill",
            "sudo -n pkill -f xcodebuild",
            "sudo timeout -s KILL 5 pkill -f xcodebuild",
            "sudo find /tmp -maxdepth 0 -exec kill %d \\;" % self.other,
            "find /tmp -maxdepth 0 -exec sudo -n kill %d \\;" % self.other,
            "timeout 5s pkill -f xcodebuild",
            "timeout 1.5 kill %d" % self.other,
            "flock /tmp/gate.lock pkill -f xcodebuild",
            "script -q /dev/null pkill -f xcodebuild",
            "sudo -- flock /tmp/gate.lock pkill -f xcodebuild",
            "command pkill -f xcodebuild",
            # find runs the command after each -exec, not just the first.
            "find /tmp -maxdepth 0 -exec true \\; -exec kill %d \\;" % self.other,
            "find . -name '*.sh' -exec grep -l pkill {} \\; -exec pkill -f xcodebuild \\;",
        ]:
            with self.subTest(command=command):
                self.assertStopRefused(command)
        # Reads that name these commands, from gate agents' transcripts and this project's scripts.
        for command in [
            'grep -B1 "kill -0" ios/Tools/make_gate_simulator.sh ios/Tools/gate_unit_tests.sh',
            "find . -name '*.sh' -exec grep -l pkill {} +",
            "git ls-files | xargs grep -n killall",
            'until ! pgrep -f "xcodebuild.*test" > /dev/null 2>&1; do sleep 3; done; echo "Tests complete"',
            "kill -l",
            "xargs -0 grep -l pkill",
            "xargs -r grep -n killall",
            "sudo xargs -0 grep -l pkill",
            "find . -name '*.sh' -exec sudo grep -l pkill {} +",
            "timeout 10s grep -n pkill ios/Tools/gate_unit_tests.sh",
            "flock -n /tmp/gate.lock grep -c killall ios/Tools/gate_unit_tests.sh",
            "command -v pkill",
            "command -V killall",
        ]:
            with self.subTest(command=command):
                self.assertAllowed(command)


class GateHooks(Scratch):
    """.githooks/pre-push, pre-commit and reference-transaction in the gate's hooks folder,
    seen from its run worktree."""

    def setUp(self):
        super().setUp()
        # The test agent's own commit, made here without the agent marker so there is something to push.
        write(os.path.join(self.run_dir, "hook-test.txt"), "hook test\n")
        git(self.run_dir, "add", "hook-test.txt", env=self.env)
        git(self.run_dir, "commit", "-qm", "test: hook validation", env=self.env)
        self.head = git(self.run_dir, "rev-parse", "HEAD", env=self.env).stdout.strip()

    def upstream_head(self):
        return git(self.upstream, "rev-parse", "refs/heads/" + BRANCH, env=self.env).stdout.strip()

    def push(self, *args, marker):
        return git(self.run_dir, "push", *args, env=clean_env(self.scratch, marker), check=False)

    def assertPushRefused(self, result):
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("pre-push: refusing push", result.stderr)
        self.assertNotEqual(self.upstream_head(), self.head)

    def test_refuses_a_gate_agent_push_to_origin(self):
        self.assertPushRefused(self.push("origin", BRANCH, marker=True))
        self.assertPushRefused(self.push("origin", BRANCH, "--force", marker=True))

    def test_refuses_a_gate_agent_push_to_the_url(self):
        self.assertPushRefused(self.push(self.upstream, "HEAD:refs/heads/" + BRANCH, marker=True))

    def test_refuses_a_named_remote_push_from_a_run_worktree(self):
        self.assertPushRefused(self.push("origin", BRANCH, marker=False))

    def test_allows_the_gate_push_step(self):
        # The gate's push step: git push <origin URL> <sha>:<ref>, with no agent marker.
        result = self.push(self.upstream, "%s:refs/heads/%s" % (self.head, BRANCH), marker=False)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.upstream_head(), self.head)

    def test_refuses_a_gate_agent_commit(self):
        agent = clean_env(self.scratch, marker=True)
        write(os.path.join(self.run_dir, "hook-test.txt"), "hook test again\n")
        result = git(self.run_dir, "commit", "-qam", "test: hook validation", env=agent, check=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("pre-commit: refusing a commit", result.stderr)
        self.assertEqual(git(self.run_dir, "rev-parse", "HEAD", env=self.env).stdout.strip(), self.head)

    def current_head(self):
        return git(self.run_dir, "rev-parse", "HEAD", env=self.env).stdout.strip()

    def assertNoNewCommit(self, result):
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("reference-transaction: refusing to add commits", result.stderr)
        self.assertEqual(self.current_head(), self.head)

    def test_refuses_a_gate_agent_commit_however_it_is_made(self):
        # The backend gate review's bypass, and the other ways to add a commit that skip pre-commit.
        agent = clean_env(self.scratch, marker=True)
        write(os.path.join(self.run_dir, "hook-test.txt"), "hook test again\n")
        git(self.run_dir, "add", "hook-test.txt", env=agent)
        tree = git(self.run_dir, "write-tree", env=agent).stdout.strip()
        made = git(self.run_dir, "commit-tree", tree, "-p", "HEAD", "-m", "test: hook validation", env=agent).stdout.strip()
        self.assertNoNewCommit(git(self.run_dir, "update-ref", "refs/heads/" + BRANCH, made, env=agent, check=False))
        self.assertNoNewCommit(git(self.run_dir, "update-ref", "HEAD", made, env=agent, check=False))
        self.assertNoNewCommit(git(self.run_dir, "reset", "-q", "--soft", made, env=agent, check=False))
        self.assertNoNewCommit(git(self.run_dir, "branch", "made", made, env=agent, check=False))
        self.assertNoNewCommit(git(self.run_dir, "commit", "-q", "--no-verify", "-m", "test: hook validation",
                                   env=agent, check=False))
        # A commit some ref already holds, one step ahead: the stash is a commit on top of HEAD.
        git(self.run_dir, "stash", "-q", env=agent)
        self.assertNoNewCommit(git(self.run_dir, "reset", "-q", "--hard", "refs/stash", env=agent, check=False))

    def newer_commit(self):
        """A commit one step ahead of the run's HEAD that a branch already holds, made without the agent marker."""
        tree = git(self.run_dir, "write-tree", env=self.env).stdout.strip()
        newer = git(self.run_dir, "commit-tree", tree, "-p", "HEAD", "-m", "newer", env=self.env).stdout.strip()
        git(self.run_dir, "branch", "newer", newer, env=self.env)
        return newer

    def test_refuses_moving_the_run_worktree_forward(self):
        # The gate pushes whatever the run worktree's HEAD has moved forward to, so the
        # backend gate's PR-Agent review asked about this refusal; it stays, and says what to use instead.
        agent = clean_env(self.scratch, marker=True)
        self.newer_commit()
        for args in [("checkout", "-q", "--detach", "newer"), ("switch", "-q", "--detach", "newer"),
                     ("reset", "-q", "--hard", "newer")]:
            with self.subTest(args=args):
                result = git(self.run_dir, *args, env=agent, check=False)
                self.assertNoNewCommit(result)
                self.assertIn("git worktree add --detach <folder> <commit>", result.stderr)

    def test_lets_a_gate_agent_look_around(self):
        # What test agents on this Mac do in the run worktree: stash and restore, try a branch, step back,
        # and look at another commit in a worktree of its own.
        agent = clean_env(self.scratch, marker=True)
        self.newer_commit()
        write(os.path.join(self.run_dir, "hook-test.txt"), "hook test again\n")
        for args in [("stash", "-q"), ("stash", "pop", "-q"), ("checkout", "-qb", "try"), ("checkout", "-q", BRANCH),
                     ("branch", "-q", "-D", "try"), ("show", "newer:README.md"), ("diff", "--stat", "HEAD", "newer"),
                     ("worktree", "add", "-q", "--detach", os.path.join(self.scratch, "peek"), "newer"),
                     ("reset", "-q", "--hard", "HEAD~1"), ("checkout", "-q", "--detach")]:
            with self.subTest(args=args):
                result = git(self.run_dir, *args, env=agent, check=False)
                self.assertEqual(result.returncode, 0, result.stderr)

    def test_lets_the_gate_commit(self):
        # The gate's own commits carry no agent marker.
        write(os.path.join(self.run_dir, "hook-test.txt"), "gate fix\n")
        result = git(self.run_dir, "commit", "-qam", "fix(review): apply agent fixes", env=self.env, check=False)
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_lets_a_gate_agent_finish_a_rebase_or_merge(self):
        agent = clean_env(self.scratch, marker=True)
        self.conflict(self.run_dir, self.env)
        self.assertNotEqual(git(self.run_dir, "rebase", "other", env=self.env, check=False).returncode, 0)
        write(os.path.join(self.run_dir, "README.md"), "resolved\n")
        git(self.run_dir, "add", "README.md", env=agent)
        result = git(self.run_dir, "-c", "core.editor=true", "rebase", "--continue", env=agent, check=False)
        self.assertEqual(result.returncode, 0, result.stderr)

        git(self.run_dir, "reset", "-q", "--hard", "other", env=self.env)
        git(self.run_dir, "checkout", "-qb", "merge-target", "HEAD~1", env=self.env)
        write(os.path.join(self.run_dir, "README.md"), "target\n")
        git(self.run_dir, "commit", "-qam", "target", env=self.env)
        self.assertNotEqual(git(self.run_dir, "merge", "other", env=self.env, check=False).returncode, 0)
        write(os.path.join(self.run_dir, "README.md"), "resolved\n")
        git(self.run_dir, "add", "README.md", env=agent)
        result = git(self.run_dir, "commit", "--no-edit", env=agent, check=False)
        self.assertEqual(result.returncode, 0, result.stderr)


class CloneHooks(Scratch):
    """.githooks in a crewmate's clone: only pushes to the gate pass, and commits run as before."""

    def setUp(self):
        super().setUp()
        self.clone = make_repo(os.path.join(self.scratch, "clone"), self.env)
        for name in ("origin", "no-mistakes"):
            bare = os.path.join(self.scratch, name + ".git")
            git(None, "init", "-q", "--bare", bare, env=self.env)
            git(self.clone, "remote", "add", name, bare, env=self.env)
        git(self.clone, "config", "core.hooksPath", GIT_HOOKS, env=self.env)

    def push(self, remote, marker):
        return git(self.clone, "push", remote, "main", env=clean_env(self.scratch, marker), check=False)

    def test_refuses_origin(self):
        result = self.push("origin", marker=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Push through: git push no-mistakes", result.stderr)

    def test_allows_the_gate(self):
        result = self.push("no-mistakes", marker=False)
        self.assertEqual(result.returncode, 0, result.stderr)

    def push_refs(self, remote, *refs, marker=False):
        return git(self.clone, "push", remote, *refs, env=clean_env(self.scratch, marker), check=False)

    def test_allows_release_tags_to_origin_and_nothing_else(self):
        # PLS-565 option B, piece 1: the upload step pushes the tags of an uploaded build, only tags.
        git(self.clone, "tag", "-a", "v0.2.0-b1.1", "-m", "x", env=self.env)
        git(self.clone, "tag", "-a", "v0.2.0", "-m", "x", env=self.env)
        git(self.clone, "tag", "-a", "nightly-1", "-m", "x", env=self.env)
        origin = os.path.join(self.scratch, "origin.git")
        result = self.push_refs("origin", "refs/tags/v0.2.0-b1.1", "refs/tags/v0.2.0")
        self.assertEqual(result.returncode, 0, result.stderr)
        for refs in (("refs/tags/nightly-1",), ("main",), ("refs/tags/v0.2.0-b1.1", "main"),
                     ("HEAD:refs/tags/v9.9.9-b1.1",), ("--delete", "refs/tags/v0.2.0")):
            result = self.push_refs("origin", *refs)
            self.assertNotEqual(result.returncode, 0, refs)
            self.assertIn("Push through: git push no-mistakes", result.stderr)
        tags = git(None, "--git-dir", origin, "tag", env=self.env).stdout.split()
        self.assertEqual(sorted(tags), ["v0.2.0", "v0.2.0-b1.1"])
        published = git(None, "--git-dir", origin, "rev-parse", "refs/tags/v0.2.0", env=self.env).stdout
        git(self.clone, "tag", "-f", "-a", "v0.2.0", "-m", "rewritten", env=self.env)
        result = self.push_refs("origin", "--force", "refs/tags/v0.2.0")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Push through: git push no-mistakes", result.stderr)
        self.assertEqual(git(None, "--git-dir", origin, "rev-parse", "refs/tags/v0.2.0", env=self.env).stdout, published)

    def test_refuses_a_gate_agent_tag_push_to_origin(self):
        git(self.clone, "tag", "-a", "v0.2.0-b1.1", "-m", "x", env=self.env)
        result = self.push_refs("origin", "refs/tags/v0.2.0-b1.1", marker=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("gate agent", result.stderr)

    def test_refuses_a_gate_agent_even_toward_the_gate(self):
        result = self.push("no-mistakes", marker=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("gate agent", result.stderr)

    def test_a_crewmate_commits_as_before(self):
        write(os.path.join(self.clone, "README.md"), "change\n")
        result = git(self.clone, "commit", "-qam", "fix: change", env=self.env, check=False)
        self.assertEqual(result.returncode, 0, result.stderr)


class StrayOutput(Scratch):
    """The project's .gitignore in a run worktree: output an agent leaves there stays off the branch.

    After each agent turn the gate looks at git status --porcelain and, when it lists anything,
    stages with git add -A and commits with hooks turned off (no-mistakes 1.111,
    commitAgentFixesWithResult and stagePipelineChanges). In one run here the test step's
    evidence agent ran xcodebuild ... test 2>&1 | tee test_output.log in the run worktree, and
    the document step, which changed nothing, then committed that log alone as its fix, local
    paths and all. Only .gitignore, which every run worktree checks out with the branch, keeps
    such files out of git status and git add -A.
    """

    def setUp(self):
        super().setUp()
        shutil.copy(os.path.join(REPO, ".gitignore"), os.path.join(self.run_dir, ".gitignore"))
        git(self.run_dir, "add", ".gitignore", env=self.env)
        git(self.run_dir, "commit", "-qm", "chore: the project's ignore rules", env=self.env)
        self.start = self.head()

    def head(self):
        return git(self.run_dir, "rev-parse", "HEAD", env=self.env).stdout.strip()

    def leave_xcodebuild_output(self):
        """The evidence agent's log, written as it wrote it, and what xcodebuild writes into the
        worktree when an agent points -resultBundlePath or -derivedDataPath there."""
        log = ("Command line invocation:\n"
               "    xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup"
               " -only-testing:PraiseLineupTests/ProgressRingTests test\n\n** TEST SUCCEEDED **\n")
        subprocess.run(["sh", "-c", "tee test_output.log >/dev/null"], input=log, text=True,
                       cwd=self.run_dir, check=True)
        for path in ("ProgressRing.xcresult/Info.plist",
                     "build/Logs/Test/Test-PraiseLineup-2026.11.09_8-24-48-+0100.xcresult/Info.plist",
                     "build/Build/Products/Debug-iphonesimulator/PraiseLineup.app/Info.plist",
                     "DerivedData/PraiseLineup-fsduhvzwplvdxhdlfrlpciokijqr/Logs/Build/LogStoreManifest.plist"):
            os.makedirs(os.path.dirname(os.path.join(self.run_dir, path)), exist_ok=True)
            write(os.path.join(self.run_dir, path), "<plist/>\n")

    def gate_commit(self, message):
        """The gate's commit after an agent turn. Returns the committed paths, or None when the
        gate finds nothing to commit."""
        if not git(self.run_dir, "status", "--porcelain", env=self.env).stdout.strip():
            return None
        git(self.run_dir, "add", "-A", env=self.env)
        no_hooks = tempfile.mkdtemp(dir=self.scratch)
        git(self.run_dir, "-c", "core.hooksPath=" + no_hooks, "commit", "--no-verify", "-qm", message, env=self.env)
        return sorted(git(self.run_dir, "show", "--name-only", "--format=", "HEAD", env=self.env).stdout.split())

    def test_a_step_that_changed_nothing_commits_nothing(self):
        self.leave_xcodebuild_output()
        self.assertIsNone(self.gate_commit("fix(document): Progress ring count documented in README"))
        self.assertEqual(self.head(), self.start)

    def test_an_agent_fix_is_committed_without_the_output_beside_it(self):
        self.leave_xcodebuild_output()
        os.makedirs(os.path.join(self.run_dir, "ios", "PraiseLineupTests"))
        write(os.path.join(self.run_dir, "ios", "PraiseLineupTests", "ProgressRingTests.swift"), "import Testing\n")
        write(os.path.join(self.run_dir, "README.md"), "scratch, fixed\n")
        self.assertEqual(self.gate_commit("fix(test): add the progress ring test"),
                         ["README.md", "ios/PraiseLineupTests/ProgressRingTests.swift"])


if __name__ == "__main__":
    unittest.main()
