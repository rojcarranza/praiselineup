#!/usr/bin/env python3
"""Claude Code PreToolUse hook: a no-mistakes gate agent may not commit or push,
or stop processes it did not start.

The no-mistakes gate runs its review, test and fix agents in a run worktree of
its own. The gate commits their file edits and pushes the branch itself once
every step passes. Run worktrees take their git hooks from the gate's hooks
folder, so .githooks/pre-push did not run there, and the gate's origin can
push to GitHub. Gate agents in this project committed their fixes themselves
in run worktrees, and one wrote core.hooksPath into the gate's shared git
config. In the backend project a test agent pushed straight to GitHub.

In a gate run this hook refuses a Bash command that would:
  - push, from any folder;
  - write to GitHub with gh, gh-axi (which runs gh), curl or wget;
  - in the gate's own repository, commit, merge, rebase, cherry-pick, revert or pull, make or move
    commits with plumbing (commit-tree, update-ref, fast-import), edit HEAD's reflog (git reflog
    expire, delete, drop or write), or change git config or remotes;
  - run git with the gate's git hooks turned off, as git -c core.hooksPath=/dev/null checkout
    does, unless the command only reads or runs in another repository (the git hooks cannot
    refuse a command that turns them off);
  - stop a process the agent did not start: killall, pkill by name or
    pattern, or kill with a process id that is not the agent's own, or that
    comes from ps, pgrep or a file, as in ps aux | grep xcodebuild | xargs kill;
  - build, install, test or run anything on a simulator that is not its own
    run's: .claude/hooks/gate_simulators.py says which commands it reads;
  - write, replace, empty, delete or chmod one of the gate's own git hook files or the run worktree's
    config.worktree, however it writes (sed w, piped code, find, xargs, a loop): gate_files.py, gate_variables.py.
Several gate runs and tasks build and test on this Mac at the same time (a test
agent here ran ps aux | grep xcodebuild | ... | xargs kill, and three other runs'
unit tests ended with exit 143). A process is the agent's own when it descends
from the agent (the program that runs this hook) or works in the agent's run
worktree, as a background build does after its shell has gone. kill $!, kill %1,
a variable set from $! in the same command, signal 0, and pkill -P with the
agent's own parent stay allowed. It lets the gate's conflict resolver finish a
merge or rebase, and a scratch repository of the agent's own (git init, commit,
config) runs as before; a rebase the agent would start itself is refused,
including the gate CI step's when the branch conflicts (the person who pushed it
brings it up to date instead). It reads through shell keywords (if, then, elif, else, while, until, do, {, !, function),
wrappers (env, nice, xargs), every command a find runs with -exec, sh -c and sh -s scripts with their positional
parameters put in, function bodies, heredocs, git aliases, inline code, loops and arrays. A quoted
or escaped ;, such as the \\; that ends find's -exec, is a word, not the end of a
command. Outside a gate run it allows everything.

Three git hooks back it up in the gate's hooks folder, where
scripts/install-gate-guard.sh puts them: .githooks/pre-push refuses a gate
agent's push, and .githooks/pre-commit and .githooks/reference-transaction
refuse its commits, plumbing included, however they start. gate_files.py keeps
an agent from writing those hook files to turn the guards off.

A gate run is recognised by NO_MISTAKES_GATE, which the gate sets for every
agent it starts, or by a working directory under the gate's worktrees folder.

Claude Code sends the tool call as JSON on stdin. Exit code 2 refuses the call
and shows stderr to the agent; exit code 0 allows it.
"""

import json
import os
import re
import shlex
import subprocess
import sys

sys.dont_write_bytecode = True  # no __pycache__ in the run worktree, which the gate commits from
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gate_simulators  # noqa: E402
import gate_files  # noqa: E402
import gate_variables  # noqa: E402
import gate_wrappers  # noqa: E402

REFUSAL = (
    "Refused by .claude/hooks/gate-agent-guard.py: no-mistakes gate agents may not "
    "commit, push or change the repository on GitHub ({what}). The gate commits your "
    "file edits and pushes the branch itself after every step passes. Commits in a "
    "scratch repository of your own are fine; pushes are not. To check the push guard, "
    "run `python3 scripts/test-gate-guard.py`, or run the hook script directly, for "
    "example `.githooks/pre-push origin <url> </dev/null; echo $?`, and read its exit code."
)

STOP_REFUSAL = (
    "Refused by .claude/hooks/gate-agent-guard.py: no-mistakes gate agents may stop only "
    "processes they started ({what}). Other gate runs and tasks build and test on this Mac "
    "at the same time, and stopping their xcodebuild, simulator or test script fails their "
    "run with exit 143. Stop a background command of yours with your tool for stopping "
    "background tasks, with `kill $!` in the command that started it, or with `kill <pid>` "
    "for a process you started. Never stop processes by name, or with process ids from ps or pgrep."
)

