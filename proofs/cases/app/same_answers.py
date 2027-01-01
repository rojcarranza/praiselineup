#!/usr/bin/env python3
"""Asks the real server what the pretend server of the random orders was asked, and compares the answers (same-answers.sh).

  same_answers.py <server> <record>...    replays each order of the records (PretendServer/Record.swift) and prints a "problem: " line that
                                          names the request for each order whose answers differ. It exits 1 when one does. When none of
                                          500 or more does, on the server version the tests are pinned to, it notes that in compared.txt.
  same_answers.py --compared              fails unless compared.txt names this pretend server and that version

Each order gets accounts and groups of its own on the real server, so orders run side by side. The two servers name rows, sign-ins and invites
differently, so each name is learnt from the answer that first gives it and is put in the other's place from then on. A time the server
gives a row is compared by its form alone: which rows changed since the last read shows in what `/changes` sends.
"""

import calendar
import glob
import hashlib
import http.client
import itertools
import json
import os
import re
import sys
import threading
import time
import urllib.parse
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
COMPARED = os.path.join(HERE, "compared.txt")
PIN = os.path.join(HERE, "../../../ios/Tools/backend-commit")
AGAIN = "sh ios/Tools/with_local_server.sh sh proofs/cases/app/same-answers.sh"
# As few orders as a comparison that counts may play.
ENOUGH = 500

