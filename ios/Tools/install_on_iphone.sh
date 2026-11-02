#!/bin/sh
# Builds Praise Everywhere from the latest main on GitHub and installs and opens it on your iPhone:
# ios/Tools/install_on_iphone.sh [--phone <name or id>] [--this-copy]
#
# The Mac reaches a paired phone over Wi-Fi when both are on the same network, and over the cable when it is plugged in. CoreDevice picks the way and
# the script says which it used. Pair the phone once first (docs/iphone-and-testflight.md). With several paired phones, --phone picks one by its name or
# identifier and saves it in ~/.config/praise-everywhere/iphone for later runs.
#
# The code comes from a clean copy of main in ~/Library/Caches/PraiseEverywhere-iPhone/source, so changes Xcode or you made in this copy are left alone
# and not built; --this-copy builds this copy as it is instead. The build goes to the same folder, outside the project, so a later build only redoes what
# changed. Signing is Xcode's automatic signing with the team in the project and the account in Xcode's settings: no secret passes through this script.
# Task PRE-81 proved these steps by hand.
set -eu

usage() {
	sed -n '2,13s/^# \{0,1\}//p' "$0"
}

say() {
	printf '%s\n' "$@"
}

# Says what went wrong and what to do, one line per argument, and stops.
fail() {
	printf '\n' >&2
	printf '%s\n' "$@" >&2
	exit 1
}

# The reason devicectl gives last in its log, which is the one closest to the phone, or its last line.
mac_said() {
	reason=$(sed -n 's/.*NSLocalizedFailureReason = //p' "$1" | tail -n 1)
	[ -n "$reason" ] || reason=$(sed -n 's/^ERROR: //p' "$1" | tail -n 1)
	[ -n "$reason" ] || reason=$(tail -n 1 "$1")
	printf '%s' "$reason"
}

phone_arg=
this_copy=no
while [ $# -gt 0 ]; do
	case $1 in
		--phone)
			[ $# -ge 2 ] || fail "--phone needs a name or an identifier, for example: --phone \"Roj's iPhone\""
			phone_arg=$2
			shift 2
			;;
		--this-copy)
			this_copy=yes
			shift
			;;
		-h | --help)
			usage
			exit 0
			;;
		*)
			usage >&2
			fail "Unknown option: $1"
			;;
	esac
done

root=$(cd "$(dirname "$0")/../.." && pwd)
saved=$HOME/.config/praise-everywhere/iphone
build_dir=$HOME/Library/Caches/PraiseEverywhere-iPhone
source=$build_dir/source
work=$(mktemp -d "${TMPDIR:-/tmp}/install_on_iphone.XXXXXX")
trap 'rm -rf "$work"' EXIT

# The command line tools alone cannot build for a phone.
if [ -z "${DEVELOPER_DIR:-}" ] && ! xcode-select -p 2> /dev/null | grep -q '\.app/Contents/Developer$' && [ -d /Applications/Xcode.app ]; then
	export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
xcodebuild -version > /dev/null 2>&1 ||
	fail "Xcode is not ready on this Mac." "Install Xcode from the App Store, open it once and accept what it asks, then run this again."

# One line per phone this Mac knows, split by |: UDID, CoreDevice identifier, pairing, connection, Developer Mode, name.
# An empty connection means the Mac cannot reach the phone now; an empty Developer Mode means the phone has not said.
say "Looking for your iPhone..."
xcrun devicectl list devices --quiet --timeout 30 --filter "properties.hardware.reality = 'physical' AND properties.hardware.platform = 'iOS'" \
	--json-output "$work/devices.json" > /dev/null 2>&1 ||
	fail "This Mac could not list its phones." "Open Xcode once so it can finish setting up, then run this again."
field() {
	plutil -extract "result.devices.$1.$2" raw -o - "$work/devices.json" 2> /dev/null || true
}
: > "$work/phones"
count=$(plutil -extract result.devices raw -o - "$work/devices.json")
i=0
while [ "$i" -lt "$count" ]; do
	developer_mode=$(plutil -extract "result.devices.$i.properties.state.developerModeStatus" json -o - "$work/devices.json" 2> /dev/null || true)
	case $developer_mode in
		'') ;;
		*'"enabled"'*) developer_mode=on ;;
		*) developer_mode=off ;;
	esac
	printf '%s|%s|%s|%s|%s|%s\n' "$(field "$i" properties.hardware.udid)" "$(field "$i" identifier)" \
		"$(field "$i" properties.connection.pairingState)" "$(field "$i" properties.connection.transportType)" "$developer_mode" \
		"$(field "$i" properties.state.name)" >> "$work/phones"
	i=$((i + 1))
done

# Names match whatever their case, and a typed ' matches the ’ an iPhone puts in its name.
normalize() {
	printf '%s' "$1" | sed "s/’/'/g" | tr '[:upper:]' '[:lower:]'
}

