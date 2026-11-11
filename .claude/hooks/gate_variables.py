#!/usr/bin/env python3
"""A no-mistakes gate agent may not write a gate hook or config.worktree through a shell variable.

gate_files.py refuses a write whose own words name one of the gate's hook files or the run worktree's
config.worktree. A shell variable hides that name: while read f; do rm -f "$f"; done <<< <hook> deletes
the hook it reads, and so do for f in <hooks>/*; do rm -f "$f"; done and f=<hook>; rm -f "$f". A shell -c
script given the hook as a positional parameter, sh -c 'f=$1; rm -f "$f"' _ <hook>, becomes such text once
gate_files.positional() puts the parameter in.

So in a gate run, refusal() checks shell text again with each gate file a variable may hold put in place of
every $name and ${name...} of it. What a variable may hold:
  - set by read, alone or as a while or until loop's test, or an array mapfile or readarray sets: each word
    it may read. That is what a pipe feeds it (a find's selected gate files, the folder git rev-parse
    --git-path hooks prints, an earlier command's words; gate_files.printed), what a pipe feeds the shell
    that runs the text, and a here-string or heredoc fed to it or to the done that ends its loop. Reading a
    file (read < <list>, done < <list>, read -u, mapfile < <(...)) it may hold any gate file, since the agent
    can write the list just before;
  - set by a for or select loop: each word of its list, a wildcard expanded as the shell would;
  - set by an assignment (name=value, or after export, local, declare, typeset or readonly): its value, and
    each word of an array's list, as a=(<hooks>/pre-*) and a+=(<hook>) set;
  - set from a command's output, as f=$(...) or for f in $(...) are: any word a command in the text prints.
A positional parameter ($1, ${2}, "$@", $*), and a for loop with no list, may hold any word passed to a
function the text defines (f() { rm -f "$1"; }; f <hook>, or function f { ... }), set by set (set -- <hook>,
so shift changes nothing), or given to a shell that reads its script from standard input (echo 'rm -f "$1"' |
sh -s <hook>). Only words that are or hold a gate file count (gate_files.gate_items), so a loop over other
files stays allowed, and so does one that only reads the hooks. Variables are followed within the shell text
that sets them and, through the guard, into a shell -c script it runs, a function body it calls and what a
variable set from another holds.

A variable can also hold the writer's own name: c=rm; $c -f <hook>, c=rm; eval "$c -f <hook>" and, behind a
wrapper (env, nice, command, exec, timeout, sudo, xargs), c=rm; env $c -f <hook> wrote a hook because the
guard read $c, not rm. So _command_name_refusal puts each variable a command runs through -- its first word,
the command a wrapper runs, whose options gate_wrappers.wrapper_runs reads as gate-agent-guard.py does, or an
eval's -- back to each command name it may hold -- every value an assignment or append gives it, even one a
later conditional assignment would overwrite (c=rm; [ -z "$X" ] && c=cat still sees rm), a declarer's, a
${name:-default}, or a set, function call or sh -s argument -- and checks the text again, so $c becomes rm
and the write is seen. A name that resolves only to readers (c=cat) stays allowed; one the text does not set
(an environment variable, a command's output) is left as before.

gate-agent-guard.py calls refusal() for each shell text it reads, with its simple commands, and drops a
SHELL_KEYWORDS word that starts a command, as do does in do rm -f "$f", so the command after it is read;
after function it drops the function's name too.
"""

import glob
import os
import re
import shlex

import gate_files
import gate_wrappers

