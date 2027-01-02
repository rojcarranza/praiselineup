#!/usr/bin/env python3
"""Tests for how with_local_server.sh finds Docker for the test Postgres.

Intent (the nightly run's Local server stage, failed every night after the Mac restarted): the test Postgres runs in Rancher Desktop's
Docker engine, which does not start at login. After a restart, Docker did not answer ("failed to connect to the docker API at
unix:///var/run/docker.sock"), with_local_server.sh gave up with "The test Postgres did not start", and the nightly run's live sync,
first-run, lineup-server and two-person stages did not run. So when Docker does not answer, the script opens Rancher Desktop hidden and
goes on once Docker answers; when Docker answers, it opens nothing.

Stand-ins for docker and open on PATH, and a backend folder whose test-db.sh does nothing; HOME is a scratch folder, so the script's
$HOME/.rd/bin adds no real docker. The stand-in's createdb fails, so each run ends right after the Docker wait, before any server is
built. The server's log tests use stand-ins for the server too. Run with: python3 ios/Tools/test_with_local_server.py
"""

import os
import re
import signal
import subprocess
import tempfile
import time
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


def run_with_marks(env, marks):
    proc = subprocess.run(["/bin/sh", SCRIPT, "true"], env=env, capture_output=True, text=True, timeout=60)
    with open(marks) as f:
        return proc, [line.strip() for line in f]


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
        return run_with_marks(self.env, self.marks)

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


# Docker answers everything; swift records its arguments and, for PL_SWIFT_HANGS, never ends, as a build waiting on GitHub. Its compiler never
# ends either and has a process group of its own, as the real swift-frontend has (seen with Xcode 27.3).
DOCKER_UP = "#!/bin/sh\nexit 0\n"
SWIFT = """#!/bin/bash
echo "swift $*" >> "$PL_MARKS"
case "$*" in *--show-bin-path*) echo "$PL_BIN"; exit 0 ;; esac
[ -n "${PL_SWIFT_HANGS:-}" ] || exit 0
set -m; sleep 60 & set +m  # job control gives the background job its own group
echo "$$ $!" > "$PL_SWIFT_PID"
wait
"""


class TheServerBuild(unittest.TestCase):
    """Intent (the nightly's server build needed GitHub on a fresh checkout and could hold the run): the build keeps its packages
    in a folder of its own that outlives the checkout, and a build that does not end is stopped after PL_SERVER_BUILD_SECONDS."""
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        bins, backend, home = (os.path.join(tmp.name, d) for d in ("bin", "backend", "home"))
        for d in (bins, os.path.join(backend, "scripts"), home):
            os.makedirs(d)
        for name, body in (("docker", DOCKER_UP), ("swift", SWIFT)):
            path = os.path.join(bins, name)
            with open(path, "w") as f:
                f.write(body)
            os.chmod(path, 0o755)
        open(os.path.join(backend, "Package.swift"), "w").close()
        with open(os.path.join(backend, "scripts", "test-db.sh"), "w") as f:
            f.write("exit 0\n")
        self.marks = os.path.join(tmp.name, "marks.txt")
        self.scratch = os.path.join(tmp.name, "scratch")
        open(self.marks, "w").close()
        self.env = dict(os.environ, PATH=bins + ":" + os.environ["PATH"], HOME=home, PL_BACKEND_DIR=backend, PL_MARKS=self.marks,
                        PL_SERVER_SCRATCH=self.scratch, PL_BIN=os.path.join(tmp.name, "bin-dir"), PL_SWIFT_PID=os.path.join(tmp.name, "swift.pid"))

    def run_script(self, **env):
        return run_with_marks(dict(self.env, **env), self.marks)

    def test_every_swift_call_uses_the_scratch_folder_kept_outside_the_checkout(self):
        proc, marks = self.run_script()
        swifts = [m for m in marks if m.startswith("swift ")]
        self.assertEqual(len(swifts), 2, proc.stderr)
        for call in swifts:
            self.assertIn(f"--scratch-path {self.scratch}", call)
        self.assertTrue(os.path.isdir(self.scratch))

    def test_a_build_that_does_not_end_is_stopped_with_its_processes(self):
        began = time.time()
        proc, marks = self.run_script(PL_SWIFT_HANGS="1", PL_SERVER_BUILD_SECONDS="2")
        self.assertLess(time.time() - began, 30)
        self.assertNotEqual(proc.returncode, 0)
        self.assertIn("swift build stopped after 2 seconds", proc.stderr)
        self.assertIn("The server did not build.", proc.stderr)
        self.assertEqual(self.still_running(), [])

    def still_running(self, wait=0):
        """Which of swift and its compiler still run `wait` seconds from now at the latest; each is stopped, so that a failing test leaves none."""
        with open(self.env["PL_SWIFT_PID"]) as f:
            running = dict(zip(("swift", "its compiler"), map(int, f.read().split())))
        os.remove(self.env["PL_SWIFT_PID"])
        deadline = time.monotonic() + wait
        while True:
            for name, pid in list(running.items()):
                try:
                    os.getsid(pid)  # refused for a process that has ended, also before its parent collects it
                except ProcessLookupError:
                    del running[name]
            if not running or time.monotonic() >= deadline:
                break
            time.sleep(0.05)
        for pid in running.values():
            os.kill(pid, signal.SIGKILL)
        return list(running)

    def test_a_stop_of_the_script_ends_its_build(self):
        """A terminal sends Ctrl-C and its own end to the whole group; the full run stops this script alone."""
        for sent in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
            with self.subTest(sent.name):
                run = subprocess.Popen(["/bin/sh", SCRIPT, "true"], env=dict(self.env, PL_SWIFT_HANGS="1"), start_new_session=True,
                                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                                       preexec_fn=lambda: [signal.signal(each, signal.SIG_DFL) for each in (signal.SIGINT, signal.SIGHUP)])
                while run.poll() is None and not (os.path.exists(self.env["PL_SWIFT_PID"]) and os.path.getsize(self.env["PL_SWIFT_PID"])):
                    time.sleep(0.05)
                (os.kill if sent == signal.SIGTERM else os.killpg)(run.pid, sent)
                run.wait(timeout=60)
                self.assertEqual(self.still_running(wait=10), [])


