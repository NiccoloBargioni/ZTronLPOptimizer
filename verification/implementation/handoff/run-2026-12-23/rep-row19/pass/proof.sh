#!/bin/zsh
# proof.sh: the kit with the one condition of the trigger as S/base has it, built and asked with the filter of the piece;
# then the kit's sources back, compared file by file.
S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-row19; P=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg; K=$S/kits/REP-19
F=Sources/ZTronLPSimplex/Simplex+UnboundedPoint.swift
cmp $P/$F $K/$F || exit 1
[ "$(grep -c '^        guard miss.isFinite else { return answer }$' $P/$F)" = 1 ] || { echo "the condition is not there once"; exit 1; }
sed -i '' 's/^        guard miss.isFinite else { return answer }$/        guard miss > 1, miss.isFinite else { return answer }/' $P/$F
grep -c '^        guard miss > 1, miss.isFinite else { return answer }$' $S/base/$F
diff $K/$F $P/$F
zsh $S/authors/build.sh proof
zsh $S/authors/lists.sh proof mine
cp $K/$F $P/$F
while read f; do cmp $P/$f $K/$f && echo "same $f"; done < $K/files.txt
