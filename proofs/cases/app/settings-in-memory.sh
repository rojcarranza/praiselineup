#!/bin/sh
# Starts a command whose settings stay in its own memory: settings-in-memory.sh <command> [argument]... build.sh puts a copy beside each
# program, as <program>.sh, which starts that program.
#
# macOS keeps the settings of every program in the person's own ~/Library/Preferences, whatever home folder the program is given: its
# settings agent (cfprefsd) writes them there, and a program that does not reach the agent writes them there itself. A suite that is removed
# still leaves an empty file. Each pretend phone has a suite or two, so the proofs left tens of thousands of files there, and the agent then
# had no file left to open: no app on that Mac could save a setting. Refused both, a program still reads back all it saved.
#
# The person's Contacts stay out of reach too: macOS itself reaches for them some two seconds into a `swift test` run that holds the app's
# code, whatever the test does. The hidden apps of ios/Tools/no_simulator_tests.sh never did, in a run of every unit test.
set -eu
case ${0##*/} in settings-in-memory.sh) ;; *) set -- "${0%.sh}" "$@" ;; esac

in_memory='(version 1)
(allow default)
(deny mach-lookup (global-name "com.apple.cfprefsd.agent") (global-name "com.apple.cfprefsd.daemon"))
(deny file-write* (with no-log) (regex #"/Library/Preferences/"))
(deny mach-lookup (global-name-regex #"^com\.apple\.(contacts|contactsd|AddressBook)\."))
(deny file-read* file-write* (regex #"/Library/Application Support/AddressBook(/|$)"))'

# macOS starts no sandbox inside another, unless the two are the same. So the trial is this very one: a plain one that allows everything
# starts inside another such, where this one is then refused.
if sandbox-exec -p "$in_memory" /usr/bin/true 2>/dev/null; then
  exec sandbox-exec -p "$in_memory" "$@"
fi
# Claude Code's, where that happens, already refuses a command the settings; Contacts are then up to it. One that lets them through is named.
if [ -w "${HOME:-}/Library/Preferences" ]; then
  echo "settings-in-memory.sh: the sandbox this session is in lets programs save settings, and macOS starts no other inside it, so this run may leave files in ~/Library/Preferences. Run it outside that sandbox" >&2
fi
exec "$@"
