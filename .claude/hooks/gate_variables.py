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
variable set from another holds; a writer's name held in a variable ($c -f <hook>, or eval of one) is not.

gate-agent-guard.py calls refusal() for each shell text it reads, with its simple commands, and drops a
SHELL_KEYWORDS word that starts a command, as do does in do rm -f "$f", so the command after it is read;
after function it drops the function's name too.
"""

import glob
import os
import re
import shlex

import gate_files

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


def refusal(text, commands, docs, here, run, fed=()):
    """What shell text would write in a gate file a variable may hold, or None.

    commands are the text's simple commands as the guard parsed them, each with its here-strings, the files
    it reads with < (inputs) and whether a pipe feeds it; docs are its heredocs as (text before the <<, the
    rest of that line, body); fed is what a pipe feeds the shell that runs the text. run(variant) checks a
    variant of the text as the guard checks any shell text. Each variant puts one word in place of every
    variable that may hold a gate file, so the variant sets none that it still uses.
    """
    hooks, cfgwt = gate_files.gate_targets(here)
    if not (hooks or cfgwt) and here:
        hooks, cfgwt = gate_files.gate_targets(None)
    if not (hooks or cfgwt) or not re.search(r"\$\{?[A-Za-z_1-9@*]", text):
        return None
    held = {name: values for name, values in _bindings(commands, docs, here, fed, text).items()
            if values and re.search(_uses([name]), text)}
    if not held:
        return None
    use = re.compile(_uses(sorted(held, key=len, reverse=True)))
    for i in range(max(len(values) for values in held.values())):
        chosen = {name: values[min(i, len(values) - 1)] for name, values in held.items()}
        found = run(use.sub(lambda match: chosen.get(match.group(1) or match.group(2), chosen.get(POSITIONAL)), text))
        if isinstance(found, gate_files.FileWrite):  # say how, as a list file read into $f may be any gate file
            shown = " or ".join("$" + name if name != POSITIONAL else "a positional parameter" for name in held)
            return gate_files.FileWrite("%s, which %s may hold" % (found, shown))
        if found:
            return found
    return None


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
