#!/usr/bin/env python3
"""A no-mistakes gate agent may not disable the gate's git hooks by writing files.

.githooks/pre-push, pre-commit and reference-transaction guard a gate run's HEAD and refuse
the agent's commits and pushes. scripts/install-gate-guard.sh copies them into the gate's own
hooks folder, which every run worktree takes its hooks from (core.hooksPath), and the gate sets
core.hooksPath in each run worktree's config.worktree. gate-agent-guard.py refuses the git
commands that would turn those hooks off or move HEAD past the change. But the hook files and
config.worktree are ordinary files: an agent that overwrites, empties or deletes a gate hook, or
points core.hooksPath away in config.worktree, turns the guards off for this run and -- because
the hooks folder is shared -- for every later run, until install-gate-guard.sh runs again. The
installer also puts .githooks/pre-receive there as pre-receive.no-mistakes-user, which the gate's
own pre-receive runs to refuse a push that names no issue; overwriting either turns that check off.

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
  - a find that selects such a path, by its starting points (a -files0-from list included) and its
    -name, -path and -type tests, and deletes it (-delete) or runs a command on it that writes it
    (-exec rm {} \\;, -execdir, -ok), or that writes such a path with -fprint, -fprintf or -fls;
  - a command xargs runs that writes such a path it reads from a pipe, here-string, heredoc or list
    file (echo <hook> | xargs rm -f, xargs rm < <list>, xargs -a <list>), a shell's $1 or "$@" included;
  - a shell -c script that writes such a path it is given as a positional parameter (sh -c 'rm "$1"' _
    <hook>), and a write through a variable a while-read or for loop, an assignment or an array sets to one
    (while read f; do rm "$f"; done <<< <hook>, a=(<hook>), mapfile), or through a positional parameter
    that set --, a function's call or sh -s gives one (f() { rm "$1"; }; f <hook>), which gate_variables.py reads;
  - Claude's Write, Edit, MultiEdit or NotebookEdit tool pointed at such a path.
Reading the hook files (cat, grep, sed -n, awk, running them) and writing anywhere else stay allowed,
and outside the gate's repository -- a crewmate's own clone, a scratch repository -- nothing is refused.
Which repository a folder is in comes from git (gate_git.py), with no time limit of its own. When git fails
there, or answers what it cannot mean, the guard refuses the call: reading the failure as "not the gate's
repository" let every one of these writes through on a busy Mac.

gate-agent-guard.py imports this module and calls writes_protected() for each parsed Bash command,
with the words a pipe may feed it, code_refusal() for a heredoc fed to an interpreter,
program_refusal() for the commands a heredoc feeds, selected_refusal() for a find or a command xargs
runs, positional() for a shell's -c script, and file_tool_refusal() for a file-tool call; a FileWrite result
is shown with FILE_REFUSAL. It also reads every command in COMMANDS behind a wrapper such as env, nice or xargs.
"""

import fnmatch
import glob
import os
import re
import shlex

import gate_git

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
    r"""(?:^|[/\s'"=([])(?:reference-transaction|pre-commit|pre-push|pre-receive(?:\.no-mistakes-user)?|config\.worktree)(?:['")\s\]]|$)|"""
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
    """(hooks_dir, config_worktree) in the gate's own repository, else (None, None); gate_git.Unchecked when
    git fails in a folder in a repository, or answers what it cannot mean."""
    key = here or ""
    if key in _targets_cache:
        return _targets_cache[key]
    hooks = cfgwt = None
    result = gate_git.lookup(["rev-parse", "--path-format=absolute", "--git-common-dir",
                              "--git-path", "hooks", "--git-path", "config.worktree"], here)
    lines = []
    if result is not None and result.returncode == 0:
        lines = result.stdout.splitlines()
        if len(lines) != 3:
            raise gate_git.failed(result, here)
    elif result is not None and not gate_git.outside_repository(result):
        raise gate_git.failed(result, here)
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


