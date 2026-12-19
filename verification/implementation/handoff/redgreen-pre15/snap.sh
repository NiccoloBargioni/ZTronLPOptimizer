#!/bin/bash
# snap.sh <step id>: the kit of a step, made right after the step is green.
# A kit is every file under pkg/Sources and pkg/Tests that differs from the base copy or is
# new, at the same relative path, plus `files.txt` (the list) and `time.txt` (when it was made).
set -euo pipefail
S=/private/tmp/claude-501/s/665872153694/scratchpad/pre15
id="$1"
kit="$S/kits/$id"
if [ -e "$kit" ]; then echo "snap.sh: $kit exists already" >&2; exit 1; fi
mkdir -p "$kit"
cd "$S/pkg"
: > "$kit/files.txt"
find Sources Tests -type f | sort | while read -r f; do
  base="$S/base-${f%%/*}/${f#*/}"
  if [ ! -f "$base" ] || ! cmp -s "$f" "$base"; then
    mkdir -p "$kit/$(dirname "$f")"
    cp "$f" "$kit/$f"
    echo "$f" >> "$kit/files.txt"
  fi
done
date -u +%Y-%m-%dT%H:%M:%SZ > "$kit/time.txt"
echo "kit $id: $(wc -l < "$kit/files.txt" | tr -d ' ') files"; cat "$kit/files.txt"
