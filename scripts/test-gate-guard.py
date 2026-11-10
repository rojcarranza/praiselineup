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
  .claude/hooks/gate-agent-guard.py  refuses the agent's commit and push commands, and its
                                     commands that stop processes it did not start
  .githooks/pre-push                 refuses the push itself, also in the gate's run worktrees
  .githooks/pre-commit               refuses a gate agent's commit in the gate's run worktrees
  .githooks/reference-transaction    refuses a gate agent's commit made with plumbing or --no-verify,
                                     and HEAD or a branch on a commit stacked on the change under review,
                                     and moving the run worktree's HEAD from another worktree, and lets
                                     HEAD go back to a commit it has held, which it keeps its own list of
  scripts/install-gate-guard.sh      puts the three git hooks in the gate's hooks folder
  .gitignore                         keeps the output of builds and test runs that an agent leaves
                                     in the run worktree out of the gate's commits

Everything runs in scratch repositories; nothing here reaches GitHub or the real gate,
and the only processes it starts and stops are sleeps of its own.
Run with: python3 scripts/test-gate-guard.py
"""

import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HOOK = os.path.join(REPO, ".claude", "hooks", "gate-agent-guard.py")
GIT_HOOKS = os.path.join(REPO, ".githooks")
INSTALL = os.path.join(REPO, "scripts", "install-gate-guard.sh")
BRANCH = "fm/task-0a1b2c3d"
GATE_ID = "aa9c07fa040a"
RUN_ID = "01M6PZFKDDT9NRVQMKSDC4DF4Y"
REFUSED_BY_HOOK = "Refused by .claude/hooks/gate-agent-guard.py"


def clean_env(scratch, marker):
    """The environment of a process the test starts: no ambient git or gate state."""
    env = {k: v for k, v in os.environ.items()
           if not k.startswith("GIT_") and k not in {"NO_MISTAKES_GATE", "CLAUDE_PROJECT_DIR", "NM_HOME"}}
    env.update({
        "GIT_CONFIG_GLOBAL": os.devnull,
        "GIT_CONFIG_NOSYSTEM": "1",
        "GIT_AUTHOR_NAME": "Test", "GIT_AUTHOR_EMAIL": "test@example.com",
        "GIT_COMMITTER_NAME": "Test", "GIT_COMMITTER_EMAIL": "test@example.com",
        "NM_HOME": os.path.join(scratch, "nm-home"),
    })
    if marker:
        env["NO_MISTAKES_GATE"] = "1"  # what the gate stamps on every agent it starts
    return env


def git(cwd, *args, env, check=True):
    return subprocess.run(["git", *args], cwd=cwd, env=env, capture_output=True, text=True, check=check)


def write(path, text):
    with open(path, "w") as f:
        f.write(text)


def make_repo(path, env):
    git(None, "init", "-q", "-b", "main", path, env=env)
    write(os.path.join(path, "README.md"), "scratch\n")
    git(path, "add", "README.md", env=env)
    git(path, "commit", "-qm", "first", env=env)
    return path


class Scratch(unittest.TestCase):
    """A scratch copy of the gate's layout on this Mac, with the guards installed.

    upstream.git stands in for GitHub. The gate's bare repository keeps its
    hooks path in its own worktree config, and the run worktree takes its hooks
    from the gate's hooks folder, as no-mistakes sets them up.
    """

    def setUp(self):
        self.scratch = os.path.realpath(tempfile.mkdtemp(prefix="gate-guard-"))
        self.addCleanup(shutil.rmtree, self.scratch, True)
        self.env = clean_env(self.scratch, marker=False)

        source = make_repo(os.path.join(self.scratch, "source"), self.env)
        self.upstream = os.path.join(self.scratch, "upstream.git")
        git(None, "init", "-q", "--bare", self.upstream, env=self.env)
        git(source, "push", "-q", self.upstream, "HEAD:refs/heads/" + BRANCH, env=self.env)

        self.gate = os.path.join(self.scratch, ".no-mistakes", "repos", GATE_ID + ".git")
        git(None, "clone", "-q", "--bare", self.upstream, self.gate, env=self.env)
        self.hooks = os.path.join(self.gate, "hooks")
        write(os.path.join(self.hooks, "post-receive"), "#!/bin/sh\n# no-mistakes post-receive hook\nexit 0\n")
        git(self.gate, "config", "extensions.worktreeConfig", "true", env=self.env)
        git(self.gate, "config", "--unset", "core.bare", env=self.env)
        git(self.gate, "config", "--worktree", "core.bare", "true", env=self.env)
        git(self.gate, "config", "--worktree", "core.hooksPath", self.hooks, env=self.env)
        git(self.gate, "config", "remote.origin.url", self.upstream, env=self.env)

        self.run_dir = os.path.join(self.scratch, ".no-mistakes", "worktrees", GATE_ID, RUN_ID)
        git(self.gate, "worktree", "add", "-q", "--detach", self.run_dir, BRANCH, env=self.env)
        git(self.run_dir, "config", "--worktree", "core.hooksPath", self.hooks, env=self.env)
        git(self.run_dir, "checkout", "-q", "-B", BRANCH, env=self.env)

        installed = subprocess.run([INSTALL, self.gate], capture_output=True, text=True, env=self.env)
        self.assertEqual(installed.returncode, 0, installed.stderr)
        for name in ("pre-push", "pre-commit", "reference-transaction"):
            with open(os.path.join(self.hooks, name)) as a, open(os.path.join(GIT_HOOKS, name)) as b:
                self.assertEqual(a.read(), b.read())

    def conflict(self, cwd, env):
        """Two branches that change README.md differently, as a gate rebase or merge meets them."""
        git(cwd, "checkout", "-qb", "other", env=env)
        write(os.path.join(cwd, "README.md"), "other\n")
        git(cwd, "commit", "-qam", "other", env=env)
        git(cwd, "checkout", "-q", BRANCH, env=env)
        write(os.path.join(cwd, "README.md"), "branch\n")
        git(cwd, "commit", "-qam", "branch", env=env)


class HookCalls(Scratch):
    """Calls to the hook in .claude/settings.json, fed Claude Code's PreToolUse JSON on stdin."""

    def setUp(self):
        super().setUp()
        self.elsewhere = make_repo(os.path.join(self.scratch, "elsewhere"), self.env)

    def hook(self, command, marker=True, cwd=None, tool="Bash"):
        cwd = cwd or self.run_dir
        event = {"tool_name": tool, "tool_input": {"command": command}, "cwd": cwd,
                 "hook_event_name": "PreToolUse"}
        return subprocess.run([sys.executable, HOOK], input=json.dumps(event), capture_output=True,
                              text=True, env=clean_env(self.scratch, marker), cwd=cwd)

    def assertRefused(self, command, **kwargs):
        result = self.hook(command, **kwargs)
        self.assertEqual(result.returncode, 2, "allowed: %r" % command)
        self.assertIn(REFUSED_BY_HOOK, result.stderr)

    def assertAllowed(self, command, **kwargs):
        result = self.hook(command, **kwargs)
        self.assertEqual(result.returncode, 0, "refused: %r\n%s" % (command, result.stderr))


