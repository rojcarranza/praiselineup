# The steps install_on_iphone.sh, install_on_ipad.sh and install_on_iphone_and_ipad.sh share. They read this file in; it does nothing on its own.
#
# A device is one line, split by |: iPhone or iPad, UDID, CoreDevice identifier, pairing, connection, Developer Mode, name. An empty connection means the
# Mac cannot reach the device now; an empty Developer Mode means the device has not said. use puts a line's fields in the variables of the same names.

usage() {
	sed -n '2,/^set /s/^# \{0,1\}//p' "$0"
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

# The reason devicectl gives last in its log, which is the one closest to the device, or its last line.
mac_said() {
	reason=$(sed -n 's/.*NSLocalizedFailureReason = //p' "$1" | tail -n 1)
	[ -n "$reason" ] || reason=$(sed -n 's/^ERROR: //p' "$1" | tail -n 1)
	[ -n "$reason" ] || reason=$(tail -n 1 "$1")
	printf '%s' "$reason"
}

# Reads the options the script lists in $allowed: --phone and --ipad pick a device by its name or identifier, --this-copy builds this copy.
read_options() {
	phone_arg=
	ipad_arg=
	this_copy=no
	while [ $# -gt 0 ]; do
		case " $allowed -h --help " in
			*" $1 "*) ;;
			*)
				usage >&2
				fail "Unknown option: $1"
				;;
		esac
		case $1 in
			--phone)
				[ $# -ge 2 ] || fail "--phone needs a name or an identifier, for example: --phone \"Roj's iPhone\""
				phone_arg=$2
				shift 2
				;;
			--ipad)
				[ $# -ge 2 ] || fail "--ipad needs a name or an identifier, for example: --ipad \"Roj's iPad\""
				ipad_arg=$2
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
		esac
	done
}

# Sets the words the messages use for an iPhone or an iPad, the option that picks one, and the file that remembers the one picked.
words() {
	kind=$1
	case $kind in
		iPhone)
			thing=phone
			a_thing="a phone"
			things=phones
			os=iOS
			option=--phone
			saved=$HOME/.config/praiselineup/iphone
			;;
		iPad)
			thing=iPad
			a_thing="an iPad"
			things=iPads
			os=iPadOS
			option=--ipad
			saved=$HOME/.config/praiselineup/ipad
			;;
	esac
}

use() {
	IFS='|' read -r kind udid identifier pairing transport developer_mode name << EOF
$1
EOF
	words "$kind"
	case $transport in
		wired) how="over the cable" ;;
		localNetwork) how="over Wi-Fi" ;;
		*) how= ;;
	esac
}

# Gets ready to build in ~/Library/Caches/$1, outside the project, so a later build only redoes what changed.
start() {
	root=$(cd "$(dirname "$0")/../.." && pwd)
	script=ios/Tools/$(basename "$0")
	build_dir=$HOME/Library/Caches/$1
	source=$build_dir/source
	work=$(mktemp -d "${TMPDIR:-/tmp}/$(basename "$0" .sh).XXXXXX")
	trap 'rm -rf "$work"' EXIT

	# The command line tools alone cannot build for a device.
	if [ -z "${DEVELOPER_DIR:-}" ] && ! xcode-select -p 2> /dev/null | grep -q '\.app/Contents/Developer$' && [ -d /Applications/Xcode.app ]; then
		export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
	fi
	xcodebuild -version > /dev/null 2>&1 ||
		fail "Xcode is not ready on this Mac." "Install Xcode from the App Store, open it once and accept what it asks, then run this again."
}

field() {
	plutil -extract "result.devices.$1.$2" raw -o - "$work/devices.json" 2> /dev/null || true
}

