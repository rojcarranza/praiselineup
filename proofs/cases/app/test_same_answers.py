#!/usr/bin/env python3
"""Tests for same_answers.py and same-answers.sh, which compare the pretend server of the random orders with the real one.

Intent (issue #1510 and the plan behind it): every answer the pretend server gives in the orders is compared with the real server's; a
difference fails the run and names the request; the run names the server's version; it is never the live server; and a push that changes the
pretend server, or the server version the tests are pinned to, fails until the two are compared again. A run that compared nothing, or
half an order, must not pass.

The real server is a stand-in with one group and its songs, whose answers have the shapes of the real one's (ChurchDataRoutes.swift). The
record is what an order with one song wrote down. same-answers.sh with the real server compares the two for real.
Run with: python3 proofs/cases/app/test_same_answers.py
"""

import json
import os
import shutil
import subprocess
import sys
import tempfile
import threading
import unittest
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HERE = os.path.dirname(os.path.abspath(__file__))
COMMIT = "5a2bc51b2844a862e5b97dbc443fcb0253a75d46"
NOW = "2026-12-31T15:00:00Z"
GROUP, TEAM = "E880D9ED-9385-4F35-9923-A58B20F4C550", "43E725AC-5216-4FA2-8EBD-2C5382BEFE70"
FIRST, SECOND = "9C4B8F0E-3C61-4C5E-8A3E-0B1D4E7F2A01", "9C4B8F0E-3C61-4C5E-8A3E-0B1D4E7F2A02"


def song(row, title, key="G"):
    return {"id": row, "title": title, "key": key, "updatedAt": NOW}


class RealServer(ThreadingHTTPServer):
    """What the real server answers to an order's start and to the song requests below."""
    daemon_threads = True
    # same_answers.py opens up to 250 connections at once, and a full queue refuses the rest.
    request_queue_size = 250

    def __init__(self):
        super().__init__(("127.0.0.1", 0), Answers)
        self.commit, self.made, self.songs, self.heard, self.knows_keys = COMMIT, 0, {}, [], False
        self.events, self.saves, self.people = {}, set(), {}
        self.lock = threading.Lock()

    def new_id(self):
        self.made += 1
        return f"AAAAAAAA-0000-4000-8000-{self.made:012X}"

    def answer(self, method, path, body, token, key, caller):
        parts = path.strip("/").split("/")
        self.heard.append((method, path, token, caller))
        if parts == ["version"]:
            return 200, {"commit": self.commit}
        if parts == ["auth", "test"]:
            return 200, {"token": "real " + body["appleUserID"], "user": {"id": self.people.setdefault(body["appleUserID"], self.new_id())}}
        if parts == ["me"]:
            return 200, {}
        if parts == ["churches"]:
            church = self.new_id()
            self.songs[church] = {}
            return 200, {"id": church}
        if parts[-1] == "teams":
            return 200, [{"id": self.new_id()}]
        if parts[-1] == "invites":
            return 200, {"code": self.new_id()[-6:], "teamID": body["teamID"], "role": body["role"]}
        if parts[-1] == "accept":
            return 200, {}
        if parts[-2] == "invites":
            return 204, None
        if parts[2] == "events":
            row = parts[3] if method == "PATCH" else self.new_id()
            if not (self.knows_keys and (row, key) in self.saves):
                self.events[row] = body["title"]
            self.saves.add((row, key))
            return 200, {"id": row, "title": self.events[row]}
        if parts[2] == "changes":
            return 404, {"error": True, "reason": "Not Found"}
        songs = self.songs[parts[1]]
        if parts[-1] == "notes":
            return 200, [{"id": row, "body": kept["title"]} for row, kept in reversed(list(songs.items()))]
        if method == "POST":
            row = song(self.new_id(), body["title"], body.get("key", "G"))
            songs[row["id"]] = row
            return 200, row
        if method == "GET":
            return 200, sorted(songs.values(), key=lambda row: row["title"])
        if parts[3] not in songs:
            return 404, {"error": True, "reason": "Not Found"}
        if method == "DELETE":
            del songs[parts[3]]
            return 204, None
        songs[parts[3]].update(body)
        return 200, songs[parts[3]]


