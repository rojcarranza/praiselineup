#!/usr/bin/env python3
"""The wrappers a no-mistakes gate agent's command can run another command behind, and how to read their options.

env, nice, sudo, timeout, xargs and the rest run the command after their own options and arguments, so
env rm -f <hook> runs rm and c=rm; env $c -f <hook> runs what $c holds. gate-agent-guard.py reads the command
a wrapper runs, and gate_variables.py the variable a wrapper runs through, both with these tables, so the
two read a wrapper's options the same way.
"""

import os

# Wrappers whose remaining arguments are another command.
WRAPPERS = {"command", "builtin", "exec", "nohup", "time", "nice", "caffeinate", "stdbuf", "env",
            "sudo", "doas", "xargs", "timeout", "gtimeout", "ionice", "taskpolicy", "arch", "chronic",
            "watch", "parallel", "flock", "unbuffer", "script"}
# Wrapper options that take no value, as in xargs -0 grep. Any other option of a wrapper is taken
# to have a value, so a flag missing here can only refuse a harmless command, never let a stop through.
WRAPPER_FLAGS = {
    "xargs": {"-0", "-o", "-p", "-r", "-t", "-x", "--null", "--no-run-if-empty", "--verbose", "--interactive", "--open-tty", "--exit"},
    "sudo": {"-A", "-B", "-b", "-E", "-e", "-H", "-i", "-K", "-k", "-l", "-N", "-n", "-P", "-S", "-s", "-V", "-v"},
    "env": {"-i", "-0", "-v", "-", "--ignore-environment", "--null"},
    "timeout": {"-f", "-p", "-v", "--foreground", "--preserve-status", "--verbose"},
    "time": {"-a", "-l", "-p", "-v"},
    "caffeinate": {"-d", "-i", "-m", "-s", "-u"},
    "command": {"-p", "-v", "-V"},
    "exec": {"-c", "-l"},
    "flock": {"-s", "-x", "-e", "-u", "-n", "-o", "-F", "--shared", "--exclusive", "--unlock", "--nonblock",
              "--close", "--no-fork", "--verbose"},
    "script": {"-a", "-d", "-e", "-k", "-p", "-q", "-r"},
    "nohup": set(),
}
# Arguments a wrapper reads before the command it runs: timeout's duration, flock's lock file, script's
# output file. A count one too high can only refuse a harmless command; one too low lets a stop through.
WRAPPER_ARGUMENTS = {"timeout": 1, "gtimeout": 1, "flock": 1, "script": 1}


def wrapper_runs(argv, i):
    """True when argv[i] is the command the wrapper argv[0] runs, not a word another command reads.

    Wrappers can run wrappers (sudo timeout -s KILL 5 pkill), so each option is read with the table
    of the wrapper it belongs to. timeout, flock and script read an argument of their own before the
    command, and -- ends a wrapper's options.
    """
    wrapper, after_option = os.path.basename(argv[0]), False
    arguments = WRAPPER_ARGUMENTS.get(wrapper, 0)
    for j in range(1, i):
        word = argv[j]
        if word.startswith("-"):
            if wrapper == "command" and word in ("-v", "-V"):
                return False  # command -v and -V only say what a name is
            after_option = word != "--" and "=" not in word and word not in WRAPPER_FLAGS.get(wrapper, ())
        elif os.path.basename(word) in WRAPPERS:
            # Another wrapper, with options and arguments of its own, even where an option's
            # value could stand, so a flag missing from WRAPPER_FLAGS never hides it.
            wrapper, after_option = os.path.basename(word), False
            arguments = WRAPPER_ARGUMENTS.get(wrapper, 0)
        elif after_option:
            after_option = False  # an option's value
        elif arguments:
            arguments -= 1  # an argument of the wrapper's own, as in timeout 5s
        elif "=" in word or word.isdigit() or word == "{}":
            pass  # a setting, a number or xargs' {}
        else:
            return False
    return True