SHELLS = {"sh", "bash", "zsh", "dash", "ksh"}
INTERPRETERS = {"python", "node", "ruby", "perl", "osascript", "swift"}
HTTP_CLIENTS = {"curl", "wget", "http", "https", "xh"}
GH_TOOLS = {"gh", "gh-axi"}  # GitHub's command line tool, and gh-axi, which runs gh for agents with the same commands
# Commands that stop processes.
STOPPERS = {"kill", "pkill", "killall"}
# Wrappers whose remaining arguments are another command, shared with gate_variables.py.
WRAPPERS = gate_wrappers.WRAPPERS
# The commands this hook reads, gate_files' writers too; a wrapper runs the first of them among its arguments.
CHECKED = {"git", "eval"} | GH_TOOLS | SHELLS | INTERPRETERS | HTTP_CLIENTS | STOPPERS | gate_files.COMMANDS
WRAPPER_FLAGS, WRAPPER_ARGUMENTS = gate_wrappers.WRAPPER_FLAGS, gate_wrappers.WRAPPER_ARGUMENTS
# find options that run the command after them, up to the ; or {} + that ends it. find runs each one,
# as in find . -exec true \; -exec git push origin HEAD \;.
FIND_RUNS = {"-exec", "-execdir", "-ok", "-okdir"}
# Characters that end a word, and make an operator, where they stand unquoted and unescaped.
OPERATORS = ";&|()<>\n"
# A stand-in for each, from Unicode's private use area, that keeps a quoted or escaped one inside its word.
STAND_INS = {c: chr(0xE000 + i) for i, c in enumerate(OPERATORS)}
RESTORE = str.maketrans({stand_in: c for c, stand_in in STAND_INS.items()})
# pkill options that take a value, as in pkill -P 123 or pkill -P123.
PKILL_OPTIONS_WITH_VALUE = set("FGPUgtuj")
# A process id the shell running the command knows is its own: $!, $$ or a job such as %1.
OWN_PID_WORDS = {"$!", "${!}", "$$", "${$}", "$BASHPID", "${BASHPID}"}
SHELL_OPTIONS_WITH_VALUE = {"-o", "+o", "-O", "+O", "--rcfile", "--init-file"}
HTTP_BODY_OPTIONS = ("-d", "--data", "--json", "-F", "--form", "-T", "--upload-file", "--post-data",
                     "--post-file", "--body-data", "--body-file")

GIT_PUSHING = {"push", "send-pack", "http-push"}
# git subcommands that create commits, unless they finish a sequence the gate started.
GIT_COMMITTING = {"merge", "rebase", "cherry-pick", "revert", "am", "pull"}
# Plumbing that makes commits or moves a branch without git commit.
GIT_REF_WRITES = {"commit-tree", "update-ref", "fast-import", "filter-branch", "filter-repo", "replace"}
# git reflog subcommands that edit a reflog, such as HEAD's list of the commits it has held.
# Reading one (git reflog, git reflog show, list or exists) is fine.
GIT_REFLOG_EDITS = {"expire", "delete", "drop", "write"}
# Subcommands that never update a ref, so no git hook guards them and they may run with hooks turned off.
GIT_READS = {"status", "log", "diff", "show", "rev-parse", "ls-files", "ls-tree", "blame", "grep", "describe",
             "cat-file", "for-each-ref", "rev-list", "shortlog", "merge-base", "config", "add", "rm", "mv", "help"}
# Variables that add git config to a command as -c does, as in GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.hooksPath.
GIT_CONFIG_VARIABLES = re.compile(r"""(?<![\w$])(GIT_CONFIG_(?:PARAMETERS|COUNT|KEY_\d+|VALUE_\d+))="""
                                  r"""("(?:[^"\\]|\\.)*"|'[^']*'|[^\s;&|)]*)""")
SEQUENCE_ENDS = {"--continue", "--abort", "--skip", "--quit", "--edit-todo", "--show-current-patch"}
# Common subcommands, which no alias can replace, so no alias lookup is needed.
GIT_BUILTINS = {"status", "log", "diff", "show", "rev-parse", "ls-files", "ls-remote", "branch", "tag",
                "fetch", "blame", "grep", "describe", "cat-file", "for-each-ref", "rev-list", "shortlog",
                "add", "checkout", "switch", "restore", "stash", "reset", "worktree", "merge-base",
                "init", "clone", "rm", "mv", "bundle", "apply", "notes", "reflog", "symbolic-ref"}
GIT_OPTIONS_WITH_VALUE = {"-C", "-c", "--git-dir", "--work-tree", "--namespace", "--config-env", "--exec-path"}
REMOTE_WRITES = {"add", "rename", "remove", "rm", "set-url", "set-head", "set-branches"}
CONFIG_WRITE_FLAGS = {"--unset", "--unset-all", "--add", "--replace-all", "--rename-section",
                      "--remove-section", "-e", "--edit"}
CONFIG_READ_FLAGS = {"--get", "--get-all", "--get-regexp", "--get-urlmatch", "--get-color",
                     "--get-colorbool", "-l", "--list"}
CONFIG_OPTIONS_WITH_VALUE = {"-f", "--file", "--blob", "--type", "--default", "--comment", "--value"}

# gh and gh-axi subcommands that write to GitHub, one table for both, so neither spelling gets past where the other
# is refused. It holds every write gh-axi's help lists, such as pr revert, gist and stack (gh-stack), which gh has too.
GH_WRITES = {
    "pr": {"create", "edit", "merge", "close", "reopen", "comment", "review", "ready",
           "update-branch", "lock", "unlock", "revert"},
    "issue": {"create", "edit", "close", "reopen", "comment", "delete", "transfer", "pin",
              "unpin", "lock", "unlock", "develop"},
    "release": {"create", "edit", "delete", "upload", "delete-asset"},
    "repo": {"create", "edit", "delete", "rename", "archive", "unarchive", "sync", "fork"},
    "workflow": {"run", "enable", "disable"},
    "run": {"rerun", "cancel", "delete"},
    "secret": {"set", "delete", "remove"},
    "variable": {"set", "delete", "remove"},
    "label": {"create", "edit", "delete", "clone"},
    "discussion": {"create", "edit", "comment"},
    "gist": {"create", "edit", "rename", "delete"},
    "project": {"create", "edit", "close", "copy", "delete", "link", "unlink", "mark-template", "field-create",
                "field-delete", "item-add", "item-create", "item-edit", "item-archive", "item-delete"},
    "stack": {"push", "submit", "sync", "link", "unstack", "merge"},
}
# A subcommand whose next word says whether it writes: gh-axi issue subissue add 16 20 writes, subissue list reads.
GH_NESTED_WRITES = {("issue", "subissue"): {"add", "remove"}}
# gh-axi api options that take the next word as their value, so that word is not the method or path.
AXI_API_VALUES = {"-X", "--field", "--raw-field", "--header", "--input", "--jq", "--template"}