class Answers(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def handle_any(self):
        length = int(self.headers.get("Content-Length") or 0)
        body = json.loads(self.rfile.read(length)) if length else {}
        with self.server.lock:
            status, answer = self.server.answer(self.command, self.path, body, self.headers.get("Authorization", "").removeprefix("Bearer "),
                                                self.headers.get("X-Save-Key"), self.headers.get("X-Forwarded-For"))
        data = b"" if answer is None else json.dumps(answer).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    do_GET = do_POST = do_PATCH = do_DELETE = handle_any

    def log_message(self, *_):
        pass


PEOPLE = {"anna": "EC277D58-82DD-4585-A5C4-BBCAE641B7B6", "ben": "7C0AAD52-6C53-4F1B-8A5B-3D6D6B0C5E11",
          "cas": "0F4C9A1E-5E0B-4B53-9E53-8B0E3B7A9D21", "dana": "5D0C5F0A-7A44-4B8B-9A35-5E9E2B0E6F33"}
SEED = {"people": PEOPLE, "seed": [{"id": GROUP, "name": "Grace", "team": TEAM, "code": "RT4MW2",
                  "members": [{"name": "dana", "role": "leader"}, {"name": "anna", "role": "leader"}],
                  "rows": [{"kind": "song", "author": "dana", "json": song(FIRST, "Amazing Grace")}]}]}


def heard(request, status, answer, body=None, **more):
    return {"request": request, "status": status, "answer": answer, "body": body or {}, "phone": "A", "token": "anna 1", **more}


def order():
    """Anna signs in, adds a song and renames it, and reads the list."""
    return [
        SEED,
        heard("POST auth/test", 200, {"token": "anna 1", "user": {"id": PEOPLE["anna"]}}, {"appleUserID": "anna"}, token=""),
        {"step": "A signs in"},
        heard(f"POST churches/{GROUP}/songs", 200, song(SECOND, "Be Thou My Vision"), {"title": "Be Thou My Vision"}),
        {"step": "A adds song"},
        heard(f"PATCH churches/{GROUP}/songs/{SECOND}", 200, song(SECOND, "Be Thou My Vision", "D"), {"key": "D"}),
        heard(f"GET churches/{GROUP}/songs", 200, [song(FIRST, "Amazing Grace"), song(SECOND, "Be Thou My Vision", "D")]),
        {"step": "A edits song"},
        {"order": "3 of seed 1510"},
    ]


class Case(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.app = os.path.join(folder.name, "proofs/cases/app")
        os.makedirs(os.path.join(self.app, "Sources/PretendServer"))
        os.makedirs(os.path.join(folder.name, "ios/Tools"))
        for name in ("same_answers.py", "same-answers.sh"):
            shutil.copy(os.path.join(HERE, name), self.app)
        self.write("Sources/PretendServer/Server.swift", "// answers\n")
        self.write("../../../ios/Tools/backend-commit", f"# the pin\n{COMMIT}\n")
        self.write("compared.txt", "# what was compared\n")
        self.real = RealServer()
        threading.Thread(target=self.real.serve_forever, daemon=True).start()
        self.addCleanup(self.real.server_close)
        self.addCleanup(self.real.shutdown)
        self.url = f"http://127.0.0.1:{self.real.server_port}"

    def write(self, name, text):
        path = os.path.join(self.app, name)
        with open(path, "w") as file:
            file.write(text)
        return path

    def read(self, name):
        with open(os.path.join(self.app, name)) as file:
            return file.read()

    def program(self, *args):
        done = subprocess.run([sys.executable, os.path.join(self.app, "same_answers.py"), *args], stdout=subprocess.PIPE,
                              stderr=subprocess.STDOUT, text=True, timeout=120)
        return done.returncode, done.stdout.splitlines()

    def replay(self, lines, times=1):
        return self.program(self.url, self.write("record", "".join(json.dumps(line) + "\n" for line in lines) * times))

    def problem(self, lines):
        status, out = self.replay(lines)
        self.assertEqual(status, 1, out)
        found = [line for line in out if line.startswith("problem: ")]
        self.assertEqual(len(found), 1, out)
        return found[0]


class Compares(Case):
    def test_the_same_answers_pass_and_the_run_names_the_servers_version(self):
        status, out = self.replay(order())
        self.assertEqual(status, 0, out)
        self.assertIn(f"4 answers of 1 orders compared with praiselineup-backend {COMMIT}", out)
        self.assertIn("asked PATCH churches/…/songs/… in 1 orders", out)

    def test_a_field_that_differs_names_the_request_the_field_and_the_steps(self):
        lines = order()
        lines[5]["answer"]["key"] = "E"
        self.assertEqual(self.problem(lines), f"problem: PATCH churches/{GROUP}/songs/{SECOND}: key: the pretend server says \"E\", the real one \"D\": "
                                              "A signs in ; A adds song ; A edits song (order 3 of seed 1510)")

    def test_a_field_only_one_of_them_sends_differs(self):
        lines = order()
        lines[5]["answer"]["lyrics"] = "words"
        self.assertIn('lyrics: the pretend server says "words", the real one leaves it out', self.problem(lines))
        lines = order()
        del lines[5]["answer"]["key"]
        self.assertIn('key: the pretend server leaves it out, the real one says "D"', self.problem(lines))

    def test_another_status_differs(self):
        lines = order()
        lines[5] |= {"status": 409, "answer": {"error": True, "reason": "Someone else changed this"}}
        self.assertIn(f"problem: PATCH churches/{GROUP}/songs/{SECOND}: the pretend server answers 409", self.problem(lines))

    def test_a_request_both_refuse_is_no_difference(self):
        refused = {"error": True, "reason": "Not Found"}
        lines = order()
        lines[6:6] = [heard(f"GET churches/{GROUP}/changes", 404, refused), heard(f"PATCH churches/{GROUP}/songs/{GROUP}", 404, refused)]
        status, out = self.replay(lines)
        self.assertEqual(status, 0, out)

    def test_a_missing_row_and_another_order_of_rows_differ(self):
        lines = order()
        lines[6]["answer"].pop()
        self.assertIn("[1]: only the real server has", self.problem(lines))
        lines = order()
        lines[6]["answer"].reverse()
        self.assertIn(f"problem: GET churches/{GROUP}/songs: [0]", self.problem(lines))

    def test_a_songs_notes_come_in_any_order(self):
        # The server reads them from its database with no order.
        notes = [{"id": FIRST, "body": "Amazing Grace"}, {"id": SECOND, "body": "Be Thou My Vision"}]
        lines = order()
        lines[6:6] = [heard(f"GET churches/{GROUP}/songs/{FIRST}/notes", 200, notes)]
        status, out = self.replay(lines)
        self.assertEqual(status, 0, out)
        notes[0]["body"] = "Another"
        self.assertIn('[0].body: the pretend server says "Another", the real one "Amazing Grace"', self.problem(lines))

    def test_a_row_named_as_another_differs(self):
        lines = order()
        lines[5]["answer"]["id"] = FIRST
        self.assertIn(f'id: the pretend server says "{FIRST}", the real one "{SECOND}"', self.problem(lines))

    def test_a_time_that_is_none_differs(self):
        lines = order()
        lines[5]["answer"]["updatedAt"] = None
        self.assertIn("updatedAt: the pretend server says null", self.problem(lines))

    def test_a_person_asks_as_themselves(self):
        self.replay(order())
        patch = next(asked for asked in self.real.heard if asked[0] == "PATCH" and "/songs/" in asked[1])
        self.assertRegex(patch[2], "^real anna of ")

    def test_each_order_asks_from_an_address_of_its_own(self):
        self.replay(order(), times=3)
        self.assertEqual(len({caller for method, path, _, caller in self.real.heard if method == "PATCH" and "/songs/" in path}), 3)

    def test_a_save_sent_again_is_left_out_until_the_server_knows_its_key(self):
        lines = order()
        again = json.loads(json.dumps(lines[3])) | {"skipped": True, "saveKey": "one"}
        lines[4:4] = [again]
        status, out = self.replay(lines)
        self.assertEqual(status, 0, out)
        self.assertIn("left out 1 saves sent again: this version of the server does not know them by their X-Save-Key yet", out)
        self.real.knows_keys = True
        self.assertIn(f"problem: POST churches/{GROUP}/songs", self.problem(lines))


class RefusesToPass(Case):
    def test_a_server_elsewhere_is_never_asked(self):
        record = self.write("record", "".join(json.dumps(line) + "\n" for line in order()))
        status, out = self.program("https://api.example.com", record)
        self.assertEqual(status, 1)
        self.assertTrue(out[-1].startswith("problem: https://api.example.com is not on this computer."), out)

    def test_a_server_that_names_no_version_fails(self):
        self.real.commit = "unknown"
        self.assertIn("the server names its version 'unknown'", self.problem(order()))

    def test_no_order_and_half_an_order_fail(self):
        status, out = self.replay([])
        self.assertEqual((status, out[-1]), (1, "problem: no order was compared"))
        status, out = self.replay(order()[:-1])
        self.assertEqual(status, 1)
        self.assertIn("has no end", out[-1])


class OwedAgain(Case):
    def compared(self):
        return self.program("--compared")

    def test_five_hundred_orders_settle_it_until_either_server_changes(self):
        self.assertEqual(self.compared()[0], 1)
        self.assertEqual(self.replay(order(), times=499)[0], 0)
        self.assertEqual(self.compared()[0], 1, "499 orders are too few")
        self.assertEqual(self.replay(order(), times=500)[0], 0)
        self.assertEqual(self.compared(), (0, []))
        self.assertTrue(self.read("compared.txt").startswith("# what was compared\n"))
        self.write("Sources/PretendServer/Server.swift", "// answers otherwise\n")
        self.assertIn("problem: the pretend server changed", self.compared()[1][0])
        self.write("Sources/PretendServer/Server.swift", "// answers\n")
        self.write("../../../ios/Tools/backend-commit", "# the pin\n" + "b" * 40 + "\n")
        self.assertIn("problem: the server version ios/Tools/backend-commit names changed", self.compared()[1][0])

    def test_orders_on_another_version_than_the_pinned_one_settle_nothing(self):
        self.real.commit = "b" * 40
        self.assertEqual(self.replay(order(), times=500)[0], 0)
        self.assertEqual(self.compared()[0], 1)


class TheWholeRun(Case):
    """same-answers.sh, with a stand-in for random-orders.sh that writes the record above."""
    def run_whole(self, played):
        self.write("lines", "".join(json.dumps(line) + "\n" for line in order()))
        self.write("random-orders.sh", f'cp "{self.app}/lines" "$PL_ORDER_RECORDS/0"; echo "played $*"; exit {played}\n')
        done = subprocess.run(["sh", os.path.join(self.app, "same-answers.sh"), "new", "1000"], env=dict(os.environ, TEST_RUNNER_PL_SYNC_SERVER=self.url),
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=120)
        return done.returncode, done.stdout

    def test_it_replays_what_the_orders_recorded(self):
        status, out = self.run_whole(played=0)
        self.assertEqual(status, 0, out)
        self.assertIn("played new 1000", out)
        self.assertIn("4 answers of 1 orders compared", out)

    def test_an_order_that_broke_a_fact_still_fails_it(self):
        self.assertEqual(self.run_whole(played=1)[0], 1)


if __name__ == "__main__":
    unittest.main()
