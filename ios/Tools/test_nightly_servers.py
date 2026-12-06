#!/usr/bin/env python3
"""Tests for which local server each UI stage of nightly_ui_tests.sh reaches.

Intent (issue #1054): the iPhone and iPad UI stages, which run side by side, never share a local server. One server has one
owner account, licensed catalog, announcement list and set of switches, and each stage runs OwnerAdminUITests and
LicensedCatalogUITests on them. On 4 and 5 December 2026 the iPad's OwnerAdminUITests deleted the owner's account while the
iPhone's LicensedCatalogUITests was signed in to it, and both catalog tests failed. So when both stages run, the iPad's has a
server of its own; when that server does not start, the run says so in a failed row and the iPad's stage gets no server, so its
server suites skip rather than reach the iPhone's.

The run uses the scratch checkouts and stand-ins of test_nightly_stop.py; with_local_server.sh is a stand-in that gives each
server it starts the next port from 61786. Run with: python3 ios/Tools/test_nightly_servers.py
"""

import time
import unittest

import test_nightly_stop as stop

# The stand-in for with_local_server.sh: the first server is on port 61786, the second on 61787. With PL_SECOND_SERVER_FAILS
# set, the second ends at once without answering, as a server whose build or database failed does.
LOCAL_SERVERS = """#!/bin/sh
n=$(grep -c '^server started$' "$PL_MARKS")
echo "server started" >> "$PL_MARKS"
[ "$n" -ge 1 ] && [ -n "${PL_SECOND_SERVER_FAILS:-}" ] && exit 1
export TEST_RUNNER_PL_SYNC_SERVER=http://127.0.0.1:$((61786 + n))
"$@"
"""
# xcodebuild by stage, read from -resultBundlePath: the build leaves its derived data; a UI stage marks the servers its tests
# would reach, and the port that stage's slow proxy forwards to, read from the proxy's command line once it listens.
UI_SERVERS_XCODEBUILD = """#!/bin/sh
bundle=""; dd=""; prev=""
for a; do
  [ "$prev" = -resultBundlePath ] && bundle=$a
  [ "$prev" = -derivedDataPath ] && dd=$a
  prev=$a
done
stage=$(basename "$bundle" .xcresult)
mkdir -p "$bundle"
case $stage in
  build) mkdir -p "$dd/Build/Products"; echo '** TEST BUILD SUCCEEDED **'; exit 0 ;;
  ui-*) echo "$stage reaches: ${TEST_RUNNER_PL_SYNC_SERVER:-none} ${TEST_RUNNER_PL_FIRSTRUN_SERVER:-none} ${TEST_RUNNER_PL_JOURNEY_SERVER:-none} ${TEST_RUNNER_PL_LINEUP_SERVER:-none}" >> "$PL_MARKS"
    port=${TEST_RUNNER_PL_LINEUP_SERVER:-}
    port=${port##*:}
    if [ -n "$port" ]; then
      i=0; while [ $i -lt 100 ] && ! nc -z 127.0.0.1 "$port"; do sleep 0.1; i=$((i+1)); done
      ps -A -o command= | sed -n "s/.*slow_proxy\\.py $port \\([0-9]*\\) .*/$stage proxy forwards to \\1/p" >> "$PL_MARKS"
    fi ;;
esac
echo '** TEST EXECUTE SUCCEEDED **'
"""


class EachUIStageHasItsOwnServer(stop.ScratchCheckouts):
    only = "phones ipad"
    xcodebuild = UI_SERVERS_XCODEBUILD
    xcrun = stop.XCRUN_BUNDLES
    app_files = {"ios/Tools/with_local_server.sh": LOCAL_SERVERS}

    def reached(self, key):
        [line] = [m for m in self.marks_seen() if m.startswith(f"ui-{key} reaches: ")]
        return line.split(": ")[1].split(" ")

    def test_the_two_ui_stages_never_share_a_server(self):
        status, out = self.finish(proc := self.start(self.env))
        marks = self.marks_seen()
        self.assertEqual(marks.count("server started"), 2, out)
        for key, port in (("iphone", 61786), ("ipad", 61787)):
            sync, first_run, journey, lineup = self.reached(key)
            self.assertEqual([sync, first_run, journey], [f"http://127.0.0.1:{port}"] * 3, out)
            self.assertNotEqual(lineup, sync, "the lineup server is the stage's slow proxy")
            self.assertIn(f"ui-{key} proxy forwards to {port}", marks, out)
        self.assertEqual([r[:2] for r in self.stages()],
                         [[stop.UI_ROWS[0], "passed"], [stop.UI_ROWS[2], "passed"]], out)
        self.assertEqual(status, 0, out)
        self.assertEqual(stop.left_of_run(proc.pid), [], "a process of the run outlived it")

    def test_when_the_ipads_server_does_not_start_its_stage_reaches_none(self):
        status, out = self.finish(proc := self.start(dict(self.env, PL_SECOND_SERVER_FAILS="1")))
        self.assertEqual(self.reached("iphone")[:3], ["http://127.0.0.1:61786"] * 3, out)
        self.assertEqual(self.reached("ipad"), ["none"] * 4, out)
        self.assertNotIn("ui-ipad proxy forwards to 61786", self.marks_seen(), out)
        rows = [r[:2] for r in self.stages()]
        self.assertIn(["Local server of the iPad UI stage", "failed"], rows, out)
        self.assertNotEqual(status, 0, out)
        self.assertEqual(stop.left_of_run(proc.pid), [], "a process of the run outlived it")


# A server that is still building (or hangs on its way down) when its stage ends: it never looks at its stop file.
STUCK_SERVER = """#!/bin/sh
echo "server started" >> "$PL_MARKS"
echo http://127.0.0.1:61786 > "$5"
sleep 300
"""


class AServerThatDoesNotStopDoesNotHoldTheRun(stop.ScratchCheckouts):
    """Intent (the nightly's late server build held the run: stop_server waited for with_local_server.sh, which was still building,
    for as long as the build took): the run ends the server it asked to stop once PL_NIGHTLY_SERVER_STOP_SECONDS have passed."""
    only = "phones"
    xcodebuild = UI_SERVERS_XCODEBUILD
    xcrun = stop.XCRUN_BUNDLES
    app_files = {"ios/Tools/with_local_server.sh": STUCK_SERVER}

    def test_the_run_ends_a_server_that_ignores_its_stop_file(self):
        env = dict(self.env, PL_NIGHTLY_SERVER_STOP_SECONDS="2")
        began = time.time()
        status, out = self.finish(proc := self.start(env), timeout=120)
        self.assertLess(time.time() - began, 100, out)
        self.assertIn("the server did not stop within 2 seconds; ending it", out)
        self.assertEqual(stop.left_of_run(proc.pid), [], "the server outlived the run")


if __name__ == "__main__":
    unittest.main()
