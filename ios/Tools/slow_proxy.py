#!/usr/bin/env python3
"""A slow connection for LineupServerChurchUITests: forwards every request to a local server unchanged and holds the ones a rule names.

    python3 ios/Tools/slow_proxy.py <listen port> <server port> <rules file> [<log file>]

The rules file is read for each request, one rule a line: METHOD regex seconds, or METHOD regex until-released. An empty or missing
file holds nothing, so a test can write the hold it needs. A hold of some seconds sends the request on after them; one past the app's
20-second timeout ends the request on the phone while it still reaches the server. A hold until released sends the request on once no
until-released rule in the file matches it any more, so the test that wrote the rule says when, however long its own steps took. Meanwhile
the proxy answers the phone "102 Processing" every few seconds, so the app's timeout, which counts only time with nothing received,
never ends the request; the phone then gets the server's own answer. Each request a rule holds is added, as METHOD path, to the rules
file's name with .held after it as its hold starts, so a test can wait until a request has left the phone before it acts inside that
hold. The file named with .inflight after it holds how many held requests the server has not answered yet, so a test can wait until a
request the phone gave up on has landed, whatever it did to the .held file meanwhile. The log, when named, gets a line for each request as it is answered.
"""
import http.client
import re
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

LISTEN, SERVER, RULES = int(sys.argv[1]), int(sys.argv[2]), sys.argv[3]
HELD = RULES + ".held"
INFLIGHT = RULES + ".inflight"
in_flight = 0
LOG = sys.argv[4] if len(sys.argv) > 4 else None
UNTIL_RELEASED = "until-released"
# Well under the app's 20 seconds, so a late interim answer on a loaded Mac still comes in time.
INTERIM_EVERY = 5.0
log_lock = threading.Lock()


def count_in_flight(change):
    """Moves the number of held requests still on their way to the server, and writes it where a test can read it."""
    global in_flight
    with log_lock:
        in_flight += change
        with open(INFLIGHT, "w") as shown:
            shown.write(str(in_flight))


def hold_for(method, path):
    """The first rule naming this request: its seconds, UNTIL_RELEASED, or 0 when none does."""
    try:
        with open(RULES) as rules:
            for line in rules:
                parts = line.split()
                if len(parts) == 3 and parts[0] == method and re.search(parts[1], path):
                    return parts[2] if parts[2] == UNTIL_RELEASED else float(parts[2])
    except FileNotFoundError:
        pass
    return 0.0


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass

    def wait_until_released(self):
        interim = 0.0
        while hold_for(self.command, self.path) == UNTIL_RELEASED:
            if time.monotonic() - interim >= INTERIM_EVERY:
                interim = time.monotonic()
                try:
                    self.send_response_only(102)
                    self.end_headers()
                except OSError:
                    # The phone hung up; as with a hold past its timeout, the request still reaches the server once released.
                    interim = float("inf")
            time.sleep(0.2)

    def forward(self):
        length = int(self.headers.get("Content-Length") or 0)
        body = self.rfile.read(length) if length else None
        hold = hold_for(self.command, self.path)
        started = time.monotonic()
        if hold:
            count_in_flight(1)
            with log_lock, open(HELD, "a") as listed:
                listed.write(f"{self.command} {self.path}\n")
            if hold == UNTIL_RELEASED:
                self.wait_until_released()
            else:
                time.sleep(hold)
        held = time.monotonic() - started
        connection = http.client.HTTPConnection("127.0.0.1", SERVER, timeout=60)
        connection.request(self.command, self.path, body, {k: v for k, v in self.headers.items() if k.lower() != "host"})
        response = connection.getresponse()
        data = response.read()
        if hold:
            count_in_flight(-1)
        if LOG:
            until = " until released" if hold == UNTIL_RELEASED else ""
            with log_lock, open(LOG, "a") as log:
                log.write(f"{time.strftime('%H:%M:%S')} {self.command} {self.path} -> {response.status} held {held:.0f}s{until} body {(body or b'')[:400].decode('utf8', 'replace')}\n")
        self.send_response(response.status)
        for key, value in response.getheaders():
            if key.lower() not in ("transfer-encoding", "connection", "content-length"):
                self.send_header(key, value)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    do_GET = do_POST = do_PUT = do_PATCH = do_DELETE = forward


ThreadingHTTPServer(("127.0.0.1", LISTEN), Handler).serve_forever()
