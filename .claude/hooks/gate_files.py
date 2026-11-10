#!/usr/bin/env python3
"""A no-mistakes gate agent may not disable the gate's git hooks by writing files.

.githooks/pre-push, pre-commit and reference-transaction guard a gate run's HEAD and refuse
the agent's commits and pushes. scripts/install-gate-guard.sh copies them into the gate's own
hooks folder, which every run worktree takes its hooks from (core.hooksPath), and the gate sets
core.hooksPath in each run worktree's config.worktree. gate-agent-guard.py refuses the git
commands that would turn those hooks off or move HEAD past the change. But the hook files and
config.worktree are ordinary files: an agent that overwrites, empties or deletes a gate hook, or
points core.hooksPath away in config.worktree, turns the guards off for this run and -- because
the hooks folder is shared -- for every later run, until install-gate-guard.sh runs again.

So in a gate run, in the gate's own repository, this module refuses any command or file-tool call
that would write, replace, empty, delete or chmod one of the gate's hook files (any file in the
gate's hooks folder) or the run worktree's config.worktree:
  - a shell redirection (> or >>) to such a path;
  - a writer command whose target is such a path: cp, mv, tee, sed -i, dd, install, ln, truncate,
    rm, unlink, shred, chmod, chown, touch;
  - a sed script whose w or W command, or s command's w flag, writes such a path, or whose e command
    or s command's e flag runs a command that names one;
  - awk code that prints to a file or a command, or runs one with system() or | getline, and names
    such a path, or builds one from a hook's name;
  - interpreter code (python, node, ruby, perl) inline, in a here-string or heredoc, or piped in on
    standard input, that names such a path at all, or writes a path it builds from a hook's name;
  - Claude's Write, Edit, MultiEdit or NotebookEdit tool pointed at such a path.
Reading the hook files (cat, grep, sed -n, awk, running them) and writing anywhere else stay allowed,
and outside the gate's repository -- a crewmate's own clone, a scratch repository -- nothing is refused.

gate-agent-guard.py imports this module and calls writes_protected() for each parsed Bash command,
with the words a pipe may feed it, code_refusal() for a heredoc fed to an interpreter,
program_refusal() for the commands a heredoc feeds and file_tool_refusal() for a file-tool call; a FileWrite result is shown with FILE_REFUSAL. It also
reads every command in COMMANDS behind a wrapper such as env, nice or xargs.
"""

import os
import re
import subprocess

# Claude Code's file-writing tools, whose PreToolUse call carries the target path, not a Bash command.
FILE_TOOLS = {"Write", "Edit", "MultiEdit", "NotebookEdit"}
# Commands that create, replace, empty, delete or change the mode of a file named in their arguments.
# A redirection (> or >>) is read from the command's own redirects, so it needs no command here.
WRITER_COMMANDS = {"cp", "mv", "tee", "sed", "gsed", "dd", "install", "ln", "truncate", "gtruncate",
                   "rm", "unlink", "shred", "chmod", "chown", "touch"}
INTERPRETERS = {"python", "node", "ruby", "perl"}
SEDS = {"sed", "gsed"}
AWKS = {"awk", "gawk", "mawk", "nawk"}
# Interpreters that edit the files named in their arguments in place when given -i (perl -i, ruby -i,
# gawk -i inplace). sed's -i is covered by WRITER_COMMANDS. A -i, -pi, -i.bak or --in-place marks it.
INPLACE_INTERPRETERS = {"perl", "ruby", "awk", "gawk", "mawk"}
INPLACE_FLAG = re.compile(r"^-[A-Za-z]*i")
# Every command whose words this module reads, which gate-agent-guard.py reads behind a wrapper too.
COMMANDS = WRITER_COMMANDS | INTERPRETERS | SEDS | AWKS | INPLACE_INTERPRETERS
# Options after which an interpreter runs code from its command line or a module, not from standard
# input: python's -c and -m, perl's -e and -E, ruby's -e, node's -e, -p, --eval and --print, each also
# at the end of a cluster of flags that take no value (perl -lne, python -Ic, node -pe).
CODE_OPTIONS = {
    "python": re.compile(r"^-[bBdEhiIOPqRsSuvVx]*[cm]"),
    "perl": re.compile(r"^-[0-9acflnpsStTuUvwWX]*[eE]"),
    "ruby": re.compile(r"^-[0-9acdlnpsSvwy]*e"),
    "node": re.compile(r"^(?:-[cip]*[ep]$|--(?:eval|print)(?:=|$))"),
}
# Interpreter options whose value is the next word, which is then not the script's file: python -W and
# -X, perl's and ruby's -I, ruby -r and -C, node -r, --require, --import, --loader and -C.
VALUE_OPTIONS = {"-W", "-X", "-I", "-r", "-C", "--require", "--import", "--loader", "--experimental-loader",
                 "--conditions", "--input-type", "--env-file", "--title"}
