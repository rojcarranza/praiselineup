#!/bin/sh
# Copy .githooks/pre-push, pre-commit and reference-transaction into the
# no-mistakes gate's own hooks folder. The gate's run worktrees take their
# hooks from there, not from .githooks, so without this a gate agent's git push
# reaches GitHub. Run it once per Mac, from a clone with the no-mistakes
# remote, and again after no-mistakes init or after any of these hooks changes.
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
for hook in pre-push pre-commit reference-transaction; do
  cp "$hooks_dir/$hook" "$gate/hooks/$hook.tmp"
  chmod 755 "$gate/hooks/$hook.tmp"
  mv "$gate/hooks/$hook.tmp" "$gate/hooks/$hook"
  echo "Installed $gate/hooks/$hook"
done
