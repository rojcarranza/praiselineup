#!/bin/sh
# Plays the random orders (random-orders.sh), then asks the real server everything the pretend server was asked, and fails when an answer
# differs (same_answers.py says how the two are compared). The real server is one of its own on this computer, with an empty database:
#
#   sh ios/Tools/with_local_server.sh sh proofs/cases/app/same-answers.sh [<seed|new> <count>]
#
# The full run does it with the newest server. By hand it is owed after every change of the pretend server (Sources/PretendServer) and of the
# server version in ios/Tools/backend-commit: a pass writes compared.txt, and until that is committed ../R28.sh refuses the push.
#
# A difference is one line, "problem: <request>: <how the answers differ>: <the steps up to it> (order <n> of seed <seed>)". The pretend server
# is wrong until its author has read the real one's code.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
server=${TEST_RUNNER_PL_SYNC_SERVER:?names no server: run this in ios/Tools/with_local_server.sh}
records=$(mktemp -d "${TMPDIR:-/tmp}/answers.XXXXXX")
trap 'rm -rf "$records"' EXIT
played=0
PL_ORDER_RECORDS="$records" sh "$here/random-orders.sh" "$@" || played=$?
python3 "$here/same_answers.py" "$server" "$records"/*
exit "$played"
