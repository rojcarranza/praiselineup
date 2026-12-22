#!/usr/bin/env python3
"""Tests ios/Tools/slow_proxy.py's `.held` and `.inflight` files, which LineupServerChurchUITests waits on instead of a fixed sleep.

Intent (PLS-1234, UI launch part): a test can tell that a request the phone gave up on has reached the server: the proxy lists a held
request in `.held` as its hold starts and counts it in `.inflight` until the server has answered it, even when the test emptied `.held`
meanwhile; an unheld request is in neither.
Run with: python3 ios/Tools/test_slow_proxy.py
"""

import http.client
import os
import socket
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from http.server import BaseHTTPRequestHandler, HTTPServer

PROXY = os.path.join(os.path.dirname(os.path.abspath(__file__)), "slow_proxy.py")


class Answer(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_POST(self):
        self.rfile.read(int(self.headers.get("Content-Length") or 0))
        self.send_response(200)
        self.send_header("Content-Length", "2")
        self.end_headers()
        self.wfile.write(b"ok")


def free_port():
    with socket.socket() as probe:
        probe.bind(("127.0.0.1", 0))
        return probe.getsockname()[1]


class SlowProxyTests(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.mkdtemp()
        self.rules = os.path.join(self.folder, "rules")
        server = HTTPServer(("127.0.0.1", 0), Answer)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        self.addCleanup(server.shutdown)
        self.port = free_port()
        self.proxy = subprocess.Popen([sys.executable, PROXY, str(self.port), str(server.server_port), self.rules])  # baseline:allow-test-process (the proxy is a script run as a process; its files are what the tests read)
        self.addCleanup(self.proxy.kill)
        self.until(lambda: self.listening())

    def listening(self):
        try:
            socket.create_connection(("127.0.0.1", self.port), timeout=0.2).close()
            return True
        except OSError:
            return False

    def until(self, condition, seconds=10):
        end = time.monotonic() + seconds
        while time.monotonic() < end and not condition():
            threading.Event().wait(0.05)
        self.assertTrue(condition())

    def post(self, path):
        connection = http.client.HTTPConnection("127.0.0.1", self.port, timeout=10)
        connection.request("POST", path, b"{}")
        return connection.getresponse().status

    def lines(self, suffix):
        try:
            with open(self.rules + suffix) as fh:
                return fh.read().split()
        except FileNotFoundError:
            return []

    def test_a_held_request_is_listed_when_its_hold_starts_and_again_when_the_server_has_answered(self):
        with open(self.rules, "w") as fh:
            fh.write("POST /churches/[^/]+/songs$ 1\n")
        answer = []
        asked = threading.Thread(target=lambda: answer.append(self.post("/churches/c1/songs")))
        asked.start()
        self.until(lambda: self.lines(".held") == ["POST", "/churches/c1/songs"])
        self.assertEqual(self.lines(".inflight"), ["1"])
        open(self.rules + ".held", "w").close()
        asked.join()
        self.assertEqual(answer, [200])
        self.assertEqual(self.lines(".inflight"), ["0"])

    def test_a_request_no_rule_holds_is_in_neither_file(self):
        self.assertEqual(self.post("/me"), 200)
        self.assertEqual((self.lines(".held"), self.lines(".inflight")), ([], []))


if __name__ == "__main__":
    unittest.main()