# awk code that writes a file or runs a command: print or printf to a file (>, >>) or a command (|),
# system(), a command read with | getline, or gawk's inplace extension. A > before print is a comparison,
# and a string between print and its > may hold ; { or }: print "true; exit 0" > "<hook>".
AWK_WRITE = re.compile(r"""\bprintf?\b(?:"(?:[^"\\]|\\.)*"|[^;{}\n"])*?[>|]|\bsystem\s*\(|\|\s*&?\s*getline\b|\binplace\b""")
# An awk variable set on the command line, as -v f=FILE or an operand f=FILE: its value is the path.
AWK_ASSIGNMENT = re.compile(r"^(?:-v)?[A-Za-z_][A-Za-z0-9_]*=")
# awk code that names its input files, so one of them can be where it writes: print > FILENAME, ARGV[1].
AWK_INPUT_NAMES = re.compile(r"\b(?:ARGV|FILENAME)\b")
# Shell text a sed e command runs counts as code that writes, as a shell command can write any file.
ANYTHING = re.compile("")
# A write redirection or writer command whose target is built from git rev-parse --git-path, so
# tokenizing cannot split the path out: > `git rev-parse --git-path hooks`/pre-push, cp x $(... hooks).
# sed counts only with -i (-i, -Ei, -i.bak, --in-place): without it sed only prints what it reads.
RAW_GITPATH_WRITE = re.compile(
    r"""(?:>>?|\b(?:cp|mv|tee|install|ln|truncate|dd)\b[^>;&|]*|"""
    r"""\b(?:sed|gsed)\b[^>;&|]*?(?:\s-[A-Za-z]*i|--in-place)[^>;&|]*)\s*['"]?[`$]\(?"""
    r"""[^)`'";&|]*rev-parse[^)`'";&|]*--git-path[=\s]+(?:hooks|config\.worktree)""", re.I)
# A write or delete primitive in inline interpreter code. With a protected file's name it refuses.
# open() in a write mode: python's and ruby's "w", "a", "x" or "r+", and perl's and ruby's ">", ">>",
# "+<" or a pipe, as in perl's open(F, ">file") and open(my $fh, '>', $file), with or without parentheses.
INLINE_WRITE = re.compile(
    r"""\b(?:(?:sys)?open|File\.new)\b\s*\(?.*?,\s*(?:mode\s*=\s*)?["'](?:[wax]|r[bt]?\+|\+?>|\+<|\|)|"""
    r"""\bO_(?:WRONLY|RDWR|CREAT|TRUNC|APPEND)\b|\b(?:unlink|rename|symlink)\b|\bFileUtils\b|"""
    r"""\bwrite_(?:text|bytes)\b|\bwriteFile\b|"""
    r"""\bappendFile\b|\bwriteFileSync\b|\bFile\.(?:write|open|delete|unlink)|\bIO\.write\b|\.truncate\b|"""
    r"""\bos\.(?:remove|unlink|rename|replace)\b|\bfs\.(?:write|append|unlink|rm|copy|rename)|\bshutil\.(?:copy|move)|"""
    r"""\bos\.system\b|\bsubprocess\b|\bPopen\b|\bpopen\b|\bexecSync\b|\bspawnSync\b|system\s*\(|`[^`]*>""")
