#!/bin/sh
# Writes ios/Config/Google.local.xcconfig from Infisical (PE_GOOGLE_IOS_CLIENT_ID, dev environment of the Play Skillfully project).
# The id is read from Infisical straight into the git-ignored file; it is never printed or put on a command line.
set -eu
cd "$(dirname "$0")/.."
out=Config/Google.local.xcconfig
umask 077
id=$(infisical secrets get PE_GOOGLE_IOS_CLIENT_ID --projectId 4629619f-7f76-42b5-b5e7-b1d139449c3d --env dev --plain --silent)
[ -n "$id" ] || { echo "PE_GOOGLE_IOS_CLIENT_ID is empty in Infisical" >&2; exit 1; }
printf 'PE_GOOGLE_CLIENT_ID = %s\n' "$id" > "$out"
echo "Wrote $out"
