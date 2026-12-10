#!/usr/bin/env python3
"""A slow connection for LineupServerChurchUITests: forwards every request to a local server unchanged and holds the ones a rule names.

    python3 ios/Tools/slow_proxy.py <listen port> <server port> <rules file> [<log file>]

The rules file is read for each request, one rule a line: METHOD regex seconds. An empty or missing file holds nothing, so a test can
write the hold it needs. Each request a rule holds is added, as METHOD path, to the rules file's name with .held after it as its hold
starts, so a test can wait until a request has left the phone before it acts inside that hold. The log, when named, gets a line for each
request as it is answered.
"""
import http.client
import re
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

LISTEN, SERVER, RULES = int(sys.argv[1]), int(sys.argv[2]), sys.argv[3]
HELD = RULES + ".held"
LOG = sys.argv[4] if len(sys.argv) > 4 else None
log_lock = threading.Lock()


def held_seconds(method, path):
    try:
        with open(RULES) as rules:
            for line in rules:
                parts = line.split()
                if len(parts) == 3 and parts[0] == method and re.search(parts[1], path):
                    return float(parts[2])
    except FileNotFoundError:
        pass
    return 0.0


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass

    def forward(self):
        length = int(self.headers.get("Content-Length") or 0)
        body = self.rfile.read(length) if length else None
        held = held_seconds(self.command, self.path)
        if held:
            with log_lock, open(HELD, "a") as listed:
                listed.write(f"{self.command} {self.path}\n")
            time.sleep(held)
        connection = http.client.HTTPConnection("127.0.0.1", SERVER, timeout=60)
        connection.request(self.command, self.path, body, {k: v for k, v in self.headers.items() if k.lower() != "host"})
        response = connection.getresponse()
        data = response.read()
        if LOG:
            with log_lock, open(LOG, "a") as log:
                log.write(f"{time.strftime('%H:%M:%S')} {self.command} {self.path} -> {response.status} held {held:.0f}s body {(body or b'')[:400].decode('utf8', 'replace')}\n")
        self.send_response(response.status)
        for key, value in response.getheaders():
            if key.lower() not in ("transfer-encoding", "connection", "content-length"):
                self.send_header(key, value)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    do_GET = do_POST = do_PUT = do_PATCH = do_DELETE = forward


ThreadingHTTPServer(("127.0.0.1", LISTEN), Handler).serve_forever()
