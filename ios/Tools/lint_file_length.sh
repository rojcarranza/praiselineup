#!/bin/sh
# Lint rule: no code file may be longer than 1000 lines: lint_file_length.sh. The gate reads its lint command from main, so it runs this script on any branch while main still names it; `baseline lint .` checks the same limit through .baseline-long-files.
#
# It checks every tracked code file (Swift, shell, Python, JavaScript and TypeScript) and fails, naming each file, when one has more
# than MAX lines. A file listed in EXEMPT is skipped until someone splits it or drops it from the list, so each exemption is a decision
# the captain can read here. Keep EXEMPT short: a new file over the limit is a finding, not a reason to add an exemption.
set -u

MAX=1000

# Files over the limit that the captain has not yet had split: one path per line, relative to the repository root.
EXEMPT="
design-system/delivered/_ds_bundle.js
"

cd "$(dirname "$0")/../.." || exit 1

over=$(git ls-files -- '*.swift' '*.sh' '*.py' '*.js' '*.jsx' '*.ts' '*.tsx' '*.mjs' | while IFS= read -r file; do
  printf '%s\n' "$EXEMPT" | grep -Fxq -- "$file" && continue
  lines=$(awk 'END { print NR }' "$file")
  [ "$lines" -gt "$MAX" ] && printf '%s: %s lines (limit %s)\n' "$file" "$lines" "$MAX"
  true
done)

if [ -n "$over" ]; then
  printf 'Code files over %s lines:\n%s\n' "$MAX" "$over"
  exit 1
fi
printf 'No code file is over %s lines.\n' "$MAX"
