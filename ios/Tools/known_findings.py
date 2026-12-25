"""The findings check_doc_facts.py, check_folder_order.py, check_settings_reads.py and check_test_actors.py let pass: known_findings.tsv
holds how many each file had when the check was added.

A file with more findings than listed shows all of them, since a count cannot tell which one is new.
"""

import collections
import os

LIST = "ios/Tools/known_findings.tsv"


def new_findings(root, check, findings):
    """The findings of every file that has more than the list allows; each finding starts with `path:`."""
    allowed = {}
    path = os.path.join(root, LIST)
    if os.path.exists(path):
        with open(path, encoding="utf-8") as fh:
            for line in fh:
                fields = line.rstrip("\n").split("\t")
                if len(fields) == 3 and fields[0] == check:
                    allowed[fields[1]] = int(fields[2])
    counts = collections.Counter(line.split(":", 1)[0] for line in findings)
    return [line for line in findings if counts[line.split(":", 1)[0]] > allowed.get(line.split(":", 1)[0], 0)]
