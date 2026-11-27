#!/bin/sh
# Writes ios/Config/Google.local.xcconfig from Infisical (GOOGLE_IOS_CLIENT_ID, dev environment of the app's Infisical project).
# The id is read from Infisical straight into the git-ignored file; it is never printed or put on a command line.
set -eu
cd "$(dirname "$0")/.."
. Tools/infisical_id.sh
write_id_config GOOGLE_IOS_CLIENT_ID PL_GOOGLE_CLIENT_ID Config/Google.local.xcconfig "a Google iOS client id" \
	'[0-9]+-[0-9a-z]+\.apps\.googleusercontent\.com'