# Shell keywords that can start a simple command, before the command they run or test. function is followed
# by the name it defines, which the guard drops with it: function f { rm -f "$1"; } runs rm -f "$1".
SHELL_KEYWORDS = {"if", "then", "elif", "else", "while", "until", "do", "{", "!", "function"}
# Commands whose name=value arguments set variables, as export f=<hook> does.
DECLARERS = {"export", "local", "declare", "typeset", "readonly"}
# read options whose value is the rest of the word or the next word: -a names the array it sets, and -u a
# file descriptor it reads from instead of standard input.
READ_VALUE_LETTERS = set("adinNptu")
# mapfile and readarray options whose value is the rest of the word or the next word, -u's a file descriptor.
MAPFILE_VALUE_LETTERS = set("CcdnOsu")
# An array's list, as in a=(<hook>), a+=(<hooks>/pre-*) or a=($(find <hooks>)): its name and the words inside.
ARRAY = re.compile(r"(?<![\w$])([A-Za-z_][A-Za-z0-9_]*)\+?=\(((?:[^()]|\([^()]*\))*)\)")
# A function the text defines, function f or f(), whose calls set its positional parameters.
FUNCTION = re.compile(r"\bfunction\s+([A-Za-z_][\w:.-]*)|(?<![\w$:.-])([A-Za-z_][\w:.-]*)\s*\(\s*\)")
# The key positional parameters ($1, ${2}, "$@", $*) are bound under; _uses says what a use of one looks like.
POSITIONAL = "@"
ASSIGNMENT = re.compile(r"^([A-Za-z_][A-Za-z0-9_]*)(?:\[[^]]*\])?\+?=(.*)$", re.S)
NAME = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")
# A word that is only a variable reference, as a command name is in $c -f <hook>, ${c} ... or "$1" ...
# (the tokenizer drops the quotes). ${c:-rm} matches too; its default is read with ASSIGN_OP's cousin below.
VARREF = re.compile(r"^\$\{?(?:([A-Za-z_][A-Za-z0-9_]*)|([1-9][0-9]*)|([@*]))")
# A scalar assignment, name=value or name+=value, as c=rm or c+=m; the + marks an append to the name.
ASSIGN_OP = re.compile(r"^([A-Za-z_][A-Za-z0-9_]*)(\+?)=(.*)$", re.S)
# A ${name:-default} or ${name:=default}: the default is a value the name may hold when it is unset.
DEFAULT = re.compile(r"\$\{([A-Za-z_][A-Za-z0-9_]*):[-=]([^}]*)\}")


def refusal(text, commands, docs, here, run, fed=()):
    """What shell text would write in a gate file a variable may hold, or a command a variable names, or None.

    commands are the text's simple commands as the guard parsed them, each with its here-strings, the files
    it reads with < (inputs) and whether a pipe feeds it; docs are its heredocs as (text before the <<, the
    rest of that line, body); fed is what a pipe feeds the shell that runs the text. run(variant) checks a
    variant of the text as the guard checks any shell text. Each variant puts one word in place of every
    variable that may hold a gate file, so the variant sets none that it still uses. When no gate-file
    variable writes, _command_name_refusal puts back each variable a command runs through ($c, eval of one).
    """
    hooks, cfgwt = gate_files.gate_targets(here)
    if not (hooks or cfgwt) and here:
        hooks, cfgwt = gate_files.gate_targets(None)
    if not (hooks or cfgwt) or not re.search(r"\$\{?[A-Za-z_1-9@*]", text):
        return None
    held = {name: values for name, values in _bindings(commands, docs, here, fed, text).items()
            if values and re.search(_uses([name]), text)}
    if held:
        use = re.compile(_uses(sorted(held, key=len, reverse=True)))
        for i in range(max(len(values) for values in held.values())):
            chosen = {name: values[min(i, len(values) - 1)] for name, values in held.items()}
            found = run(use.sub(lambda match: chosen.get(match.group(1) or match.group(2), chosen.get(POSITIONAL)), text))
            if isinstance(found, gate_files.FileWrite):  # say how, as a list file read into $f may be any gate file
                shown = " or ".join("$" + name if name != POSITIONAL else "a positional parameter" for name in held)
                return gate_files.FileWrite("%s, which %s may hold" % (found, shown))
            if found:
                return found
    return _command_name_refusal(text, commands, run)