# Writes the iPhones this Mac knows to $work/iPhone and its iPads to $work/iPad, one line each. $1 names them in a message.
list_devices() {
	xcrun devicectl list devices --quiet --timeout 30 --filter "properties.hardware.reality = 'physical' AND properties.hardware.platform = 'iOS'" \
		--json-output "$work/devices.json" > /dev/null 2>&1 ||
		fail "This Mac could not list its $1." "Open Xcode once so it can finish setting up, then run this again."
	: > "$work/iPhone"
	: > "$work/iPad"
	count=$(plutil -extract result.devices raw -o - "$work/devices.json")
	i=0
	while [ "$i" -lt "$count" ]; do
		type=$(field "$i" properties.hardware.deviceType)
		developer_mode=$(plutil -extract "result.devices.$i.properties.state.developerModeStatus" json -o - "$work/devices.json" 2> /dev/null || true)
		case $developer_mode in
			'') ;;
			*'"enabled"'*) developer_mode=on ;;
			*) developer_mode=off ;;
		esac
		case $type in
			iPhone | iPad)
				printf '%s|%s|%s|%s|%s|%s|%s\n' "$type" "$(field "$i" properties.hardware.udid)" "$(field "$i" identifier)" \
					"$(field "$i" properties.connection.pairingState)" "$(field "$i" properties.connection.transportType)" "$developer_mode" \
					"$(field "$i" properties.state.name)" >> "$work/$type"
				;;
		esac
		i=$((i + 1))
	done
}

# Names match whatever their case, and a typed ' matches the ’ an iPhone or iPad puts in its name.
normalize() {
	printf '%s' "$1" | sed "s/’/'/g" | tr '[:upper:]' '[:lower:]'
}

# Prints the line of the paired $kind whose UDID, identifier or name is $1.
find_device() {
	wanted=$(normalize "$1")
	while IFS='|' read -r line_kind line_udid line_identifier line_pairing line_transport line_developer_mode line_name; do
		[ "$line_pairing" = paired ] || continue
		if [ "$line_udid" = "$1" ] || [ "$line_identifier" = "$1" ] || [ "$(normalize "$line_name")" = "$wanted" ]; then
			printf '%s|%s|%s|%s|%s|%s|%s\n' "$line_kind" "$line_udid" "$line_identifier" "$line_pairing" "$line_transport" "$line_developer_mode" \
				"$line_name"
			return
		fi
	done < "$work/$kind"
}

paired_names() {
	awk -F '|' '$4 == "paired" { print "  " $7 }' "$work/$kind"
}

pair_steps() {
	say "To pair $a_thing, open Xcode and choose Xcode > Open Developer Tool > Device Hub. Then either:" \
		"  - over Wi-Fi ($os 27 or later): put the $thing on the same Wi-Fi network as this Mac, click + and choose Pair Nearby Device...," \
		"    choose $kind at the top of the sheet, and follow the steps on the Mac and on the $thing;" \
		"  - or with a cable: plug the $thing into this Mac, unlock it, tap Trust, and click Pair in Device Hub." \
		"Turn on Developer Mode on the $thing if Device Hub asks (Settings > Privacy & Security > Developer Mode). After an $os update, pair it again." \
		"The guide in docs/iphone-and-testflight.md has every step."
}

# Picks the paired $1 (iPhone or iPad) to install on and puts its line in $chosen: the one named by $2, else the one picked before, else the only one
# paired, else the only one the Mac can reach. One named by $2 is remembered for later runs.
choose() {
	words "$1"
	chosen=
	if [ -n "$2" ]; then
		chosen=$(find_device "$2")
		[ -n "$chosen" ] || fail "No $thing called \"$2\" is paired with this Mac. The paired $things are:" "$(paired_names)" "" "$(pair_steps)"
	elif [ -s "$saved" ]; then
		chosen=$(find_device "$(cat "$saved")")
		[ -n "$chosen" ] || say "The $thing you chose before is no longer paired with this Mac, so I am looking for another."
	fi
	if [ -z "$chosen" ]; then
		paired=$(awk -F '|' '$4 == "paired"' "$work/$kind")
		reachable=$(printf '%s\n' "$paired" | awk -F '|' '$5 != ""')
		if [ -z "$paired" ]; then
			nearby=$(awk -F '|' '$5 != "" { print $7; exit }' "$work/$kind")
			[ -z "$nearby" ] || fail "$nearby is near this Mac but not paired with it yet." "$(pair_steps)"
			fail "I could not find an $kind paired with this Mac." \
				"If the $thing has been used with this Mac before, unlock it and connect it to the same Wi-Fi network as this Mac, or plug it into the" \
				"Mac with a cable, and run this again." "" "$(pair_steps)"
		elif [ "$(printf '%s\n' "$paired" | grep -c .)" -eq 1 ]; then
			chosen=$paired
		elif [ -n "$reachable" ] && [ "$(printf '%s\n' "$reachable" | grep -c .)" -eq 1 ]; then
			chosen=$reachable
		else
			fail "Several $things are paired with this Mac:" "$(paired_names)" "" \
				"Say which one with $option and its name, for example: $script $option \"$(paired_names | sed -n '1s/^  //p')\"" \
				"I remember the one you choose for later runs."
		fi
	fi
	if [ -n "$2" ]; then
		use "$chosen"
		mkdir -p "$(dirname "$saved")"
		printf '%s\n' "$udid" > "$saved"
		say "I will use $name from now on when you run this without $option."
	fi
}