# Git asked for a protected path: rev-parse --git-path hooks or config.worktree, or --git-common-dir,
# in shell words or as separate arguments in code (['git', 'rev-parse', '--git-path', 'hooks']).
GIT_PATH_QUERY = re.compile(r"""--git-path[=\s'",]+(?:hooks|config\.worktree)|--git-common-dir""")
# A protected file named literally, or git asked for its path, inside an unresolved target or inline code.
PROTECTED_NAMES = re.compile(
    r"""(?:^|[/\s'"=([])(?:reference-transaction|pre-commit|pre-push|config\.worktree)(?:['")\s\]]|$)|"""
    + GIT_PATH_QUERY.pattern)
# The mode perl and ruby put before the file in open(F, ">file"): >, >>, +<, +>, < or a pipe.
OPEN_MODE = re.compile(r"""^\s*(?:\+?(?:>>|>|<)|\|)\s*""")
# A $(git rev-parse ... ) or `git rev-parse ... ` that resolves to one of the protected paths.
GITPATH_SUB = re.compile(r"""\$\(([^()]*rev-parse[^()]*)\)|`([^`]*rev-parse[^`]*)`""")

FileWrite = type("FileWrite", (str,), {})  # a refusal of a write to a protected gate file
FILE_REFUSAL = (
    "Refused by .claude/hooks/gate-agent-guard.py: no-mistakes gate agents may not write, replace, "
    "empty, delete or chmod the gate's own git hook files or the run worktree's config.worktree ({what}). "
    "Those files keep the gate's hooks guarding HEAD for this run and every later run; the gate installs "
    "them. Read them if you need to, but do not change them. To look at another commit, use git show, "
    "git diff or a worktree of your own, and leave the run worktree's HEAD where the gate left it."
)

# The gate's hooks folder and the run worktree's config.worktree, per working folder. Computed with the
# hook's own clean git, so an agent's inline core.hooksPath cannot hide the real gate hooks folder.
_targets_cache = {}


def command_name(word):
    return re.sub(r"[0-9.]+$", "", os.path.basename(word)) or os.path.basename(word)


def gate_targets(here):
    """(hooks_dir, config_worktree) when `here` is in the gate's own repository, else (None, None)."""
    key = here or ""
    if key in _targets_cache:
        return _targets_cache[key]
    hooks = cfgwt = None
    try:
        result = subprocess.run(["git", "rev-parse", "--path-format=absolute", "--git-common-dir",
                                 "--git-path", "hooks", "--git-path", "config.worktree"],
                                cwd=here or None, capture_output=True, text=True, timeout=5)
        lines = result.stdout.splitlines() if result.returncode == 0 else []
    except (OSError, subprocess.SubprocessError):
        lines = []
    if len(lines) == 3:
        common, hooks, cfgwt = (os.path.realpath(p) for p in lines)
        home = os.environ.get("NM_HOME") or os.path.join(os.path.expanduser("~"), ".no-mistakes")
        in_gate = (re.search(r"/\.no-mistakes/(?:repos|worktrees)/", common + os.sep) is not None or
                   common.startswith(os.path.realpath(os.path.join(home, "repos")) + os.sep) or
                   common.startswith(os.path.realpath(os.path.join(home, "worktrees")) + os.sep))
        if not in_gate:
            hooks = cfgwt = None
    _targets_cache[key] = (hooks, cfgwt)
    return hooks, cfgwt


def _substitute_gitpaths(text, hooks, cfgwt):
    """Replace a $(git rev-parse --git-path hooks) or --git-path config.worktree with the real path."""
    def repl(match):
        inner = match.group(1) or match.group(2)
        if "config.worktree" in inner:
            return cfgwt or "\x00"
        if "--git-common-dir" in inner or re.search(r"--git-path[=\s]+hooks", inner):
            return (os.path.dirname(hooks) if "--git-common-dir" in inner else hooks) or "\x00"
        return "\x00"
    return GITPATH_SUB.sub(repl, text)