def program_refusal(commands, here, stdin, run=None):
    """What the program of any of these interpreter, sed or awk commands would write that a gate agent may
    not, or None: its code inline, in a here-string, or in stdin, the text a pipe or heredoc feeds it, as
    a heredoc's body feeds sed -n -f - <<EOF. Unlike writes_protected it leaves the commands' redirections
    and file arguments alone, which the caller already checked in the folder each command runs in. With
    run, a find or xargs among them is checked too (selected_refusal), as xargs rm <<EOF reads its items."""
    hooks, cfgwt = _gate_targets_from(here)
    for argv in commands if hooks or cfgwt else ():
        found = _program_refusal(argv, here, stdin, hooks, cfgwt) or (run and selected_refusal(argv, here, stdin, run))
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


# A find selects files by itself, and xargs passes what it reads as arguments, so neither names the gate
# file it writes: find <hooks> -name pre-push -delete, find ... -exec rm {} \;, echo <hook> | xargs rm.
FINDS = {"find", "bfs"}
SHELLS = {"sh", "bash", "zsh", "dash", "ksh"}
# find primaries that run a command on each file it selects, up to the ; or {} + that ends the command.
FIND_RUNS = {"-exec", "-execdir", "-ok", "-okdir"}
# Primaries that print the files find selects, which a pipe then feeds the next command.
FIND_PRINTS = {"-print", "-print0", "-printf", "-ls", "-fprint", "-fprint0", "-fprintf", "-fls"}
# GNU find's and bfs' primaries that write what they print to the file named after them.
FIND_WRITES_TO = {"-fprint", "-fprint0", "-fprintf", "-fls"}
# Tests of a file's name or path that this module matches against each gate file a find could reach,
# with whether they ignore case. Other tests are taken to pass.
FIND_NAME_TESTS = {"-name": False, "-iname": True, "-path": False, "-ipath": True, "-wholename": False,
                   "-iwholename": True}
# Primaries whose value is the next word (two for -fprintf), so the value is not read as a primary.
FIND_VALUE_PRIMARIES = set(FIND_NAME_TESTS) | {
    "-regex", "-iregex", "-lname", "-ilname", "-type", "-xtype", "-maxdepth", "-mindepth", "-newer",
    "-anewer", "-cnewer", "-Bnewer", "-perm", "-user", "-group", "-uid", "-gid", "-size", "-mtime",
    "-atime", "-ctime", "-Btime", "-mmin", "-amin", "-cmin", "-Bmin", "-inum", "-links", "-samefile",
    "-fstype", "-used", "-context", "-regextype", "-printf", "-fprint", "-fprint0", "-fls", "-flags",
    "-xattrname", "-files0-from"}
# Operators that join tests other than by and, and bfs' -exclude. With one, every test is taken to pass.
FIND_OPERATORS = {"!", "-not", "-o", "-or", "(", ")", ",", "-exclude"}
# xargs options that take a value, joined (-n1) or as the next word; GNU's -e, -i and -l take one only
# when it is joined. -I, -J, -i and --replace name the string xargs replaces with each item it reads.
XARGS_VALUE_LETTERS = set("EIJLnPRSsad")
XARGS_JOINED_LETTERS = set("eil")
XARGS_VALUE_LONG = {"--arg-file", "--delimiter", "--max-args", "--max-procs", "--max-chars",
                    "--process-slot-var"}


class Run(list):
    """A command one simple command runs. xargs is the xargs words before it (xargs and its options) when
    xargs runs it, since xargs then passes the items it reads as the command's arguments."""

    def __init__(self, command, simple=()):
        super().__init__(command)
        self.xargs = _xargs_words(list(simple), list(command))


def _xargs_words(simple, command):
    """The words from the xargs that runs `command` up to it, when `command` ends `simple` behind xargs."""
    n = len(simple) - len(command)
    if n <= 0 or simple[n:] != command:
        return None
    names = [os.path.basename(word) for word in simple[:n]]
    if "xargs" not in names:
        return None
    return simple[len(names) - 1 - names[::-1].index("xargs"):n]