# Prints the line of the paired phone whose UDID, identifier or name is $1.
find_phone() {
	wanted=$(normalize "$1")
	while IFS='|' read -r udid identifier pairing transport developer_mode name; do
		[ "$pairing" = paired ] || continue
		if [ "$udid" = "$1" ] || [ "$identifier" = "$1" ] || [ "$(normalize "$name")" = "$wanted" ]; then
			printf '%s|%s|%s|%s|%s|%s\n' "$udid" "$identifier" "$pairing" "$transport" "$developer_mode" "$name"
			return
		fi
	done < "$work/phones"
}

paired_names() {
	awk -F '|' '$3 == "paired" { print "  " $6 }' "$work/phones"
}

pair_steps() {
	say "To pair a phone, open Xcode and choose Xcode > Open Developer Tool > Device Hub. Then either:" \
		"  - over Wi-Fi (iOS 27 or later): put the phone on the same Wi-Fi network as this Mac, click + and choose Pair Nearby Device..., and follow" \
		"    the steps on the Mac and on the phone;" \
		"  - or with a cable: plug the phone into this Mac, unlock it, tap Trust, and click Pair in Device Hub." \
		"Turn on Developer Mode on the phone if Device Hub asks (Settings > Privacy & Security > Developer Mode). After an iOS update, pair it again." \
		"The guide in docs/iphone-and-testflight.md has every step."
}

chosen=
if [ -n "$phone_arg" ]; then
	chosen=$(find_phone "$phone_arg")
	[ -n "$chosen" ] || fail "No phone called \"$phone_arg\" is paired with this Mac. The paired phones are:" "$(paired_names)" "" "$(pair_steps)"
elif [ -s "$saved" ]; then
	chosen=$(find_phone "$(cat "$saved")")
	[ -n "$chosen" ] || say "The phone you chose before is no longer paired with this Mac, so I am looking for another."
fi
if [ -z "$chosen" ]; then
	paired=$(awk -F '|' '$3 == "paired"' "$work/phones")
	reachable=$(printf '%s\n' "$paired" | awk -F '|' '$4 != ""')
	if [ -z "$paired" ]; then
		nearby=$(awk -F '|' '$4 != "" { print $6; exit }' "$work/phones")
		[ -z "$nearby" ] || fail "$nearby is near this Mac but not paired with it yet." "$(pair_steps)"
		fail "I could not find an iPhone paired with this Mac." \
			"If the phone has been used with this Mac before, unlock it and connect it to the same Wi-Fi network as this Mac, or plug it into the" \
			"Mac with a cable, and run this again." "" "$(pair_steps)"
	elif [ "$(printf '%s\n' "$paired" | grep -c .)" -eq 1 ]; then
		chosen=$paired
	elif [ -n "$reachable" ] && [ "$(printf '%s\n' "$reachable" | grep -c .)" -eq 1 ]; then
		chosen=$reachable
	else
		fail "Several phones are paired with this Mac:" "$(paired_names)" "" \
			"Say which one with --phone and its name, for example: ios/Tools/install_on_iphone.sh --phone \"$(paired_names | sed -n '1s/^  //p')\"" \
			"I remember the one you choose for later runs."
	fi
fi
IFS='|' read -r udid identifier pairing transport developer_mode name << EOF
$chosen
EOF
if [ -n "$phone_arg" ]; then
	mkdir -p "$(dirname "$saved")"
	printf '%s\n' "$udid" > "$saved"
	say "I will use $name from now on when you run this without --phone."
fi

case $transport in
	wired) how="over the cable" ;;
	localNetwork) how="over Wi-Fi" ;;
	*) how= ;;
esac
[ -n "$how" ] || fail "$name is paired with this Mac, but the Mac cannot reach it right now. Do one of these, then run this again:" \
	"  1. Unlock the phone and connect it to the same Wi-Fi network as this Mac." \
	"  2. Or plug it into this Mac with a cable and unlock it." "" "$(pair_steps)"
[ "$developer_mode" != off ] || fail "Developer Mode is off on $name, so it will not run an app from this Mac." \
	"On the phone, open Settings > Privacy & Security > Developer Mode, turn it on and tap Restart. After the restart, tap Enable and enter" \
	"your passcode. Then run this again."

