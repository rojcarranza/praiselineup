#!/usr/bin/env python3
"""Tests for the script of .github/workflows/close-batched-issues.yml.

Intent (the captain's words, SCR-693: "yes, use gh-axi for all, don't ever use raw gh"): the workflow calls gh-axi, never plain gh,
and still does what it did with gh: it reads the batch pull request, finds the open issues the closed change named and closes them.
gh-axi differs from gh where this script touches it: it refuses -f and -F (--raw-field and --field instead), it sends GET for a
request with fields unless told POST, and it writes its errors to stdout as `error:` and `code:` lines, so the script must show them.

The script is run for real, by bash, from the workflow file, with a stand-in gh-axi that refuses what the real one refuses and a PATH
with no gh at all. GitHub itself is the stand-in, so the real gh-axi's output for these calls is checked by hand (SCR-701's proof).
Run with: python3 ios/Tools/test_close_batched_workflow.py
"""

import os
import subprocess
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
WORKFLOW = os.path.join(ROOT, ".github", "workflows", "close-batched-issues.yml")

# Records every call; refuses what gh-axi 0.1.52 refuses; answers as the GitHub API would for the batch #50 that merged into main.
GH_AXI = r"""#!/bin/sh
echo "gh-axi $*" >> "$MARKS"
for a in "$@"; do
  case "$a" in
    -f|-F|--json) echo "error: $a is not supported"; echo "code: UNSUPPORTED_FLAG"; exit 2 ;;
  esac
done
if [ -n "$AXI_FAILS" ]; then echo "error: HTTP 401: Bad credentials"; echo "code: UNAUTHORIZED"; exit 1; fi
case "$1" in
  api)
    if [ "$2" = POST ] && [ "$3" = graphql ]; then
      printf '%s\n' "$GRAPHQL_ISSUES"
    elif [ "$2" = POST ]; then echo "error: unexpected POST"; exit 1
    elif [ "$2" = graphql ]; then echo "error: graphql sent without POST"; echo "code: BAD_METHOD"; exit 1
    else echo "$PULL"; fi ;;
  issue) echo "Closed issue #$3" ;;
esac
"""


def step_of(step_name):
    """The env and run block of the workflow step with that name, as the runner hands them to the shell."""
    with open(WORKFLOW) as f:
        lines = f.read().split("\n")
    start = lines.index(f"      - name: {step_name}")
    end = next((i for i in range(start + 1, len(lines)) if lines[i].startswith("      - ")
                or lines[i].strip() and not lines[i].startswith("    ")), len(lines))
    env, body, section = {}, [], None
    for line in lines[start + 1:end]:
        if line.startswith("        ") and not line.startswith("         "):
            key, _, value = line.strip().partition(":")
            section = key
            if key == "run" and value.strip() != "|":
                raise ValueError(f"{step_name}: run is not a literal block")
            continue
        if section == "env" and line.strip() and not line.strip().startswith("#"):
            key, _, value = line.strip().partition(":")
            value = value.strip()
            env[key] = value[1:-1] if value[:1] == value[-1:] == '"' else value
        elif section == "run":
            if line.strip() and not line.startswith(" " * 10):
                break  # a less-indented comment between steps is not part of the script
            body.append(line[10:])
    while body and not body[-1].strip():
        body.pop()
    return env, "\n".join(body)


def script_of(step_name):
    return step_of(step_name)[1]