def selected_refusal(argv, here, stdin, run):
    """What a find or xargs would write in a gate file it never names, or None.

    find writes the files it selects with -delete, or with the command an -exec, -execdir, -ok or -okdir
    runs with {} in its words: find <hooks> -name pre-push -exec rm {} \\;. xargs passes each item it
    reads as an argument of the command it runs: echo <hook> | xargs rm -f, or with -I {} in its place.
    So each command they run is checked again with each gate file they may select or read in its words,
    by run(words, folder), which checks a command as the guard checks any other: a writer, a shell's
    script, interpreter code. A shell's positional parameters ($1, "$@") count as the words after its
    script. stdin is what a pipe or heredoc feeds the command; argv.herestrings counts too. Items xargs
    reads from a file (xargs -a <list>, xargs rm < <list>), and starting points find reads from one
    (-files0-from), may be any gate file: the file can be written just before, so it is not read.
    """
    hooks, cfgwt = _gate_targets_from(here)
    if not (hooks or cfgwt) or not argv:
        return None
    xargs = getattr(argv, "xargs", None)
    found = None
    if xargs:
        items = list(stdin) + list(getattr(argv, "herestrings", ()))
        from_file = any(path != "/dev/null" for path in getattr(argv, "inputs", ()))  # xargs rm < list
        found = _xargs_refusal(xargs, list(argv), items, here, run, from_file)
    if not found and command_name(argv[0]) in FINDS:
        found = _find_refusal(list(argv[1:]), here, hooks, cfgwt, run)
    return found


def printed(command, here):
    """The words a command may print, which a pipe feeds the next one: the gate files a find selects, the
    folder git rev-parse --git-path hooks or --git-common-dir prints, and otherwise its words."""
    words = list(command[1:]) + list(getattr(command, "herestrings", ()))
    hooks, cfgwt = _gate_targets_from(here)
    if not command or not (hooks or cfgwt):
        return words
    name = command_name(command[0])
    if name in FINDS:
        return [path for action, _, entries in _find_actions(list(command[1:]), here, hooks, cfgwt)
                if action in FIND_PRINTS or action in FIND_RUNS for path, _, _ in entries]
    if name == "git" and "rev-parse" in command:
        path = _substitute_gitpaths("$(%s)" % " ".join(command), hooks, cfgwt)
        return words + ([path] if "\x00" not in path else [])
    return words


def _xargs_refusal(words, command, items, here, run, from_file=False):
    """The command xargs runs, checked with each item it reads that is or holds a gate file in its words:
    appended, or in place of -I's, -i's or --replace's string, or of a word that is -J's string. When it
    reads its items from a file (from_file, -a, --arg-file), each gate file is an item it may read."""
    replace, whole, arg_file = _xargs_mode(words)
    for item in gate_items(items, here, from_file or arg_file):
        if replace is None:
            variant = command + [item]
        elif whole:
            variant = [item if word == replace else word for word in command]
        else:
            variant = [word.replace(replace, item) for word in command]
        found = variant != command and run(positional(variant), here)
        if found:
            return found
    return None


def _xargs_mode(words):
    """How xargs passes its items, from its words: (replace, whole, arg_file), replace being the string -I,
    -i, --replace or -J replaces with each item (None to append them), whole True for -J, which replaces
    only a word that is the string, arg_file True when it reads its items from a file (-a, --arg-file)."""
    replace, whole, arg_file, i = None, False, False, 1
    while i < len(words):
        word = words[i]
        i += 1
        if word == "--" or not word.startswith("-") or word == "-":
            break
        if word.startswith("--"):
            option, has_value, value = word.partition("=")
            if option == "--replace":
                replace, whole = value if has_value else "{}", False
            elif option == "--arg-file":
                arg_file = True
                i += 0 if has_value else 1
            elif option in XARGS_VALUE_LONG and not has_value:
                i += 1
            continue
        for j, letter in enumerate(word[1:], 2):
            if letter in XARGS_VALUE_LETTERS or letter in XARGS_JOINED_LETTERS:
                value = word[j:]
                if not value and letter in XARGS_VALUE_LETTERS and i < len(words):
                    value, i = words[i], i + 1
                if letter in "IJ":
                    replace, whole = value, letter == "J"
                elif letter == "i":
                    replace, whole = value or "{}", False
                elif letter == "a":
                    arg_file = True
                break
    return replace, whole, arg_file


