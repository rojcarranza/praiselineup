#!/bin/sh
# Runs unit tests on the Mac with no simulator, through simless (https://github.com/abacusai/simless): the app's iOS build starts as
# a hidden Mac program and its test bundle runs inside it.
#
#   no_simulator_tests.sh test [PraiseLineupTests/<Suite>[/<test>]]...   build what changed and run every unit test, or those named
#   no_simulator_tests.sh results                                      print where the last run's test-results.json is
#   no_simulator_tests.sh clean                                        stop this working copy's hidden apps and delete their builds
#
# test exits 0 only when every test it was to run ran and passed. .simless.json, tests.simulatorOnly, lists the tests that need a
# simulator, each with its reason: a run leaves them out and says how many. A pass here never replaces the simulator run before a
# merge (AGENTS.md, "Build and test"). check_no_simulator.py checks the list.
#
# Only the pinned commit runs. The first run on a Mac builds it into ~/Library/Caches/praiselineup/simless/<commit>.
set -eu

commit=72e39796d07b2fd196c798266095fa21ad091253 # simless 0.8.0
repository=https://github.com/abacusai/simless

export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
root=$(cd "$(dirname "$0")/../.." && pwd)
cache="$HOME/Library/Caches/praiselineup/simless"
tool="$cache/$commit"
simless="$tool/.build/release/simless"

fail() {
  echo "no_simulator_tests.sh: $1" >&2
  exit 1
}

usage() {
  sed -n 's/^#   \(no_simulator_tests.sh.*\)/  \1/p' "$0" >&2
  exit 2
}

command=${1:-}
[ $# -eq 0 ] || shift
case $command in test | results | clean) ;; *) usage ;; esac

# The other mode signs with the person's certificate and reads their keychain; native signs ad hoc and reads none.
export SIMLESS_MODE=native
# Letting requests through would show macOS's own microphone and notification questions on the person's screen.
export SIMLESS_PERMISSIONS=deny
# Its default is one compile cache for all working copies, which its clean leaves behind. This one goes with the working copy's builds.
export SIMLESS_COMPILATION_CACHE=worktree
unset SIMLESS_ROOT SIMLESS_TEAM SIMLESS_COVERAGE_DIR

# Everything simless keeps for all working copies together. Over it, the least recently used one's builds go first.
export SIMLESS_DISK_LIMIT_GB="${PL_SIMLESS_DISK_GB:-12}"

build_tool() {
  [ ! -x "$simless" ] || return 0
  mkdir -p "$cache"
  # Tasks share the cache: each builds beside it and moves a finished build into place whole.
  new=$(mktemp -d "$cache/build.XXXXXX")
  trap 'rm -rf "$new"' EXIT
  echo "building simless at $commit, once on this Mac" >&2
  git init -q "$new"
  git -C "$new" fetch -q --depth 1 "$repository" "$commit" || fail "could not fetch $commit from $repository"
  git -C "$new" -c advice.detachedHead=false checkout -q "$commit"
  swift build -c release --package-path "$new" >&2 || fail "simless did not build"
  [ -x "$simless" ] || mv "$new" "$tool" 2> /dev/null || [ -x "$simless" ] || fail "could not move simless into $tool"
}

# A task's copy goes when the task closes, though simless itself would keep it until some later run finds the copy gone.
clean_when_task_closes() {
  command -v infinitary-stops-axi > /dev/null 2>&1 || return 0
  label="tests with no simulator: hidden apps and builds"
  case $(infinitary-stops-axi 2> /dev/null) in
    *"$label"*) ;;
    *) infinitary-stops-axi add --label "$label" "sh '$root/ios/Tools/no_simulator_tests.sh' clean" > /dev/null 2>&1 || true ;;
  esac
}

# simless names a working copy's folder after a hash of its path, and writes the path into worktree.txt there.
work_folder() {
  for folder in "$HOME/Library/Caches/simless/work"/*/; do
    [ "$(cat "$folder/worktree.txt" 2> /dev/null)" = "$root" ] && printf '%s\n' "${folder%/}" && return 0
  done
  fail "no run of this working copy yet"
}

cd "$root"
case $command in
  results)
    printf '%s/test-results.json\n' "$(work_folder)"
    ;;
  clean)
    # Nothing to stop or delete before the first build of the tool.
    [ -x "$simless" ] || exit 0
    "$simless" clean
    ;;
  test)
    build_tool
    clean_when_task_closes
    [ $# -gt 0 ] || set -- PraiseLineupTests
    # test alone would first build the local packages' tests too, which package_tests.py runs.
    "$simless" current > /dev/null 2>&1 || "$simless" up --no-tests
    python3 "$root/ios/Tools/wake_test_apps.py" "$root" &
    waker=$!
    trap 'kill "$waker" 2> /dev/null || true' EXIT
    status=0
    "$simless" test --no-build "$@" || status=$?
    # A unit test never sees PL_SLOW_TESTS there, so the slow groups always skip.
    slow=$(python3 "$root/ios/Tools/slow_tests.py")
    [ -z "$slow" ] || echo "no_simulator_tests.sh: this branch touches the code of slow tests ($slow), which were skipped; the simulator run takes them (AGENTS.md, \"Build and test\")" >&2
    exit "$status"
    ;;
esac
