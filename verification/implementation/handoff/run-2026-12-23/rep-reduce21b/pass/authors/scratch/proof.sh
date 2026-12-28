#!/bin/zsh
# the proof: the kit's tests with the fix taken out (S/authors/mutants/fix-out over the kit), built and asked; the count of its instructions;
# then the kit's sources put back and compared
N=/private/tmp/claude-501/s/523035753280/scratchpad/run
S=$N/rep-reduce21b; PKG=$N/lane/pkg; L=$S/logs; K=$S/kits/REP-final; D=$S/authors/mutants/fix-out
strip() { sed 's/\x1b\[[0-9;]*m//g'; }
[ -f $K/files.txt ] || { echo "no kit"; exit 1; }
cd $PKG
while ! zsh $N/tools/build_lock.sh take reduce21b; do sleep 5; done
for f in $(cd $D && find . -type f | sed 's#^\./##'); do cp $D/$f $PKG/$f; echo "fix out: $f"; done
echo "proof start $(date -u +%H:%M:%S) $(uptime)"
swift build --build-tests 2>&1 | strip > $L/proof-build.log
if grep -q "error:" $L/proof-build.log; then grep "error:" $L/proof-build.log | sort -u | head; echo "PROOF BUILD FAILED"; else
echo "proof built $(date -u +%H:%M:%S) $(uptime)"
swift test --skip-build --filter 'ReducedAnswersThatStay|ReducedEndsFinding|SecondReducedRunTests|CoarseEndNote|ReducedEndsParts' 2>&1 | strip > $L/proof-tests.log
grep "Test run with" $L/proof-tests.log; echo "red with the fix out: $(zsh $N/tools/names.sh $L/proof-tests.log | tr '\n' ' ')"
[ -f $PKG/Tests/ZTronLPOptimizerTests/ZZReduce21b.swift ] && zsh $S/authors/scratch/count.sh fix-out
fi
zsh $N/tools/build_lock.sh release reduce21b
while read f; do case $f in Sources/*) cp $K/$f $PKG/$f;; esac; done < $K/files.txt
grep -v '^DELETED ' $K/files.txt > $S/authors/scratch/kit-files.txt
bad=0; while read f; do cmp -s $K/$f $PKG/$f || { echo "DIFFERS: $f"; bad=1; }; done < $S/authors/scratch/kit-files.txt; [ $bad = 0 ] && echo "every file of the kit is in PKG as it is in the kit: $(wc -l < $S/authors/scratch/kit-files.txt | tr -d ' ') files"
echo "proof done $(date -u +%H:%M:%S)"
