#!/usr/bin/env python3
"""A no-mistakes gate agent may not write a gate hook or config.worktree through a shell variable.

gate_files.py refuses a write whose own words name one of the gate's hook files or the run worktree's
config.worktree. A shell variable hides that name: while read f; do rm -f "$f"; done <<< <hook> deletes
the hook it reads, and so do for f in <hooks>/*; do rm -f "$f"; done and f=<hook>; rm -f "$f". A shell -c
script given the hook as a positional parameter, sh -c 'f=$1; rm -f "$f"' _ <hook>, becomes such text once
gate_files.positional() puts the parameter in.

So in a gate run, refusal() checks shell text again with each gate file a variable may hold put in place of
every $name and ${name...} of it. What a variable may hold:
  - set by read, alone or as a while or until loop's test: each word it may read. That is what a pipe feeds
    it (a find's selected gate files, the folder git rev-parse --git-path hooks prints, an earlier command's
    words; gate_files.printed), what a pipe feeds the shell that runs the text, and a here-string or heredoc
    fed to it or to the done that ends its loop. Reading a file (read < <list>, done < <list>, read -u) it
    may hold any gate file, since the agent can write the list just before;
  - set by a for or select loop: each word of its list, a wildcard expanded as the shell would;
  - set by an assignment (name=value, or after export, local, declare, typeset or readonly): its value;
  - set from a command's output, as f=$(...) or for f in $(...) are: any word a command in the text prints.
Only words that are or hold a gate file count (gate_files.gate_items), so a loop over other files stays
allowed, and so does one that only reads the hooks. Variables are followed within the shell text that sets
them and, through the guard, into a shell -c script it runs; a function's arguments, shift, set --, arrays
set with ( ), mapfile and eval of a built string are not followed.

gate-agent-guard.py calls refusal() for each shell text it reads, with its simple commands, and drops a
SHELL_KEYWORDS word that starts a command, as do does in do rm -f "$f", so the command after it is read.
"""

import glob
import os
import re

import gate_files

# Shell keywords that can start a simple command, before the command they run or test.
SHELL_KEYWORDS = {"if", "then", "elif", "else", "while", "until", "do", "{", "!"}
# Commands whose name=value arguments set variables, as export f=<hook> does.
DECLARERS = {"export", "local", "declare", "typeset", "readonly"}
# read options whose value is the rest of the word or the next word: -a names the array it sets, and -u a
# file descriptor it reads from instead of standard input.
READ_VALUE_LETTERS = set("adinNptu")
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
    if not (hooks or cfgwt) or not re.search(r"\$\{?[A-Za-z_]", text):
        return None
    held = {name: values for name, values in _bindings(commands, docs, here, fed).items()
            if values and re.search(_uses(name), text)}
    if not held:
        return None
    names = "|".join(re.escape(name) for name in sorted(held, key=len, reverse=True))
    use = re.compile(_uses(names))
    for i in range(max(len(values) for values in held.values())):
        chosen = {name: values[min(i, len(values) - 1)] for name, values in held.items()}
        found = run(use.sub(lambda match: chosen[match.group(1) or match.group(2)], text))
        if isinstance(found, gate_files.FileWrite):  # say how, as a list file read into $f may be any gate file
            return gate_files.FileWrite("%s, which %s may hold" % (found, " or ".join("$" + name for name in held)))
        if found:
            return found
    return None


def _uses(names):
    """A pattern for each use of the variables `names` (a name, or names joined by |): $name, ${name},
    "$name" and ${name...} with any expansion after the name, as ${f%/*} or ${arr[@]}."""
    return r"\$(?:\{(%s)(?:[^A-Za-z0-9_}][^}]*)?\}|(%s)(?![A-Za-z0-9_]))" % (names, names)


def _bindings(commands, docs, here, fed):
    """Each variable the text's commands set, with the words it may hold that are or hold a gate file."""
    values = {}
    printed = [gate_files.printed(command, here) for command in commands]
    every = [word for words in printed for word in words]  # what $(...) or `...` in the text may print
    bodies = [body for _, _, body in docs]

    def bind(name, items, from_file=False):
        if NAME.match(name):
            held = gate_files.gate_items(items, here, from_file)
            values[name] = list(dict.fromkeys(values.get(name, []) + held))

    def output(value):
        return value in ("", "$") or value.startswith("`")  # the tokenizer cut $( ... ) or ` ... ` out

    for index, argv in enumerate(commands):
        words = list(argv)
        while words and words[0] in SHELL_KEYWORDS:
            words = words[1:]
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
            bind(words[1], (every if cut else []) + _expand(listed, here))
        elif name == "read":
            names, from_fd = _read_names(words[1:])
            loop = [argv] + [other for other in commands[index + 1:] if other[:1] == ["done"]]
            items = list(fed) + bodies + [word for other in loop for word in getattr(other, "herestrings", ())]
            items += [word for seen in printed[:index] for word in seen] if getattr(argv, "piped", False) else []
            from_file = from_fd or any(path != "/dev/null" for other in loop for path in getattr(other, "inputs", ()))
            for variable in names:
                bind(variable, items, from_file)
    return values


def _read_names(args):
    """The variables read sets (REPLY when it names none), and whether it reads a file descriptor (-u)."""
    names, from_fd, i = [], False, 0
    while i < len(args):
        word = args[i]
        i += 1
        if word.startswith("-") and len(word) > 1 and word != "--":
            for j, letter in enumerate(word[1:], 2):
                if letter in READ_VALUE_LETTERS:
                    value = word[j:]
                    if not value and i < len(args):
                        value, i = args[i], i + 1
                    if letter == "a":
                        names.append(value)
                    from_fd = from_fd or letter == "u"
                    break
        elif word != "--":
            names.append(word)
    return names or ["REPLY"], from_fd


def _expand(words, here):
    """A for loop's words as the shell expands them: a word with a wildcard is each path it matches."""
    expanded = []
    for word in words:
        pattern = os.path.join(here or "", os.path.expanduser(word))
        matches = sorted(glob.glob(pattern)) if re.search(r"[*?[]", word) else []
        expanded += matches or [word]
    return expanded
