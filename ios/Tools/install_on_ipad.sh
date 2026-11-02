#!/bin/sh
# Builds Praise Everywhere from the latest main on GitHub and installs and opens it on your iPad:
# ios/Tools/install_on_ipad.sh [--ipad <name or id>] [--this-copy]
#
# The Mac reaches a paired iPad over Wi-Fi when both are on the same network, and over the cable when it is plugged in. CoreDevice picks the way and
# the script says which it used. Pair the iPad once first (docs/iphone-and-testflight.md). With several paired iPads, --ipad picks one by its name or
# identifier and saves it in ~/.config/praise-everywhere/ipad for later runs. A paired iPhone is left alone: install_on_iphone.sh installs on it.
#
# The code comes from a clean copy of main in ~/Library/Caches/PraiseEverywhere-iPad/source, so changes Xcode or you made in this copy are left alone
# and not built; --this-copy builds this copy as it is instead. The build goes to the same folder, outside the project, so a later build only redoes what
# changed. Signing is Xcode's automatic signing with the team in the project and the account in Xcode's settings: no secret passes through this script.
# An iPad new to the team is added to it, as Xcode's first Run does. The steps are in install_common.sh.
set -eu
. "$(dirname "$0")/install_common.sh"

allowed='--ipad --this-copy'
read_options "$@"
start PraiseEverywhere-iPad

say "Looking for your iPad..."
list_devices iPads
choose iPad "$ipad_arg"
ipad=$chosen
connect "$ipad"
get_code
build "$ipad"
install_and_open "$ipad"