# A push inside inline code: subprocess.run(["git", "push", ...]) or os.system("git push ...").
LIST_FORM = re.compile(r"""["']git["']\s*,\s*(?:["'][^"']*["']\s*,\s*)*["']push["']""")
STRING_FORM = re.compile(r"""(?:\b(?:system|popen|run|call|check_call|check_output|Popen|exec|execSync|"""
                         r"""spawn|spawnSync)\s*\(\s*|do shell script\s+)f?["'](?:[^"']*?[\s;&|(])?"""
                         r"""git\s+(?:-\S+\s+)*push\b""")
HEREDOC = re.compile(r"(?<!<)<<(?!<)(-?)\s*(['\"]?)([A-Za-z_][A-Za-z0-9_]*)\2")


def in_gate_run(event):
    if os.environ.get("NO_MISTAKES_GATE"):
        return True
    home = os.environ.get("NM_HOME") or os.path.join(os.path.expanduser("~"), ".no-mistakes")
    roots = (os.path.join(home, "worktrees") + os.sep, os.sep + ".no-mistakes" + os.sep + "worktrees" + os.sep)
    for path in (event.get("cwd") or "", os.environ.get("CLAUDE_PROJECT_DIR") or ""):
        path = os.path.realpath(path) + os.sep if path else ""
        if path.startswith(roots[0]) or roots[1] in path:
            return True
    return False


def is_gate_repository(path):
    """True in the gate's own repository, False elsewhere, None when the folder is unknown."""
    if path is None:
        return None
    try:
        result = subprocess.run(["git", "rev-parse", "--path-format=absolute", "--git-common-dir"],
                                cwd=path, capture_output=True, text=True, timeout=5)
        common = result.stdout.strip() if result.returncode == 0 else ""
    except (OSError, subprocess.SubprocessError):
        common = ""  # the folder does not exist yet, so it is a new scratch folder
    if common:
        common = os.path.realpath(common)
        home = os.environ.get("NM_HOME") or os.path.join(os.path.expanduser("~"), ".no-mistakes")
        return (re.search(r"/\.no-mistakes/repos/[^/]+\.git$", common) is not None or
                common.startswith(os.path.realpath(os.path.join(home, "repos")) + os.sep))
    real = os.path.realpath(path) + os.sep
    return "/.no-mistakes/worktrees/" in real or "/.no-mistakes/repos/" in real


def sequence_in_progress(path):
    """True while a merge, rebase, cherry-pick or revert waits for its commit."""
    names = ["MERGE_HEAD", "CHERRY_PICK_HEAD", "REVERT_HEAD", "rebase-merge", "rebase-apply"]
    args = ["git", "rev-parse"]
    for name in names:
        args += ["--git-path", name]
    try:
        result = subprocess.run(args, cwd=path, capture_output=True, text=True, timeout=5)
    except (OSError, subprocess.SubprocessError):
        return False
    if result.returncode != 0:
        return False
    return any(os.path.exists(os.path.join(path, p)) for p in result.stdout.splitlines() if p)


class Word(str):
    """A word made only of operator characters because they were quoted or escaped, as find's \\; is."""


def tokenize(text):
    """Split shell text into words and operators; newlines end a command.

    shlex returns the escaped \\; or quoted ';' that ends find's -exec as the same ; as a real separator,
    so each quoted or escaped operator goes through shlex as its stand-in and comes back as a Word.
    """
    lexer = shlex.shlex(hide_quoted_operators(text), posix=True, punctuation_chars=OPERATORS)
    lexer.whitespace = " \t\r"
    lexer.whitespace_split = True
    lexer.commenters = ""
    tokens = []
    for token in lexer:
        restored = token.translate(RESTORE)
        tokens.append(Word(restored) if restored != token else token)
    return tokens


def hide_quoted_operators(text):
    """The shell text with each quoted or escaped operator character replaced by its stand-in.

    It reads quotes and backslashes as shlex does: a backslash escapes the next character outside quotes
    and inside double quotes, nothing inside single quotes, and a backslash itself (so after an even run,
    echo \\\\; git push, the ; still ends the command); one before a newline joins the lines.
    """
    out, quote, j = [], None, 0
    while j < len(text):
        c = text[j]
        if c == "\\" and quote != "'" and j + 1 < len(text):
            if text[j + 1] != "\n":
                out.append(c + STAND_INS.get(text[j + 1], text[j + 1]))
            j += 2
            continue
        if quote:
            quote = None if c == quote else quote
            out.append(STAND_INS.get(c, c))
        else:
            quote = c if c in "'\"" else None
            out.append(c)
        j += 1
    return "".join(out)


def heredoc_starts(line, quote):
    """Find each << that starts a heredoc in one line of shell, and the quote still open after it.

    A << inside quotes, $(( )) or a comment starts nothing, so the lines after it stay shell.
    """
    starts, depth, j = [], 0, 0
    while j < len(line):
        c = line[j]
        if quote == "'":
            quote = None if c == "'" else quote
        elif quote == '"':
            if c == "\\":
                j += 1
            elif c == '"':
                quote = None
        elif c == "\\":
            j += 1
        elif c in "'\"":
            quote = c
        elif line.startswith("((", j) or line.startswith("$((", j):
            depth += 1
            j += 2 if c == "(" else 3
            continue
        elif depth and line.startswith("))", j):
            depth -= 1
            j += 2
            continue
        elif c == "#" and (j == 0 or line[j - 1] in " \t;&|("):
            break
        elif not depth:
            match = HEREDOC.match(line, j)
            if match:
                starts.append(match)
                j = match.end()
                continue
        j += 1
    return starts, quote


