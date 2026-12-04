#!/bin/sh
# Hot reload on the task's simulator: a saved Swift edit shows in the running app in about a second, with no rebuild.
#
#   hot_reload.sh start [launch arguments]   build the app in hot reload mode, install it on the task's simulator (task_simulator.sh up)
#                                            and launch it with the hot reload dylib inserted; waits until the first save will reload.
#                                            Launch arguments go to the app, such as -plRoute settings. Run it again to rebuild.
#   hot_reload.sh relaunch [launch arguments]   launch the installed app again, without building
#   hot_reload.sh wait <file.swift>          after saving the file, wait for its reload: exit 0 reloaded, 1 compile errors at
#                                            file:line, 2 rebuild needed, 3 timeout with a hint (hot_reload_wait.py)
#   hot_reload.sh shot <picture.png>         take the status pill off the screen, then photograph the simulator
#   hot_reload.sh stop                       quit the app and shut the task's simulator down (task_simulator.sh down)
#
# The session folder is $PL_HOT_DIR, by default <TMPDIR>/pl-hot-reload-<working copy folder name>: the app's build, the build log
# InjectionLite reads compile commands from, events.jsonl, the app's output.txt and errors.txt, and the warm-up folder. Point it at the
# task's temporary folder. The project file stays as it is: the hot reload settings are passed on xcodebuild's command line.
#
# The dylib (ios/Tools/HotReload: InjectionLite, pinned, and a small shim) is built from source into the Mac's per-user cache folder,
# keyed by the Xcode version and the package's files, and inserted with SIMCTL_CHILD_DYLD_INSERT_LIBRARIES. No target links it,
# and normal Debug and Release builds are untouched. See AGENTS.md, "Hot reload", and .claude/skills/ios-tests/SKILL.md.
set -e

export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
dir="${PL_HOT_DIR:-${TMPDIR:-/tmp}/pl-hot-reload-$(basename "$root")}"
dir="${dir%/}"
bundle=com.rojcarranza.praiselineup

usage() {
  echo "usage: hot_reload.sh start|relaunch [launch arguments] | wait <file.swift> | shot <picture.png> | stop" >&2
  exit 2
}

# Prints the path of the dylib, building it first when the cache has none for this Xcode and these package files. The package is
# copied out of the working copy to build, so xcodebuild's .swiftpm folder never lands in the project.
dylib() {
  package="$here/HotReload"
  key=$( (xcodebuild -version; cd "$package" && find Package.swift Package.resolved Sources -type f | LC_ALL=C sort | xargs shasum) \
    | shasum | cut -c1-16)
  cache="$(getconf DARWIN_USER_CACHE_DIR)praiselineup-hot-reload/$key"
  product="$cache/build/Build/Products/Debug-iphonesimulator/PackageFrameworks/PLHotReload.framework/PLHotReload"
  if [ ! -f "$product" ]; then
    rm -rf "$cache"
    mkdir -p "$cache/package"
    (cd "$package" && cp -R Package.swift Package.resolved Sources "$cache/package/")
    echo "building the hot reload dylib into $cache" >&2
    if ! (cd "$cache/package" && xcodebuild -scheme PLHotReload -configuration Debug -destination 'generic/platform=iOS Simulator' \
      -derivedDataPath "$cache/build" -disableAutomaticPackageResolution ARCHS=arm64 build > "$cache/build.txt" 2>&1); then
      grep -E 'error:' "$cache/build.txt" >&2 || tail -n 20 "$cache/build.txt" >&2
      echo "the hot reload dylib did not build; the whole output is in $cache/build.txt" >&2
      exit 1
    fi
  fi
  echo "$product"
}

udid() {
  [ -f "$dir/udid" ] || { echo "no hot reload session in $dir: run hot_reload.sh start" >&2; exit 1; }
  cat "$dir/udid"
}