# Checks that the Mac can reach the device on line $1 and that it runs apps from this Mac, and opens a connection to it.
connect() {
	use "$1"
	[ -n "$how" ] || fail "$name is paired with this Mac, but the Mac cannot reach it right now. Do one of these, then run this again:" \
		"  1. Unlock the $thing and connect it to the same Wi-Fi network as this Mac." \
		"  2. Or plug it into this Mac with a cable and unlock it." "" "$(pair_steps)"
	[ "$developer_mode" != off ] || fail "Developer Mode is off on $name, so it will not run an app from this Mac." \
		"On the $thing, open Settings > Privacy & Security > Developer Mode, turn it on and tap Restart. After the restart, tap Enable and enter" \
		"your passcode. Then run this again."

	say "Connecting to $name $how..."
	if ! open_connection; then
		# On 2 November 2026 the phone stayed "connecting" until the Mac's device service was restarted; macOS starts it again on its own.
		say "The Mac found $name but could not open a connection to it."
		connected=yes
		if [ -t 0 ]; then
			printf '%s' "Press Return to restart the Mac's device service and try again, or Control-C to stop. It stops Xcode's connections to" \
				" phones and iPads for a moment. "
			read -r _ || exit 1
			pkill -U "$(id -u)" -f CoreDeviceService || true
			sleep 5
			open_connection || connected=no
		else
			connected=no
		fi
		[ "$connected" = yes ] || fail "The Mac still cannot connect to $name. Try these in order, running this again after each:" \
			"  1. Unlock the $thing and keep it unlocked." \
			"  2. On Wi-Fi: check the $thing and this Mac are on the same Wi-Fi network. Or plug the $thing straight into the Mac with a cable that" \
			"     carries data, not through a hub, unplugging and plugging it in again if it was already in." \
			"  3. Run this in Terminal and press Return when it offers to restart the Mac's device service." \
			"  4. Restart the $thing, then the Mac." \
			"What the Mac said: $(mac_said "$work/connect-$udid.log")"
	fi
}

open_connection() {
	xcrun devicectl device info details --device "$udid" --quiet --timeout 60 > "$work/connect-$udid.log" 2>&1
}

# Puts the code to build in $source: the latest main from GitHub in a clean copy of its own, so changes Xcode or you made in this copy are left alone,
# or this copy as it is with --this-copy.
get_code() {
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
	write_client_ids
}

# Writes the Google and Spotify client ids from Infisical into the code to build. A clean copy of main has neither git-ignored file, and without them the
# app offers no Sign in with Google and no in-app Spotify player. The ids go straight from Infisical into the files and are never printed.
write_client_ids() {
	for config in google spotify; do
		if ! "$source/ios/Tools/write_${config}_config.sh" > /dev/null 2> "$work/$config.log"; then
			say "I could not read the $config client id from Infisical, so this build leaves out $config features. What it said: $(tail -n 1 "$work/$config.log")" \
				"Sign in to Infisical (infisical login) and run this again."
		fi
	done
}

