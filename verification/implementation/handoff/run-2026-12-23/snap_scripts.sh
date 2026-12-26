#!/bin/zsh
# snap.sh <S> <PKG> <step>: the kit of a step: every file under PKG/Sources, PKG/Tests and PKG/Scripts
# that is new or differs from S/base, copied to S/kits/<step>/, with the list and the time.
set -u
S=$1; PKG=$2; step=$3
K=$S/kits/$step
[ -e $K ] && { echo "REFUSED: kit $step exists"; exit 3; }
mkdir -p $K
cd $PKG
find Sources Tests Scripts -type f -not -path "*/.build/*" \( -name "*.py" -o -name "*.sh" -o -name "*.sol" -o -name "*.expected" -o -name "*.json" -o -name '*.swift' -o -name '*.h' -o -name '*.c' -o -name '*.mps' -o -name '*.lp' \) | sort | while read f; do
  if ! cmp -s "$f" "$S/base/$f"; then mkdir -p "$K/$(dirname $f)"; cp "$f" "$K/$f"; echo "$f"; fi
done > $K/files.txt
(cd $S/base && find Sources Tests Scripts -type f -not -path "*/.build/*" | sort) | while read f; do [ -e "$PKG/$f" ] || echo "DELETED $f"; done >> $K/files.txt
date -u +%Y-%m-%dT%H:%M:%SZ > $K/time.txt
echo "kit $step: $(wc -l < $K/files.txt | tr -d ' ') files"; cat $K/files.txt
