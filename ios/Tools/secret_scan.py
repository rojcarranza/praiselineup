#!/usr/bin/env python3
"""Secret scan for the no-mistakes gate: fail a push that adds a key, token or password.

Why it exists: a test server password was printed once already (PLS-56), and a pushed secret
stays in GitHub's history after it is deleted. The gate's lint step runs this before the branch
leaves this Mac. The same file lives in play-skillfully and play-skillfully-backend; keep them equal.

What it reads: the lines each commit of the push adds (default branch..HEAD, commit by commit, so a
secret added in one commit and removed in the next is still found), and the names of added files.
It never prints a secret: a finding shows the file, the line, the rule and the first four characters.

  secret_scan.py             scan the commits HEAD has beyond the default branch
  secret_scan.py --all       scan every line of every commit (an audit of the whole history)
  secret_scan.py --base REF  scan REF..HEAD

Accepting a finding that is not a secret: put `secret-scan:allow` on the same line, or add the
rule and the first 12 hex characters of the finding's fingerprint to ALLOWLIST_FILE
(`.secret-scan-allow`, one `rule fingerprint` per line, `#` for comments). Both show in review.
Stdlib only, so the gate needs nothing installed.
"""

import argparse
import hashlib
import math
import os
import re
import subprocess
import sys

BASE_CANDIDATES = ("origin/main", "origin/master", "main", "master")
ALLOW_MARKER = "secret-scan:allow"
ALLOWLIST_FILE = ".secret-scan-allow"
WINDOW = 2000  # a longer line (minified code, one-line data) is scanned in overlapping windows, never cut
OVERLAP = 300  # longer than any secret shape above

# Files whose presence in a push is a finding by name alone.
FORBIDDEN_NAMES = re.compile(
    r"(^|/)(\.env(\.[^/]*)?|[^/]*\.(p8|p12|pfx|pem|key|mobileprovision)|id_(rsa|ed25519|ecdsa)|\.netrc)$"
)
NAME_EXEMPT = re.compile(r"(^|/)\.env\.(example|sample|template)$|\.pub$")

# (rule, pattern). Each pattern's first group, or the whole match, is the secret.
RULES = [
    ("private-key", re.compile(r"-----BEGIN (?:[A-Z]+ )*PRIVATE KEY(?: BLOCK)?-----")),
    ("aws-access-key", re.compile(r"\b((?:AKIA|ASIA)[0-9A-Z]{16})\b")),
    ("github-token", re.compile(r"\b(gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{40,})\b")),
    ("google-api-key", re.compile(r"\b(AIza[0-9A-Za-z_\-]{35})\b")),
    ("slack-token", re.compile(r"\b(xox[abprs]-[0-9A-Za-z\-]{10,})\b")),
    ("stripe-key", re.compile(r"\b((?:sk|rk)_live_[0-9A-Za-z]{16,})\b")),
    ("ai-provider-key", re.compile(r"\b(sk-(?:ant-|proj-)?[A-Za-z0-9_\-]{32,})\b")),
    ("infisical-token", re.compile(r"\b(st\.[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.[0-9a-f]{16,}\.[0-9a-f]{16,}|(?:st|sa)\.[0-9a-f]{32,})\b")),
    ("jwt", re.compile(r"\b(eyJ[A-Za-z0-9_\-]{10,}\.eyJ[A-Za-z0-9_\-]{10,}\.[A-Za-z0-9_\-]{10,})\b")),
    # A URL with a user name and a real-looking password in front of the host; the throwaway test database `pe:pe` is too short to match.
    ("url-password", re.compile(r"\b[a-z][a-z0-9+.\-]*://[^\s:/@'\"]+:([^\s:/@'\"$<>{}()\[\]]{8,})@[^\s/'\"]+")),
]

# name = "literal" assignments: password, secret, token, api key, client secret, private key.
ASSIGNMENT = re.compile(
    r"""(?ix)
    (?P<name>[A-Za-z0-9_.\-]*(?:password|passwd|secret|token|api[_\-]?key|apikey|auth[_\-]?key|private[_\-]?key|credential)[A-Za-z0-9_.\-]*)
    ["']?\s*[:=]\s*
    (?:["'](?P<quoted>[^"'\s]{12,})["']|(?P<bare>[^\s"'#,;()<>{}\[\]]{16,}))
    """
)
# A value that names where the secret comes from, or is a placeholder, is not a secret.
PLACEHOLDER = re.compile(
    r"(?i)^(\$\{|\$[A-Za-z_]+$|<[^<>\s]*>$|\{\{|%\(?\w+\)?[sd@]$|%[A-Z_]+%$|\*{3,}$|\.{3}$)|^(x{3,}|your[_\-]\w*|example|placeholder|changeme|dummy|fake|test|sample|todo|none|null|true|false)$"
    r"|[$]\{|\bprocess\.env|ProcessInfo|Environment\.|\.get\(|getenv|\.self$|^[A-Za-z_]+[?!]?(\.[A-Za-z_]+[?!]?)+$"
)