class TheServersLog(unittest.TestCase):
    """Intent (issue #1328): the local server's log is kept beside a failed run's results."""
    setUp_build = TheServerBuild.setUp

    def setUp(self):
        self.setUp_build()
        bins = self.env["PATH"].split(":")[0]
        os.makedirs(self.env["PL_BIN"])
        for path, body in ((os.path.join(bins, "curl"), "#!/bin/sh\nexit 0\n"),
                           (os.path.join(self.env["PL_BIN"], "Run"), "#!/bin/sh\n[ \"$1\" != migrate ] || exit 0\necho \"commit $GIT_COMMIT\"\necho 'POST /songs -> 500'\nexec sleep 300\n")):
            with open(path, "w") as f:
                f.write(body)
            os.chmod(path, 0o755)

    def run_command(self, status, **env):
        # The wait gives the stand-in server time to write its line.
        return subprocess.run(["/bin/sh", SCRIPT, "sh", "-c", f"sleep 1; exit {status}"], env=dict(self.env, **env),
                              capture_output=True, text=True, timeout=60)

    def kept(self, proc):
        named = re.search(r"The server's log is kept in (.+)", proc.stderr)
        if named:
            self.addCleanup(os.remove, named.group(1))
            with open(named.group(1)) as f:
                return f.read()

    def test_a_failed_command_keeps_the_log_and_names_it(self):
        proc = self.run_command(3)
        self.assertEqual(proc.returncode, 3, proc.stderr)
        self.assertIn("POST /songs -> 500", self.kept(proc) or "")

    def test_a_command_that_passes_keeps_nothing(self):
        proc = self.run_command(0)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertNotIn("log is kept", proc.stderr)

    def test_a_named_log_stays_whatever_the_command_did(self):
        for status in (0, 3):
            log = os.path.join(self.scratch, f"server-{status}.log")
            proc = self.run_command(status, PL_SERVER_LOG=log)
            self.assertEqual(proc.returncode, status, proc.stderr)
            with open(log) as f:
                self.assertIn("POST /songs -> 500", f.read())

    def test_the_server_is_told_the_commit_it_was_built_from(self):
        """Intent (issue #1510's plan): a comparison with the real server names the server's version, which GET /version gives."""
        log = os.path.join(self.scratch, "server.log")

        def git(*args):
            return subprocess.run(["git", "-c", "user.name=Test", "-c", "user.email=test@example.invalid", "-c", "commit.gpgsign=false", *args],
                                  cwd=self.env["PL_BACKEND_DIR"], capture_output=True, text=True, check=True).stdout.strip()

        git("init", "--quiet", "-b", "main")
        git("add", "-A")
        git("commit", "--quiet", "-m", "the backend")
        proc = self.run_command(0, PL_SERVER_LOG=log)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        with open(log) as f:
            self.assertIn(f"commit {git('rev-parse', 'HEAD')}\n", f.read())


