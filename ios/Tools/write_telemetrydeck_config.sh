#!/bin/sh
# Writes ios/Config/TelemetryDeck.local.xcconfig from Infisical (TELEMETRYDECK_APP_ID, dev environment of the app's Infisical project).
# The id is read from Infisical straight into the git-ignored file; it is never printed or put on a command line.
set -eu
cd "$(dirname "$0")/.."
. Tools/infisical_id.sh
write_id_config TELEMETRYDECK_APP_ID PL_TELEMETRYDECK_APP_ID Config/TelemetryDeck.local.xcconfig "a TelemetryDeck app id, which is a UUID" \
	'[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}'
