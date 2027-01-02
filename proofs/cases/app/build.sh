#!/bin/sh
# Builds one of this package's programs for the Mac and prints what starts it: build.sh <program> [folder]. That is a copy of
# settings-in-memory.sh beside the program, so no script can start one that leaves settings on the person's Mac. When it cannot build, its
# last line says why, and scripts/proofs.sh shows that line alone.
#
# The push check judges each commit in a new checkout at a new path, where Swift would build everything again. So the sources are
# copied into a folder kept on this computer, every program is built there at once, and the one asked for is copied into the folder
# given. Up to three are kept, PL_PROOF_BUILD else ~/.cache/praiselineup/proof-build and the same with -2 and -3, and folder.py gives
# each check that runs one of its own until it ends. A new empty folder there builds from nothing. Whenever no kept folder can be
# used, or its build fails, the checkout itself is built, and that build alone judges the code.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

# macOS starts no sandbox inside another, so in Claude Code's, Swift has to build without its own. The outer one still holds the build.
# The trial names a file of its own, since one that is the same as the outer one does start.
nested=""
if ! sandbox-exec -p '(version 1)(allow default)(deny file-read* (literal "/a-trial-of-build.sh"))' /usr/bin/true 2>/dev/null; then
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

# compile <package folder> <build folder> [swift build options]: builds and prints the folder that holds the programs.
compile() {
  package=$1 scratch=$2
  shift 2
  # shellcheck disable=SC2086 # one option or none
  swift build $nested --package-path "$package" --scratch-path "$scratch" -j 4 "$@" >"$log" 2>&1 || return 1
  # shellcheck disable=SC2086
  swift build $nested --package-path "$package" --scratch-path "$scratch" --show-bin-path
}

# take <folder that holds the programs>: copies the program asked for, with the resources it loads.
take() {
  cp "$1/$product" "$out/" || return 1
  for bundle in "$1"/*.bundle; do
    [ ! -d "$bundle" ] || cp -R "$bundle" "$out/" || return 1
  done
}

# give: prints what starts the program in $out.
give() {
  cp "$here/settings-in-memory.sh" "$out/$product.sh" && chmod +x "$out/$product.sh" && echo "$out/$product.sh"
}

# Run by lockf below, so one script at a time reads and writes the kept folder. The program is copied out before the lock is let go.
if [ "$1" = --kept ]; then
  kept=$2 product=$3 out=$4 owner=$5
  # A script that outlived its check may have waited here while another check got the folder.
  [ "$(cat "$kept/owner")" = "$owner" ] || exit 75
  # A module cache in the checkout would be gone at the next check, while what is kept still names it.
  [ -z "$nested" ] || export CLANG_MODULE_CACHE_PATH="$kept/module-cache"
  # What an earlier build was made with. Another toolchain or SDK starts over.
  tools=$(swift --version 2>&1 && xcrun --sdk macosx --show-sdk-path && xcrun --sdk macosx --show-sdk-build-version) || exit 1
  if [ "$(cat "$kept/tools" 2>/dev/null)" != "$tools" ]; then
    rm -rf "$kept/build" "$kept/built" "$kept/tools"
    printf '%s\n' "$tools" >"$kept/tools"
  fi
  # $kept/built names the folder of programs that were all built from what $kept/src holds now. mirror.py removes it before it
  # changes a file there. While it stands, a script takes its program without asking Swift, which would make it wait in turn.
  python3 "$here/mirror.py" "$here/../../.." "$kept/src" "$kept/built" || exit 1
  app=$kept/src/proofs/cases/app
  if [ -f "$kept/built" ]; then
    bin=$(cat "$kept/built")
  else
    # Swift leaves the program of a target the package dropped or renamed, and a rule would pass on that old code. So the
    # programs and their resources go first, and the build makes again only what the package still has.
    # shellcheck disable=SC2086
    bin=$(swift build $nested --package-path "$app" --scratch-path "$kept/build" --show-bin-path) || exit 1
    if [ -d "$bin" ]; then
      find "$bin" -maxdepth 1 -type f -perm -u+x -delete
      rm -rf "$bin"/*.bundle
    fi
    if bin=$(compile "$app" "$kept/build"); then
      printf '%s\n' "$bin" >"$kept/built"
    else
      # One program that does not build refuses only the rules that use it.
      bin=$(compile "$app" "$kept/build" --product "$product") || exit 1
    fi
  fi
  take "$bin"
  exit
fi

product=$1 out=${2:-}
first=${PL_PROOF_BUILD:-${XDG_CACHE_HOME:-${HOME:-/nonexistent}/.cache}/praiselineup/proof-build}
kept="" owner="" failed=""
# NEW_PROJECT_FRESH asks the proof check to reuse nothing. A sandbox may allow no write outside the checkout, or none in it.
if [ -z "${NEW_PROJECT_FRESH:-}" ] &&
  { [ -n "$out" ] || { mkdir -p "$here/.build" 2>/dev/null && out=$(mktemp -d "$here/.build/taken.XXXXXX" 2>/dev/null); }; } &&
  mkdir -p "$first" 2>/dev/null; then
  first=$(cd "$first" && pwd)
  # "<id> <when it started> <folder>": whom the folder is for, and the folder.
  given=$(python3 "$here/folder.py" "$first" "$here/.build/no-folder" $$) || given=""
  kept=${given#* }
  kept=${kept#* }
  owner=${given%" $kept"}
  [ -n "$kept" ] || echo "proof build: this check has no kept folder, so it builds in its checkout" >&2
fi
if [ -n "$kept" ]; then
  # -k keeps the lock file, so every script locks the same one. The system drops the lock if a check is killed. A script that waited
  # 15 minutes builds its own instead.
  status=0
  lockf -k -t 900 "$kept/lock" sh "$here/build.sh" --kept "$kept" "$product" "$out" "$owner" || status=$?
  if [ "$status" = 0 ]; then
    give
    exit
  fi
  # 75 is lockf giving up the wait, or a folder that is another check's by now, so nothing is wrong with what is kept.
  [ "$status" = 75 ] || failed=yes
  echo "proof build: the kept build in $kept was not used, so this one builds from nothing" >&2
fi

bin=$(compile "$here" "$here/.build" --product "$product") || {
  grep 'error:' "$log" | sort -u | cut -c1-300 | tail -5
  why=$(grep -m1 'Operation not permitted' "$log" || grep -m1 'error:' "$log" || tail -1 "$log")
  echo "the app's files did not build for the Mac: $why" | cut -c1-500
  exit 1
} >&2
# The checkout built what the kept folder could not, so what is kept is at fault. A check that holds the lock now keeps it.
[ -z "$failed" ] || lockf -k -t 0 "$kept/lock" rm -rf "$kept/src" "$kept/build" "$kept/built" "$kept/tools" 2>/dev/null || true
if [ -n "$out" ]; then take "$bin"; else out=$bin; fi
give
