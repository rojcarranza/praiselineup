#!/bin/sh
# Builds Praise Everywhere from the latest main on GitHub once, then installs and opens it on your iPhone and your iPad at the same time:
# ios/Tools/install_on_iphone_and_ipad.sh [--phone <name or id>] [--ipad <name or id>] [--this-copy]
#
# It finds the phone as install_on_iphone.sh does and the iPad as install_on_ipad.sh does, with the same choices: --phone and --ipad pick one by its name
# or identifier and save it for later runs of all three. Both have to be paired and reachable, over Wi-Fi or the cable, before it builds; if one is not,
# it says what to do and builds nothing. The app is one build for both, so they get the same version.
#
# The code comes from a clean copy of main in ~/Library/Caches/PraiseEverywhere-iPhone-and-iPad/source, so changes Xcode or you made in this copy are
# left alone and not built; --this-copy builds this copy as it is instead. The build goes to the same folder, outside the project, so a later build only
# redoes what changed, and runs of the other two scripts at the same time do not get in its way. Signing is Xcode's automatic signing: no secret passes
# through this script. The steps are in install_common.sh.
set -eu
. "$(dirname "$0")/install_common.sh"

allowed='--phone --ipad --this-copy'
read_options "$@"
start PraiseEverywhere-iPhone-and-iPad

say "Looking for your iPhone and iPad..."
list_devices "phones and iPads"
choose iPhone "$phone_arg"
phone=$chosen
choose iPad "$ipad_arg"
ipad=$chosen
connect "$phone"
connect "$ipad"
get_code
build "$phone" "$ipad"

use "$phone"
phone_name=$name
use "$ipad"
ipad_name=$name
say "Installing on $phone_name and $ipad_name at the same time."
install_and_open "$phone" &
phone_job=$!
install_and_open "$ipad" &
ipad_job=$!
not_done=
wait "$phone_job" || not_done=$phone_name
wait "$ipad_job" || not_done=${not_done:+$not_done and }$ipad_name
[ -z "$not_done" ] || fail "Praise Everywhere did not finish on $not_done. What to do is above." \
	"To try one again alone, run ios/Tools/install_on_iphone.sh or ios/Tools/install_on_ipad.sh."
say "Praise Everywhere is open on $phone_name and $ipad_name."
