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
  - interpreter code (python, node, ruby, perl), inline or in a heredoc, that names such a path at
    all, or writes a path it builds from a hook's name;
  - Claude's Write, Edit, MultiEdit or NotebookEdit tool pointed at such a path.
Reading the hook files (cat, grep, running them) and writing anywhere else stay allowed, and
outside the gate's repository -- a crewmate's own clone, a scratch repository -- nothing is refused.

gate-agent-guard.py imports this module and calls writes_protected() for each parsed Bash command,
code_refusal() for a heredoc fed to an interpreter and file_tool_refusal() for a file-tool call; a
FileWrite result is shown with FILE_REFUSAL.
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
# Interpreters that edit the files named in their arguments in place when given -i (perl -i, ruby -i,
# gawk -i inplace). sed's -i is covered by WRITER_COMMANDS. A -i, -pi, -i.bak or --in-place marks it.
INPLACE_INTERPRETERS = {"perl", "ruby", "awk", "gawk", "mawk"}
INPLACE_FLAG = re.compile(r"^-[A-Za-z]*i")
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
# Git asked for a protected path: rev-parse --git-path hooks or config.worktree, or --git-common-dir.
GIT_PATH_QUERY = re.compile(r"""--git-path[=\s]+(?:hooks|config\.worktree)|--git-common-dir""")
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


def writes_protected(argv, here):
    """What a parsed simple command would write that a gate agent may not, or None.

    argv is the command's words, with any redirection targets on argv.redirects. Checks the
    redirections, a writer command's file arguments, and inline interpreter code.
    """
    hooks, cfgwt = gate_targets(here)
    if not hooks and not cfgwt and here:
        hooks, cfgwt = gate_targets(None)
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
    if argv and command_name(argv[0]) in INTERPRETERS:
        found = _inline_refusal(argv[1:], getattr(argv, "herestrings", ()), here, hooks, cfgwt)
        if found:
            return found
    return None


def _inline_refusal(args, herestrings, here, hooks, cfgwt, script=False):
    """Interpreter code that names a protected path at all, or writes a path it builds from one's name.

    The code is every word after the interpreter's name, and any here-string, not just the value of
    an option such as -c or -e: each interpreter reads its options its own way (perl -lne, perl -p -e,
    node -p, python -I -c, perl -e'...'), and a word mistaken for an option's value would hide the code.
    Gate work never needs to name a gate hook or config.worktree in code, so naming one is refused
    whatever the code does with it: a string literal in the code, or a word passed to it
    (node -e '...writeFileSync(process.argv[1]...)' "$(... --git-path hooks)/pre-commit"), that is one
    of those files, or code that asks git for their path. No list of write primitives names every way
    code can write a file; perl's open(F, ">file") was one such list's gap. A protected file's name the
    code joins to a path it only builds as it runs ("$ENV{H}/pre-push") is refused with a write primitive.

    A script fed in on a heredoc is often a long edit of the project's own files, whose text can name
    the hooks or git rev-parse --git-path hooks as words; with `script` only a literal path counts.
    """
    words = list(args) + list(herestrings)
    text = "\n".join(words)
    if not script and GIT_PATH_QUERY.search(text):
        return FileWrite("a protected gate file")
    literals = re.findall(r"""["']([^"']+)["']""", text)
    positional = [word for word in args if not word.startswith("-")]
    for word in literals + positional:
        resolved = _resolve(OPEN_MODE.sub("", word), here, hooks, cfgwt)
        hit = resolved and _names_protected(resolved, hooks, cfgwt)
        if hit:
            return FileWrite(hit)
    if script or not INLINE_WRITE.search(text):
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
    return _inline_refusal((), (code,), here, hooks, cfgwt, script=True)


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
