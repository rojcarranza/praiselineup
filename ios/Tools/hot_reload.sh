#!/bin/sh
# Hot reload on the task's simulator with stoke (https://github.com/rojcarranza/stoke): a saved Swift edit shows in the
# running app in about a second, with no rebuild.
#
#   hot_reload.sh start [-- <app arguments>]   hot build, install and launch on the task's simulator, such as -- -plRoute settings
#   hot_reload.sh wait <file.swift> [--check]  after saving: exit 0 reloaded, 1 compile error, 2 rebuild needed, 3 stale or no answer;
#                                              with --check, a 0 also prints one JSON line per layout fault on the screen
#   hot_reload.sh tree                         print the screen's accessibility elements, one line each
#   hot_reload.sh shot [<picture.png>]         photograph the simulator without the status pill
#   hot_reload.sh relaunch                     launch the same build again, without its loaded edits
#   hot_reload.sh stop                         end the session and shut the task's simulator down
#   hot_reload.sh totals                       add up this working copy's sessions: starts and their seconds, reloads and their
#                                              median from save to reload, waits that exited 1, 2 and 3 (for the Hot session line)
#
# This script only picks the simulator and runs the stoke release .stoke.json pins; the commands are stoke's. It downloads
# that release once into ~/Library/Caches/praiselineup/stoke and runs nothing whose SHA-256 differs from .stoke.json's.
# STOKE_DEVICE or start's --device names another simulator, such as an iPad's id. The session's files are in .stoke/.
set -e

export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
settings="$root/.stoke.json"
command=${1:-}

# stoke's wait keeps 1 for a compile error, so a launcher failure under wait is 3, no answer.
fail() {
  echo "hot_reload.sh: $1" >&2
  [ "$command" = wait ] && exit 3
  exit 1
}

setting() {
  plutil -extract "$1" raw -o - "$settings" 2> /dev/null || fail "no \"$1\" in $settings"
}

pinned() {
  [ -f "$1" ] && [ "sha256:$(shasum -a 256 "$1" | cut -d ' ' -f 1)" = "$checksum" ]
}

version=$(setting stoke)
checksum=$(setting checksum)
cache="$HOME/Library/Caches/praiselineup/stoke"
stoke="$cache/stoke-$version"
if ! pinned "$stoke"; then
  url="https://github.com/rojcarranza/stoke/releases/download/v$version/stoke-$version-macos-arm64"
  mkdir -p "$cache"
  # Parallel tasks share the cache: each downloads beside it and moves a checked file into place whole.
  download=$(mktemp "$cache/download.XXXXXX")
  trap 'rm -f "$download"' EXIT
  echo "downloading stoke $version" >&2
  curl -fsSL -o "$download" "$url" || fail "could not download $url"
  pinned "$download" || fail "refusing stoke $version: the download's SHA-256 is not the $checksum that $settings pins"
  chmod +x "$download"
  mv "$download" "$stoke"
fi

export STOKE_SETTINGS="$settings"
case $command in
  start)
    named=${STOKE_DEVICE:-}
    for word in "$@"; do
      [ "$word" = -- ] && break
      [ "$word" = --device ] && named=1
    done
    if [ -z "$named" ]; then
      STOKE_DEVICE=$(sh "$here/task_simulator.sh" up)
      export STOKE_DEVICE
    fi
    ;;
  stop)
    status=0
    "$stoke" "$@" || status=$?
    sh "$here/task_simulator.sh" down
    exit "$status"
    ;;
esac
exec "$stoke" "$@"
