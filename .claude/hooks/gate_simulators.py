"""The simulator part of .claude/hooks/gate-agent-guard.py: a no-mistakes gate agent builds,
installs and tests only on its own run's simulator.

Crewmates' tasks test on their own simulators, PL-<task id> <device>, and gate runs test at the
same time on this Mac. A gate run's test agent here ran task_simulator.sh up, was told to pass
--task, found the task's branch among the gate's branches and passed that task's id. It then
built, installed and tested on the task's simulator while the task's own UI tests ran there,
and the install ended the task's app mid-test ("Application is not running"). Other gate agents
passed a task's id to task_simulator.sh up, down and delete, and pointed xcodebuild at
name=iPhone 18 Pro, a name several simulators share.

A gate run's own simulators are named PL-run <run id> <device>; task_simulator.sh up makes and
boots one and prints its id. In a gate run the hook refuses a command that would:
  - point xcodebuild's -destination at a simulator by any name but the run's own, or by the id
    of any other simulator, or at no particular simulator;
  - run a simctl subcommand on booted, all, unavailable or any simulator but the run's own, or
    create, clone or rename one under any other name;
  - pass another simulator to close_pasteboard_link.sh, keep_keys_on_screen.sh or
    compare_screenshots.sh;
  - pass --task to task_simulator.sh, or sweep with it.
It reads xcodebuild and simctl wherever they stand in a command, so a wrapper such as timeout or
with_local_server.sh hides neither. It reads the project's scripts where the command runs them:
as its first word, after a wrapper, or after sh or with_local_server.sh, so cat, cp or sed on a
script's file is not refused. A simulator given as a variable counts as the run's own
only when the same command sets it from $(sh ios/Tools/task_simulator.sh up ...) or to the id of
the run's own simulator: the agent's shell starts afresh for every command. The hook reads the
simulator's name from its record in the device set, ~/Library/Developer/CoreSimulator/Devices.
It does not read scripts or code an agent writes to a file and runs.
"""

import os
import plistlib
import re
import shlex

PREFIX = "PL-run"
UDID = re.compile(r"^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}$")
VARIABLE = re.compile(r"^\$\{?([A-Za-z_][A-Za-z0-9_]*)\}?$")
# simctl subcommands that name no simulator.
NO_DEVICE = {"list", "help", "runtime", "diagnose", "darwinup", "--version", "--help", "-h"}
# simctl subcommands whose every later argument is a simulator, and those with two simulators.
ALL_DEVICES = {"boot", "shutdown", "erase", "delete"}
TWO_DEVICES = {"pbsync", "pair"}
# simctl subcommands whose next argument after the simulator, or whose first, is a new simulator's name.
NAMES_AFTER_DEVICE = {"clone", "rename"}
SIMCTL_OPTIONS_WITH_VALUE = {"--set", "--profiles"}
# This project's scripts that act on the simulator they are given, and where its id stands among their arguments.
SCRIPTS = {"close_pasteboard_link.sh": 0, "keep_keys_on_screen.sh": 0, "compare_screenshots.sh": 1}
SHELLS = {"sh", "bash", "zsh", "dash", "ksh"}
# This project's script that runs the command after it, as a wrapper does.
PROJECT_WRAPPERS = {"with_local_server.sh"}
ASSIGNMENT = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*=")
# A wrapper's own argument, as in timeout 600 or timeout 10m.
DURATION = re.compile(r"^\d+(\.\d+)?[smhd]?$")

REFUSAL = (
    "Refused by .claude/hooks/gate-agent-guard.py: a no-mistakes gate agent builds, installs and "
    "tests only on its own run's simulator ({what}). Crewmates' tasks and other gate runs test on this "
    "Mac at the same time, and an install, a test or a shutdown on their simulator ends their app "
    "mid-test. Run `sh ios/Tools/task_simulator.sh up`, without --task (add --device \"<type>\" for "
    "another device): it makes and boots this run's own simulator, {name}, and prints its id. Pass that "
    "id to xcodebuild as -destination 'platform=iOS Simulator,id=<id>' and to simctl, written out or in "
    "a variable the same command sets with udid=$(sh ios/Tools/task_simulator.sh up). A build alone "
    "takes -destination 'generic/platform=iOS Simulator'. Run `sh ios/Tools/task_simulator.sh delete` "
    "before you finish."
)