class RunsTheWorkflowScript(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.bins = os.path.join(self.tmp.name, "bin")
        os.mkdir(self.bins)
        with open(os.path.join(self.bins, "gh-axi"), "w") as f:
            f.write(GH_AXI)
        os.chmod(os.path.join(self.bins, "gh-axi"), 0o755)
        self.marks = os.path.join(self.tmp.name, "marks")
        open(self.marks, "w").close()

    def run_script(self, note="This change merged as part of #50 (link), so this pull request is closed.", pull="true main",
                   issues="12\n14", fails=False):
        # Bash by its own path: the PATH holds the stand-in gh-axi and nothing else, so a call to plain gh cannot be found.
        env = {"PATH": self.bins, "MARKS": self.marks, "GH_TOKEN": "x", "GH_REPO": "rojcarranza/praiselineup", "PR": "49",
               "NOTE": note, "DEFAULT_BRANCH": "main", "PULL": pull, "GRAPHQL_ISSUES": issues}
        if fails:
            env["AXI_FAILS"] = "1"
        done = subprocess.run(["/bin/bash", "-c", script_of("Close the issues this pull request named")], env=env,
                              capture_output=True, text=True)
        with open(self.marks) as f:
            return done, f.read().splitlines()

    def test_a_merged_batch_closes_each_issue_named_through_gh_axi(self):
        done, marks = self.run_script()
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertEqual([m.split(" ")[:3] for m in marks if " issue " in m],
                         [["gh-axi", "issue", "close"], ["gh-axi", "issue", "close"]])
        self.assertEqual([m.split(" ")[3] for m in marks if " issue " in m], ["12", "14"])
        self.assertIn("Closed #12.", done.stdout)
        self.assertIn("Closed #14.", done.stdout)

    def test_the_graphql_call_names_post_and_uses_the_flags_gh_axi_takes(self):
        done, marks = self.run_script()
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        graphql = "\n".join(marks)  # the query's own lines are part of the call
        self.assertIn("gh-axi api POST graphql", graphql)
        for flag in ("--raw-field owner=rojcarranza", "--raw-field name=praiselineup", "--field number=49"):
            self.assertIn(flag, graphql)
        self.assertIn("api repos/rojcarranza/praiselineup/pulls/50", " ".join(marks))

    def test_a_batch_that_has_not_merged_into_the_default_branch_closes_nothing(self):
        done, marks = self.run_script(pull="false main")
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertIn("has not merged into main", done.stdout)
        self.assertEqual([m for m in marks if " issue " in m or "graphql" in m], [])

    def test_a_pull_request_naming_no_open_issue_closes_nothing(self):
        done, marks = self.run_script(issues="")
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertIn("names no open issue", done.stdout)
        self.assertEqual([m for m in marks if " issue " in m], [])

    def test_a_comment_that_is_not_the_note_does_nothing(self):
        done, marks = self.run_script(note="Looks good to me")
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertEqual(marks, [])

    def test_a_refused_call_stops_the_job_and_shows_the_error_lines_gh_axi_wrote_to_stdout(self):
        done, _ = self.run_script(fails=True)
        self.assertNotEqual(done.returncode, 0)
        self.assertIn("error: HTTP 401: Bad credentials", done.stderr)
        self.assertIn("code: UNAUTHORIZED", done.stderr)


class InstallsThePinnedGhAxi(unittest.TestCase):
    # Oracle: `npm view gh-axi@0.1.52 dependencies` lists axi-sdk-js ^0.1.10 and @toon-format/toon ^2.1.0, and
    # axi-sdk-js's one dependency is @toon-format/toon, which has none, so pinning those three pins the whole tree gh-axi
    # runs with the job's token.
    def test_the_install_step_installs_the_pinned_tree_without_scripts_and_puts_it_on_path(self):
        with tempfile.TemporaryDirectory() as tmp:
            bins, runner_temp = os.path.join(tmp, "bin"), os.path.join(tmp, "runner")
            os.mkdir(bins)
            os.mkdir(runner_temp)
            argv, github_path = os.path.join(tmp, "argv"), os.path.join(tmp, "github_path")
            open(github_path, "w").close()
            with open(os.path.join(bins, "npm"), "w") as f:
                f.write('#!/bin/sh\nprintf \'%s\\n\' "$@" > "$ARGV"\n')
            os.chmod(os.path.join(bins, "npm"), 0o755)
            step_env, script = step_of("Install gh-axi")
            env = {**step_env, "PATH": bins, "ARGV": argv, "RUNNER_TEMP": runner_temp, "GITHUB_PATH": github_path}
            done = subprocess.run(["/bin/bash", "-c", script], env=env, capture_output=True, text=True)
            self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
            with open(argv) as f:
                self.assertEqual(f.read().splitlines(),
                                 ["install", "--ignore-scripts", "--prefix", f"{runner_temp}/gh-axi",
                                  "gh-axi@0.1.52", "axi-sdk-js@0.1.10", "@toon-format/toon@2.1.0"])
            with open(github_path) as f:
                self.assertEqual(f.read().splitlines(), [f"{runner_temp}/gh-axi/node_modules/.bin"])


if __name__ == "__main__":
    unittest.main()