def _resolve(text, here, hooks, cfgwt):
    """A write target as an absolute path, or None when an expansion leaves it unknown."""
    text = text.strip().strip("'\"")
    if text.startswith("of="):
        text = text[3:]
    text = _substitute_gitpaths(text, hooks, cfgwt)
    text = os.path.expanduser(text)
    if "\x00" in text or re.search(r"[$`]", text):
        return None
    if not os.path.isabs(text):
        if not here:
            return None
        text = os.path.join(here, text)
    return os.path.normpath(text)


def _names_protected(path, hooks, cfgwt):
    """Which protected file `path` is: config.worktree, the hooks folder or a file inside it; else None.

    Unlike _hits, a folder above the hooks folder does not count: code may name the home folder.
    """
    path = os.path.realpath(path)
    if cfgwt and path == cfgwt:
        return "the run worktree's config.worktree"
    if hooks and (path == hooks or path.startswith(hooks + os.sep)):
        return "a git hook in the gate's hooks folder"
    return None


def _hits(path, hooks, cfgwt):
    path = os.path.realpath(path)
    if cfgwt and path == cfgwt:
        return "the run worktree's config.worktree"
    if hooks and (path == hooks or os.path.dirname(path) == hooks or
                  path.startswith(hooks + os.sep) or hooks.startswith(path + os.sep)):
        return "a git hook in the gate's hooks folder"
    return None


def _candidate_targets(argv):
    """The write-target words of a writer or in-place command: its non-option words (and dd's of=)."""
    name = command_name(argv[0]) if argv else ""
    inplace = name in INPLACE_INTERPRETERS and any(
        w == "--in-place" or w.startswith("--in-place") or (not w.startswith("--") and INPLACE_FLAG.match(w))
        for w in argv[1:])
    if name not in WRITER_COMMANDS and not inplace:
        return []

    # sed/gsed: only a writer if it has -i flag (short or long form)
    if name in {"sed", "gsed"}:
        has_i_flag = any(
            w == "--in-place" or w.startswith("--in-place") or (not w.startswith("--") and INPLACE_FLAG.match(w))
            for w in argv[1:])
        if not has_i_flag:
            return []

    # Commands where only the last non-option argument is the write destination (unless -t/--target-directory is used)
    dest_only_commands = {"cp", "install", "ln"}
    if name in dest_only_commands:
        target_opt_values = []
        positional = []
        i = 1
        while i < len(argv):
            word = argv[i]
            if word in {"-t", "--target-directory"}:
                # Next word is the target directory
                if i + 1 < len(argv):
                    target_opt_values.append(argv[i + 1])
                    i += 2
                else:
                    i += 1
            elif word.startswith("--target-directory="):
                # --target-directory=<value>
                target_opt_values.append(word.split("=", 1)[1])
                i += 1
            elif word.startswith("-t") and not word.startswith("--") and len(word) > 2:
                # -tVALUE form where value is attached, like -t/hooks
                target_opt_values.append(word[2:])
                i += 1
            elif word.startswith("-") and not word.startswith("--") and "t" in word:
                # Check for -t in short option clusters: -pt, -Dt, -sft, -vpt, etc.
                t_index = word.rfind("t")  # Find the last 't' in the option cluster
                if t_index > 0 and t_index == len(word) - 1:
                    # 't' is the last character: -pt, -Dt, -sft
                    # Target is the next argument
                    if i + 1 < len(argv):
                        target_opt_values.append(argv[i + 1])
                        i += 2
                    else:
                        i += 1
                elif t_index > 0 and t_index < len(word) - 1:
                    # 't' is in the middle with something after: -pt/hooks, -t/hooks
                    target_opt_values.append(word[t_index + 1:])
                    i += 1
                else:
                    i += 1
            elif not word.startswith("-"):
                positional.append(word)
                i += 1
            else:
                i += 1
        # Return targets from -t/--target-directory if present, else return last positional argument
        return target_opt_values if target_opt_values else (positional[-1:] if positional else [])

    # For mv, both sources (deleted) and destination are write targets
    if name == "mv":
        targets = []
        for word in argv[1:]:
            if not word.startswith("-"):
                targets.append(word)
        return targets

    # For all other writer commands, take all non-option arguments as targets
    targets = []
    for word in argv[1:]:
        if word.startswith("of="):
            targets.append(word)  # dd of=FILE; _resolve strips the of= prefix
        elif not word.startswith("-"):
            targets.append(word)
    return targets