def split_heredocs(text):
    """Return the shell text without heredoc bodies, and for each heredoc
    (text before <<, the rest of that line after the delimiter word, body)."""
    lines = text.split("\n")
    shell, docs = [], []
    quote = None
    i = 0
    while i < len(lines):
        line = lines[i]
        shell.append(line)
        i += 1
        starts, quote = heredoc_starts(line, quote)
        for match in starts:
            body = []
            while i < len(lines):
                end = lines[i].lstrip("\t") if match.group(1) else lines[i]
                i += 1
                if end == match.group(3):
                    break
                body.append(lines[i - 1])
            docs.append((line[:match.start()], line[match.end():], "\n".join(body)))
    return "\n".join(shell), docs


def simple_commands(text):
    """Yield the argument list of each simple command in shell text."""
    try:
        tokens = tokenize(text)
    except ValueError:
        # An unbalanced quote, often prose. Read line by line instead.
        for line in text.splitlines():
            try:
                yield from simple_commands_from(tokenize(line))
            except ValueError:
                # A quote the line leaves open runs on to a later line (git ... -m "$(cat <<'EOF' ...).
                # Read the words before that quote, and the rest of the line as one word.
                start = open_quote_at(line)
                try:
                    words = tokenize(line[:start]) + [line[start:]]
                except ValueError:
                    words = line.split()
                yield from simple_commands_from(words)
        return
    yield from simple_commands_from(tokens)


def open_quote_at(line):
    """Where the quote a line of shell leaves open starts, or None when every quote closes."""
    quote, start, j = None, None, 0
    while j < len(line):
        c = line[j]
        if quote == "'":
            quote = None if c == "'" else quote
        elif c == "\\":
            j += 1
        elif quote == '"':
            quote = None if c == '"' else quote
        elif c in "'\"":
            quote, start = c, j
        j += 1
    return start if quote else None


class Argv(list):
    """A simple command's words, here-strings (<<<), redirections (> writes, < reads), whether a pipe feeds it."""
    def __init__(self, words=(), herestrings=(), redirects=(), piped=False, inputs=()):
        super().__init__(words)
        self.herestrings, self.redirects, self.piped = list(herestrings), list(redirects), piped
        self.inputs, self.xargs = list(inputs), getattr(words, "xargs", None)  # the xargs that runs it


def simple_commands_from(tokens):
    argv = Argv()
    skip_next = herestring_next = input_next = redirect_next = False
    for token in tokens:
        if skip_next:  # the target of a > or >> write redirection, or the file a < redirection reads
            skip_next = False
            (argv.redirects if redirect_next else argv.inputs if input_next else []).append(token)
            redirect_next = input_next = False
            continue
        if herestring_next:
            herestring_next = False
            argv.herestrings.append(token)
            continue
        operator = token and not isinstance(token, Word)
        if operator and set(token) <= set(";&|()\n"):
            if argv or argv.herestrings:
                yield argv
            argv = Argv(piped=argv.piped or re.search(r"(?<!\|)\|(?!\|)", token) is not None)  # after any |, not ||
            continue
        if operator and token == "<<<":
            herestring_next = True  # sh <<< "git push" runs the string
            continue
        if operator and set(token) <= set("<>&"):
            if argv and argv[-1].isdigit():
                argv.pop()  # the file descriptor of 2>&1 or 2>/dev/null
            redirect_next, input_next = ">" in token, token == "<"  # a write redirection has a > ; < reads
            skip_next = True  # the redirection target
            continue
        if token.startswith("`"):
            if argv or argv.herestrings:
                yield argv
            argv = Argv()
            token = token.lstrip("`")
        token = token.rstrip("`")
        if token:
            argv.append(token)
    if argv or argv.herestrings:
        yield argv


command_name = gate_files.command_name  # git for /usr/bin/git, python for python3.12