# The built server: answers /health on the --port it is given, with a body only it sends.
SERVER = """#!/usr/bin/env python3
import http.server, sys
if sys.argv[1] == "migrate":
    sys.exit(0)
class Health(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-Length", "14")
        self.end_headers()
        self.wfile.write(b"the run server")
    def log_message(self, *args):
        pass
http.server.HTTPServer(("127.0.0.1", int(sys.argv[sys.argv.index("--port") + 1])), Health).serve_forever()
"""
# The built server as the backend behaves: `serve` answers /health at once and finishes its migrations seconds later, without having
# waited for them; `migrate` returns only when they are done, or fails for PL_MIGRATE_FAILS.
EARLY_SERVER = """#!/usr/bin/env python3
import http.server, os, sys, threading, time
def migrate():
    open(os.environ["PL_MIGRATED"], "w").close()
    print("migrated", flush=True)
if sys.argv[1] == "migrate":
    if os.environ.get("PL_MIGRATE_FAILS"):
        sys.exit("migration M032 failed")
    migrate()
    sys.exit(0)
if not os.path.exists(os.environ["PL_MIGRATED"]):
    threading.Timer(5, migrate).start()
class Health(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-Length", "0")
        self.end_headers()
    def log_message(self, *args):
        pass
print("serving", flush=True)
http.server.HTTPServer(("127.0.0.1", int(sys.argv[sys.argv.index("--port") + 1])), Health).serve_forever()
"""


class TheDatabaseIsMigrated(unittest.TestCase):
    """Intent (PraiseLineup's backend answers /health before its migrations end, so a run's first sign-in got a 500 for a table that
    was not there yet): the command starts only once every migration has finished, and a failed migration stops the run."""
    setUp_build = TheServerBuild.setUp

    def setUp(self):
        self.setUp_build()
        os.makedirs(self.env["PL_BIN"])
        server = os.path.join(self.env["PL_BIN"], "Run")
        with open(server, "w") as f:
            f.write(EARLY_SERVER)
        os.chmod(server, 0o755)
        self.migrated = os.path.join(self.env["PL_BIN"], "migrated")
        self.log = os.path.join(self.env["PL_BIN"], "server.log")
        self.env.update(PL_MIGRATED=self.migrated, PL_SERVER_LOG=self.log)

    def run_script(self, **env):
        command = 'if [ -f "$PL_MIGRATED" ]; then echo command-after-migrations; else echo command-before-migrations; fi'
        return subprocess.run(["/bin/sh", SCRIPT, "sh", "-c", command], env=dict(self.env, **env), capture_output=True, text=True,
                              timeout=60)

    def test_the_command_starts_once_the_migrations_have_finished(self):
        proc = self.run_script()
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        self.assertIn("command-after-migrations", proc.stdout)
        with open(self.log) as f:
            log = f.read()
        self.assertLess(log.index("migrated"), log.index("serving"), "the log lost the migrations, or they ran after the server started")

    def test_a_failed_migration_stops_the_run_and_shows_why(self):
        proc = self.run_script(PL_MIGRATE_FAILS="1")
        self.assertNotEqual(proc.returncode, 0)
        self.assertNotIn("command-", proc.stdout)
        self.assertIn("migration M032 failed", proc.stderr)
        self.assertIn("The database did not migrate.", proc.stderr)


# Prints what the command was given, and what the lineup server's address answers.
ASKS = """echo "$TEST_RUNNER_PL_SYNC_SERVER"; echo "$TEST_RUNNER_PL_LINEUP_SERVER"; echo "$TEST_RUNNER_PL_SLOW_RULES"
[ -f "$TEST_RUNNER_PL_SLOW_RULES" ] && echo rules-file
curl -fsS --max-time 5 "$TEST_RUNNER_PL_LINEUP_SERVER/health"
"""


