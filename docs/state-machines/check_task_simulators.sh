#!/bin/sh
# Checks TaskSimulators.tla with TLC from the pinned TLA+ tools release, on a Java already installed: the rules must hold,
# and each broken copy and the reachability run must fail, or the spec no longer checks anything.
set -e
here=$(cd "$(dirname "$0")" && pwd)
jar="$HOME/Library/Caches/praiselineup/tla/tla2tools-1.7.4.jar"
sum=936a262061c914694dfd669a543be24573c45d5aa0ff20a8b96b23d01e050e88
if [ ! -f "$jar" ]; then
  mkdir -p "$(dirname "$jar")"
  curl -sSfL -o "$jar.part" https://github.com/tlaplus/tlaplus/releases/download/v1.7.4/tla2tools.jar
  mv "$jar.part" "$jar"
fi
[ "$(shasum -a 256 "$jar" | cut -d ' ' -f 1)" = "$sum" ] || { echo "$jar is not the pinned release" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "${work:?}"' EXIT
cp "$here"/TaskSimulators* "$work"
cd "$work"
failed=0
check() { # $1 configuration, $2 what TLC must say
  out=$(java -Xmx2g -XX:+UseParallelGC -cp "$jar" tlc2.TLC -workers 2 -config "TaskSimulators-$1.cfg" TaskSimulators.tla 2>&1) || true
  if printf '%s\n' "$out" | grep -qF -- "$2"; then
    echo "ok $1: $2"
    printf '%s\n' "$out" | grep -E 'distinct states found' | tail -n 1
  else
    echo "FAILED $1: expected: $2"
    printf '%s\n' "$out" | tail -n 40
    failed=1
  fi
}
check rules "Model checking completed. No error has been found."
check reaches "Invariant NothingHappens is violated."
check broken-in-use "Invariant RunHasItsSimulator is violated."
check broken-cap "Invariant AtMostTwo is violated."
check broken-up "Invariant UpKeepsItsPlace is violated."
exit "$failed"
