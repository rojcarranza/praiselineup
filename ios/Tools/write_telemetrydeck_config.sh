#!/bin/sh
# Writes ios/Config/TelemetryDeck.local.xcconfig from Infisical (TELEMETRYDECK_APP_ID, dev environment of the app's Infisical project).
# The id is read from Infisical straight into the git-ignored file; it is never printed or put on a command line.
set -eu
cd "$(dirname "$0")/.."
out=Config/TelemetryDeck.local.xcconfig
umask 077
id=$(infisical secrets get TELEMETRYDECK_APP_ID --projectId 4629619f-7f76-42b5-b5e7-b1d139449c3d --env dev --plain --silent)
[ -n "$id" ] || { echo "TELEMETRYDECK_APP_ID is empty in Infisical" >&2; exit 1; }
printf 'PL_TELEMETRYDECK_APP_ID = %s\n' "$id" > "$out"
echo "Wrote $out"
