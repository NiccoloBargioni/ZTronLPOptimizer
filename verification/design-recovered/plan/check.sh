#!/bin/bash
# Text-only check of the fix plan: format + in-memory dry run of every edit. Builds nothing.
#   check.sh all        every track's sections, in the global order
#   check.sh <TRACK>    one track's sections (CM, IO, SXA, …)
set -uo pipefail
WS="$(cd "$(dirname "$0")" && pwd)"
ORDER="CM IO SXA SXB IPA IPB BBA BBB CPA CPB RTA RTB PI"
[ "${1:-all}" = all ] || ORDER="$1"
FILES=()
for track in $ORDER; do
    for file in "$WS/$track"/??-??.md; do [ -f "$file" ] && FILES+=("$file"); done
done
[ ${#FILES[@]} -gt 0 ] || { echo "no sections for: $ORDER"; exit 1; }
python3 -I "$WS/plancheck.py" --external-needs --issues "${FILES[@]}"