connect() {
	xcrun devicectl device info details --device "$udid" --quiet --timeout 60 > "$work/connect.log" 2>&1
}
say "Connecting to $name $how..."
if ! connect; then
	# On 2 November 2026 the phone stayed "connecting" until the Mac's device service was restarted; macOS starts it again on its own.
	say "The Mac found $name but could not open a connection to it."
	if [ -t 0 ]; then
		printf '%s' "Press Return to restart the Mac's device service and try again, or Control-C to stop. It stops Xcode's connections to phones for a moment. "
		read -r _ || exit 1
		pkill -U "$(id -u)" -f CoreDeviceService || true
		sleep 5
		connect || connected=no
	else
		connected=no
	fi
	[ "${connected:-yes}" = yes ] || fail "The Mac still cannot connect to $name. Try these in order, running this again after each:" \
		"  1. Unlock the phone and keep it unlocked." \
		"  2. On Wi-Fi: check the phone and this Mac are on the same Wi-Fi network. Or plug the phone straight into the Mac with a cable that carries" \
		"     data, not through a hub, unplugging and plugging it in again if it was already in." \
		"  3. Run this in Terminal and press Return when it offers to restart the Mac's device service." \
		"  4. Restart the phone, then the Mac." \
		"What the Mac said: $(mac_said "$work/connect.log")"
fi

mkdir -p "$build_dir"
if [ "$this_copy" = yes ]; then
	source=$root
	say "Using this copy of the project as it is."
else
	say "Getting the latest code from GitHub..."
	url=$(git -C "$root" remote get-url origin)
	[ -d "$source/.git" ] || GIT_TERMINAL_PROMPT=0 git clone --quiet --no-checkout "$url" "$source" > "$work/git.log" 2>&1 || true
	if [ -d "$source/.git" ] && git -C "$source" remote set-url origin "$url" &&
		GIT_TERMINAL_PROMPT=0 git -C "$source" fetch --quiet origin main > "$work/git.log" 2>&1; then
		git -C "$source" checkout --quiet --force --detach FETCH_HEAD
	elif git -C "$source" rev-parse --verify --quiet HEAD > /dev/null 2>&1; then
		say "I could not reach GitHub, so I am building the latest code I got before. What git said: $(sed -n '1{s/^fatal: //;p;}' "$work/git.log")"
	else
		fail "I could not get the code from GitHub. What git said: $(sed -n '1{s/^fatal: //;p;}' "$work/git.log")" \
			"Check that this Mac is online, or run this again with --this-copy to build the copy this script is in."
	fi
fi
say "Building the version of $(git -C "$source" log -1 --format=%cd --date=format:'%-d %B %Y, %H:%M'): $(git -C "$source" log -1 --format=%s)"
say "The first build takes a few minutes; later ones are quicker."

log=$build_dir/build.log
if ! xcodebuild -project "$source/ios/PraiseEverywhere.xcodeproj" -scheme PraiseEverywhere -configuration Debug -destination generic/platform=iOS \
	-derivedDataPath "$build_dir" -allowProvisioningUpdates build > "$log" 2>&1; then
	grep -E '(error|fatal):' "$log" | sort -u | head -n 8 >&2 || true
	fail "The build failed. The whole log is in $log" \
		"If it is about signing, open Xcode, choose Xcode > Settings > Apple Accounts, check that your developer account is there, and run this again."
fi
app=$build_dir/Build/Products/Debug-iphoneos/PraiseEverywhere.app
bundle_id=$(plutil -extract CFBundleIdentifier raw -o - "$app/Info.plist")

install_app() {
	xcrun devicectl device install app --device "$udid" --timeout 600 "$app" > "$work/install.log" 2>&1
}
say "Installing on $name $how. Keep the phone unlocked until the app opens."
# On 2 November 2026 one install over Wi-Fi stopped with "IXRemoteErrorDomain, code 5", and the same install went through straight after.
if ! install_app && ! { say "The install stopped part way, so I am trying once more." && install_app; }; then
	fail "The app did not install on $name. Unlock the phone and run this again." \
		"If the Mac says the phone is not in the app's profile, the phone is new to your team: open ios/PraiseEverywhere.xcodeproj in Xcode, choose" \
		"the phone in the run destination menu and press Run once. Xcode adds it to your team. Then run this again." \
		"What the Mac said: $(mac_said "$work/install.log")"
fi

launch() {
	xcrun devicectl device process launch --device "$udid" --terminate-existing --timeout 120 "$bundle_id" > "$work/launch.log" 2>&1
}
# The app installs on a locked phone, but only opens once it is unlocked.
locked() {
	grep -q 'BSErrorCodeDescription = Locked' "$work/launch.log"
}
launched=no
if launch; then
	launched=yes
elif locked; then
	say "$name is locked. Unlock it and Praise Everywhere opens; I wait a minute for that."
	tries=0
	while [ "$tries" -lt 20 ] && locked; do
		sleep 3
		if launch; then
			launched=yes
			break
		fi
		tries=$((tries + 1))
	done
fi
[ "$launched" = yes ] || fail "Praise Everywhere is on $name now but did not open. Unlock the phone and tap Praise Everywhere on its home screen." \
	"If the phone says Untrusted Developer, open Settings > General > VPN & Device Management, tap your developer account and trust it." \
	"What the Mac said: $(mac_said "$work/launch.log")"
say "Praise Everywhere is open on $name."