def _command_name_refusal(text, commands, run):
    """What a command a variable names would do that a gate agent may not, or None.

    rm -f <hook> is refused, but c=rm; $c -f <hook> and c=rm; eval "$c -f <hook>" slipped through: the guard
    read $c, not rm, so the command was never seen as a writer. Here each variable a command runs through --
    its first word directly, the command a wrapper runs, or the first word of an eval's script -- is put back
    to the command name it may hold (from an assignment, a declarer, a ${name:-default}, or a set, function
    call or sh -s argument), and the text is checked again as the guard checks any other, so $c becomes rm and rm -f <hook> is refused. A
    name that resolves to a reader (c=cat) stays allowed, since the recheck decides; a command name whose
    value the text does not set (an environment variable, a command's output) is left as before.
    """
    names = _command_name_vars(commands)
    values = {name: vals for name, vals in _command_name_values(commands, text, names).items()
              if vals and re.search(_uses([name]), text)}
    if not values:
        return None
    use = re.compile(_uses(sorted(values, key=len, reverse=True)))
    for i in range(max(len(vals) for vals in values.values())):
        chosen = {name: vals[min(i, len(vals) - 1)] for name, vals in values.items()}
        found = run(use.sub(lambda match: chosen.get(match.group(1) or match.group(2), chosen.get(POSITIONAL)), text))
        if found:
            return found
    return None


def _command_name_vars(commands, depth=0):
    """The variables a command runs through: the first word of a simple command (past leading assignments),
    the command a wrapper runs (env $c, sudo -u x $c, echo <hook> | xargs $c), and the first word of each
    command of an eval's script or a shell's -c script, where it is only a variable. eval and a double-quoted
    sh -c "$c ..." expand $c in the same shell that set it, so c=rm; eval "$c ..." and c=rm; sh -c "$c ..."
    run rm; a single-quoted sh -c '$c ...' would not, but the quotes are gone by here, and refusing the
    harmless form too only stops a gate agent writing a hook a stranger way."""
    names = set()
    for argv in commands:
        words = _command_words(argv)
        while words and ASSIGN_OP.match(words[0]):
            words = words[1:]
        for run in _wrapped(words):
            match = VARREF.match(run[0])
            if match:
                names.add(match.group(1) or POSITIONAL)
                continue
            if depth >= 3:
                continue
            name = gate_files.command_name(run[0])
            script = " ".join(run[1:]) if name == "eval" else _shell_c(run[1:]) if name in gate_files.SHELLS else None
            if script:
                names |= _command_name_vars(list(_simple_split(script)), depth + 1)
    return names


def _wrapped(words):
    """The command `words` runs, and behind a wrapper (env, nice, command, exec, timeout 5, sudo -u x, xargs)
    each later command the wrapper may run, as gate_wrappers.wrapper_runs reads its options: c=rm; env $c -f
    <hook> runs $c. Where an option's value could be the command, it counts too, so a doubt only rechecks."""
    if not words:
        return []
    if os.path.basename(words[0]) not in gate_wrappers.WRAPPERS:
        return [words]
    return [words] + [words[i:] for i in range(1, len(words))
                      if not words[i].startswith("-") and gate_wrappers.wrapper_runs(words, i)]


def _shell_c(args):
    """A shell's -c script, as sh -c '...' holds it, or None when it reads its script elsewhere (-s, a file)."""
    for i, word in enumerate(args):
        if re.match(r"^-[a-zA-Z]*c[a-zA-Z]*$", word):
            return args[i + 1] if i + 1 < len(args) else None
    return None