class Refusal(str):
    """What a command would do to a simulator that is not the run's own; refused with REFUSAL."""


def run_id(run_root):
    """This gate run's id: the name of its run worktree, as task_simulator.sh reads it.

    Mirrors task_simulator.sh, which reads the run id from its own location: when run_root
    is None, uses the working copy the hook file itself sits in (three levels up from
    .claude/hooks/gate_simulators.py) and returns its basename.
    """
    folder = run_root or os.path.dirname(os.path.dirname(os.path.dirname(os.path.realpath(__file__))))
    return os.path.basename(folder.rstrip(os.sep)) if folder else None


def own_name(run):
    return "%s %s <device>" % (PREFIX, run or "<run id>")


def is_own_name(name, run):
    return bool(run) and name.startswith("%s %s " % (PREFIX, run))


def device_sets(set_path):
    if set_path == "testing":
        return [os.path.expanduser("~/Library/Developer/XCTestDevices")]
    if set_path:
        return [os.path.expanduser(set_path)]
    return [os.path.expanduser("~/Library/Developer/CoreSimulator/Devices")]


def recorded_name(udid, set_path=None):
    """The name in the simulator's record in its device set, or None when there is no such simulator."""
    for folder in device_sets(set_path):
        try:
            with open(os.path.join(folder, udid.upper(), "device.plist"), "rb") as f:
                record = plistlib.load(f)
        except (OSError, ValueError, plistlib.InvalidFileException):
            continue
        if not record.get("isDeleted"):
            return record.get("name") or ""
    return None


def substitution_at(text, j):
    """The text inside the $( ... ) that starts at text[j], or None when it does not close.

    It counts the parentheses inside, as in --device "iPad Pro 11-inch (M4)", and reads quotes.
    """
    depth, quote, k = 0, None, j + 2
    while k < len(text):
        c = text[k]
        if quote:
            if c == "\\" and quote == '"':
                k += 1
            elif c == quote:
                quote = None
        elif c == "\\":
            k += 1
        elif c in "'\"":
            quote = c
        elif c == "(":
            depth += 1
        elif c == ")":
            if not depth:
                return text[j + 2:k]
            depth -= 1
        k += 1
    return None


def from_task_simulator(substitution):
    """True when a command substitution prints the id task_simulator.sh up gives this run."""
    try:
        words = shlex.split(substitution, posix=True)
    except ValueError:
        words = substitution.split()
    for i, word in enumerate(words):
        if os.path.basename(word) == "task_simulator.sh":
            return words[i + 1:i + 2] == ["up"] and "--task" not in words[i + 1:]
    return False


def variables(text, run):
    """Each variable the command sets, with True when every value it gets is the run's own simulator:
    the output of task_simulator.sh up, or the id of a simulator named for this run."""
    owners = {}
    for match in re.finditer(r"(?<![\w$])([A-Za-z_][A-Za-z0-9_]*)=", text):
        rest = text[match.end():]
        if rest.startswith(("$(", '"$(')):
            inner = substitution_at(text, match.end() + (1 if rest.startswith('"') else 0))
            own = inner is not None and from_task_simulator(inner)
        else:
            value = re.match(r"[^\s;&|)]*", rest).group(0).strip("\"'")
            own = bool(UDID.match(value)) and is_own_name(recorded_name(value) or "", run)
        owners[match.group(1)] = owners.get(match.group(1), True) and own
    return owners


class Context:
    """What the hook knows of the call: this run's id, the variables its command sets, and the
    wrappers the hook knows, such as timeout or env, which run the command after them."""

    def __init__(self, text, run, wrappers=()):
        self.run = run
        self.variables = variables(text, run)
        self.wrappers = set(wrappers)


def whose(word, context, set_path=None):
    """None when the word names the run's own simulator, otherwise what it names, for the refusal."""
    word = word.strip()
    if word.startswith("$(") and word.endswith(")"):
        return None if from_task_simulator(word[2:-1]) else "a simulator a command substitution picks"
    variable = VARIABLE.match(word)
    if variable:
        if context.variables.get(variable.group(1)):
            return None
        return "a simulator in $%s, which this command does not set from task_simulator.sh up" % variable.group(1)
    if word in {"booted", "all", "unavailable"}:
        return "%s, which can be any task's or run's simulator" % word
    if UDID.match(word):
        name = recorded_name(word, set_path)
        if name is None:
            return "%s, which is no simulator in the device set" % word
        return None if is_own_name(name, context.run) else "%s, %s" % (word, name)
    return None if is_own_name(word, context.run) else "the simulator named %s" % word


