# The step write_google_config.sh, write_spotify_config.sh and write_telemetrydeck_config.sh share. They read this file in; it does nothing
# on its own.

# Writes the id Infisical holds in key $1 (dev environment of the app's Infisical project) into the git-ignored xcconfig file $3 as the build
# setting $2, only when Infisical's answer is one line matching the extended regular expression $5, $4 in words. Anything else stops the
# writer and leaves $3 as it was. When its session has expired, `infisical secrets get` signs in again before it answers, and that sign-in
# prints a welcome naming the signed-in account on the same output, ahead of the value; no option keeps it off (Infisical CLI 0.45.15). Kept,
# that welcome would put the account's name into the build and stop Xcode with "expected a '='". The callers show only the last line the
# writer prints on stderr, so each refusal is one line and repeats nothing Infisical printed.
write_id_config() {
	key=$1
	setting=$2
	out=$3
	what=$4
	shape=$5
	id=$(infisical secrets get "$key" --projectId 4629619f-7f76-42b5-b5e7-b1d139449c3d --env dev --plain --silent)
	[ -n "$id" ] || { echo "$key is empty in Infisical" >&2; exit 1; }
	case $id in
		*'
'*)
			echo "Infisical printed more than the $key value, such as its welcome after signing in again, so $out was not written. Run this again." >&2
			exit 1
			;;
	esac
	printf '%s\n' "$id" | grep -Eqx "$shape" ||
		{ echo "$key in Infisical is not $what, so $out was not written. Check its value in Infisical (docs/SECRETS.md)." >&2; exit 1; }
	umask 077
	printf '%s = %s\n' "$setting" "$id" > "$out"
	echo "Wrote $out"
}
