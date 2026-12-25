#!/bin/sh
# Runs a command with the saved chord page served on 127.0.0.1: with_share_page.sh <command> [arguments]
#
# `ShareFromSafariUITests` opens this page in Safari on the simulator and shares it to PraiseLineup; `EditorUITests` and `FirstSongsUITests` read it with
# the song editor's Read this page. The page is the test fixture
# PraiseLineupTests/Fixtures/chord-page-amazing-grace.html (a hymn in the public domain). The command runs with its address in
# TEST_RUNNER_PL_SHARE_PAGE_URL; the server stops when the command ends, and the command's status is the script's.
#
#   sh ios/Tools/with_share_page.sh xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup \
#     -destination 'platform=iOS Simulator,id=<udid>' -only-testing:PraiseLineupUITests/ShareFromSafariUITests test
set -u
[ "$#" -gt 0 ] || { echo "usage: with_share_page.sh <command> [arguments]" >&2; exit 2; }
here="$(cd "$(dirname "$0")/.." && pwd)"
sh "$here/Tools/build_in_checkout.sh" || exit 1
port=$(python3 -I -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1])')
python3 -I -m http.server "$port" --bind 127.0.0.1 --directory "$here/PraiseLineupTests/Fixtures" > /dev/null 2>&1 &
server=$!
trap 'kill $server 2> /dev/null' EXIT INT TERM
export TEST_RUNNER_PL_SHARE_PAGE_URL="http://127.0.0.1:$port/chord-page-amazing-grace.html"
"$@"
