#!/bin/zsh
# snap.sh <S> <PKG> <step>: the kit of a step: every file under PKG/Sources and PKG/Tests
# that is new or differs from S/base, copied to S/kits/<step>/, with the list and the time.
# (Recovered on 2026-12-28 from the session's transcript of 2026-12-24, after a restart of the
# machine emptied /private/tmp; the lines below are the ones of N/tools/snap.sh then.)
set -u
S=$1; PKG=$2; step=$3
K=$S/kits/$step
[ -e $K ] && { echo "REFUSED: kit $step exists"; exit 3; }
mkdir -p $K
cd $PKG
find Sources Tests -type f \( -name '*.swift' -o -name '*.h' -o -name '*.c' -o -name '*.mps' -o -name '*.lp' \) | sort | while read f; do
  if ! cmp -s "$f" "$S/base/$f"; then mkdir -p "$K/$(dirname $f)"; cp "$f" "$K/$f"; echo "$f"; fi
done > $K/files.txt
(cd $S/base && find Sources Tests -type f ! -name .DS_Store | sort) | while read f; do [ -e "$PKG/$f" ] || echo "DELETED $f"; done >> $K/files.txt
# (Finder's .DS_Store files are no part of a kit: S/base has them from the checkout and the lane never does. Since 2026-12-28,
# after two kits listed them as DELETED and the proof stopped at them.)
date -u +%Y-%m-%dT%H:%M:%SZ > $K/time.txt
echo "kit $step: $(wc -l < $K/files.txt | tr -d ' ') files"; cat $K/files.txt
