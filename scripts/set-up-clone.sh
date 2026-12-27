#!/bin/sh
# Set up a clone to push from: turn on the push hook, and keep the connection to GitHub alive while
# the hook works. Run it once in each clone, from anywhere in it; its linked worktrees share the settings:
#   sh scripts/set-up-clone.sh
cd "$(dirname "$0")/.." || exit 1
git config core.hooksPath .githooks || exit 1

# Git opens its connection before the push hook runs and sends nothing until the hook ends. GitHub closed
# such a silent connection between 330 and 420 seconds in, so the branch of a push whose proofs ran longer
# was never sent. A message a minute stays well inside that, and ssh gives up only after three go
# unanswered, so a network that drops out for a minute or two does not end the push either.
command=$(git config core.sshCommand) || command=ssh
case "$command" in
  *ServerAliveInterval*) ;;
  *) git config core.sshCommand "$command -o ServerAliveInterval=60" ;;
esac
