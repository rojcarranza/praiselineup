#!/bin/sh
# Builds one of this package's programs for the Mac and prints where it is: build.sh <program>. When it cannot, its last line says why, and
# scripts/proofs.sh shows that line alone.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

# macOS starts no sandbox inside another, so in Claude Code's, Swift has to build without its own. The outer one still holds the build.
nested=""
if ! sandbox-exec -p '(version 1)(allow default)' /usr/bin/true 2>/dev/null; then
  nested=--disable-sandbox
  # The usual place is a folder such a sandbox refuses, which stops the first build on a computer.
  export CLANG_MODULE_CACHE_PATH="$here/.build/module-cache"
  # Swift's build, and every file the app saves whole, go through this folder in a sandbox, whatever TMPDIR says.
  temporary=$(cd "$(getconf DARWIN_USER_TEMP_DIR)" && pwd -P)
  probe=$(mktemp -d "$temporary/proofs.XXXXXX" 2>/dev/null) || {
    echo "this session's sandbox refuses writes to $temporary, the temporary folder macOS has Swift and the app use. The shipped code was not checked. Run this check outside the sandbox. Or, in Claude Code's sandbox, the owner can add that folder to sandbox.filesystem.allowWrite in their settings" >&2
    exit 1
  }
  rmdir "$probe"
fi

log=$(mktemp "${TMPDIR:-/tmp}/build.XXXXXX")
trap 'rm -f "$log"' EXIT
# shellcheck disable=SC2086 # one option or none
swift build $nested --package-path "$here" --product "$1" -j 4 >"$log" 2>&1 || {
  grep 'error:' "$log" | sort -u | cut -c1-300 | tail -5
  why=$(grep -m1 'Operation not permitted' "$log" || grep -m1 'error:' "$log" || tail -1 "$log")
  echo "the app's files did not build for the Mac: $why" | cut -c1-500
  exit 1
} >&2
# shellcheck disable=SC2086
folder=$(swift build $nested --package-path "$here" --show-bin-path)
echo "$folder/$1"