def _check(target, here, hooks, cfgwt):
    """A FileWrite reason when `target` names a protected path, else None."""
    resolved = _resolve(target, here, hooks, cfgwt)
    if resolved is not None:
        hit = _hits(resolved, hooks, cfgwt)
        return FileWrite(hit) if hit else None
    # Unresolved (a variable or substitution we could not expand): refuse if it still names a protected file.
    return FileWrite("a protected gate file") if PROTECTED_NAMES.search(target) else None


def writes_protected(argv, here, stdin=()):
    """What a parsed simple command would write that a gate agent may not, or None.

    argv is the command's words, with any redirection targets on argv.redirects and here-strings on
    argv.herestrings. stdin is the text a pipe or heredoc may feed the command: the words of the
    commands before a |, as printf's in printf 'open(F, ">hook")' | perl, or a heredoc's body. Checks
    the redirections, a writer command's file arguments, sed scripts, awk code, and interpreter code
    inline or read from standard input.
    """
    hooks, cfgwt = _gate_targets_from(here)
    if not hooks and not cfgwt:
        return None
    for target in getattr(argv, "redirects", ()):
        found = _check(target, here, hooks, cfgwt)
        if found:
            return found
    for target in _candidate_targets(argv):
        found = _check(target, here, hooks, cfgwt)
        if found:
            return found
    return _program_refusal(argv, here, stdin, hooks, cfgwt)


def program_refusal(commands, here, stdin):
    """What the program of any of these interpreter, sed or awk commands would write that a gate agent may
    not, or None: its code inline, in a here-string, or in stdin, the text a pipe or heredoc feeds it, as
    a heredoc's body feeds sed -n -f - <<EOF. Unlike writes_protected it leaves the commands' redirections
    and file arguments alone, which the caller already checked in the folder each command runs in."""
    hooks, cfgwt = _gate_targets_from(here)
    for argv in commands if hooks or cfgwt else ():
        found = _program_refusal(argv, here, stdin, hooks, cfgwt)
        if found:
            return found
    return None


def _gate_targets_from(here):
    """gate_targets for `here`, or for the folder the hook runs in when `here` is not in a gate repository."""
    hooks, cfgwt = gate_targets(here)
    if not hooks and not cfgwt and here:
        hooks, cfgwt = gate_targets(None)
    return hooks, cfgwt


def _program_refusal(argv, here, stdin, hooks, cfgwt):
    name = command_name(argv[0]) if argv else ""
    herestrings = list(getattr(argv, "herestrings", ()))
    if name in INTERPRETERS:
        piped = list(stdin) if _program_from_stdin(name, argv[1:]) else []
        return _inline_refusal(list(argv[1:]) + piped, herestrings, here, hooks, cfgwt)
    if name in AWKS:
        return _awk_refusal(argv[1:], list(stdin) + herestrings, here, hooks, cfgwt)
    if name in SEDS:
        return _sed_refusal(argv[1:], list(stdin) + herestrings, here, hooks, cfgwt)
    return None


def _program_from_stdin(name, args):
    """True when an interpreter reads its program from standard input, as perl does in printf '...' | perl:
    no -c, -e or the like, and no script file before a - (python3 -, perl, node)."""
    code = CODE_OPTIONS.get(name)
    i = 0
    while i < len(args):
        word = args[i]
        if word == "-":
            return True
        if word == "--":
            return i + 1 >= len(args) or args[i + 1] == "-"
        if code and code.match(word):
            return False
        if not word.startswith("-"):
            return False  # the script's file
        i += 2 if word in VALUE_OPTIONS else 1
    return True