def positional(words):
    """A shell's -c script with its positional parameters ($0, $1, ${2}, "$@", $*) replaced by the words
    after the script, as sh -c 'rm "$1"' _ <file> runs rm on <file>, and a for loop with no list (for f; do)
    given "$@" as its list. Any other command is unchanged."""
    if not words or command_name(words[0]) not in SHELLS:
        return words
    for i, word in enumerate(words[1:-1], 1):
        if re.match(r"^-[a-zA-Z]*c[a-zA-Z]*$", word):
            script, params = words[i + 1], words[i + 2:]
            rest = params[1:]
            script = re.sub(r"\bfor\s+([A-Za-z_][A-Za-z0-9_]*)\s*[;\n]?\s*(?=do\b)", r'for \1 in "$@"; ', script)
            # A parameter it is not given stays, so a set -- in the script can give it (gate_variables.py).
            script = re.sub(r'"\$(?:@|\{@\})"', lambda m: " ".join(shlex.quote(p) for p in rest) or m.group(0), script)
            script = re.sub(r"\$(?:[@*]|\{[@*]\})", lambda m: " ".join(rest) or m.group(0), script)

            def numbered(match):
                n = int(match.group(1) or match.group(2))
                return params[n] if n < len(params) else match.group(0)
            script = re.sub(r"(?<![\\$])\$(?:\{(\d+)\}|(\d))", numbered, script)
            return words[:i + 1] + [script] + params
    return words


def _find_refusal(args, here, hooks, cfgwt, run):
    """A find that deletes a gate file it may select, writes one with -fprint, or runs a command that would
    write one when {} stands for it. -execdir and -okdir run the command in the file's folder."""
    for action, words, entries in _find_actions(args, here, hooks, cfgwt):
        if action == "-delete" and entries:
            return FileWrite(_hits(entries[0][0], hooks, cfgwt))
        if action in FIND_WRITES_TO and words:
            found = _check(words[0], here, hooks, cfgwt)
            if found:
                return found
        if action in FIND_RUNS and words:
            in_folder = action in ("-execdir", "-okdir")
            for path, _, _ in entries if in_folder or any("{}" in word for word in words) else ():
                variant = positional([word.replace("{}", path) for word in words])
                found = run(variant, os.path.dirname(path) if in_folder else here)
                if found:
                    return found
    return None


def _find_actions(args, here, hooks, cfgwt):
    """Each action in a find's expression, as (primary, its words, the gate files it may act on).

    The gate files are those find could reach from its starting points within -maxdepth and -mindepth,
    narrowed by each -name, -iname, -path, -ipath, -wholename, -iwholename and -type test before the
    action when the tests are only joined by and; with !, -o, a comma or parentheses, every reachable
    gate file counts, and every gate file is a starting point -files0-from may read. An -exec and every
    other test are taken to pass. With no action, find prints.
    """
    starts, expression = _find_parts(args)
    least, most = 0, float("inf")
    for i, word in enumerate(expression[:-1]):
        if word in ("-mindepth", "-maxdepth") and expression[i + 1].isdigit():
            if word == "-mindepth":
                least = int(expression[i + 1])
            else:
                most = int(expression[i + 1])
    entries = [entry for start in starts for entry in _find_reach(start, here, hooks, cfgwt)
               if least <= entry[2] <= most]
    if "-files0-from" in expression[:-1]:  # starting points read from a file may be any gate file
        entries += [(path, path, 0) for path in _gate_files(hooks, cfgwt) if least == 0]
    narrows = not any(word in FIND_OPERATORS for word in expression)
    actions, i = [], 0
    while i < len(expression):
        word = expression[i]
        if word in FIND_RUNS:
            end = i + 1
            while end < len(expression) and expression[end] != ";" and not (
                    expression[end] == "+" and expression[end - 1] == "{}"):
                end += 1
            actions.append((word, expression[i + 1:end], entries))
            i = end + 1
            continue
        count = 2 if word == "-fprintf" else 1 if word in FIND_VALUE_PRIMARIES or re.match(
            r"^-newer[aBcmt]{2}$", word) else 0
        value = expression[i + 1:i + 1 + count]
        if word == "-delete" or word in FIND_PRINTS:
            actions.append((word, value, entries))
        elif narrows and value and (word in FIND_NAME_TESTS or word == "-type"):
            entries = [entry for entry in entries if _find_passes(word, value[0], entry)]
        i += 1 + count
    if not actions:
        actions.append(("-print", [], entries))
    return actions


