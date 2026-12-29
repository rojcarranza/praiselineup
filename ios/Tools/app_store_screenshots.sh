#!/bin/sh
# Takes the App Store listing's screenshots from the app's own screens, in English and Dutch, at the sizes App Store Connect asks for.
#
#   app_store_screenshots.sh [folder]     default build/app-store-screenshots (ignored by git)
#
# App Store Connect needs, for an app on iPhone and iPad: iPhone with Dynamic Island (medium display), and either the large display
# with Dynamic Island or the large display with Face ID, and iPad 13-inch. Smaller sizes are scaled from these. For each size this
# boots the task's own stock simulator of that device (task_simulator.sh), sets the status bar to 9:41 with full signal and battery,
# runs PraiseLineupUITests/AppStoreScreenshots once per language, shuts the simulator down, and checks every picture has the size
# App Store Connect takes and no alpha channel. The pictures land in <folder>/<language>/<size>/, named in the listing's order:
#
#   iphone-6.3   iPhone 18 Pro            1206 x 2622   iPhone with Dynamic Island (medium display)
#   iphone-6.9   iPhone 18 Pro Max        1320 x 2868   iPhone with Dynamic Island (large display)
#   ipad-13      iPad Pro 13-inch (M5)    2064 x 2752   iPad 13-inch display
#
# PL_STORE_SIZES=iphone-6.3,ipad-13 and PL_STORE_LANGUAGES=nl narrow a run. Outside a task's working copy (branch fm/task-<id>),
# PL_SIM_TASK=<8 hex digits> names the simulators, PL-<id> <device> stock; delete them when done with task_simulator.sh delete --stock.
# Upload the folders as docs/app-store/screenshots.md says. Never point the folder at the repository: the pictures are not kept there.
set -eu

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
out=${1:-$root/build/app-store-screenshots}
sizes=${PL_STORE_SIZES:-iphone-6.3,iphone-6.9,ipad-13}
languages=${PL_STORE_LANGUAGES:-en,nl}
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
mkdir -p "$out"
out=$(cd "$out" && pwd)
logs="$out/logs"
mkdir -p "$logs"

device_for() {
  case "$1" in
    iphone-6.3) echo "iPhone 18 Pro" ;;
    iphone-6.9) echo "iPhone 18 Pro Max" ;;
    ipad-13) echo "iPad Pro 13-inch (M5)" ;;
    *) echo "unknown size $1; it is iphone-6.3, iphone-6.9 or ipad-13" >&2; exit 2 ;;
  esac
}
pixels_for() {
  case "$1" in
    iphone-6.3) echo "1206 2622" ;;
    iphone-6.9) echo "1320 2868" ;;
    ipad-13) echo "2064 2752" ;;
  esac
}

# task_simulator.sh takes the task id from the branch, or from --task. The pictures are of an iPhone with every iOS service on.
sim() { if [ -n "${PL_SIM_TASK:-}" ]; then sh "$here/task_simulator.sh" "$@" --stock --task "$PL_SIM_TASK"; else sh "$here/task_simulator.sh" "$@" --stock; fi; }

failed=0
for size in $(echo "$sizes" | tr ',' ' '); do
  device=$(device_for "$size")
  udid=$(sim up --device "$device")
  xcrun simctl status_bar "$udid" override --time 9:41 --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 --batteryState discharging --batteryLevel 100
  for language in $(echo "$languages" | tr ',' ' '); do
    folder="$out/$language/$size"
    rm -rf "$folder"
    mkdir -p "$folder"
    echo "$size ($device), $language: $folder"
    if ! TEST_RUNNER_PL_STORE_SHOTS_DIR="$folder" TEST_RUNNER_PL_STORE_LANGUAGE="$language" \
      xcodebuild -project "$root/ios/PraiseLineup.xcodeproj" -scheme PraiseLineup -destination "platform=iOS Simulator,id=$udid" \
      -only-testing:PraiseLineupUITests/AppStoreScreenshots test > "$logs/$language-$size.log" 2>&1; then
      echo "  the run failed; see $logs/$language-$size.log" >&2
      failed=1
    fi
  done
  xcrun simctl status_bar "$udid" clear
  sim down --device "$device"
done

# Every picture must be one App Store Connect takes: the size's exact pixels, portrait, with no alpha channel.
for size in $(echo "$sizes" | tr ',' ' '); do
  set -- $(pixels_for "$size")
  for language in $(echo "$languages" | tr ',' ' '); do
    count=0
    for picture in "$out/$language/$size"/*.png; do
      [ -f "$picture" ] || continue
      count=$((count + 1))
      width=$(sips -g pixelWidth "$picture" | awk '/pixelWidth/ {print $2}')
      height=$(sips -g pixelHeight "$picture" | awk '/pixelHeight/ {print $2}')
      alpha=$(sips -g hasAlpha "$picture" | awk '/hasAlpha/ {print $2}')
      if [ "$width" != "$1" ] || [ "$height" != "$2" ] || [ "$alpha" != "no" ]; then
        echo "  $picture is ${width}x${height}, alpha $alpha; App Store Connect takes $1x$2 with no alpha" >&2
        failed=1
      fi
    done
    if [ "$count" -lt 1 ] || [ "$count" -gt 10 ]; then
      echo "  $out/$language/$size holds $count pictures; App Store Connect takes 1 to 10" >&2
      failed=1
    fi
    echo "$language $size: $count pictures, ${1}x${2}"
  done
done
exit "$failed"