# In a URL only a variable or a template slot is a placeholder; a word like "test" is a real password's start.
URL_PLACEHOLDER = re.compile(r"^(\$\{|\$[A-Za-z_]+$|<[^<>\s]*>$|\{\{|%\(?\w+\)?[sd@]$|%[A-Z_]+%$|\*{3,}$|\.{3}$)|\$\{")


def entropy(text):
    counts = {c: text.count(c) for c in set(text)}
    return -sum(n / len(text) * math.log2(n / len(text)) for n in counts.values())


def looks_random(value):
    """A secret-like value: long enough, mixed characters, high entropy. A word or a path is not."""
    if len(value) < 12 or entropy(value) < 3.3:
        return False
    classes = sum(bool(re.search(p, value)) for p in ("[a-z]", "[A-Z]", "[0-9]", r"[^A-Za-z0-9]"))
    return classes >= 3 or (classes >= 2 and len(value) >= 24 and entropy(value) >= 3.8)


def fingerprint(rule, secret):
    return hashlib.sha256((rule + "\0" + secret).encode()).hexdigest()[:12]


def scan_line(line):
    """Return [(rule, secret)] for one added line."""
    if ALLOW_MARKER in line:
        return []
    if len(line) > WINDOW:
        found = []
        for start in range(0, len(line), WINDOW - OVERLAP):
            for hit in scan_line(line[start:start + WINDOW]):
                if hit not in found:
                    found.append(hit)
        return found
    found = []
    for rule, pattern in RULES:
        for match in pattern.finditer(line):
            secret = match.group(1) if match.groups() else match.group(0)
            if rule == "url-password" and URL_PLACEHOLDER.search(secret):
                continue
            found.append((rule, secret))
    for match in ASSIGNMENT.finditer(line):
        value = match.group("quoted") or match.group("bare")
        if PLACEHOLDER.search(value) or not looks_random(value):
            continue
        if any(value == s for _, s in found):
            continue
        found.append(("secret-assignment", value))
    return found


def git(*args):
    # quotepath=false keeps non-ASCII file names as they are; git still quotes names with quotes or control characters.
    # Read bytes and decode here: text mode turns a lone carriage return into a newline and would cut a line in two.
    done = subprocess.run(["git", "-c", "core.quotepath=false", *args], capture_output=True)
    done.stdout = done.stdout.decode("utf-8", "replace")
    done.stderr = done.stderr.decode("utf-8", "replace")
    return done


def find_base():
    for base in BASE_CANDIDATES:
        merge_base = git("merge-base", "HEAD", base)
        if merge_base.returncode == 0:
            return merge_base.stdout.strip()
    return None


def load_allowlist(root):
    allowed = set()
    try:
        with open(os.path.join(root, ALLOWLIST_FILE), encoding="utf-8") as handle:
            for raw in handle:
                parts = raw.split("#")[0].split()
                if len(parts) == 2:
                    allowed.add((parts[0], parts[1]))
    except OSError:
        pass
    return allowed


def commits_and_diff(rev_range):
    log = git("log", "--no-color", "--text", "--src-prefix=a/", "--dst-prefix=b/", "--no-merges", "--format=commit %H", "-p", "-U0", "--no-ext-diff", "--diff-filter=AMR", *rev_range)
    if log.returncode != 0:
        sys.exit("secret-scan: git log failed: " + log.stderr.strip())
    return log.stdout


def unquote_c(text):
    """Undo git's C-style quoting (\\", \\\\, \\t, \\n and \\NNN octal bytes) without losing non-ASCII characters."""
    simple = {"t": 9, "n": 10, "r": 13, "a": 7, "b": 8, "f": 12, "v": 11, '"': 34, "\\": 92}
    out, i = bytearray(), 0
    while i < len(text):
        char = text[i]
        if char == "\\" and i + 3 < len(text) + 0 and text[i + 1 : i + 4].isdigit():
            out.append(int(text[i + 1 : i + 4], 8) & 0xFF)
            i += 4
        elif char == "\\" and i + 1 < len(text) and text[i + 1] in simple:
            out.append(simple[text[i + 1]])
            i += 2
        else:
            out.extend(char.encode("utf-8", "replace"))
            i += 1
    return out.decode("utf-8", "replace")


