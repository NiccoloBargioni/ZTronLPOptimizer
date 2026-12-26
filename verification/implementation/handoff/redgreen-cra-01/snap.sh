#!/bin/zsh
# snap.sh <step>: the kit of a step: every file under pkg/Sources and pkg/Tests that is new
# or differs from base, copied to kits/<step>/, with the list and the time.
set -u
S=/private/tmp/claude-501/s/642156962994/scratchpad/cra01
PKG=/private/tmp/claude-501/s/642156962994/scratchpad/cra01/pkg
step=$1
K=$S/kits/$step
[ -e $K ] && { echo "REFUSED: kit $step exists"; exit 3; }
mkdir -p $K
cd $PKG
find Sources Tests -type f \( -name '*.swift' -o -name '*.h' -o -name '*.c' -o -name '*.mps' -o -name '*.lp' \) | sort | while read f; do
  if ! cmp -s "$f" "$S/base/$f"; then mkdir -p "$K/$(dirname $f)"; cp "$f" "$K/$f"; echo "$f"; fi
done > $K/files.txt
(cd $S/base && find Sources Tests -type f | sort) | while read f; do [ -e "$PKG/$f" ] || echo "DELETED $f"; done >> $K/files.txt
date -u +%Y-%m-%dT%H:%M:%SZ > $K/time.txt
echo "kit $step: $(wc -l < $K/files.txt | tr -d ' ') files"; cat $K/files.txt
