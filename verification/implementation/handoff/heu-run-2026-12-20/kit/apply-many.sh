#!/bin/zsh
# apply-many.sh <filter> <marker> <step-id>...   applies the steps in order, stops at the first failure
set -u
HEU=/private/tmp/claude-501/s/225754098142/scratchpad/heu
FILTER="$1"; MARKER="$2"; shift 2
for STEP in "$@"; do
  echo "=== $STEP"
  if [ -n "$MARKER" ]; then
    python3 -I $HEU/kit/apply.py "$STEP" "$FILTER" --marker "$MARKER" || { echo "STOPPED at $STEP"; exit 1; }
  else
    python3 -I $HEU/kit/apply.py "$STEP" "$FILTER" || { echo "STOPPED at $STEP"; exit 1; }
  fi
done
echo "ALL APPLIED: $*"
