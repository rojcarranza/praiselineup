#!/usr/bin/env python3
"""The git lookups the gate agent guard makes, and the refusal of a call it could not check.

gate-agent-guard.py and gate_files.py ask git which repository a folder is in, where its hooks are, whether
a merge or rebase waits for its commit, and what an alias runs. Each lookup had a 5-second time limit, and
a lookup that gave up or failed read as "not the gate's repository" or "no alias". On a Mac at load average
850 a gate run's check of the guard then let a python3 heredoc write the gate's pre-push hook, and with git
failing every write to a gate hook went through. So a lookup has no time limit of its own, and one git
cannot answer raises Unchecked, which the guard refuses as a call it could not check. The guard's own
deadline (DEADLINE in gate-agent-guard.py) bounds the wait, before Claude Code's limit for the hook in
.claude/settings.json cancels it and lets the call through.
"""

import os
import subprocess


class Unchecked(Exception):
    """A git lookup the guard needs failed, or the guard ran out of time, so it cannot tell what a call does.

    gate-agent-guard.py refuses the call with REFUSAL. It is no OSError or ValueError, so no handler for those
    in the guard catches it on its way out.
    """


REFUSAL = (
    "Refused by .claude/hooks/gate-agent-guard.py: the guard could not check this command ({what}), so it "
    "refuses it rather than let a commit, a push or a write to the gate's own git hooks through unchecked. "
    "Nothing was run. Run the command again; if git keeps failing, fix what it names first."
)


def lookup(args, here):
    """git with these arguments, run in `here` (None: the folder the hook runs in), or None when `here` is no
    folder yet, as one a command makes and then enters is not. Raises Unchecked when git cannot run or its
    answer cannot be read. Its messages are in English (LC_ALL=C), so outside_repository can read them."""
    if here and not os.path.isdir(here):
        return None
    try:
        return subprocess.run(["git", *args], cwd=here or None, env=dict(os.environ, LC_ALL="C"),
                              capture_output=True, text=True)
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        raise Unchecked("git %s could not run: %s" % (args[0], error)) from None


def outside_repository(result):
    """True when git answered that the folder is in no repository at all."""
    return result.returncode == 128 and "not a git repository" in result.stderr


def failed(result, here):
    """Unchecked naming a lookup git answered with an error, and the first line of its answer."""
    lines = (result.stderr or result.stdout).strip().splitlines()
    return Unchecked("git %s failed in %s: %s" % (result.args[1], here or "the hook's folder",
                                                   lines[0] if lines else "exit code %d" % result.returncode))
