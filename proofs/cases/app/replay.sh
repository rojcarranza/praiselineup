#!/bin/sh
# Replays orders on the shipped code: replay.sh <program>, with "<order> => <how it must end>" lines on standard input. It fails on the
# first order that ends another way, which is also how the program reports a rule that broke on the way there. It fails too when it is given
# no order: a rule's script picks its lines with grep, whose own failure a pipe hides, and a check of nothing must not pass.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
orders=$(mktemp -d "${TMPDIR:-/tmp}/replay.XXXXXX")
trap 'rm -rf "$orders"' EXIT
cat >"$orders/all"
if [ ! -s "$orders/all" ]; then
  echo "no orders came in, so nothing was checked" >&2
  exit 1
fi
if grep -v ' => ' "$orders/all" >&2; then
  echo "a line above has no ' => ' and an ending" >&2
  exit 1
fi
sed 's/ => .*//' "$orders/all" >"$orders/order"
sed 's/.* => //' "$orders/all" >"$orders/wanted"
sh "$here/run.sh" "$1" <"$orders/order" >"$orders/got"
cmp -s "$orders/wanted" "$orders/got" || {
  paste -d '\n' "$orders/order" "$orders/wanted" "$orders/got" | awk '
    { line[NR % 3] = $0 } NR % 3 == 0 && line[2] != line[0] { print "order \"" line[1] "\" ended as \"" line[0] "\", not \"" line[2] "\""; exit }' >&2
  exit 1
}
echo "$(awk 'END { print NR }' "$orders/got") orders end as they must"
