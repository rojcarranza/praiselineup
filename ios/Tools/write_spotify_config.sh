#!/bin/sh
# Writes ios/Config/Spotify.local.xcconfig from Infisical (SPOTIFY_CLIENT_ID, dev environment of the app's Infisical project).
# The id is read from Infisical straight into the git-ignored file; it is never printed or put on a command line.
set -eu
cd "$(dirname "$0")/.."
. Tools/infisical_id.sh
write_id_config SPOTIFY_CLIENT_ID PL_SPOTIFY_CLIENT_ID Config/Spotify.local.xcconfig "a Spotify client id of 32 hexadecimal characters" \
	'[0-9a-f]{32}'