# The hot reload mode: -interposable lets the dylib rebind the app's functions; EMIT_FRONTEND_COMMAND_LINES puts each file's
# compile command in the build log, where InjectionLite finds it; Xcode's compilation cache leaves llvmcas:// references there that
# InjectionLite cannot use; PL_HOT_RELOAD compiles the app's redraw hook (HotReloadRedraw.swift) in.
build() {
  rm -rf "$dir/results/build.xcresult"
  mkdir -p "$dir/results"
  echo "building the app in hot reload mode into $dir/build" >&2
  # $(inherited) is xcodebuild's, not the shell's.
  # shellcheck disable=SC2016
  if ! xcodebuild -project "$root/ios/PraiseLineup.xcodeproj" -scheme PraiseLineup -configuration Debug \
    -destination "platform=iOS Simulator,id=$1" -derivedDataPath "$dir/build" -resultBundlePath "$dir/results/build.xcresult" \
    OTHER_LDFLAGS='$(inherited) -Xlinker -interposable' EMIT_FRONTEND_COMMAND_LINES=YES COMPILATION_CACHE_ENABLE_CACHING=NO \
    SWIFT_ACTIVE_COMPILATION_CONDITIONS='$(inherited) PL_HOT_RELOAD' build > "$dir/build.txt" 2>&1; then
    grep -E 'error:' "$dir/build.txt" >&2 || tail -n 20 "$dir/build.txt" >&2
    echo "the app did not build; the whole output is in $dir/build.txt" >&2
    exit 1
  fi
  xcrun simctl install "$1" "$dir/build/Build/Products/Debug-iphonesimulator/PraiseLineup.app"
}

# Launches the app with the dylib inserted and waits for its ready event. INJECTION_DIRECTORIES limits watching to this working copy
# and the warm-up folder, and the build log path keeps InjectionLite from adding the whole Library folder, which holds every other
# working copy on this Mac.
launch() {
  udid=$1
  shift
  buildlog=$(find "$dir/build/Logs/Build" -name '*.xcactivitylog' -exec ls -t {} + 2> /dev/null | head -n 1)
  [ -n "$buildlog" ] || { echo "no build log in $dir/build: run hot_reload.sh start" >&2; exit 1; }
  mkdir -p "$dir/watch"
  rm -f "$dir/events.jsonl"
  since=$(date +%s)
  SIMCTL_CHILD_DYLD_INSERT_LIBRARIES="$(cat "$dir/dylib")" SIMCTL_CHILD_PL_HOT_LOG="$dir/events.jsonl" \
    SIMCTL_CHILD_PL_HOT_WARMUP="$dir/watch/warmup.txt" SIMCTL_CHILD_INJECTION_DIRECTORIES="$root,$dir/watch" \
    xcrun simctl launch --terminate-running-process --stdout="$dir/output.txt" --stderr="$dir/errors.txt" "$udid" "$bundle" \
    -HotReloadingBuildLogsDir "$buildlog" "$@" | sed 's/.*: //' > "$dir/pid"
  python3 "$here/hot_reload_wait.py" event ready --dir "$dir" --since "$since" --timeout 60
  echo "ready: save a Swift file in $root, then run hot_reload.sh wait <file>; session folder $dir"
}

[ $# -ge 1 ] || usage
cmd=$1
shift
case $cmd in
  start)
    mkdir -p "$dir"
    dylib > "$dir/dylib.new"
    mv "$dir/dylib.new" "$dir/dylib"
    udid=$(sh "$here/task_simulator.sh" up)
    echo "$udid" > "$dir/udid"
    build "$udid"
    launch "$udid" "$@"
    ;;
  relaunch)
    launch "$(udid)" "$@"
    ;;
  wait)
    [ $# -eq 1 ] || usage
    status=0
    python3 "$here/hot_reload_wait.py" reload "$1" --dir "$dir" || status=$?
    [ $status -eq 0 ] || exit $status
    # A view the app cannot draw ends it while drawing, which can finish a frame after the reloaded line; launchctl keeps listing a
    # crashed app for a moment without a process id, so the launched process id must still be there.
    sleep 0.3
    if ! xcrun simctl spawn "$(udid)" launchctl list | grep "^$(cat "$dir/pid")[[:space:]].*UIKitApplication:$bundle" > /dev/null; then
      echo "the app quit while drawing the reload: run hot_reload.sh start to rebuild and relaunch"
      exit 2
    fi
    ;;
  shot)
    [ $# -eq 1 ] || usage
    udid=$(udid)
    since=$(date +%s)
    xcrun simctl spawn "$udid" notifyutil -p com.rojcarranza.praiselineup.hot-reload.hide-pill
    python3 "$here/hot_reload_wait.py" event pill-hidden --dir "$dir" --since "$since" --timeout 5
    xcrun simctl io "$udid" screenshot "$1" > /dev/null 2>&1
    echo "$1"
    ;;
  stop)
    udid=$(udid)
    xcrun simctl terminate "$udid" "$bundle" 2> /dev/null || true
    sh "$here/task_simulator.sh" down
    ;;
  *) usage ;;
esac
