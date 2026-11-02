#!/bin/sh
# Builds Praise Everywhere from the latest main on GitHub and installs and opens it on your iPhone:
# ios/Tools/install_on_iphone.sh [--phone <name or id>] [--this-copy]
#
# The Mac reaches a paired phone over Wi-Fi when both are on the same network, and over the cable when it is plugged in. CoreDevice picks the way and
# the script says which it used. Pair the phone once first (docs/iphone-and-testflight.md). With several paired phones, --phone picks one by its name or
# identifier and saves it in ~/.config/praise-everywhere/iphone for later runs. A paired iPad is left alone: install_on_ipad.sh installs on it.
#
# The code comes from a clean copy of main in ~/Library/Caches/PraiseEverywhere-iPhone/source, so changes Xcode or you made in this copy are left alone
# and not built; --this-copy builds this copy as it is instead. The build goes to the same folder, outside the project, so a later build only redoes what
# changed. Signing is Xcode's automatic signing with the team in the project and the account in Xcode's settings: no secret passes through this script.
# A phone new to the team is added to it, as Xcode's first Run does. Task PRE-81 proved these steps by hand. The steps are in install_common.sh.
set -eu
. "$(dirname "$0")/install_common.sh"

allowed='--phone --this-copy'
read_options "$@"
start PraiseEverywhere-iPhone

say "Looking for your iPhone..."
list_devices phones
choose iPhone "$phone_arg"
phone=$chosen
connect "$phone"
get_code
build "$phone"
install_and_open "$phone"
