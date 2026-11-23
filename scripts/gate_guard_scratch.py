#!/usr/bin/env python3
"""Scratch repositories and helpers the gate guard tests share.

These are the setup, environment, and base test classes used across test-gate-guard.py,
test_gate_guard_head.py and test_gate_guard_files.py, along with the constants and utility
functions they need. HookCalls feeds the Claude hook a PreToolUse call as Claude Code would.
"""

import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(REPO, ".claude", "hooks"))
import gate_git  # noqa: E402
HOOK = os.path.join(REPO, ".claude", "hooks", "gate-agent-guard.py")
GIT_HOOKS = os.path.join(REPO, ".githooks")
INSTALL = os.path.join(REPO, "scripts", "install-gate-guard.sh")
BRANCH = "fm/task-0a1b2c3d"
GATE_ID = "aa9c07fa040a"
RUN_ID = "01M6PZFKDDT9NRVQMKSDC4DF4Y"
REFUSED_BY_HOOK = "Refused by .claude/hooks/gate-agent-guard.py"
# The guard's refusal of a call it could not check, up to the reason it names.
UNCHECKED = gate_git.REFUSAL.split("({what})")[0]
# Stands in for the pre-receive hook no-mistakes writes into its gate (internal/git/hook.go in
# no-mistakes): once its daemon admits the push, it runs hooks/pre-receive.no-mistakes-user, if there
# is one, with the push's refs on stdin and its options in GIT_PUSH_OPTION_<i>.
GATE_PRE_RECEIVE = (
    "#!/bin/sh\n# no-mistakes pre-receive hook\n"
    "GATE_DIR=$(git rev-parse --absolute-git-dir)\n"
    'USER_HOOK="$GATE_DIR/hooks/pre-receive.no-mistakes-user"\n'
    'if [ -x "$USER_HOOK" ]; then\n  exec "$USER_HOOK"\nfi\nexit 0\n'
)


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


# A stand-in for git that the hook alone runs, as git answers on a busy Mac: late, or only after the
# guard's deadline. Once it has waited, the real git answers.
STAND_IN_GIT = """#!%(python)s
import os, sys, time
time.sleep(%(delay)r)
os.execv(%(git)r, [%(git)r] + sys.argv[1:])
"""


def stand_in_git(folder, delay):
    """A folder holding a stand-in git that waits `delay` seconds, then runs the real git."""
    os.makedirs(folder)
    path = os.path.join(folder, "git")
    write(path, STAND_IN_GIT % {"python": sys.executable, "delay": delay, "git": shutil.which("git")})
    os.chmod(path, 0o755)
    return folder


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
        write(os.path.join(self.hooks, "pre-receive"), GATE_PRE_RECEIVE)
        os.chmod(os.path.join(self.hooks, "pre-receive"), 0o755)
        git(self.gate, "config", "receive.advertisePushOptions", "true", env=self.env)  # as no-mistakes init sets it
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
        for name, source in (("pre-push", "pre-push"), ("pre-commit", "pre-commit"),
                             ("reference-transaction", "reference-transaction"),
                             ("pre-receive.no-mistakes-user", "pre-receive")):
            with open(os.path.join(self.hooks, name)) as a, open(os.path.join(GIT_HOOKS, source)) as b:
                self.assertEqual(a.read(), b.read())
        with open(os.path.join(self.hooks, "pre-receive")) as f:
            self.assertEqual(f.read(), GATE_PRE_RECEIVE, "the installer must leave the gate's own pre-receive alone")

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

    def hook(self, command, marker=True, cwd=None, tool="Bash", extra=None, git=None, deadline=None):
        cwd = cwd or self.run_dir
        event = {"tool_name": tool, "tool_input": {"command": command, **(extra or {})}, "cwd": cwd,
                 "hook_event_name": "PreToolUse"}
        return subprocess.run([sys.executable, HOOK], input=json.dumps(event), capture_output=True,
                              text=True, env=self.hook_env(marker, git, deadline), cwd=cwd)

    def hook_env(self, marker, git=None, deadline=None):
        """The hook's environment; git is a folder whose stand-in git the hook runs instead of the real one,
        and deadline shortens the guard's own (PL_GATE_GUARD_DEADLINE)."""
        env = clean_env(self.scratch, marker)
        if git:
            env["PATH"] = git + os.pathsep + env.get("PATH", "")
        if deadline:
            env["PL_GATE_GUARD_DEADLINE"] = str(deadline)
        return env

    def assertRefused(self, command, **kwargs):
        result = self.hook(command, **kwargs)
        self.assertEqual(result.returncode, 2, "allowed: %r" % command)
        self.assertIn(REFUSED_BY_HOOK, result.stderr)

    def assertAllowed(self, command, **kwargs):
        result = self.hook(command, **kwargs)
        self.assertEqual(result.returncode, 0, "refused: %r\n%s" % (command, result.stderr))

    def file_tool(self, tool, tool_input, marker=True, cwd=None, git=None, deadline=None):
        """A Write/Edit/MultiEdit/NotebookEdit PreToolUse call, whose tool_input carries the path."""
        cwd = cwd or self.run_dir
        event = {"tool_name": tool, "tool_input": tool_input, "cwd": cwd, "hook_event_name": "PreToolUse"}
        return subprocess.run([sys.executable, HOOK], input=json.dumps(event), capture_output=True,
                              text=True, env=self.hook_env(marker, git, deadline), cwd=cwd)