def diff_path(header):
    """The file name in a `+++ ` header, or None for /dev/null. Git quotes names with special characters."""
    header = header.rstrip("\t")  # git adds a tab after names that contain spaces
    if header.startswith('"'):
        header = unquote_c(header[1:-1])
    if header == "/dev/null":
        return None
    if not header.startswith("b/"):
        # Never skip a file silently: a scan that cannot read a header must fail, not report "no secrets".
        sys.exit("secret-scan: cannot read the file name in diff header %r" % header)
    return header[2:]


def forbidden_files(rev_range, allowed):
    """Added or changed file names that are a finding by name. Read from git's name list, because a binary
    file (a .p12) or an empty one has no `+++` header in the diff."""
    log = git("log", "-z", "--no-merges", "--no-renames", "--diff-filter=AM", "--name-only", "--format=%x01%H", *rev_range)
    if log.returncode != 0:
        sys.exit("secret-scan: git log failed: " + log.stderr.strip())
    findings = []
    for record in log.stdout.split("\x01")[1:]:
        commit, *names = record.split("\0")
        for name in names:
            name = name.strip("\n")
            if name and FORBIDDEN_NAMES.search(name) and not NAME_EXEMPT.search(name) and ("forbidden-file", fingerprint("forbidden-file", name)) not in allowed:
                findings.append((commit[:12], name, 0, "forbidden-file", name))
    return findings


def scan_history(rev_range, allowed):
    """Walk `git log -p` output and return findings as (commit, path, line_no, rule, secret)."""
    findings = forbidden_files(rev_range, allowed)
    commit = path = None
    line_no = 0
    in_hunk = False
    for raw in commits_and_diff(rev_range).split("\n"):
        if in_hunk and raw[:1] in ("+", "-", " ", "\\"):
            # A line inside a hunk, even one that reads `+++ x` or `--- x`: it is content, never a file header.
            if raw.startswith("+") and path:
                line_no += 1
                for rule, secret in scan_line(raw[1:]):
                    if (rule, fingerprint(rule, secret)) not in allowed:
                        findings.append((commit, path, line_no, rule, secret))
        elif raw.startswith("commit "):
            commit, path, in_hunk = raw[7:19], None, False
        elif raw.startswith("diff --git "):
            path, in_hunk = None, False
        elif raw.startswith("+++ "):
            path = diff_path(raw[4:])
        elif raw.startswith("@@"):
            match = re.match(r"@@ -\S+ \+(\d+)", raw)
            line_no = int(match.group(1)) - 1 if match else 0
            in_hunk = True
    return findings


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--all", action="store_true", help="scan every commit reachable from HEAD")
    parser.add_argument("--base", help="scan BASE..HEAD instead of the default branch..HEAD")
    args = parser.parse_args(argv)

    root = git("rev-parse", "--show-toplevel").stdout.strip()
    if not root:
        sys.exit("secret-scan: not inside a git repository")
    os.chdir(root)

    if args.all:
        rev_range, label = ["HEAD"], "all history"
    else:
        base = args.base or find_base()
        if base is None:
            # A first push has no default branch to compare with: everything in it is new.
            rev_range, label = ["HEAD"], "all history (no default branch to compare with)"
        else:
            rev_range, label = [base + "..HEAD"], base[:10] + "..HEAD"

    findings = scan_history(rev_range, load_allowlist(root))
    if not findings:
        print("secret-scan: no secrets found in " + label + ".")
        return 0
    print("secret-scan: %d possible secret(s) in %s. Nothing below is the full secret." % (len(findings), label))
    for commit, path, line_no, rule, secret in findings:
        shown = secret[:4] + "..." if rule != "forbidden-file" else "file name"
        where = "%s:%s" % (path, line_no) if line_no else path
        print("  %s  %s  [%s]  %s  fingerprint %s" % (commit, where, rule, shown, fingerprint(rule, secret)))
    print(
        "\nIf it is a real secret: rotate it, then remove it from the commit (a secret in history is still leaked).\n"
        "Secrets belong in Infisical. If it is not a secret: add `%s` to that line, or `<rule> <fingerprint>` to %s."
        % (ALLOW_MARKER, ALLOWLIST_FILE)
    )
    return 1


if __name__ == "__main__":
    sys.exit(main())