ID = re.compile(r"[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}")
TIME = re.compile(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ")
# The server's own clock says these.
TIMES = {"updatedAt", "deletedAt", "createdAt", "publishedAt", "firstPublishedAt", "expiresAt", "serverTime"}
# The database gives these in any order. Every other list has an order, and a phone may show it.
UNORDERED = {"memberIDs", "roles"}


class Differs(Exception):
    pass


def shown(value):
    text = json.dumps(value, ensure_ascii=False, sort_keys=True)
    return text if len(text) <= 200 else text[:200] + "…"


class Real:
    """A connection to the real server."""

    def __init__(self, address, owner=None):
        self.connection = http.client.HTTPConnection(address, timeout=120)
        self.owner = owner
        self.caller = "10.0.0.1"

    def ask(self, request, body=None, token="", key=None, **query):
        method, path = request.split(" ", 1)
        query = urllib.parse.urlencode({name: value for name, value in query.items() if value})
        path = "/" + urllib.parse.quote(path) + (f"?{query}" if query else "")
        # The newest app: a server treats an account that an old one makes in another way.
        headers = {"Content-Type": "application/json", "X-App-Version": "99.0", "X-Forwarded-For": self.caller}
        if token:
            headers["Authorization"] = "Bearer " + token
        if key:
            headers["X-Save-Key"] = key
        self.connection.request(method, path, None if method == "GET" else json.dumps(body or {}), headers)
        answer = self.connection.getresponse()
        text = answer.read()
        if text and "json" not in answer.getheader("Content-Type", ""):
            raise Differs(f"the real server answers {answer.status} {shown(text.decode(errors='replace'))}, which is no JSON")
        return answer.status, json.loads(text) if text else None

    def must(self, *args, **more):
        status, body = self.ask(*args, **more)
        if status >= 300:
            raise Differs(f"the real server refused {args[0]} of the order's start: {status} {shown(body)}")
        return body


class Order:
    """One order on the real server, with what it calls each thing the pretend server named."""

    def __init__(self, real, name, sends_repeats):
        self.real, self.name, self.sends_repeats = real, name, sends_repeats
        self.names, self.taken = {}, set()
        self.tokens, self.times = {}, {}
        self.owners, self.accounts = {}, {}
        self.saved_at = 0.0
        self.asked = self.repeats = 0
        self.kinds = set()

    # Names

    def learn(self, pretend, real):
        if self.names.get(pretend, real) != real or pretend not in self.names and real in self.taken:
            raise Differs(f"the real server names another row {real}, which the pretend server names {pretend}")
        self.names[pretend] = real
        self.taken.add(real)

    def translated(self, value):
        if isinstance(value, dict):
            return {k: self.account(v) if k == "appleUserID" else self.translated(v) for k, v in value.items()}
        if isinstance(value, list):
            return [self.translated(v) for v in value]
        return self.names.get(value, value) if isinstance(value, str) else value

    def account(self, person):
        return f"{person} of {self.name}"

    # What an order starts with, and what people without a phone do

    def begin(self, groups, people):
        for person in ("anna", "ben", "cas", "dana"):
            made = self.real.must("POST auth/test", {"appleUserID": self.account(person), "displayName": person})
            self.accounts[person] = made["token"]
            self.real.must("PATCH me", {"ageConfirmed16": True}, made["token"])
            self.owners[person] = made["user"]["id"]
            self.learn(people[person], made["user"]["id"])
        dana = self.accounts["dana"]
        for group in groups:
            church = self.real.must("POST churches", {"name": group["name"], "country": "NL", "firstTeamName": "Band"}, dana)["id"]
            team = self.real.must(f"GET churches/{church}/teams", token=dana)[0]["id"]
            self.learn(group["id"], church)
            self.learn(group["team"], team)
            code = {role: self.real.must(f"POST churches/{church}/invites", {"teamID": team, "role": role}, dana)["code"] for role in ("leader", "member")}
            self.learn(group["code"], code["member"])
            for member in group["members"]:
                if member["name"] != "dana":
                    self.real.must(f"POST invites/{code[member['role']]}/accept", token=self.accounts[member["name"]])
            # The pretend server's groups start with the invite for members alone.
            self.real.must(f"DELETE churches/{church}/invites/{code['leader']}", token=dana)
            for row in group["rows"]:
                self.add(row["kind"], row["json"], church, team, self.accounts[row["author"]])
        self.saved_at = time.time()

    def add(self, kind, row, church, team, token):
        body = self.translated(row)
        if kind == "parts":
            self.real.must(f"PUT churches/{church}/parts", {"parts": row["parts"]}, token)
            return
        path = {"song": "songs", "date": "sundays", "event": "events", "post": f"teams/{team}/posts"}[kind]
        made = self.real.must(f"POST churches/{church}/{path}", body, token)
        self.learn(row["id"], made["id"])
        if kind != "date":
            return
        date = f"churches/{church}/sundays/{made['id']}"
        songs = [{name: value for name, value in song.items() if name != "id"} for song in body["songs"]]
        for old, new in zip(row["songs"], self.real.must(f"PUT {date}/songs", {"songs": songs}, token)["songs"], strict=True):
            self.learn(old["id"], new["id"])
        self.real.must(f"PUT {date}/roles", {"roles": body["roles"]}, token)
        if "publishedAt" in row:
            self.real.must(f"POST {date}/publish", token=token)

    def change(self, line):
        person, dana = line.get("person"), self.accounts["dana"]
        group = self.names.get(line.get("group"))
        if line["change"] == "role":
            self.real.must(f"PATCH churches/{group}/members/{self.owners[person]}", {"role": line["role"]}, dana)
        elif line["change"] == "join":
            code = self.names[self.codes[line["group"]]]
            self.real.must(f"POST invites/{code}/accept", token=self.accounts[person])
        elif line["change"] == "leave":
            self.real.must(f"POST churches/{group}/leave", token=self.accounts[person])
        elif line["change"] == "remove":
            self.real.must(f"DELETE churches/{group}/members/{self.owners[person]}", token=dana)
            # That ended the group's invites too.
            team = next(self.names[g["team"]] for g in self.groups if g["id"] == line["group"])
            self.learn(line["code"], self.real.must(f"POST churches/{group}/invites", {"teamID": team, "role": "member"}, dana)["code"])
            self.codes[line["group"]] = line["code"]
        elif line["change"] == "block":
            self.real.must(f"PUT admin/churches/{group}/block", {"blocked": line["blocked"]}, self.real.owner)
        elif line["change"] == "away":
            self.real.must("PUT me/away", {"dates": line["dates"]}, self.accounts[person])
        elif line["change"] == "keep post":
            for report in self.real.must(f"GET churches/{group}/reports", token=dana):
                if report["postID"] == self.names[line["post"]]:
                    self.real.must(f"PATCH churches/{group}/reports/{report['id']}", {"status": "resolved"}, dana)
        elif line["change"] == "end sign-ins":
            for token in [real for real, phone in self.tokens.values() if phone == line["phone"]]:
                self.real.ask("DELETE me/session", token=token)
        else:
            raise ValueError(f"no such change: {line['change']}")
        self.saved_at = time.time()

    # Requests

    def request(self, line):
        method, path = line["request"].split(" ", 1)
        parts = path.split("/")
        self.kinds.add(" ".join([method, "/".join("…" if ID.fullmatch(p) or p in self.names else p for p in parts)]))
        if line.get("skipped") and "run" in line:
            # The end of an earlier run of a live set, which an order had the pretend server know: the real one would end the newer run.
            return
        if line.get("skipped") and not self.sends_repeats:
            self.repeats += 1
            return
        asked = method + " " + "/".join(self.names.get(p, p) for p in parts)
        token = self.tokens.get(line["token"], (line["token"], ""))[0]
        since = self.times[line["since"]] if "since" in line else None

        def ask():
            return self.real.ask(asked, self.translated(line["body"]), token, line.get("saveKey"), since=since, run=line.get("run"))

        if path.endswith("/changes"):
            status, answer = self.settled(ask)
        else:
            status, answer = ask()
            if method != "GET":
                self.saved_at = time.time()
        self.asked += 1
        if status != line["status"]:
            raise Differs(f"the pretend server answers {line['status']} {shown(line['answer'])}, the real one {status} {shown(answer)}")
        if status == 204:
            return
        self.compare(line["answer"], answer, "", unordered=path.endswith(("/changes", "/invites", "/away", "/notes")) or path == "blocks")
        if status >= 300:
            return
        if path == "auth/test":
            self.tokens[line["answer"]["token"]] = (answer["token"], line["phone"])
        if path.endswith("/changes"):
            self.times[line["answer"]["serverTime"]] = answer["serverTime"]

    def settled(self, ask):
        """The answer of `/changes` once its time lies after the last save. Until then the server sends the rows of its last two seconds
        again at the next read, so what it sends would hang on how fast this order was replayed."""
        # Its time is two seconds back, in whole seconds.
        time.sleep(max(0.0, int(self.saved_at) + 3 - time.time()))
        while True:
            status, answer = ask()
            if status != 200 or calendar.timegm(time.strptime(answer["serverTime"], "%Y-%m-%dT%H:%M:%SZ")) > self.saved_at:
                return status, answer
            if time.time() > self.saved_at + 120:
                raise Differs(f"the real server's time stays before the last save: {answer['serverTime']}")
            time.sleep(0.2)

    # Answers

    def compare(self, pretend, real, at, unordered=False):
        if isinstance(pretend, dict) and isinstance(real, dict):
            for name in sorted(set(pretend) | set(real)):
                here = f"{at}.{name}" if at else name
                if name not in pretend:
                    raise Differs(f"{here}: the pretend server leaves it out, the real one says {shown(real[name])}")
                if name not in real:
                    raise Differs(f"{here}: the pretend server says {shown(pretend[name])}, the real one leaves it out")
                if name in TIMES:
                    self.alike(TIME, pretend[name], real[name], here)
                elif name == "token":
                    self.alike(re.compile(".+"), pretend[name], real[name], here)
                elif name == "code" and "teamID" in real and pretend[name] not in self.names:
                    self.learn(pretend[name], real[name])
                else:
                    self.compare(pretend[name], real[name], here, unordered or name in UNORDERED)
        elif isinstance(pretend, list) and isinstance(real, list):
            if unordered:
                pretend, real = sorted(pretend, key=lambda row: self.row(self.translated(row))), sorted(real, key=self.row)
            for n, (one, other) in enumerate(itertools.zip_longest(pretend, real)):
                if n >= len(real) or unordered and n < len(pretend) and self.row(self.translated(one)) < self.row(other):
                    raise Differs(f"{at}[{n}]: only the pretend server has {shown(one)}")
                if n >= len(pretend) or unordered and self.row(self.translated(one)) > self.row(other):
                    raise Differs(f"{at}[{n}]: only the real server has {shown(other)}")
                self.compare(one, other, f"{at}[{n}]")
        elif isinstance(pretend, str) and isinstance(real, str) and ID.fullmatch(pretend) and ID.fullmatch(real) and pretend not in self.names:
            self.learn(pretend, real)
        elif type(pretend) is not type(real) or self.translated(pretend) != real:
            raise Differs(f"{at}: the pretend server says {shown(pretend)}, the real one {shown(self.names_back(real))}")

    def names_back(self, real):
        return next((old for old, new in self.names.items() if new == real), real)

    @staticmethod
    def alike(form, pretend, real, at):
        if not all(isinstance(value, str) and form.fullmatch(value) for value in (pretend, real)):
            raise Differs(f"{at}: the pretend server says {shown(pretend)}, the real one {shown(real)}")

    @staticmethod
    def row(value):
        """What a row of a list with no order is known by."""
        if not isinstance(value, dict):
            return str(value)
        return " ".join(str(value[name]) for name in ("id", "lineupSongID", "songID", "userID", "personID", "roleName", "startsOn", "code") if name in value and (name == "id" or "id" not in value))


def play(real, number, name, lines, sends_repeats):
    """Replays an order; answers it, and the first difference with the request that showed it."""
    order = Order(real, name, sends_repeats)
    # The server counts how many invites one address has open at once, and an order's phones are not at the address of the next one's.
    real.caller = f"10.{number >> 16 & 255}.{number >> 8 & 255}.{number & 255}"
    steps, wrong = [], None
    for line in lines:
        if "step" in line:
            steps.append(line["step"])
            if wrong:
                break
        if wrong or "step" in line:
            continue
        try:
            if "seed" in line:
                order.groups = line["seed"]
                order.codes = {group["id"]: group["code"] for group in order.groups}
                order.begin(line["seed"], line["people"])
            elif "change" in line:
                order.change(line)
            else:
                order.request(line)
        except (Differs, KeyError, OSError, http.client.HTTPException) as error:
            what = line.get("request") or line.get("change") or "the order's start"
            wrong = f"{what}: {error if isinstance(error, Differs) else repr(error)}"
    if wrong:
        # An answer that never came leaves the connection waiting for it; the next order starts with a fresh one.
        real.connection.close()
    return order, wrong and f"{wrong}: {' ; '.join(steps) or 'before its first step'}"


def orders(records):
    """Each order of the records: its name and its lines."""
    for path in records:
        lines = []
        with open(path) as file:
            for text in file:
                line = json.loads(text)
                if "order" in line:
                    yield line["order"], lines
                    lines = []
                else:
                    lines.append(line)
        if lines:
            raise SystemExit(f"problem: the record of an order in {path} has no end, so the program that wrote it died")


def knows_repeats(real, nonce):
    """Whether the server takes a save sent again with its key as one save. Until it does, the pretend server knows more than the real one."""
    token = real.must("POST auth/test", {"appleUserID": f"repeats {nonce}", "displayName": "anna"})["token"]
    real.must("PATCH me", {"ageConfirmed16": True}, token)
    church = real.must("POST churches", {"name": "Grace", "country": "NL", "firstTeamName": "Band"}, token)["id"]
    event = real.must(f"POST churches/{church}/events", {"title": "first", "startsAt": "2036-11-04T09:00:00Z"}, token)["id"]
    saves = [("one", "key 1"), ("two", "key 2"), ("one", "key 1")]
    return [real.must(f"PATCH churches/{church}/events/{event}", {"title": title}, token, key=key) for title, key in saves][-1]["title"] == "two"


def compare(server, records):
    url = urllib.parse.urlparse(server)
    if url.hostname not in ("127.0.0.1", "localhost"):
        raise SystemExit(f"problem: {server} is not on this computer. Orders are replayed only on a server of their own: {AGAIN}")
    real = Real(url.netloc)
    version = real.must("GET version")["commit"]
    nonce = f"{os.getpid()}-{int(time.time())}"
    sends_repeats = knows_repeats(real, nonce)
    # The one account that may block a group (with_local_server.sh).
    owner = os.environ.get("PL_SERVER_OWNER")
    owner = owner and real.must("POST auth/test", {"appleUserID": owner, "displayName": "owner"})["token"]
    # A replay mostly waits for the server's two seconds, so many run at once. The records are far larger than memory should hold.
    room = threading.Semaphore(300)
    wrong, asked, repeats, count, kinds = [], 0, 0, 0, {}
    # Each thread keeps one connection: one for each order would use up the computer's free ports in a long run.
    thread = threading.local()

    def connected():
        thread.real = Real(url.netloc, owner)

    def one(number, name, lines):
        try:
            return name, play(thread.real, number, f"{nonce}-{number}", lines, sends_repeats)
        finally:
            room.release()

    with ThreadPoolExecutor(250, initializer=connected) as pool:
        waiting = []
        for number, (name, lines) in enumerate(orders(records)):
            room.acquire()
            waiting.append(pool.submit(one, number, name, lines))
        for done in waiting:
            name, (order, problem) = done.result()
            count, asked, repeats = count + 1, asked + order.asked, repeats + order.repeats
            for kind in order.kinds:
                kinds[kind] = kinds.get(kind, 0) + 1
            if problem:
                wrong.append(f"problem: {problem} (order {name})")
    for kind in sorted(kinds):
        print(f"asked {kind} in {kinds[kind]} orders")
    if repeats:
        print(f"left out {repeats} saves sent again: this version of the server does not know them by their X-Save-Key yet")
    print(f"{asked} answers of {count} orders compared with praiselineup-backend {version}")
    if not count:
        raise SystemExit("problem: no order was compared")
    if not re.fullmatch("[0-9a-f]{40}", version):
        wrong.append(f"problem: the server names its version {version!r}, so nobody can tell what was compared")
    for line in wrong:
        print(line)
    if not wrong and count >= ENOUGH and version == pinned():
        compared(write=True)
    return 1 if wrong else 0


def pinned():
    with open(PIN) as file:
        return next(line.strip() for line in file if re.fullmatch("[0-9a-f]{40}", line.strip()))


def pretend():
    """A mark of the pretend server's sources."""
    files = sorted(glob.glob(os.path.join(HERE, "Sources/PretendServer/*.swift")))
    digest = hashlib.sha256()
    for path in files:
        with open(path, "rb") as file:
            digest.update(f"{os.path.basename(path)}\n".encode() + file.read())
    return digest.hexdigest()


def compared(write=False):
    wanted = f"server {pinned()}\npretend server {pretend()}\n"
    with open(COMPARED) as file:
        text = file.read()
    comment = "".join(line for line in text.splitlines(True) if line.startswith("#"))
    if write:
        with open(COMPARED, "w") as file:
            file.write(comment + wanted)
        return 0
    if text == comment + wanted:
        return 0
    what = "the pretend server" if wanted.splitlines()[1] not in text else "the server version ios/Tools/backend-commit names"
    print(f"problem: {what} changed since the two were last compared. Run {AGAIN} and commit proofs/cases/app/compared.txt")
    return 1


if __name__ == "__main__":
    if sys.argv[1:2] == ["--compared"]:
        sys.exit(compared())
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    sys.exit(compare(sys.argv[1], sys.argv[2:]))