def _script_from_stdin(args):
    """True when sed or awk reads its script from standard input: -f -, -f /dev/stdin or --file=-."""
    for i, word in enumerate(args):
        value = None
        if word == "--file" or re.match(r"^-[A-Za-z]*f$", word):
            value = args[i + 1] if i + 1 < len(args) else None
        elif word.startswith("--file="):
            value = word[len("--file="):]
        elif re.match(r"^-[A-Za-z]*f.", word) and not word.startswith("--"):
            value = word[word.index("f") + 1:]
        if value in ("-", "/dev/stdin", "/dev/fd/0"):
            return True
    return False


def _awk_refusal(args, stdin, here, hooks, cfgwt):
    """awk code that prints to a file or a command, or runs one, and names a protected path or builds one
    from a hook's name, as in awk 'BEGIN{print "exit 0" > "<hooks>/pre-push"}'.

    The code is every word after awk, with the value of each -v name=value or name=value operand read as
    a path, and a program it reads with -f - from a pipe, here-string or heredoc. What a pipe or
    here-string feeds awk counts too, since code such as print > $0 or system($0) writes to or runs the
    lines it reads: printf '<hook>\n' | awk '{print "exit 0" > $0}'. A file awk reads counts only when
    the code names its input files with FILENAME or ARGV, as print > FILENAME writes the file it reads.
    awk that only reads, as awk 'NR<3' <hook> does, is allowed.
    """
    program = list(stdin) if _script_from_stdin(args) else []
    code = "\n".join(list(args) + program)
    if not AWK_WRITE.search(code):
        return None
    inputs = set() if AWK_INPUT_NAMES.search(code) else _awk_inputs(args)
    words = [AWK_ASSIGNMENT.sub("", word) for i, word in enumerate(args) if i not in inputs]
    return _inline_refusal(words + list(stdin), program, here, hooks, cfgwt, AWK_WRITE)


def _awk_inputs(args):
    """The indexes in args of the files awk reads: the operands after its program that set no variable.
    -f, -v and -F take a value, joined or as the next word; with -f the program is in a file, so every
    operand is an input."""
    inputs, program, i = set(), False, 0
    while i < len(args):
        word = args[i]
        i += 1
        if word == "--":
            for j in range(i, len(args)):
                if not program:
                    program = True
                elif not AWK_ASSIGNMENT.match(args[j]):
                    inputs.add(j)
            break
        if word.startswith("--"):
            option, has_value, _ = word.partition("=")
            program = program or option in ("--file", "--source")
            i += 1 if option in ("--file", "--source", "--assign", "--field-separator") and not has_value else 0
        elif word.startswith("-") and len(word) > 1:
            program = program or word[1] == "f"
            i += 1 if word in ("-f", "-v", "-F") else 0
        elif not program:
            program = True
        elif not AWK_ASSIGNMENT.match(word):
            inputs.add(i - 1)
    return inputs


def _sed_refusal(args, stdin, here, hooks, cfgwt):
    """A sed script that writes a protected path, or runs a command that names one.

    sed writes the file its w or W command, or its s command's w flag, names, and empties it as it reads
    the script, even with no input: sed -n 'w <hooks>/pre-push' /dev/null. GNU sed's e command, and its
    s command's e flag, run a command: the text after e, or each line sed reads, after the substitution
    for s///e, so the s command's text and what a pipe feeds sed both count. sed that only prints,
    substitutes or reads a file with r stays allowed.
    """
    files, commands = [], []
    for script in _sed_scripts(args, stdin):
        written, run = _sed_parts(script)
        files += written
        commands += run
    for target in files:
        found = _check(target, here, hooks, cfgwt)
        if found:
            return found
    if files and GIT_PATH_QUERY.search(" ".join(args)):
        return FileWrite("a protected gate file")  # a w file built across words: w`git rev-parse ... hooks`/x
    for command, runs_input in commands:  # a bare e or s///e runs the lines sed reads as commands
        text = "\n".join([command] + (list(stdin) if runs_input else []))
        found = _inline_refusal(_shell_words(text), (), here, hooks, cfgwt, ANYTHING)
        if found:
            return found
    return None