def _find_parts(args):
    """find's starting points and expression. The starting points follow its options (-H, -L, -P, -E, -X,
    -d, -s, -x, -O3, -j4, -D and -S with a value, BSD's -f <path>) up to the first word that starts with
    -, (, ) or !; with none, find starts in the current folder."""
    starts, i = [], 0
    while i < len(args):
        word = args[i]
        if word in ("-f", "-D", "-S") and i + 1 < len(args):
            if word == "-f":
                starts.append(args[i + 1])
            i += 2
        elif re.match(r"^-(?:[HLPEXdsx]+|O\d*|j\d+)$", word):
            i += 1
        else:
            break
    while i < len(args) and not re.match(r"^[-()!]|^,$", args[i]):
        starts.append(args[i])
        i += 1
    return starts or ["."], args[i:]


def _gate_files(hooks, cfgwt):
    """The gate files that exist: the hooks folder, each file in it, and the run worktree's config.worktree."""
    files = []
    if hooks and os.path.isdir(hooks):
        files.append(hooks)
        try:
            files += [os.path.join(hooks, name) for name in sorted(os.listdir(hooks))]
        except OSError:
            pass
    if cfgwt and os.path.lexists(cfgwt):
        files.append(cfgwt)
    return files


def gate_items(items, here, from_file=False):
    """The items, and the words in them, that are or hold a gate file: each that resolves to one, or names one
    while it cannot be resolved, as "$(git rev-parse --git-path hooks)/pre-push" does. Items read from a list
    file (from_file) may be any gate file, as the agent can write the file just before, so each is one then."""
    hooks, cfgwt = _gate_targets_from(here)
    words = [word for item in items for word in [item] + re.split(r"[\s\x00]+", item) if word]
    held = []
    for word in dict.fromkeys(words + (_gate_files(hooks, cfgwt) if from_file else [])):
        resolved = _resolve(word, here, hooks, cfgwt)
        if _hits(resolved, hooks, cfgwt) if resolved else PROTECTED_NAMES.search(word):
            held.append(word)
    return held


def _find_reach(start, here, hooks, cfgwt, expand=True):
    """The gate files a find could reach from one starting point, each as (path, as find prints it, depth).

    A starting point with a wildcard is each path the shell expands it to, as <hooks>/pre-* is. One this
    module cannot resolve, such as "$H", reaches them all when it names a gate file or asks git for one's
    path, and none otherwise."""
    resolved = _resolve(start, here, hooks, cfgwt)
    if resolved is None:
        return [(path, start, 0) for path in _gate_files(hooks, cfgwt)] if PROTECTED_NAMES.search(start) else []
    shown = os.path.expanduser(_substitute_gitpaths(start.strip("'\""), hooks, cfgwt))
    if expand and re.search(r"[*?[]", shown):
        base = "" if os.path.isabs(shown) or not here else os.path.join(here, "")  # root_dir needs 3.10
        matches = [match[len(base):] for match in glob.glob(glob.escape(base) + shown)]
        if matches:
            return [entry for match in matches for entry in _find_reach(match, here, hooks, cfgwt, False)]
    real = os.path.realpath(resolved).rstrip(os.sep)
    reach = []
    for path in _gate_files(hooks, cfgwt):
        if path == real or (not real and path == os.sep):
            reach.append((path, shown, 0))
        elif path.startswith(real + os.sep):
            below = path[len(real) + 1:]
            reach.append((path, shown.rstrip("/") + "/" + below, below.count(os.sep) + 1))
    return reach


def _find_passes(test, value, entry):
    """Whether a gate file passes a find test of its name, path or type; a pattern's \\x matches x."""
    path, shown, _ = entry
    if test == "-type":
        kind = "l" if os.path.islink(path) else "d" if os.path.isdir(path) else "f"
        return kind == "l" or kind in value.split(",")  # a link passes, since find -L follows it
    subject = shown if test.endswith(("path", "wholename")) else os.path.basename(shown.rstrip("/")) or shown
    pattern = re.sub(r"\\(.)", r"[\1]", value)
    if FIND_NAME_TESTS[test]:
        subject, pattern = subject.lower(), pattern.lower()
    return fnmatch.fnmatchcase(subject, pattern)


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
