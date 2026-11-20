#!/bin/sh
# Copy .githooks/pre-push, pre-commit and reference-transaction into the
# no-mistakes gate's own hooks folder. The gate's run worktrees take their
# hooks from there, not from .githooks, so without this a gate agent's git push
# reaches GitHub. Also copy .githooks/pre-receive there as
# pre-receive.no-mistakes-user, which the gate's own pre-receive hook runs for
# every push to the gate: it refuses a push that names no issue for its pull
# request to close. The gate's own pre-receive stays as no-mistakes wrote it.
# Run it once per Mac, from a clone with the no-mistakes remote, and again
# after no-mistakes init or after any of these hooks changes.
#   scripts/install-gate-guard.sh            the gate behind the no-mistakes remote
#   scripts/install-gate-guard.sh <gate dir> another gate, for example a scratch one
set -eu
hooks_dir="$(cd "$(dirname "$0")/.." && pwd)/.githooks"
gate=${1:-$(git config --get remote.no-mistakes.url || :)}
if [ -z "$gate" ]; then
  echo "No no-mistakes remote here. Run no-mistakes init in this clone first." >&2
  exit 1
fi
if [ ! -f "$gate/hooks/post-receive" ] || ! grep -q 'no-mistakes post-receive hook' "$gate/hooks/post-receive"; then
  echo "$gate is not a no-mistakes gate (its hooks/post-receive is not the gate's)." >&2
  exit 1
fi
if [ ! -f "$gate/hooks/pre-receive" ] || ! grep -q 'pre-receive\.no-mistakes-user' "$gate/hooks/pre-receive"; then
  echo "$gate/hooks/pre-receive does not run pre-receive.no-mistakes-user, so the issue check would never run. Run no-mistakes init in this clone, then this script again." >&2
  exit 1
fi
install_hook() {
  cp "$hooks_dir/$1" "$gate/hooks/$2.tmp"
  chmod 755 "$gate/hooks/$2.tmp"
  mv "$gate/hooks/$2.tmp" "$gate/hooks/$2"
  echo "Installed $gate/hooks/$2"
}
for hook in pre-push pre-commit reference-transaction; do
  install_hook "$hook" "$hook"
done
install_hook pre-receive pre-receive.no-mistakes-user
