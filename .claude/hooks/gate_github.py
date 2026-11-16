#!/usr/bin/env python3
"""Which gh and gh-axi commands write to GitHub, for gate-agent-guard.py, which refuses them in a gate run.

gh-axi runs gh for agents and takes the same commands, so the two are read with one table of writes: a write
is refused under both names or under neither. The table holds every write gh-axi's help lists, such as
pr revert, gist and stack (the gh-stack extension), which gh has too.

gh-axi takes -R, --repo and --hostname anywhere after the command and drops them with their values before it
reads the rest, so gh-axi pr -R owner/name merge 5 merges; gh reads them after a command group too. Their
values are not command words here either. gh-axi's api takes its method as its first word as well as with -X,
as in gh-axi api PATCH /repos/owner/name/git/refs/heads/x, and sends GET when it is given none, even with
fields, where gh sends POST.
"""

TOOLS = {"gh", "gh-axi"}
# Subcommands that write to GitHub, under either name.
WRITES = {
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
# A subcommand whose next word says whether it writes: issue subissue add 16 20 writes, subissue list reads.
NESTED_WRITES = {("issue", "subissue"): {"add", "remove"}}
# Options that name the repository or host; the word after each is their value, not a command word.
CONTEXT_OPTIONS = {"-R", "--repo", "--hostname"}
# gh-axi api options that take the next word as their value, so that word is not the method or path.
AXI_API_VALUES = {"-X", "--field", "--raw-field", "--header", "--input", "--jq", "--template"}
METHODS = {"GET", "POST", "PUT", "PATCH", "DELETE", "HEAD"}


def method_of(args, method_options):
    """The HTTP method that one of method_options (such as -X or --method) gives, or None. curl's too."""
    method = None
    for i, word in enumerate(args):
        if word in method_options and i + 1 < len(args):
            method = args[i + 1].upper()
        elif any(word.startswith(o + "=") for o in method_options if o.startswith("--")):
            method = word.split("=", 1)[1].upper()
        elif word.startswith("-X") and len(word) > 2:
            method = word[2:].upper()
    return method


def refusal(args, name="gh"):
    """What the gh or gh-axi command name, run with args, writes to GitHub, as "gh-axi pr merge", or None."""
    args = without_context(args)
    words = [a for a in args if not a.startswith("-")]
    groups = [i for i, w in enumerate(words) if w == "api" or w in WRITES]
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
    if len(words) > 1 and words[1] in WRITES.get(group, set()):
        return "%s %s %s" % (name, group, words[1])
    if len(words) > 2 and words[2] in NESTED_WRITES.get(tuple(words[:2]), set()):
        return "%s %s" % (name, " ".join(words[:3]))
    return None


def without_context(args):
    """args without -R, --repo and --hostname and the value after each, as gh-axi drops them."""
    kept, i = [], 0
    while i < len(args):
        if args[i] in CONTEXT_OPTIONS and i + 1 < len(args) and args[i + 1] != "--":
            i += 2
            continue
        kept.append(args[i])
        i += 1
    return kept


def axi_api_method(args):
    """The method gh-axi api sends for the words after api: -X's, a first word that names one, or else GET."""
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
    return method or (named if named in METHODS else "GET")
