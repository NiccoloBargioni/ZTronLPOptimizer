#!/bin/zsh
# build 2: the repair with the switches of the mutants, the new tests and the diagnosis. $1: the log's name
N=/private/tmp/claude-501/s/523035753280/scratchpad/run
S=$N/rep-reduce21b; PKG=$N/lane/pkg; L=$S/logs; B=$1
strip() { sed 's/\x1b\[[0-9;]*m//g'; }
cd $PKG
while ! zsh $N/tools/build_lock.sh take reduce21b; do sleep 5; done
echo "$B start $(date -u +%H:%M:%S) $(uptime)"
swift build --build-tests 2>&1 | strip > $L/$B.log
if grep -q "error:" $L/$B.log; then grep "error:" $L/$B.log | sort -u | head -40; echo "BUILD FAILED $(date -u +%H:%M:%S)"; zsh $N/tools/build_lock.sh release reduce21b; exit 1; fi
echo "$B done $(date -u +%H:%M:%S) $(uptime)"; grep "warning:" $L/$B.log | sort -u | head
swift test --skip-build --filter 'ReducedAnswersThatStay|ReducedEndsFinding|OnePointThroughPrimalNodes|SecondReducedRunTests|CoarseEndNote|ReducedEndsParts' 2>&1 | strip > $L/$B-tests.log
grep "Test run with" $L/$B-tests.log; zsh $N/tools/names.sh $L/$B-tests.log; grep "@@T" $L/$B-tests.log
for from in 0 122400; do for m in note-never -; do
  echo "sample $from, $m: start $(date -u +%H:%M:%S) $(uptime)"
  ZZ_MUTANT=$m ZZ_FROM=$from ZZ_PER=5100 swift test --skip-build --filter 'zzTheFamilyBehindReduce' 2>&1 | strip > $L/$B-zz-$from-$m.log
  grep "Test run with 1 test" $L/$B-zz-$from-$m.log
done; done
echo "samples done $(date -u +%H:%M:%S) $(uptime)"
ZZ_SIBLINGS=1 swift test --skip-build --filter 'zzTheSiblings' 2>&1 | strip > $L/$B-siblings.log
grep "@@S" $L/$B-siblings.log | grep reduce
zsh $N/tools/build_lock.sh release reduce21b