class TheSlowProxy(unittest.TestCase):
    """Intent (issue #1297): the slow-connection tests failed for want of a set-up only the full run made, so every run with a local
    server puts slow_proxy.py in front of it and names its rules file."""
    def test_the_command_reaches_the_server_through_a_proxy_with_a_rules_file(self):
        with tempfile.TemporaryDirectory() as tmp:
            bins, backend, home, built = (os.path.join(tmp, d) for d in ("bin", "backend", "home", "built"))
            for d in (bins, os.path.join(backend, "scripts"), home, built):
                os.makedirs(d)
            for path, body in ((os.path.join(bins, "docker"), DOCKER_UP), (os.path.join(bins, "swift"), SWIFT),
                               (os.path.join(built, "Run"), SERVER)):
                with open(path, "w") as f:
                    f.write(body)
                os.chmod(path, 0o755)
            open(os.path.join(backend, "Package.swift"), "w").close()
            with open(os.path.join(backend, "scripts", "test-db.sh"), "w") as f:
                f.write("exit 0\n")
            env = {k: v for k, v in os.environ.items() if not k.startswith("TEST_RUNNER_PL_")}
            env.update(PATH=bins + ":" + env["PATH"], HOME=home, PL_BACKEND_DIR=backend, PL_BIN=built,
                       PL_MARKS=os.path.join(tmp, "marks.txt"), PL_SERVER_SCRATCH=os.path.join(tmp, "scratch"))
            proc = subprocess.run(["/bin/sh", SCRIPT, "sh", "-c", ASKS], env=env, capture_output=True, text=True, timeout=60)
            self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
            server, lineup, rules, found, answer = proc.stdout.strip().splitlines()[-5:]
            self.assertNotEqual(lineup, server, "the lineup tests were given the server itself, not a proxy in front of it")
            self.assertEqual(found, "rules-file")
            self.assertEqual(answer, "the run server")
            self.assertFalse(os.path.exists(rules), "the run left its rules file behind")
            after = subprocess.run(["curl", "-fsS", "--max-time", "2", lineup + "/health"], capture_output=True)
            self.assertNotEqual(after.returncode, 0, "the proxy outlived the run")


class BackendCloneBehindItsOrigin(unittest.TestCase):
    """Intent (PLS-1219: a backend clone behind its origin lacked the licensed catalog's routes, so the app's catalog test failed for the
    clone, not the app): a run whose backend clone is on a branch behind its origin/main stops, naming the clone, before it uses Docker;
    PL_ALLOW_STALE_BACKEND=1 tests it anyway; a detached checkout, as the nightly's own, is tested as it is."""

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.tmp = tmp.name
        self.git_env = dict(os.environ, GIT_CONFIG_GLOBAL=os.path.join(self.tmp, "gitconfig"), GIT_CONFIG_NOSYSTEM="1")
        with open(os.path.join(self.tmp, "gitconfig"), "w") as f:
            f.write("[user]\n\tname = Test\n\temail = test@example.invalid\n[commit]\n\tgpgsign = false\n")
        self.origin = os.path.join(self.tmp, "origin.git")
        self.backend = os.path.join(self.tmp, "backend")
        self.git(self.tmp, "init", "--quiet", "--bare", "-b", "main", self.origin)
        self.git(self.tmp, "init", "--quiet", "-b", "main", self.backend)
        self.commit(self.backend, "Package.swift")
        self.git(self.backend, "remote", "add", "origin", self.origin)
        self.git(self.backend, "push", "--quiet", "origin", "main")
        bins, home = os.path.join(self.tmp, "bin"), os.path.join(self.tmp, "home")
        for d in (bins, home):
            os.makedirs(d)
        self.marks = os.path.join(self.tmp, "marks.txt")
        self.engine_up = os.path.join(self.tmp, "engine-up")
        open(self.marks, "w").close()
        open(self.engine_up, "w").close()
        path = os.path.join(bins, "docker")
        with open(path, "w") as f:
            f.write(DOCKER)
        os.chmod(path, 0o755)
        self.env = dict(self.git_env, PATH=bins + ":" + os.environ["PATH"], HOME=home, PL_BACKEND_DIR=self.backend,
                        PL_MARKS=self.marks, PL_ENGINE_UP=self.engine_up)

    def git(self, cwd, *args):
        return subprocess.run(["git", *args], cwd=cwd, env=self.git_env, capture_output=True, text=True, check=True).stdout

    def commit(self, repo, name):
        with open(os.path.join(repo, name), "w") as f:
            f.write("x\n")
        self.git(repo, "add", "-A")
        self.git(repo, "commit", "--quiet", "-m", name)

    def advance_origin(self):
        other = os.path.join(self.tmp, "other")
        self.git(self.tmp, "clone", "--quiet", self.origin, other)
        self.commit(other, "newer.txt")
        self.git(other, "push", "--quiet", "origin", "main")

    def run_script(self, **env):
        proc = subprocess.run(["/bin/sh", SCRIPT, "true"], env=dict(self.env, **env), capture_output=True, text=True, timeout=60)
        with open(self.marks) as f:
            return proc, f.read()

    def test_a_clone_behind_its_origin_stops_before_docker(self):
        self.advance_origin()
        proc, marks = self.run_script()
        self.assertNotEqual(proc.returncode, 0)
        self.assertIn(f"The backend clone {self.backend} is 1 commits behind its origin/main", proc.stderr)
        self.assertEqual(marks, "", "the run reached Docker")

    def test_a_clone_behind_its_origin_runs_when_allowed(self):
        self.advance_origin()
        proc, marks = self.run_script(PL_ALLOW_STALE_BACKEND="1")
        self.assertNotIn("behind its origin/main", proc.stderr)
        self.assertIn("docker", marks)

    def test_a_clone_level_with_its_origin_runs(self):
        proc, marks = self.run_script()
        self.assertNotIn("behind its origin/main", proc.stderr)
        self.assertIn("docker", marks)

    def test_a_detached_checkout_is_tested_as_it_is(self):
        checkout = os.path.join(self.tmp, "checkout")
        self.git(self.backend, "worktree", "add", "--detach", "--quiet", checkout, "main")
        self.advance_origin()
        self.git(self.backend, "fetch", "--quiet", "origin", "main")
        proc, marks = self.run_script(PL_BACKEND_DIR=checkout)
        self.assertNotIn("behind its origin/main", proc.stderr)
        self.assertIn("docker", marks)