def _command_name_values(commands, text, names):
    """Each variable in `names` with the command names it may hold: every value its assignments and appends
    give it (c=rm, c=r; c+=m, and both rm and cat for c=rm; [ -z "$X" ] && c=cat, since the later = may be
    conditional), a declarer's (export c=rm), each word of a for or select loop's list (for c in rm cp), a
    ${name:-default}, and, for a positional parameter, the first word set and the whole list, as set -- or a
    function call give."""
    scalar, running, extra, positional = {}, {}, {}, []
    functions = {name for pair in FUNCTION.findall(text) for name in pair if name}

    def assign(name, value, append):  # every value a scalar holds is a candidate: a later = may be conditional
        running[name] = (running.get(name, "") + value) if append else value
        scalar.setdefault(name, []).append(running[name])

    for argv in commands:
        words = _command_words(argv)
        head = words[0] if words else ""
        if words and head in functions:  # f rm passes rm as the body's $1, $2 ...
            positional += words[1:]
        elif head == "set":  # set -- rm -f <hook> passes rm, -f, <hook>, past set's own options
            positional += words[words.index("--") + 1:] if "--" in words else [w for w in words[1:] if not w.startswith(("-", "+"))]
        i = 0
        while i < len(words) and ASSIGN_OP.match(words[i]):
            name, plus, value = ASSIGN_OP.match(words[i]).groups()
            assign(name, value, plus == "+")
            i += 1
        rest = words[i:]
        name = gate_files.command_name(rest[0]) if rest else ""
        if name in DECLARERS:
            for match in filter(None, (ASSIGN_OP.match(word) for word in rest[1:])):
                assign(match.group(1), match.group(3), match.group(2) == "+")
        elif name in ("for", "select") and len(rest) > 3 and rest[2] == "in" and NAME.match(rest[1]):
            for word in rest[3:]:  # for c in rm cp; do $c ...: c runs each listed command name in turn
                if "$" not in word and not re.search(r"[*?[]", word):
                    extra.setdefault(rest[1], []).append(word)

    for name, default in DEFAULT.findall(text):
        extra.setdefault(name, []).append(default)
    values = {}
    for name in names:
        if name == POSITIONAL:
            continue
        candidates = scalar.get(name, []) + extra.get(name, [])
        values[name] = [value for value in dict.fromkeys(candidates) if value]
    if POSITIONAL in names and positional:
        values[POSITIONAL] = [value for value in dict.fromkeys([positional[0], " ".join(positional)]) if value]
    return values


def _simple_split(text):
    """The word lists of the simple commands in `text`, split at ; & | and ( ), for command-name reading."""
    try:
        lexer = shlex.shlex(text, posix=True, punctuation_chars=";&|()")
        lexer.whitespace_split = True
        lexer.commenters = ""
        tokens = list(lexer)
    except ValueError:
        return
    command = []
    for token in tokens:
        if token and set(token) <= set(";&|()"):
            if command:
                yield command
            command = []
        else:
            command.append(token)
    if command:
        yield command


def _uses(names):
    """A pattern for each use of the variables `names`: $name, ${name}, "$name" and ${name...} with any
    expansion after the name, as ${f%/*} or ${arr[@]}; POSITIONAL stands for $1, ${12}, "$@", $* and ${@:2}."""
    braced = "|".join(r"[1-9][0-9]*|[@*]" if name == POSITIONAL else re.escape(name) for name in names)
    bare = "|".join(r"[1-9@*]" if name == POSITIONAL else re.escape(name) + "(?![A-Za-z0-9_])" for name in names)
    return r"\$(?:\{(%s)(?:[^A-Za-z0-9_}][^}]*)?\}|(%s))" % (braced, bare)


