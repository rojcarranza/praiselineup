#!/usr/bin/env python3
"""Tests for how with_local_server.sh finds Docker for the test Postgres.

Intent (the nightly run's Local server stage, failed every night after the Mac restarted): the test Postgres runs in Rancher Desktop's
Docker engine, which does not start at login. After a restart, Docker did not answer ("failed to connect to the docker API at
unix:///var/run/docker.sock"), with_local_server.sh gave up with "The test Postgres did not start", and the nightly run's live sync,
first-run, lineup-server and two-person stages did not run. So when Docker does not answer, the script opens Rancher Desktop hidden and
goes on once Docker answers; when Docker answers, it opens nothing.

Stand-ins for docker and open on PATH, and a backend folder whose test-db.sh does nothing; HOME is a scratch folder, so the script's
$HOME/.rd/bin adds no real docker. The stand-in's createdb fails, so each run ends right after the Docker wait, before any server is
built. Run with: python3 ios/Tools/test_with_local_server.py
"""

import os
import subprocess
import tempfile
import unittest

TOOLS = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(TOOLS, "with_local_server.sh")

# What Docker printed in the nightly run's server.log while Rancher Desktop was not running.
NO_DOCKER = ("failed to connect to the docker API at unix:///var/run/docker.sock; check if the path is correct and if the daemon is "
             "running: dial unix /var/run/docker.sock: connect: no such file or directory")

DOCKER = f"""#!/bin/sh
echo "docker $*" >> "$PL_MARKS"
case "$1" in
  info) [ -e "$PL_ENGINE_UP" ] && exit 0; echo "{NO_DOCKER}" >&2; exit 1 ;;
  exec) case "$*" in *createdb*) echo "createdb: the stand-in stops the run here" >&2; exit 1 ;; esac ;;
esac
exit 0
"""
# Opening Rancher Desktop brings its Docker engine up.
OPEN = '#!/bin/sh\necho "open $*" >> "$PL_MARKS"\ntouch "$PL_ENGINE_UP"\n'


@unittest.skipUnless(os.path.isdir("/Applications/Rancher Desktop.app"), "the script opens Rancher Desktop only where it is installed")
class DockerForTheTestPostgres(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        bins, backend, home = (os.path.join(tmp.name, d) for d in ("bin", "backend", "home"))
        for d in (bins, os.path.join(backend, "scripts"), home):
            os.makedirs(d)
        for name, body in (("docker", DOCKER), ("open", OPEN)):
            path = os.path.join(bins, name)
            with open(path, "w") as f:
                f.write(body)
            os.chmod(path, 0o755)
        open(os.path.join(backend, "Package.swift"), "w").close()
        with open(os.path.join(backend, "scripts", "test-db.sh"), "w") as f:
            f.write("exit 0\n")
        self.marks = os.path.join(tmp.name, "marks.txt")
        self.engine_up = os.path.join(tmp.name, "engine-up")
        open(self.marks, "w").close()
        self.env = dict(os.environ, PATH=bins + ":" + os.environ["PATH"], HOME=home, PL_BACKEND_DIR=backend,
                        PL_MARKS=self.marks, PL_ENGINE_UP=self.engine_up)

    def run_script(self):
        proc = subprocess.run(["/bin/sh", SCRIPT, "true"], env=self.env, capture_output=True, text=True, timeout=60)
        with open(self.marks) as f:
            return proc, [line.strip() for line in f]

    def test_docker_down_opens_rancher_desktop_hidden_and_goes_on_once_docker_answers(self):
        proc, marks = self.run_script()
        self.assertIn("Docker does not answer; starting Rancher Desktop.", proc.stderr)
        self.assertNotIn("Docker did not answer", proc.stderr)
        self.assertEqual([m for m in marks if m.startswith("open")], ["open -g -j -a Rancher Desktop"])
        opened = marks.index("open -g -j -a Rancher Desktop")
        self.assertEqual(marks[0], "docker info", "the script asks Docker before it opens anything")
        self.assertIn("docker info", marks[opened + 1:], "the script waits for Docker after opening Rancher Desktop")
        self.assertTrue(any("createdb" in m for m in marks[opened:]), "the script did not go on to make its database")

    def test_docker_up_opens_nothing(self):
        open(self.engine_up, "w").close()
        proc, marks = self.run_script()
        self.assertNotIn("starting Rancher Desktop", proc.stderr)
        self.assertFalse(any(m.startswith("open") for m in marks), "the script opened Rancher Desktop although Docker answered")
        self.assertTrue(any("createdb" in m for m in marks), "the script did not go on to make its database")


if __name__ == "__main__":
    unittest.main()