def _sed_scripts(args, stdin):
    """The scripts a sed command runs: each -e or --expression value, what -f - reads from standard input,
    and with neither -e nor -f its first operand. BSD's -i and -I take the next word as a suffix
    (sed -i '' ...) where GNU's take none, and GNU's -l takes the next word as a number where BSD's takes
    none, so after one of them the next two operands are read as scripts."""
    scripts, operands, named, ambiguous, i = [], [], False, False, 0
    while i < len(args):
        word = args[i]
        i += 1
        if word == "--":
            operands += args[i:]
            break
        if word.startswith("--"):
            option, has_value, value = word.partition("=")
            if option in ("--expression", "--file"):
                if not has_value and i < len(args):
                    value, i = args[i], i + 1
                named = True
                if option == "--expression":
                    scripts.append(value)
            continue
        if word.startswith("-") and len(word) > 1:
            for j, letter in enumerate(word[1:], 2):
                if letter in "ef":
                    value = word[j:]
                    if not value and i < len(args):
                        value, i = args[i], i + 1
                    named = True
                    if letter == "e":
                        scripts.append(value)
                    break
                if letter in "iIl":
                    ambiguous = ambiguous or j == len(word)  # nothing joined, so the next word may be its value
                    break
            continue
        operands.append(word)
    if _script_from_stdin(args):
        scripts += list(stdin)
    if not named:
        scripts += operands[:2 if ambiguous else 1]
    return scripts


def _sed_parts(script):
    """The files a sed script writes (w, W and the s command's w flag) and the commands it runs, as
    (files, commands). Each command is (text, runs_input): an e command's text, with runs_input when a
    bare e runs the line sed read, or an s command's replacement when its e flag runs the line the
    substitution made.

    Each command may start with an address (a line number, $, /regex/ or \\cregexc, two of them with a
    comma between, and ! to invert it). The text of a, i and c, the file of r, R, w and W, and the
    command of e run to the end of the line; a label (:, b, t, T) runs to a ; or the end of the line, as
    GNU sed reads it. Anything this does not know is skipped a character at a time.
    """
    files, commands = [], []
    i, n = 0, len(script)

    def line_end(j):
        end = script.find("\n", j)
        end = n if end < 0 else end
        return script[j:end].strip(), end + 1

    def past(j, delimiter):
        """Just past the next delimiter from j that no backslash escapes."""
        while j < n and script[j] != delimiter:
            j += 2 if script[j] == "\\" else 1
        return j + 1

    while i < n:
        c = script[i]
        i += 1
        if c in " \t\n;{}!,0123456789$+~IM":
            continue
        if c == "#":
            _, i = line_end(i)
        elif c == "/":
            i = past(i, "/")
        elif c == "\\" and i < n:
            i = past(i + 1, script[i])
        elif c in "wW":
            target, i = line_end(i)
            files.append(target)
        elif c == "e":
            command, i = line_end(i)
            commands.append((command, not command))
        elif c in "aicrR":
            text, i = line_end(i)
            while text.endswith("\\") and i < n:
                text, i = line_end(i)
        elif c in ":btTv":
            while i < n and script[i] not in ";\n":
                i += 1
        elif c in "sy" and i < n:
            delimiter = script[i]
            middle = past(i + 1, delimiter)
            i = past(middle, delimiter)
            replacement = script[middle:i - 1].replace("\\" + delimiter, delimiter)
            while c == "s" and i < n and script[i] in "gpiImMe0123456789w":
                if script[i] == "w":
                    target, i = line_end(i + 1)
                    files.append(target)
                    break
                if script[i] == "e":
                    commands.append((replacement, True))
                i += 1
    return files, commands


