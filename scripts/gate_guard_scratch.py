#!/usr/bin/env python3
"""Scratch repositories and helpers for the push hook's tests (scripts/test_gate_guard_clone.py)."""

import os
import shutil
import subprocess
import tempfile
import unittest

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GIT_HOOKS = os.path.join(REPO, ".githooks")


def clean_env(scratch):
    """The environment of a process the test starts: no ambient git state."""
    env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
    env.update({
        "GIT_CONFIG_GLOBAL": os.devnull,
        "GIT_CONFIG_NOSYSTEM": "1",
        "GIT_AUTHOR_NAME": "Test", "GIT_AUTHOR_EMAIL": "test@example.com",
        "GIT_COMMITTER_NAME": "Test", "GIT_COMMITTER_EMAIL": "test@example.com",
    })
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
    """A scratch folder, removed after each test, and the clean environment to run git in."""

    def setUp(self):
        self.scratch = os.path.realpath(tempfile.mkdtemp(prefix="push-hook-"))
        self.addCleanup(shutil.rmtree, self.scratch, True)
        self.env = clean_env(self.scratch)