class PinnedBackend(unittest.TestCase):
    """Intent (PLS-1234's UI-launch part, "server suites run the backend at a commit pinned in this repository, checked out into a scratch
    clone, so a stale clone cannot fail them"): with no PL_BACKEND_DIR the server runs the commit the pin file names, whatever the Mac's
    clone holds: a commit behind it, a commit ahead of it, or work of its own."""
    setUp = BackendCloneBehindItsOrigin.setUp
    git = BackendCloneBehindItsOrigin.git
    commit = BackendCloneBehindItsOrigin.commit
    advance_origin = BackendCloneBehindItsOrigin.advance_origin

    def pin(self, sha):
        self.pin_file = os.path.join(self.tmp, "backend-commit")
        with open(self.pin_file, "w") as f:
            f.write(f"# a comment\n{sha}\n")
        self.checkouts = os.path.join(self.tmp, "checkouts")
        env = {k: v for k, v in self.env.items() if k != "PL_BACKEND_DIR"}
        self.env = dict(env, PL_BACKEND_PIN_FILE=self.pin_file, PL_BACKEND_SOURCE=self.backend, PL_BACKEND_CHECKOUTS=self.checkouts)

    def run_script(self, **env):
        proc = subprocess.run(["/bin/sh", SCRIPT, "true"], env=dict(self.env, **env), capture_output=True, text=True, timeout=60)
        with open(self.marks) as f:
            return proc, f.read()

    def head(self, repo):
        return self.git(repo, "rev-parse", "HEAD").strip()

    def test_a_clone_ahead_of_the_pin_runs_the_pinned_commit(self):
        pinned = self.head(self.backend)
        self.commit(self.backend, "ahead.txt")
        with open(os.path.join(self.backend, "uncommitted.txt"), "w") as f:
            f.write("work in progress\n")
        self.pin(pinned)
        proc, marks = self.run_script()
        checkout = os.path.join(self.checkouts, pinned)
        self.assertEqual(self.head(checkout), pinned)
        self.assertFalse(os.path.exists(os.path.join(checkout, "ahead.txt")), "the run holds a commit after the pin")
        self.assertFalse(os.path.exists(os.path.join(checkout, "uncommitted.txt")), "the run holds the clone's own work")
        self.assertIn(f"Backend {pinned}, the commit ios/Tools/backend-commit pins", proc.stderr)
        self.assertIn("docker", marks)

    def test_a_clone_behind_its_origin_is_no_reason_to_stop(self):
        pinned = self.head(self.backend)
        self.advance_origin()
        self.pin(pinned)
        proc, marks = self.run_script()
        self.assertNotIn("behind its origin/main", proc.stderr)
        self.assertIn("docker", marks)

    def test_a_pinned_commit_the_clone_lacks_is_fetched_from_its_origin(self):
        self.advance_origin()
        other = os.path.join(self.tmp, "other")
        newer = self.head(other)
        self.pin(newer)
        proc, marks = self.run_script()
        self.assertEqual(self.head(os.path.join(self.checkouts, newer)), newer, proc.stderr)
        self.assertIn("docker", marks)

    def test_a_pin_the_backend_does_not_hold_stops_before_docker(self):
        self.pin("0" * 40)
        proc, marks = self.run_script()
        self.assertNotEqual(proc.returncode, 0)
        self.assertIn("does not hold the pinned commit", proc.stderr)
        self.assertEqual(marks, "", "the run reached Docker")


if __name__ == "__main__":
    unittest.main()