def destination_refusal(value, context):
    """What an xcodebuild -destination names that is not the run's own simulator, or None."""
    if value.startswith("generic/"):
        return None
    fields = dict(part.split("=", 1) for part in value.split(",") if "=" in part)
    platform = fields.get("platform", "")
    if platform and "Simulator" not in platform:
        return None  # a Mac or a device on a cable, never a simulator
    if "id" in fields:
        found = whose(fields["id"], context)
        return "-destination %s: %s" % (value, found) if found else None
    if "name" in fields:
        return None if is_own_name(fields["name"], context.run) else \
            "-destination %s, a name several simulators can share" % value
    return "-destination %s, which leaves xcodebuild to pick a simulator" % value


def xcodebuild_refusal(args, context):
    for i, word in enumerate(args[:-1]):
        if word == "-destination":
            found = destination_refusal(args[i + 1], context)
            if found:
                return found
    return None


def simctl_refusal(args, context):
    set_path, i = None, 0
    while i < len(args) and args[i].startswith("-") and args[i] not in NO_DEVICE:
        if args[i] in SIMCTL_OPTIONS_WITH_VALUE:
            set_path = args[i + 1] if args[i] == "--set" and i + 1 < len(args) else set_path
            i += 2
        else:
            i += 1
    if i >= len(args) or args[i] in NO_DEVICE:
        return None
    sub = args[i]
    positional = [w for w in args[i + 1:] if not w.startswith("-")]
    if sub == "create":
        name = positional[0] if positional else ""
        return None if is_own_name(name, context.run) else "simctl create %s, not this run's own name" % name
    if sub in ALL_DEVICES:
        devices = positional or [""]
    elif sub in TWO_DEVICES:
        devices = [w for w in positional[:2] if not (sub == "pbsync" and w == "host")]
    else:
        devices = positional[:1] or [""]
    for device in devices:
        found = whose(device, context, set_path)
        if found:
            return "simctl %s %s" % (sub, found)
    if sub in NAMES_AFTER_DEVICE and len(positional) > 1 and not is_own_name(positional[1], context.run):
        return "simctl %s to %s, not this run's own name" % (sub, positional[1])
    return None


def runs_script(argv, i, names, context):
    """True when the command runs the script argv[i]: as its first word, after VAR=value words and
    wrappers such as timeout 600, or as the script a shell or with_local_server.sh runs. A command
    that only reads or copies the file, such as cat, cp, sed or git diff, does not run it."""
    j = i - 1
    while j >= 0 and argv[j].startswith(("-", "+")):  # a shell's own options, as in sh -x
        j -= 1
    if j >= 0 and (names[j] in SHELLS or os.path.basename(argv[j]) in PROJECT_WRAPPERS):
        return True
    return all(ASSIGNMENT.match(word) or os.path.basename(word) in context.wrappers or word.startswith("-")
               or DURATION.match(word) for word in argv[:i])


def refusal(argv, context, command_name):
    """What one simple command would do to a simulator that is not the run's own, or None.

    It reads the words wherever they stand, so timeout, env or with_local_server.sh in front of
    xcodebuild, or find's -exec in front of simctl, hides nothing.
    """
    names = [command_name(word) for word in argv]
    for i, name in enumerate(names):
        if name == "xcodebuild":
            found = xcodebuild_refusal(argv[i + 1:], context)
        elif name == "simctl" and ("/" in argv[i] or "xcrun" in names[:i]):
            found = simctl_refusal(argv[i + 1:], context)
        elif os.path.basename(argv[i]) == "task_simulator.sh" and runs_script(argv, i, names, context):
            rest = argv[i + 1:]
            found = "task_simulator.sh %s" % " ".join(rest) if "--task" in rest or rest[:1] == ["sweep"] else None
        elif os.path.basename(argv[i]) in SCRIPTS and runs_script(argv, i, names, context):
            at = i + 1 + SCRIPTS[os.path.basename(argv[i])]
            device = whose(argv[at], context) if at < len(argv) else "no simulator"
            found = "%s %s" % (os.path.basename(argv[i]), device) if device else None
        else:
            continue
        if found:
            return Refusal(found)
    return None