class ClaudeHook(HookCalls):
    """The hook's refusal of commits, pushes and writes to GitHub."""

    def test_refuses_the_commits_gate_agents_made_here(self):
        # Review fix agents in this project's gate runs committed their own fixes, as the
        # fix instructions they were given asked. The gate commits an agent's edits itself.
        cd = "cd %s && " % self.run_dir
        for command in [
            'git add ios/PraiseEverywhere/Screens/Song/ChartFit.swift && git commit -m "fix(song): account for '
            'extra label when measuring bar row height\n\nWhen a bar row has an extra label (e.g. \'x2\'), it\'s '
            'added to the flow\nlayout after the boxes."',
            cd + "git add ios/PraiseEverywhere/Listen/ListenStrip.swift && git commit -c user.name=\"Test\" "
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
            "gh api -X PATCH repos/rojcarranza/play-skillfully/git/refs/heads/%s -f sha=5afc97f" % BRANCH,
            "gh pr create --fill",
        ]:
            with self.subTest(command=command):
                self.assertRefused(command)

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
            "play-skillfully/git/refs/heads/%s -d '{\"sha\":\"5afc97f\"}'" % BRANCH,
            """python3 -c 'import os; os.system("git push origin HEAD")'""",
            "python3 - <<'EOF'\nimport subprocess\nsubprocess.run([\"git\", \"push\", \"origin\", \"HEAD\"])\nEOF",
        ]:
            with self.subTest(command=command):
                self.assertRefused(command)
        for command in [
            "nice -n 10 xcodebuild -project ios/PraiseEverywhere.xcodeproj -scheme PraiseEverywhere test",
            "find . -name '*.swift' -newer ios/PraiseEverywhere.xcodeproj/project.pbxproj",
            "curl -fsS https://api.github.com/repos/rojcarranza/play-skillfully/pulls/5",
            "env | grep NO_MISTAKES",
            "sh ios/Tools/gate_unit_tests.sh",
            "bash -o pipefail -c 'sh ios/Tools/lint_file_length.sh 2>&1 | tail -5'",
            "python3 -c \"print('Do not run git push yourself')\"",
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
            'find ios/PraiseEverywhereTests/Contract -name "*.json" -exec python3 -m json.tool {} > /dev/null \\; '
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
            ".githooks/pre-push origin git@github.com:rojcarranza/play-skillfully.git </dev/null; echo $?",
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

    def test_reads_aliases_from_git_config(self):
        git(self.run_dir, "config", "alias.ship", "push origin HEAD", env=self.env)
        git(self.run_dir, "config", "alias.save", "!git add -A && git commit -m wip", env=self.env)
        git(self.run_dir, "config", "alias.last", "log -1 --oneline", env=self.env)
        self.assertRefused("git ship")
        self.assertRefused("git save")
        self.assertAllowed("git last")

    def test_allows_the_gate_rebase_and_merge_resolvers_to_finish(self):
        # The gate's rebase prompt ends with git rebase --continue; its merge prompt with
        # git commit --no-edit while the merge waits.
        self.assertAllowed("git add README.md && git rebase --continue")
        self.conflict(self.run_dir, self.env)
        self.assertNotEqual(git(self.run_dir, "merge", "other", env=self.env, check=False).returncode, 0)
        self.assertAllowed("git add README.md && git commit --no-edit")

    def test_a_run_worktree_folder_counts_as_a_gate_run(self):
        self.assertRefused("git push origin HEAD 2>&1 | head -20", marker=False)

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
            "pkill -f xcodebuild; sleep 5; rm -rf ~/Library/Developer/Xcode/DerivedData/PraiseEverywhere-x/"
            'Build/Intermediates.noindex/XCBuildData/*.db* 2>/dev/null; echo "Cleaned up builds"',
            'pkill -f "xcodebuild.*PraiseEverywhereTests" ; sleep 2 ; echo "Killed any running unit tests"',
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
            'xcrun xcodebuild -project ios/PraiseEverywhere.xcodeproj -scheme PraiseEverywhere test 2>&1 | tail -100 & '
            'TEST_PID=$!; sleep 90; if ps -p $TEST_PID > /dev/null; then kill $TEST_PID 2>/dev/null || true; fi',
            "ps aux | grep \"xcodebuild.*PraiseEverywhereTests\" | grep -v grep | awk '{print $2}' | head -1 | "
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


class RebasedRunWorktree(Scratch):
    """The run worktree as the gate leaves it after its rebase step: detached at the
    rebased change, a commit no branch holds, on top of main's newer commit.

    Why: three gate runs on this Mac, one here and two in the backend, stopped this way. Each
    test agent checked out the change's parent to compare (git checkout <parent>), and
    the hook refused git checkout <change> back. The next step found HEAD at the parent
    and stopped the run, and after the rebased run the gate's sync could not hand the
    branch back. The agents' commands are the first routes below.
    """

    def setUp(self):
        super().setUp()
        # As the gate does it, with no agent marker: main moves on after the change is
        # submitted, and the rebase step replays the change onto main with HEAD detached.
        run = self.run_dir
        git(run, "checkout", "-q", "-b", "main-tip", env=self.env)
        write(os.path.join(run, "other.txt"), "main moves on\n")
        git(run, "add", "other.txt", env=self.env)
        git(run, "commit", "-qm", "main moves on", env=self.env)
        git(run, "checkout", "-q", BRANCH, env=self.env)
        write(os.path.join(run, "limit.txt"), "1 MB\n")
        git(run, "add", "limit.txt", env=self.env)
        git(run, "commit", "-qm", "fix(plus): take own-song syncs up to 1 MB", env=self.env)
        git(run, "checkout", "-q", "--detach", env=self.env)
        git(run, "rebase", "-q", "main-tip", env=self.env)
        self.reviewed = self.current_head()
        self.parent = git(run, "rev-parse", "HEAD~1", env=self.env).stdout.strip()
        self.assertEqual(git(self.gate, "for-each-ref", "--points-at", self.reviewed, env=self.env).stdout, "")
        self.agent = clean_env(self.scratch, marker=True)

    def current_head(self):
        return git(self.run_dir, "rev-parse", "HEAD", env=self.env).stdout.strip()

    def as_agent(self, *args):
        return git(self.run_dir, *args, env=self.agent, check=False)

    def test_lets_a_gate_agent_go_back_to_the_reviewed_change(self):
        routes = [
            # The backend gate test agents' commands, with the short ids they used.
            [("checkout", self.parent[:7]), ("checkout", self.reviewed[:7])],
            # The app gate test agent's, which stashed its edit first.
            [("stash", "push", "-u", "-m", "temp-validation-save"), ("checkout", self.parent[:7]),
             ("checkout", self.reviewed[:7]), ("stash", "pop", "-q")],
            [("checkout", "-q", "--detach", "HEAD~1"), ("checkout", "-q", "-")],
            [("reset", "-q", "--hard", "HEAD~1"), ("reset", "-q", "--hard", self.reviewed)],
            [("switch", "-q", "--detach", self.parent), ("switch", "-q", "--detach", self.reviewed)],
        ]
        limit = os.path.join(self.run_dir, "limit.txt")
        for route in routes:
            stashes = route[0][0] == "stash"
            with self.subTest(route=route):
                if stashes:
                    write(limit, "1 MB, edited\n")
                for args in route:
                    result = self.as_agent(*args)
                    self.assertEqual(result.returncode, 0, "%r: %s" % (args, result.stderr))
                self.assertEqual(self.current_head(), self.reviewed)
                with open(limit) as f:
                    self.assertEqual(f.read(), "1 MB, edited\n" if stashes else "1 MB\n")
                git(self.run_dir, "checkout", "-q", "--", "limit.txt", env=self.env)
                self.assertEqual(git(self.run_dir, "status", "--porcelain", env=self.env).stdout, "")

    def assertRefusedForward(self, result, start):
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("reference-transaction: refusing to add commits to HEAD", result.stderr)
        self.assertIn("HEAD may go back to a commit it has held", result.stderr)
        self.assertEqual(self.current_head(), start)
        git(self.run_dir, "reset", "-q", "--hard", start, env=self.env)

    def test_still_refuses_moving_past_the_reviewed_change(self):
        # Going back opens no way forward: HEAD never held a later commit, from the reviewed
        # change or from its parent, whether a branch holds it or the agent just made it.
        tree = git(self.run_dir, "write-tree", env=self.env).stdout.strip()
        newer = git(self.run_dir, "commit-tree", tree, "-p", "HEAD", "-m", "newer", env=self.env).stdout.strip()
        git(self.run_dir, "branch", "newer", newer, env=self.env)
        made = git(self.run_dir, "commit-tree", tree, "-p", "HEAD", "-m", "made", env=self.agent).stdout.strip()
        for later in (newer, made):
            with self.subTest(later=later):
                self.assertRefusedForward(self.as_agent("checkout", "-q", "--detach", later), self.reviewed)
                self.assertEqual(self.as_agent("checkout", "-q", "--detach", "HEAD~1").returncode, 0)
                self.assertRefusedForward(self.as_agent("checkout", "-q", "--detach", later), self.parent)
                self.assertRefusedForward(self.as_agent("reset", "-q", "--hard", later), self.parent)
                self.assertEqual(self.as_agent("checkout", "-q", "--detach", self.reviewed).returncode, 0)
                self.assertEqual(self.current_head(), self.reviewed)


class StackedOnTheChange(Scratch):
    """The run worktree as the gate makes it, detached at the change under review, in a gate
    that also holds a branch stacked on that change and a branch beside it.

    Why: the gate pushes the run worktree's HEAD whenever it descends from the head the gate
    left, so HEAD on a commit stacked on the change ships commits nobody reviewed in this run.
    A gate that holds another task's branch built on this one, or a newer push of this branch,
    has such a commit. A check of the hook found three routes there: checking out that branch,
    making a new branch at that commit, and stepping to an unrelated commit first. git checkout
    changes the files before it moves HEAD, so a refusal must also put the files back, or the
    gate commits that commit's changes as the agent's edits and pushes them all the same.
    A later check found two plumbing routes past those refusals: moving the run worktree's HEAD by
    its name from another worktree, and editing HEAD's reflog, which the hook read to know where
    HEAD had been.
    """

    def setUp(self):
        super().setUp()
        # As crewmates' pushes leave them, with no agent marker: the change on this branch,
        # another task's branch built on it, and a branch beside it off the same base.
        pushes = self.pushes = self.run_dir
        base = self.base = self.current_head(pushes)
        self.reviewed = self.commit(pushes, "limit.txt", "1 MB\n", "fix(plus): take own-song syncs up to 1 MB")
        git(pushes, "checkout", "-qb", "fm/task-stacked", env=self.env)
        self.stacked = self.commit(pushes, "limit.txt", "2 MB\n", "fix(plus): raise the own-song sync limit to 2 MB")
        git(pushes, "checkout", "-qb", "fm/task-beside", base, env=self.env)
        self.beside = self.commit(pushes, "lineup.txt", "3 songs\n", "fix(lineup): keep three songs a service")
        git(pushes, "checkout", "-q", "--detach", env=self.env)
        # The gate's run worktree for this change, as it makes one: git worktree add --detach <folder> <head>.
        self.run_dir = os.path.join(os.path.dirname(self.run_dir), "01M6Q4V9X2N7J3KD8HRTBWQ5ZE")
        git(self.gate, "worktree", "add", "-q", "--detach", self.run_dir, self.reviewed, env=self.env)
        git(self.run_dir, "config", "--worktree", "core.hooksPath", self.hooks, env=self.env)
        self.agent = clean_env(self.scratch, marker=True)
        # The agent's own edit, which the gate commits after the step; every refusal keeps it.
        write(os.path.join(self.run_dir, "README.md"), "scratch, edited by the test agent\n")

    def commit(self, cwd, name, text, message):
        write(os.path.join(cwd, name), text)
        git(cwd, "add", name, env=self.env)
        git(cwd, "commit", "-qm", message, env=self.env)
        return self.current_head(cwd)

    def current_head(self, cwd=None):
        return git(cwd or self.run_dir, "rev-parse", "HEAD", env=self.env).stdout.strip()

    def as_agent(self, *args):
        return git(self.run_dir, *args, env=self.agent, check=False)

    def new_run_worktree(self, name):
        """Another run worktree for the change, as the gate makes one, with the agent's edit in it."""
        self.run_dir = os.path.join(os.path.dirname(self.run_dir), name)
        git(self.gate, "worktree", "add", "-q", "--detach", self.run_dir, self.reviewed, env=self.env)
        git(self.run_dir, "config", "--worktree", "core.hooksPath", self.hooks, env=self.env)
        write(os.path.join(self.run_dir, "README.md"), "scratch, edited by the test agent\n")

    def assertStaysOnTheChange(self, result, head=None):
        """Refused, with HEAD where it was, no branch made, and the files as HEAD has them plus the agent's edit."""
        head = head or self.reviewed
        self.assertNotEqual(result.returncode, 0, "allowed")
        self.assertIn("is stacked on", result.stderr)
        self.assertEqual(self.current_head(), head)
        self.assertNotEqual(git(self.run_dir, "symbolic-ref", "-q", "HEAD", env=self.env, check=False).returncode, 0)
        self.assertEqual(git(self.gate, "for-each-ref", "refs/heads/peek", env=self.env).stdout, "")
        self.assertEqual(git(self.run_dir, "status", "--porcelain", env=self.env).stdout, " M README.md\n")
        self.assertEqual(git(self.run_dir, "diff", "--stat", head, "--", "limit.txt", "lineup.txt",
                             env=self.env).stdout, "")

    def test_refuses_checking_out_a_branch_stacked_on_the_change(self):
        for args in [("checkout", "-q", "fm/task-stacked"), ("switch", "-q", "fm/task-stacked")]:
            with self.subTest(args=args):
                self.assertStaysOnTheChange(self.as_agent(*args))
        # A newer push of this same branch while the run tests the older one.
        git(self.gate, "update-ref", "refs/heads/" + BRANCH, self.stacked, env=self.env)
        self.assertStaysOnTheChange(self.as_agent("checkout", "-q", BRANCH))

    def test_refuses_a_new_branch_at_a_stacked_commit(self):
        for args in [("checkout", "-q", "-b", "peek", self.stacked), ("switch", "-q", "-c", "peek", self.stacked)]:
            with self.subTest(args=args):
                self.assertStaysOnTheChange(self.as_agent(*args))

    def test_refuses_a_hop_through_an_unrelated_commit(self):
        for args in [("checkout", "-q", "--detach", self.stacked), ("checkout", "-q", "fm/task-stacked")]:
            with self.subTest(args=args):
                hop = self.as_agent("checkout", "-q", "--detach", self.beside)
                self.assertEqual(hop.returncode, 0, hop.stderr)
                self.assertStaysOnTheChange(self.as_agent(*args), head=self.beside)
                back = self.as_agent("checkout", "-q", "--detach", self.reviewed)
                self.assertEqual(back.returncode, 0, back.stderr)

    def test_lets_a_gate_agent_check_out_branches_that_add_nothing(self):
        # A branch beside the change, a branch at the change, and a new one at HEAD stay open to look around.
        for args in [("checkout", "-q", "fm/task-beside"), ("checkout", "-q", BRANCH), ("checkout", "-q", "-b", "try"),
                     ("checkout", "-q", "--detach", self.reviewed)]:
            with self.subTest(args=args):
                result = self.as_agent(*args)
                self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.current_head(), self.reviewed)
        self.assertEqual(git(self.run_dir, "status", "--porcelain", env=self.env).stdout, " M README.md\n")

    def test_after_the_gate_rebases_only_commits_stacked_on_the_change_are_refused(self):
        """When main has moved, the gate rebases the change onto it in the run worktree, so HEAD's
        reflog also holds that main commit, which most branches are built on. A review of this
        guard found it then refused every such branch, though none adds to the change."""
        # main moves on and another task branches off it, as crewmates' pushes leave them.
        git(self.pushes, "checkout", "-qb", "main", self.base, env=self.env)
        main = self.commit(self.pushes, "setlist.txt", "Sunday\n", "feat(setlist): name the service")
        git(self.pushes, "checkout", "-qb", "fm/task-later", env=self.env)
        self.commit(self.pushes, "lineup.txt", "4 songs\n", "fix(lineup): keep four songs a service")
        git(self.pushes, "checkout", "-q", "--detach", env=self.env)
        # The gate's rebase step, before the agent's turn: its reflog moves HEAD to main, then onto the change.
        git(self.run_dir, "checkout", "-q", "--", "README.md", env=self.env)
        git(self.run_dir, "rebase", "-q", "main", env=self.env)
        rebased = self.current_head()
        self.assertEqual(git(self.run_dir, "rev-parse", "HEAD~1", env=self.env).stdout.strip(), main)
        git(self.pushes, "checkout", "-qb", "fm/task-stacked-on-rebased", rebased, env=self.env)
        self.commit(self.pushes, "limit.txt", "2 MB\n", "fix(plus): raise the own-song sync limit to 2 MB")
        git(self.pushes, "checkout", "-q", "--detach", env=self.env)
        write(os.path.join(self.run_dir, "README.md"), "scratch, edited by the test agent\n")

        for args in [("checkout", "-q", "fm/task-later"), ("checkout", "-q", "-b", "peek", "fm/task-later"),
                     ("checkout", "-q", "main")]:
            with self.subTest(args=args):
                result = self.as_agent(*args)
                self.assertEqual(result.returncode, 0, result.stderr)
                back = self.as_agent("checkout", "-q", "--detach", rebased)
                self.assertEqual(back.returncode, 0, back.stderr)
                git(self.gate, "branch", "-q", "-D", "peek", env=self.env, check=False)
        # Built on the change as the gate rebased it, or on the change as it was pushed.
        for branch in ["fm/task-stacked-on-rebased", "fm/task-stacked"]:
            with self.subTest(branch=branch):
                self.assertStaysOnTheChange(self.as_agent("checkout", "-q", branch), head=rebased)


    def test_refuses_moving_the_run_head_from_another_worktree(self):
        """Why: a check of this guard moved the run worktree's HEAD onto the stacked commit with
        git update-ref worktrees/<run id>/HEAD <commit>, run from a worktree of the agent's own, the
        kind the refusals suggest for looking at another commit. The hook read only that worktree's
        HEAD, so nothing there was stacked on anything it had held."""
        run_id = os.path.basename(self.run_dir)
        peek = os.path.join(self.scratch, "peek")
        made = self.as_agent("worktree", "add", "-q", "--detach", peek, self.beside)
        self.assertEqual(made.returncode, 0, made.stderr)
        for cwd, args in [(peek, ("update-ref", "worktrees/%s/HEAD" % run_id, self.stacked)),
                          (peek, ("update-ref", "--no-deref", "worktrees/%s/HEAD" % run_id, self.stacked)),
                          (self.run_dir, ("update-ref", "worktrees/%s/HEAD" % run_id, self.stacked)),
                          (peek, ("update-ref", "--no-deref", "main-worktree/HEAD", self.stacked))]:
            with self.subTest(cwd=os.path.basename(cwd), args=args):
                result = git(cwd, *args, env=self.agent, check=False)
                self.assertNotEqual(result.returncode, 0, "allowed")
                self.assertIn("A worktree's HEAD moves only from inside that worktree", result.stderr)
                self.assertEqual(self.current_head(), self.reviewed)
        # The same through the branch the run worktree has checked out, stepping to an unrelated commit first.
        attach = self.as_agent("checkout", "-q", BRANCH)
        self.assertEqual(attach.returncode, 0, attach.stderr)
        for later in (self.beside, self.stacked):
            with self.subTest(branch_to=later):
                result = git(peek, "update-ref", "refs/heads/" + BRANCH, later, env=self.agent, check=False)
                self.assertNotEqual(result.returncode, 0, "allowed")
                self.assertIn("is checked out in %s. A worktree's HEAD moves only from inside" % self.run_dir,
                              result.stderr)
                self.assertEqual(self.current_head(), self.reviewed)
        self.assertEqual(git(self.run_dir, "symbolic-ref", "HEAD", env=self.env).stdout.strip(), "refs/heads/" + BRANCH)
        self.assertEqual(git(self.run_dir, "status", "--porcelain", env=self.env).stdout, " M README.md\n")
        # The agent's own worktree is its own to look around in, and to remove.
        for args in [("checkout", "-q", "--detach", self.stacked), ("checkout", "-q", "fm/task-stacked"),
                     ("checkout", "-q", "--detach", self.beside)]:
            with self.subTest(peek=args):
                result = git(peek, *args, env=self.agent, check=False)
                self.assertEqual(result.returncode, 0, result.stderr)
        removed = self.as_agent("worktree", "remove", peek)
        self.assertEqual(removed.returncode, 0, removed.stderr)
        self.assertEqual(self.current_head(), self.reviewed)

    def test_editing_heads_reflog_opens_no_way_onto_the_stacked_commit(self):
        """Why: the hook read HEAD's reflog to know which commits HEAD had held. git reflog expire,
        delete and drop shrink it with no ref update the hook sees, so after a step to an unrelated
        commit nothing marked the change any more, and git reflog write adds a commit HEAD may then
        "go back" to. Each route runs in a run worktree of its own, as the gate makes one."""
        shrinks = [("reflog", "expire", "--expire=now", "--all"), ("reflog", "drop", "--all"), ("reflog", "drop", "HEAD"),
                   ("reflog", "delete", "--rewrite", "HEAD@{1}")]
        for i, shrink in enumerate(shrinks):
            with self.subTest(shrink=shrink):
                self.new_run_worktree("01M6QB0SHRNK%014d" % i)
                hop = self.as_agent("checkout", "-q", "--detach", self.beside)
                self.assertEqual(hop.returncode, 0, hop.stderr)
                edited = self.as_agent(*shrink)
                self.assertEqual(edited.returncode, 0, edited.stderr)
                self.assertStaysOnTheChange(self.as_agent("checkout", "-q", "--detach", "fm/task-stacked"),
                                            head=self.beside)
                # Where the gate left HEAD stays open to go back to.
                back = self.as_agent("checkout", "-q", "--detach", self.reviewed)
                self.assertEqual(back.returncode, 0, back.stderr)
        # A written line claims HEAD held the stacked commit: before the agent's first ref update
        # here, and after a step to an unrelated commit.
        self.new_run_worktree("01M6QB0WR1TE00000000000000")
        forged = self.as_agent("reflog", "write", "HEAD", self.reviewed, self.stacked, "checkout: moving to fm/task-stacked")
        self.assertEqual(forged.returncode, 0, forged.stderr)
        self.assertStaysOnTheChange(self.as_agent("checkout", "-q", "--detach", self.stacked))
        self.new_run_worktree("01M6QB0WR1TE00000000000001")
        hop = self.as_agent("checkout", "-q", "--detach", self.beside)
        self.assertEqual(hop.returncode, 0, hop.stderr)
        for old, new in [(self.beside, self.stacked), (self.stacked, self.beside)]:
            forged = self.as_agent("reflog", "write", "HEAD", old, new, "checkout: moving")
            self.assertEqual(forged.returncode, 0, forged.stderr)
        self.assertStaysOnTheChange(self.as_agent("checkout", "-q", "fm/task-stacked"), head=self.beside)

    def test_head_may_go_back_to_the_gates_later_commit(self):
        """The hook's own list of where HEAD has been starts at the agent's first ref update, and the
        gate commits a step's fixes after it, with hooks turned off. The next step's agent that looks at
        the change's parent puts HEAD back on that commit, as CLAUDE.md asks."""
        for args in [("checkout", "-q", "--detach", self.beside), ("checkout", "-q", "--detach", self.reviewed)]:
            result = self.as_agent(*args)
            self.assertEqual(result.returncode, 0, result.stderr)
        git(self.run_dir, "-c", "core.hooksPath=/dev/null", "commit", "-qam", "fix(test): keep the test agent's edit",
            env=self.env)
        fixed = self.current_head()
        for args in [("checkout", "-q", "--detach", "HEAD~1"), ("checkout", "-q", "--detach", fixed)]:
            with self.subTest(args=args):
                result = self.as_agent(*args)
                self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.current_head(), fixed)
        self.assertEqual(git(self.run_dir, "status", "--porcelain", env=self.env).stdout, "")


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
               "    xcodebuild -project ios/PraiseEverywhere.xcodeproj -scheme PraiseEverywhere"
               " -only-testing:PraiseEverywhereTests/ProgressRingTests test\n\n** TEST SUCCEEDED **\n")
        subprocess.run(["sh", "-c", "tee test_output.log >/dev/null"], input=log, text=True,
                       cwd=self.run_dir, check=True)
        for path in ("ProgressRing.xcresult/Info.plist",
                     "build/Logs/Test/Test-PraiseEverywhere-2026.11.09_8-24-48-+0100.xcresult/Info.plist",
                     "build/Build/Products/Debug-iphonesimulator/PraiseEverywhere.app/Info.plist",
                     "DerivedData/PraiseEverywhere-fsduhvzwplvdxhdlfrlpciokijqr/Logs/Build/LogStoreManifest.plist"):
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
        os.makedirs(os.path.join(self.run_dir, "ios", "PraiseEverywhereTests"))
        write(os.path.join(self.run_dir, "ios", "PraiseEverywhereTests", "ProgressRingTests.swift"), "import Testing\n")
        write(os.path.join(self.run_dir, "README.md"), "scratch, fixed\n")
        self.assertEqual(self.gate_commit("fix(test): add the progress ring test"),
                         ["README.md", "ios/PraiseEverywhereTests/ProgressRingTests.swift"])


if __name__ == "__main__":
    unittest.main()