# Builds the app for any iPhone or iPad and puts its path in $app. A device that is new to your developer team is missing from the app's signing
# profile and refuses the app, so each device line in $@ that is missing is added to the team, as Xcode's first Run on a device does, by a build for that
# device; a second build for any device then takes the new profile.
build() {
	say "Building the version of $(git -C "$source" log -1 --format=%cd --date=format:'%-d %B %Y, %H:%M'): $(git -C "$source" log -1 --format=%s)"
	say "The first build takes a few minutes; later ones are quicker."
	log=$build_dir/build.log
	hint=
	compile generic/platform=iOS
	app=$build_dir/Build/Products/Debug-iphoneos/PraiseLineup.app
	bundle_id=$(plutil -extract CFBundleIdentifier raw -o - "$app/Info.plist")

	added=
	for device in "$@"; do
		use "$device"
		in_profile && continue
		say "$name is new to your developer team, so I am adding it, as Xcode does the first time you run an app on a device."
		hint="Or open ios/PraiseLineup.xcodeproj in Xcode, choose $name in the run destination menu and press Run once. Xcode adds it to your team."
		compile "id=$udid" -allowProvisioningDeviceRegistration
		hint=
		added=${added:+$added and }$name
	done
	[ -n "$added" ] || return 0
	say "Building again, now that your team lists $added..."
	compile generic/platform=iOS
	for device in "$@"; do
		use "$device"
		in_profile || fail "Your developer team still does not list $name, so it will not take the app." \
			"Open ios/PraiseLineup.xcodeproj in Xcode, choose $name in the run destination menu and press Run once. Xcode adds it to your team." \
			"Then run this again."
	done
}

compile() {
	destination=$1
	shift
	if ! xcodebuild -project "$source/ios/PraiseLineup.xcodeproj" -scheme PraiseLineup -configuration Debug -destination "$destination" \
		-derivedDataPath "$build_dir" -allowProvisioningUpdates "$@" build > "$log" 2>&1; then
		grep -E '(error|fatal):' "$log" | sort -u | head -n 8 >&2 || true
		fail "The build failed. The whole log is in $log" \
			"If it is about signing, open Xcode, choose Xcode > Settings > Apple Accounts, check that your developer account is there, and run this again." \
			${hint:+"$hint"}
	fi
}

# Whether the app's signing profile lists the device $udid. The profile is signed data with its list as plain text inside.
in_profile() {
	LC_ALL=C sed -n '/<?xml/,/<\/plist>/{s/.*<?xml/<?xml/;s/<\/plist>.*/<\/plist>/;p;}' "$app/embedded.mobileprovision" \
		> "$work/profile.plist" 2> /dev/null || true
	devices=$(plutil -extract ProvisionedDevices json -o - "$work/profile.plist" 2> /dev/null) || return 0
	case $devices in
		*"\"$udid\""*) return 0 ;;
		*) return 1 ;;
	esac
}

# Installs the app on the device on line $1 and opens it.
install_and_open() {
	use "$1"
	say "Installing on $name $how. Keep the $thing unlocked until the app opens."
	# On 2 November 2026 one install over Wi-Fi stopped with "IXRemoteErrorDomain, code 5", and the same install went through straight after.
	if ! install_app && ! { say "The install on $name stopped part way, so I am trying once more." && install_app; }; then
		fail "The app did not install on $name. Unlock the $thing and run this again." \
			"What the Mac said: $(mac_said "$work/install-$udid.log")"
	fi

	launched=no
	if launch; then
		launched=yes
	elif locked; then
		say "$name is locked. Unlock it and PraiseLineup opens; I wait a minute for that."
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
	[ "$launched" = yes ] || fail "PraiseLineup is on $name now but did not open. Unlock the $thing and tap PraiseLineup on its home screen." \
		"If the $thing says Untrusted Developer, open Settings > General > VPN & Device Management, tap your developer account and trust it." \
		"What the Mac said: $(mac_said "$work/launch-$udid.log")"
	say "PraiseLineup is open on $name."
}

install_app() {
	xcrun devicectl device install app --device "$udid" --timeout 600 "$app" > "$work/install-$udid.log" 2>&1
}

launch() {
	xcrun devicectl device process launch --device "$udid" --terminate-existing --timeout 120 "$bundle_id" > "$work/launch-$udid.log" 2>&1
}

# The app installs on a locked device, but only opens once it is unlocked.
locked() {
	grep -q 'BSErrorCodeDescription = Locked' "$work/launch-$udid.log"
}
