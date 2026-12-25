#!/bin/sh
# Keeps this checkout's builds inside it, so removing the checkout removes them too: build_in_checkout.sh
#
# By default Xcode keeps one build folder per checkout path in ~/Library/Developer/Xcode/DerivedData, 0.7 to 1.4 GB each, and nothing
# removes it with the checkout: in December 2026 one Mac held 938 of them, 477 GB. After this script, xcodebuild and Xcode itself build
# this checkout's project (project in ios_project.sh) in DerivedData/ at the checkout's root, which git must ignore. A build that names -derivedDataPath still goes there.
#
# The scripts that build run it first. Run it by hand before a bare xcodebuild in a checkout none of them has built in.
#
# Xcode takes a build folder's place only from the person's own settings of a project (xcuserdata, which git ignores), never from the
# shared ones in xcshareddata (tried on Xcode 27.3), so no committed file can say it. A place the person chose in Xcode stays.
# The folder is outside ios/, because the swift-format lint reads every Swift file under ios/, a build's generated ones too.
set -eu

root=$(cd "$(dirname "$0")/../.." && pwd)
. "$(dirname "$0")/ios_project.sh"
# Where DerivedData/ is from the folder that holds the project: one .. for each folder of the project's path.
above=$(dirname "${project:?}" | sed 's#^\.$##; s#[^/][^/]*#..#g')
folder="$root/$project/project.xcworkspace/xcuserdata/$(id -un).xcuserdatad"
settings="$folder/WorkspaceSettings.xcsettings"

# Xcode writes Default here when the person changes any other setting of the project, so Default is no choice of a place.
style=$(plutil -extract DerivedDataLocationStyle raw -o - "$settings" 2> /dev/null) || style=Default
[ "$style" = Default ] || exit 0

mkdir -p "$folder"
# Two runs in one checkout may write at once: each writes a file of its own and moves it into place whole.
new=$(mktemp "$folder/settings.XXXXXX")
trap 'rm -f "$new"' EXIT
if [ -f "$settings" ]; then cp "$settings" "$new"; else plutil -create xml1 "$new"; fi
plutil -replace DerivedDataLocationStyle -string WorkspaceRelativePath "$new"
# Relative to the folder that holds the project.
plutil -replace DerivedDataCustomLocation -string "${above:+$above/}DerivedData" "$new"
chmod 644 "$new"
mv "$new" "$settings"