def strip_wrappers(argv):
    """Drop leading VAR=value words and wrappers such as env, nice or xargs.

    A wrapper's own options can take values (nice -n 10, stdbuf -o L), so the command it runs is
    taken to be the first later word that names a command this hook reads, or find; a wrapper that
    runs none of them leaves nothing to read. kill, pkill, killall and find also turn up as words a
    command reads (xargs grep -l pkill), so they count only where the wrapper runs them. A shell
    keyword that starts a command, as do in for f in a; do rm "$f"; done, is dropped too.
    """
    while argv and (argv[0] in gate_variables.SHELL_KEYWORDS or re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", argv[0])):
        argv = argv[2 if argv[0] == "function" else 1:]  # function f { rm "$1"; } runs rm
    if argv and os.path.basename(argv[0]) in WRAPPERS:
        for i, word in enumerate(argv[1:], 1):
            name = command_name(word)
            if (name in CHECKED or name == "find") and (name not in STOPPERS | {"find"} or wrapper_runs(argv, i)):
                return argv[i:]
        return []
    return argv


def run_commands(argv):
    """The commands one simple command runs, each without its wrappers; none when it is empty.

    find runs the command after each -exec, -execdir, -ok and -okdir, up to the ; or {} + that ends
    it, so find . -exec git status \\; -exec git push origin HEAD \\; runs two, after the find itself.
    """
    argv = gate_files.Run(strip_wrappers(argv), argv)  # which keeps the xargs that runs it
    if not argv or command_name(argv[0]) != "find":
        return [argv] if argv else []
    commands, i = [argv], 1
    while i < len(argv):
        if argv[i] in FIND_RUNS:
            end = i + 1
            while end < len(argv) and argv[end] != ";" and not (argv[end] == "+" and argv[end - 1] == "{}"):
                end += 1
            commands += run_commands(argv[i + 1:end])
            i = end
        i += 1
    return commands


wrapper_runs = gate_wrappers.wrapper_runs  # whether a word is the command a wrapper runs


def changed_dir(here, args):
    """The folder after cd: a path, or None when it cannot be known from the text."""
    args = [a for a in args if a not in {"-L", "-P", "-e", "-q", "--"}]
    target = args[0] if args else "~"
    if target == "-" or re.search(r"[$`*?]", target):
        return None
    target = os.path.expanduser(target)
    if os.path.isabs(target):
        return os.path.normpath(target)
    return os.path.normpath(os.path.join(here, target)) if here else None


def shell_script(args):
    """The script a shell runs: its -c text, "" for a script file, None when it reads stdin."""
    for i, word in enumerate(args):
        if re.match(r"^-[a-zA-Z]*c[a-zA-Z]*$", word):
            return args[i + 1] if i + 1 < len(args) else ""
    i = 0
    while i < len(args):
        if args[i] in SHELL_OPTIONS_WITH_VALUE:
            i += 2
        elif args[i].startswith(("-", "+")):  # sh -s reads its script from stdin, its words after -s are $1 ...
            i = len(args) if re.match(r"^-[a-zA-Z]*s", args[i]) else i + 1
        else:
            return ""
    return None


def git_refusal(args, here, depth=0):
    """Return what a git command would do that a gate agent may not, or None."""
    inline_aliases = {}
    hooks_off = False
    settings = []  # the -c and --config-env options, which can point core.hooksPath away from the gate's hooks
    i = 0
    while i < len(args) and args[i].startswith("-"):
        word = args[i]
        value = args[i + 1] if i + 1 < len(args) else ""
        if word in {"-c", "--config-env"} or word.startswith("--config-env="):
            key, _, setting = (word.split("=", 1)[1] if "=" in word else value).partition("=")
            if word == "-c" and key.lower().startswith("alias."):
                inline_aliases[key[len("alias."):].lower()] = setting
            hooks_off = hooks_off or key.lower() == "core.hookspath"
            settings += [word] if "=" in word else [word, value]
        elif word in {"-C", "--git-dir", "--work-tree"}:
            here = changed_dir(here, [value])
        elif word.startswith(("--git-dir=", "--work-tree=")):
            here = changed_dir(here, [word.split("=", 1)[1]])
        i += 2 if word in GIT_OPTIONS_WITH_VALUE else 1
    if i >= len(args):
        return None
    sub, rest = args[i], args[i + 1:]
    if sub in GIT_PUSHING:
        return "git " + sub
    if sub in {"subtree", "lfs"} and rest[:1] == ["push"]:
        return "git %s push" % sub
    # checkout, switch or reset with the hooks off moves HEAD where reference-transaction would refuse
    # it. Where the folder is unknown, a command that names core.hooksPath is taken to be in the gate.
    if sub not in GIT_READS:
        gate = is_gate_repository(here)
        if (hooks_off and gate is not False) or (gate and hooks_moved(settings, here)):
            return "git %s with its hooks turned off; run it with them on, so the gate's hooks can check it" % sub
    if sub == "commit":
        no_verify = any(w == "--no-verify" or (re.match(r"^-[a-zA-Z]*n", w) and not w.startswith("--"))
                        for w in rest)
        if no_verify:
            return None if is_gate_repository(here) is False else "git commit with its hooks turned off"
        if is_gate_repository(here) and not sequence_in_progress(here):
            return "git commit"
        return None
    if sub in GIT_COMMITTING:
        if SEQUENCE_ENDS & set(rest):
            return None
        return "git " + sub if is_gate_repository(here) else None
    if sub in GIT_REF_WRITES or (sub == "symbolic-ref" and len([w for w in rest if not w.startswith("-")]) > 1):
        return "git " + sub if is_gate_repository(here) else None
    if sub == "reflog" and rest[:1] and rest[0] in GIT_REFLOG_EDITS:
        return "git reflog " + rest[0] if is_gate_repository(here) else None
    if sub == "remote" and rest[:1] and rest[0] in REMOTE_WRITES:
        return "git remote " + rest[0] if is_gate_repository(here) else None
    if sub == "config" and config_writes(rest):
        target = config_file(rest)
        if target is not None:
            path = os.path.realpath(os.path.expanduser(target))
            return "git config change in the gate" if "/.no-mistakes/" in path + "/" else None
        if {"--global", "--system"} & set(rest):
            return None
        return "git config change" if is_gate_repository(here) else None
    # An alias such as p = push, from -c alias.p=push or from git config.
    alias = inline_aliases[sub.lower()] if sub.lower() in inline_aliases else git_alias(sub, here)
    if alias and depth < 3:
        if alias.startswith("!"):
            return refusal(alias[1:] + " " + " ".join(rest), here, depth + 1)
        try:
            words = shlex.split(alias)
        except ValueError:
            words = alias.split()
        return git_refusal(words + rest, here, depth + 1)
    return None


def hooks_moved(settings, here):
    """True when git would not run the gate's hooks for this command. The run worktree's config points
    core.hooksPath at the gate's hooks folder; command-line config wins over it (-c, --config-env, an
    included file, GIT_CONFIG_* variables), so git itself is asked where it looks."""
    try:
        result = subprocess.run(["git", *settings, "rev-parse", "--path-format=absolute", "--git-common-dir",
                                 "--git-path", "hooks"], cwd=here, env=dict(os.environ, **CALL["git_config"]),
                                capture_output=True, text=True, timeout=5)
    except (OSError, subprocess.SubprocessError):
        return True
    paths = result.stdout.splitlines()
    return (result.returncode != 0 or len(paths) != 2 or
            os.path.realpath(paths[1]) != os.path.realpath(os.path.join(paths[0], "hooks")))


def git_config_variables(text):
    """The GIT_CONFIG_* variables shell text sets, each to the last value it is given."""
    found = {}
    for name, value in GIT_CONFIG_VARIABLES.findall(text):
        found[name] = value[1:-1] if len(value) > 1 and value[0] in "\"'" and value[-1] == value[0] else value
    return found


def git_alias(sub, here):
    if sub in GIT_BUILTINS or not re.match(r"^[A-Za-z0-9][A-Za-z0-9_-]*$", sub):
        return None
    try:
        result = subprocess.run(["git", "config", "--get", "alias." + sub], cwd=here,
                                capture_output=True, text=True, timeout=5)
    except (OSError, subprocess.SubprocessError):
        return None
    return result.stdout.strip() if result.returncode == 0 else None


def config_file(rest):
    for i, word in enumerate(rest):
        if word in {"-f", "--file"} and i + 1 < len(rest):
            return rest[i + 1]
        if word.startswith("--file="):
            return word.split("=", 1)[1]
    return None


def config_writes(rest):
    flags = [a.split("=", 1)[0] for a in rest if a.startswith("-")]
    if any(f in CONFIG_WRITE_FLAGS for f in flags):
        return True
    positional = []
    i = 0
    while i < len(rest):
        word = rest[i]
        if word.startswith("-"):
            i += 2 if word in CONFIG_OPTIONS_WITH_VALUE else 1
            continue
        positional.append(word)
        i += 1
    if positional[:1] and positional[0] in {"get", "list"}:
        return False
    if positional[:1] and positional[0] in {"set", "unset", "rename-section", "remove-section", "edit"}:
        return True
    if any(f in CONFIG_READ_FLAGS for f in flags):
        return False
    return len(positional) >= 2


def method_of(args, method_options):
    method = None
    for i, word in enumerate(args):
        if word in method_options and i + 1 < len(args):
            method = args[i + 1].upper()
        elif any(word.startswith(o + "=") for o in method_options if o.startswith("--")):
            method = word.split("=", 1)[1].upper()
        elif word.startswith("-X") and len(word) > 2:
            method = word[2:].upper()
    return method


def gh_refusal(args, name="gh"):
    """A gh or gh-axi command that writes to GitHub, as "gh-axi pr merge"; name is which of the two runs."""
    words = [a for a in args if not a.startswith("-")]
    groups = [i for i, w in enumerate(words) if w == "api" or w in GH_WRITES]
    if not groups:
        return None
    words = words[groups[0]:]
    group = words[0]
    if group == "api":
        if name == "gh-axi":
            method = axi_api_method(args[args.index("api") + 1:])
        else:
            method = method_of(args, {"-X", "--method"})
            has_fields = any(w in {"-f", "-F", "--field", "--raw-field", "--input"} or
                             w.startswith(("--field=", "--raw-field=", "--input=")) for w in args)
            if method is None:
                method = "POST" if has_fields else "GET"
        return None if method in {"GET", "HEAD"} else "%s api %s" % (name, method)
    if len(words) > 1 and words[1] in GH_WRITES.get(group, set()):
        return "%s %s %s" % (name, group, words[1])
    if len(words) > 2 and words[2] in GH_NESTED_WRITES.get(tuple(words[:2]), set()):
        return "%s %s" % (name, " ".join(words[:3]))
    return None


def axi_api_method(args):
    """The method gh-axi api sends for the words after api: -X's, a first word that names one (gh-axi api PATCH
    /repos/o/r/pulls/5), or else GET, which gh-axi sends even with fields, where gh would send POST."""
    positionals, method, i = [], None, 0
    while i < len(args):
        word = args[i]
        if not word.startswith("-"):
            positionals.append(word)
        elif word in AXI_API_VALUES:
            if word == "-X" and i + 1 < len(args):
                method = args[i + 1].upper()
            i += 1  # the option's value
        elif word.startswith("-X"):
            method = word[2:].lstrip("=").upper()  # -X=PATCH
        i += 1
    named = positionals[0].upper() if positionals else ""
    return method or (named if named in {"GET", "POST", "PUT", "PATCH", "DELETE", "HEAD"} else "GET")


def http_refusal(args):
    """A curl or wget call that writes to GitHub."""
    if not any("github.com" in a for a in args):
        return None
    method = method_of(args, {"-X", "--request", "--method"})
    if method is None:
        method = "POST" if any(w.startswith(HTTP_BODY_OPTIONS) for w in args) else "GET"
    return None if method in {"GET", "HEAD"} else "a %s request to GitHub" % method


def inline_push(code, name):
    match = LIST_FORM.search(code) or STRING_FORM.search(code)
    return "git push from %s" % name if match else None


class Stop(str):
    """What a command would stop that the agent did not start; refused with STOP_REFUSAL."""


# Set by main for the call being checked: its working folder, the variables it sets only from $! or
# $$ (SERVER_PID=$! ... kill $SERVER_PID), and the GIT_CONFIG_* variables it sets, which add config.
CALL = {"cwd": None, "own_vars": set(), "processes": None, "simulators": None, "git_config": {}}


def own_variables(text):
    values = {}
    for name, value in re.findall(r"(?<![\w$])([A-Za-z_][A-Za-z0-9_]*)=([^\s;&|)]*)", text):
        values.setdefault(name, set()).add(value.strip("\"'"))
    return {name for name, seen in values.items() if seen <= OWN_PID_WORDS}


def run_root(path):
    """The gate run worktree a folder is in, <gate home>/worktrees/<repository id>/<run id>, or None."""
    if not path:
        return None
    path = os.path.realpath(path)
    home = os.path.realpath(os.environ.get("NM_HOME") or os.path.join(os.path.expanduser("~"), ".no-mistakes"))
    for pattern in (r"^(.*/\.no-mistakes/worktrees/[^/]+/[^/]+)(?:/|$)",
                    "^(" + re.escape(home + "/worktrees/") + r"[^/]+/[^/]+)(?:/|$)"):
        match = re.match(pattern, path)
        if match:
            return match.group(1)
    return None


def read(args):
    """A command's output, or "" when it cannot start.

    ps and lsof -b always finish, only slower on a busy Mac, so there is no time limit here:
    whose process it is must not depend on how busy the Mac is (the hook has ten minutes).
    """
    try:
        return subprocess.run(args, capture_output=True, text=True).stdout
    except OSError:
        return ""


class Processes:
    """This Mac's processes, read when a command would stop one, and which of them are the agent's own."""

    def __init__(self, cwd):
        self.parent, self.group = {}, {}
        for line in read(["ps", "-axo", "pid=,ppid=,pgid="]).splitlines():
            fields = line.split()
            if len(fields) == 3 and all(f.isdigit() for f in fields):
                pid = int(fields[0])
                self.parent[pid], self.group[pid] = int(fields[1]), int(fields[2])
        # The agent is the program that runs this hook: Claude Code, which starts it directly.
        self.agent = os.getppid()
        while self.agent > 1 and command_name(read(["ps", "-o", "comm=", "-p", str(self.agent)]).strip()).lstrip("-") in SHELLS:
            self.agent = self.parent.get(self.agent, 0)
        self.run = run_root(cwd) or run_root(os.environ.get("CLAUDE_PROJECT_DIR"))

    def own(self, pid):
        if not self.parent:
            return False  # the process table could not be read
        if pid not in self.parent:
            return True  # no such process, so nothing to stop
        seen, ancestor = set(), pid
        while ancestor > 1 and ancestor not in seen:
            if ancestor == self.agent:
                return True
            seen.add(ancestor)
            ancestor = self.parent.get(ancestor, 0)
        return self.works_in_run(pid)

    def own_group(self, pgid):
        return bool(self.parent) and all(self.own(pid) for pid, group in self.group.items() if group == pgid)

    def works_in_run(self, pid):
        """True when the process's working folder is in the agent's run worktree, as a background build's is."""
        if not self.run:
            return False
        for line in read(["lsof", "-b", "-w", "-a", "-p", str(pid), "-d", "cwd", "-Fn"]).splitlines():
            if line.startswith("n"):
                folder = os.path.realpath(line[1:])
                return folder == self.run or folder.startswith(self.run + os.sep)
        return False


def processes():
    if CALL["processes"] is None:
        CALL["processes"] = Processes(CALL["cwd"])
    return CALL["processes"]


def own_target(word, group=False):
    """True when a kill or pkill target names the agent's own process, or its own process group."""
    if word in OWN_PID_WORDS or (word.startswith("%") and not group):
        return True
    variable = re.fullmatch(r"\$\{?([A-Za-z_][A-Za-z0-9_]*)\}?", word)
    if variable:
        return variable.group(1) in CALL["own_vars"]
    if re.fullmatch(r"\d+", word):
        number = int(word)
        if group:
            return number == 0 or processes().own_group(number)  # 0 is the command's own group
        return number > 0 and processes().own(number)
    return False


def kill_refusal(args):
    signal, targets, options, i = None, [], True, 0
    while i < len(args):
        word = args[i]
        i += 1
        if options and word == "--":
            options = False
        elif options and signal is None and word.startswith("-") and len(word) > 1:
            if word in {"-l", "-L"}:
                return None  # lists signal names
            if word in {"-s", "-n"}:
                signal = args[i] if i < len(args) else ""
                i += 1
            else:
                signal = word[1:]
        else:
            options = False
            targets.append(word)
    if signal in {"0", "SIG0"}:
        return None  # signal 0 only checks that the process exists
    if not targets:
        return Stop("kill with process ids from elsewhere, as from ps through xargs")
    for target in targets:
        if target == "-1":
            return Stop("kill -1, which signals every process of this account")
        group = target == "0" or (target.startswith("-") and len(target) > 1)  # kill 0 or kill -- -<group>
        if own_target(target.lstrip("-") if group else target, group=group):
            continue
        if group:
            return Stop("kill %s, a process group the agent did not start" % target)
        if re.fullmatch(r"\d+", target) and not processes().parent:
            return Stop("kill %s: this Mac's process list could not be read, so whose process it is is unknown" % target)
        if re.fullmatch(r"\d+", target):
            return Stop("kill %s, a process the agent did not start" % target)
        shown = "$(...)" if target == "$" else target  # kill $(pgrep x) reaches here as kill $
        return Stop("kill %s, a process id the hook cannot tell is the agent's own" % shown)
    return None


def pkill_refusal(args):
    selections, i = [], 0
    while i < len(args):
        word = args[i]
        i += 1
        if word == "--":
            break
        flags = word[1:] if word.startswith("-") else ""
        if not flags or (i == 1 and (flags.isdigit() or (flags.isalpha() and flags.isupper() and len(flags) > 1))):
            continue  # the pattern, or the signal as in -9 or -KILL
        for j, flag in enumerate(flags):
            if flag == "v":
                return Stop("pkill -v, which stops the processes that do not match")
            if flag in PKILL_OPTIONS_WITH_VALUE:
                value = flags[j + 1:]
                if not value:
                    value = args[i] if i < len(args) else ""
                    i += 1
                selections.append((flag, value))
                break
    by_parent = [(flag, value) for flag, value in selections if flag in "Pg"]
    if not by_parent or any(flag == "F" for flag, _ in selections):
        return Stop("pkill, which stops processes by name or pattern")
    for flag, value in by_parent:
        if not all(own_target(word, group=flag == "g") for word in value.split(",")):
            return Stop("pkill -%s %s, which stops processes the agent did not start" % (flag, value))
    return None


def refusal(text, cwd, depth=0, fed=()):
    """What the shell text would do that a gate agent may not, or None; fed is what a pipe feeds its shell."""
    if depth > 4:
        return None
    recheck = lambda words, where: refusal(shlex.join(words), where, depth + 1)  # noqa: E731
    found = gate_files.rawtext_refusal(text, cwd)  # a write whose target git rev-parse builds
    if found:
        return found
    shell_text, docs = split_heredocs(text)
    commands, simple = [], list(simple_commands(shell_text))
    for argv in simple:
        found = CALL["simulators"] and gate_simulators.refusal(argv, CALL["simulators"], command_name)
        if found:
            return found
        commands += ([Argv(command, argv.herestrings, argv.redirects, argv.piped, argv.inputs)
                      for command in run_commands(argv)] or [Argv((), argv.herestrings, argv.redirects)])
    here = cwd  # the folder the next command runs in, or None when unknown
    for index, argv in enumerate(commands):  # a pipe feeds a command the words before it, as in printf | perl
        stdin = list(fed) + [w for other in commands[:index] if argv.piped for w in gate_files.printed(other, here)]
        found = gate_files.writes_protected(argv, here, stdin) or gate_files.selected_refusal(argv, here, stdin, recheck)
        if found:
            return found
        if not argv:
            continue
        name = command_name(argv[0])
        found = None
        if name in {"cd", "pushd"}:
            here = changed_dir(here, argv[1:])
        elif name == "popd":
            here = None
        elif name in SHELLS:
            script = shell_script(gate_files.positional(argv)[1:])  # sh -c 'rm "$1"' _ <file> runs rm <file>
            if script:
                found = refusal(script, here, depth + 1, stdin)
            elif script is None:
                # The shell reads its script from a here-string, as in sh <<< "git push",
                # or from a pipe, as in echo "git push" | sh.
                for word in argv.herestrings:
                    found = found or refusal(word, here, depth + 1)
                for other in commands:
                    for word in other[1:] + other.herestrings:
                        if not found and any(c.isspace() for c in word):
                            found = refusal(word, None, depth + 1)
        elif name == "eval":
            found = refusal(" ".join(argv[1:]), here, depth + 1)
        elif name == "git":
            found = git_refusal(argv[1:], here, depth)
        elif name in GH_TOOLS:
            found = gh_refusal(argv[1:], name)
        elif name in HTTP_CLIENTS:
            found = http_refusal(argv[1:])
        elif name in INTERPRETERS:
            found = inline_push(" ".join(argv[1:] + argv.herestrings), name)
        elif name == "kill":
            found = kill_refusal(argv[1:])
        elif name == "pkill":
            found = pkill_refusal(argv[1:])
        elif name == "killall":
            found = Stop("killall, which stops every process with that name")
        if found:
            return found
    # Heredoc bodies: a shell runs its body as a script; an interpreter, sed -f - or awk -f - as code.
    # The body goes to the command at the <<, or through a pipe on that line, as in cat <<EOF | sh.
    moved = any(argv and command_name(argv[0]) in {"cd", "pushd", "popd"} for argv in commands)
    for before, after, body in docs:
        feeding = [c for a in simple_commands(before) for c in run_commands(a)][-1:]
        piped = [c for a in simple_commands(after) for c in run_commands(a)]
        names = [command_name(c[0]) for c in feeding + piped]
        name = next((n for n in names if n in SHELLS or n in INTERPRETERS), "")
        found = None
        if name in SHELLS:
            found = refusal(body, None if moved else cwd, depth + 1)
        elif name in INTERPRETERS:
            found = inline_push(body, name) or gate_files.code_refusal(body, None if moved else cwd)
        found = found or gate_files.program_refusal(feeding + piped, None if moved else cwd, (body,), recheck)
        if found:
            return found
    return gate_variables.refusal(text, simple, docs, cwd, lambda variant: refusal(variant, cwd, depth + 1, fed), fed)


BACKGROUND_TOOLS = ("Monitor", "ScheduleWakeup", "CronCreate")
BACKGROUND_REFUSAL = (
    "Refused by .claude/hooks/gate-agent-guard.py: nothing may keep running after your result in a gate run, so do not start background "
    "work (run_in_background, Monitor, wake-ups, cron). Run the command in the foreground and wait for it.")


def main():
    try:
        event = json.load(sys.stdin)
    except ValueError:
        return 0
    if not in_gate_run(event):
        return 0
    tool_input = event.get("tool_input") or {}
    if event.get("tool_name") in BACKGROUND_TOOLS or (event.get("tool_name") == "Bash" and tool_input.get("run_in_background")):
        # no-mistakes fails a step when claude is still running work 10 s after its result.
        print(BACKGROUND_REFUSAL, file=sys.stderr)
        return 2
    if event.get("tool_name") in gate_files.FILE_TOOLS:
        found = gate_files.file_tool_refusal(event)  # a Write/Edit/etc. pointed at a gate hook or config.worktree
        if found:
            print(gate_files.FILE_REFUSAL.format(what=found), file=sys.stderr)
            return 2
        return 0
    if event.get("tool_name") != "Bash":
        return 0
    command = (event.get("tool_input") or {}).get("command") or ""
    run = gate_simulators.run_id(run_root(event.get("cwd")) or run_root(os.environ.get("CLAUDE_PROJECT_DIR")))
    CALL.update(cwd=event.get("cwd"), own_vars=own_variables(command), git_config=git_config_variables(command),
                simulators=gate_simulators.Context(command, run, WRAPPERS))
    found = refusal(command, event.get("cwd"))
    if isinstance(found, gate_simulators.Refusal):
        print(gate_simulators.REFUSAL.format(what=found, name=gate_simulators.own_name(run)), file=sys.stderr)
        return 2
    if found:
        message = gate_files.FILE_REFUSAL if isinstance(found, gate_files.FileWrite) else (
            STOP_REFUSAL if isinstance(found, Stop) else REFUSAL)
        print(message.format(what=found), file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