def _shell_words(text):
    """The words of shell text, split at spaces, quotes and the characters between commands."""
    return [word for word in re.split(r"""[\s;&|<>()'"`]+""", text) if word]


def _inline_refusal(args, herestrings, here, hooks, cfgwt, write=INLINE_WRITE):
    """Interpreter code that names a protected path at all, or writes a path it builds from one's name.

    The code is every word after the interpreter's name, any here-string and a heredoc fed to it, and
    what a pipe feeds an interpreter that reads its program from standard input, not just the value of
    an option such as -c or -e: each interpreter reads its options its own way (perl -lne, perl -p -e,
    node -p, python -I -c, perl -e'...'), and a word mistaken for an option's value would hide the code.
    Gate work never needs to name a gate hook or config.worktree in code, so naming one is refused
    whatever the code does with it: a string literal in the code, a word in one (system("rm <hook>")),
    or a word passed to it (node -e '...writeFileSync(process.argv[1]...)' "$(... --git-path
    hooks)/pre-commit"), that is one of those files, or code that asks git for their path. No list of
    write primitives names every way code can write a file; perl's open(F, ">file") was one such list's
    gap. A protected file's name the code joins to a path it only builds as it runs ("$ENV{H}/pre-push")
    is refused with a write primitive: write finds them, INLINE_WRITE in python, node, ruby and perl
    code, AWK_WRITE in awk's, and ANYTHING in shell text a sed e command runs.
    """
    words = list(args) + list(herestrings)
    text = "\n".join(words)
    if GIT_PATH_QUERY.search(text):
        return FileWrite("a protected gate file")
    literals = re.findall(r"""["']([^"']+)["']""", text)
    literals += [word for literal in literals for word in _shell_words(literal)]
    positional = [word for word in args if not word.startswith("-")]
    for word in literals + positional:
        resolved = _resolve(OPEN_MODE.sub("", word), here, hooks, cfgwt)
        hit = resolved and _names_protected(resolved, hooks, cfgwt)
        if hit:
            return FileWrite(hit)
    if not write.search(text):
        return None
    for word in literals + positional:
        found = _check(OPEN_MODE.sub("", word), here, hooks, cfgwt)
        if found:
            return found
    return FileWrite("a protected gate file") if PROTECTED_NAMES.search(text) else None


def code_refusal(code, here):
    """What interpreter code fed in on a heredoc (python3 - <<'EOF') would write that a gate agent may not."""
    hooks, cfgwt = gate_targets(here)
    if not hooks and not cfgwt and here:
        hooks, cfgwt = gate_targets(None)
    if not hooks and not cfgwt:
        return None
    return _inline_refusal((), (code,), here, hooks, cfgwt)


def rawtext_refusal(text, here):
    """A write whose target git rev-parse --git-path builds, which tokenizing cannot split out.

    Covers `> `git rev-parse --git-path hooks`/pre-push` and the unquoted $() form.
    """
    hooks, cfgwt = gate_targets(here)
    if not (hooks or cfgwt) and here:
        hooks, cfgwt = gate_targets(None)
    if (hooks or cfgwt) and RAW_GITPATH_WRITE.search(text):
        return FileWrite("a git hook in the gate's hooks folder or the run worktree's config.worktree")
    return None


def file_tool_refusal(event):
    """What a Write, Edit, MultiEdit or NotebookEdit call would write that a gate agent may not, or None."""
    tool_input = event.get("tool_input") or {}
    path = tool_input.get("file_path") or tool_input.get("notebook_path")
    if not path:
        return None
    here = event.get("cwd")
    hooks, cfgwt = gate_targets(here)
    if not hooks and not cfgwt and here:
        hooks, cfgwt = gate_targets(None)
    if not hooks and not cfgwt:
        return None
    resolved = _resolve(str(path), here, hooks, cfgwt)
    if resolved is None:
        return None
    hit = _hits(resolved, hooks, cfgwt)
    return FileWrite(hit) if hit else None