def _bindings(commands, docs, here, fed, text):
    """Each variable the text's commands set, with the words it may hold that are or hold a gate file."""
    values = {}
    printed = [gate_files.printed(command, here) for command in commands]
    every = [word for words in printed for word in words]  # what $(...) or `...` in the text may print
    bodies = [body for _, _, body in docs]
    functions = {name for pair in FUNCTION.findall(text) for name in pair if name}

    def bind(name, items, from_file=False):
        if NAME.match(name) or name == POSITIONAL:
            held = gate_files.gate_items(items, here, from_file)
            values[name] = list(dict.fromkeys(values.get(name, []) + held))

    def output(value):
        return value in ("", "$") or value.startswith("`")  # the tokenizer cut $( ... ) or ` ... ` out

    for argv in commands:  # what set, a function's call and sh -s pass as $1, $2 ...
        words = _command_words(argv)
        if words and (words[0] == "set" or words[0] in functions or _reads_script(words)):
            bind(POSITIONAL, words[1:])
    for name, listed in ARRAY.findall(text):
        try:
            words = shlex.split(listed)
        except ValueError:
            words = listed.split()
        bind(name, (every if "$(" in listed or "`" in listed else []) + _expand(words, here))
    for index, argv in enumerate(commands):
        words = _command_words(argv)
        while words and ASSIGNMENT.match(words[0]):
            name, value = ASSIGNMENT.match(words[0]).groups()
            bind(name, every if output(value) else [value])
            words = words[1:]
        name = gate_files.command_name(words[0]) if words else ""
        if name in DECLARERS:
            for match in filter(None, (ASSIGNMENT.match(word) for word in words[1:])):
                bind(match.group(1), every if output(match.group(2)) else [match.group(2)])
        elif name in ("for", "select") and len(words) > 1:
            listed = words[3:] if words[2:3] == ["in"] else []
            cut = words[2:3] == ["in"] and (not listed or "$" in listed)  # for f in $(...) or `...`
            given = values.get(POSITIONAL, []) if words[2:3] != ["in"] else []  # for f; do takes "$@"
            bind(words[1], (every if cut else []) + _expand(listed, here) + given)
        elif name in ("read", "mapfile", "readarray"):
            names, from_fd = _read_names(words[1:], mapfile=name != "read")
            loop = [argv] + [other for other in commands[index + 1:] if other[:1] == ["done"]]
            items = list(fed) + bodies + [word for other in loop for word in getattr(other, "herestrings", ())]
            items += [word for seen in printed[:index] for word in seen] if getattr(argv, "piped", False) else []
            from_file = from_fd or any(path != "/dev/null" for other in loop for path in getattr(other, "inputs", ()))
            for variable in names:
                bind(variable, items, from_file)
    return values


def _command_words(words):
    """A simple command's words without the SHELL_KEYWORDS before it, and without the name after function."""
    words = list(words)
    while words and words[0] in SHELL_KEYWORDS:
        words = words[2 if words[0] == "function" else 1:]
    return words


def _reads_script(words):
    """True for a shell that reads its script from standard input with -s, as sh -s <hook> does; the words
    after its options are the script's $1, $2 ..."""
    args = iter(words[1:] if gate_files.command_name(words[0]) in gate_files.SHELLS else [])
    for word in args:
        if word in ("-o", "+o", "-O", "+O", "--rcfile", "--init-file"):
            next(args, None)  # an option's value, as in sh -o pipefail -s
        elif not word.startswith(("-", "+")) or word == "--" or re.match(r"^-[a-zA-Z]*c", word):
            return False
        elif re.match(r"^-[a-zA-Z]*s", word):
            return True
    return False


def _read_names(args, mapfile=False):
    """The variables read sets (REPLY when it names none), or the array mapfile and readarray set (MAPFILE when
    they name none), and whether it reads a file descriptor (-u)."""
    names, from_fd, i = [], False, 0
    letters = MAPFILE_VALUE_LETTERS if mapfile else READ_VALUE_LETTERS
    while i < len(args):
        word = args[i]
        i += 1
        if word.startswith("-") and len(word) > 1 and word != "--":
            for j, letter in enumerate(word[1:], 2):
                if letter in letters:
                    value = word[j:]
                    if not value and i < len(args):
                        value, i = args[i], i + 1
                    if letter == "a" and not mapfile:
                        names.append(value)
                    from_fd = from_fd or letter == "u"
                    break
        elif word != "--":
            names.append(word)
    if mapfile:  # mapfile -t a < <(find ...) reaches here with the find's words after a
        return names[:1] or ["MAPFILE"], from_fd
    return names or ["REPLY"], from_fd


def _expand(words, here):
    """A for loop's words as the shell expands them: a word with a wildcard is each path it matches."""
    expanded = []
    for word in words:
        pattern = os.path.join(here or "", os.path.expanduser(word))
        matches = sorted(glob.glob(pattern)) if re.search(r"[*?[]", word) else []
        expanded += matches or [word]
    return expanded
