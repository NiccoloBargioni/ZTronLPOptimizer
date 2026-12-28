#!/bin/zsh
# build 1: the untouched sources of PKG, with test files of this pass that hold today's answers and the diagnosis
N=/private/tmp/claude-501/s/523035753280/scratchpad/run
S=$N/rep-reduce21b; PKG=$N/lane/pkg; L=$S/logs
strip() { sed 's/\x1b\[[0-9;]*m//g'; }
cd $PKG
if ! diff -rq -x .DS_Store $S/base/Sources $PKG/Sources; then echo "SOURCES DIFFER FROM BASE"; exit 1; fi
while ! zsh $N/tools/build_lock.sh take reduce21b; do sleep 5; done
echo "build 1 start $(date -u +%H:%M:%S) $(uptime)"
swift build --build-tests 2>&1 | strip > $L/build-1.log
if grep -q "error:" $L/build-1.log; then grep "error:" $L/build-1.log | sort -u | head -20; echo "BUILD FAILED $(date -u +%H:%M:%S)"; zsh $N/tools/build_lock.sh release reduce21b; exit 1; fi
echo "build 1 done $(date -u +%H:%M:%S) $(uptime)"
MPR03_SEEDS=94423,78427,5911,216511,231139,68983,5347,69688,58531,45679,7509,23577 swift test --skip-build --filter 'whatHappensOnTheModelsNamed' 2>&1 | strip > $L/named-before.log
echo "named done $(date -u +%H:%M:%S)"
swift test --skip-build --filter 'ReducedAnswersThatStay|ReducedEndsFinding|OnePointThroughPrimalNodes' 2>&1 | strip > $L/red-before.log
grep "Test run with" $L/red-before.log; zsh $N/tools/names.sh $L/red-before.log
ZZ_SIBLINGS=1 swift test --skip-build --filter 'zzTheSiblings' 2>&1 | strip > $L/zz-siblings-before.log
echo "siblings done $(date -u +%H:%M:%S)"; grep "@@S" $L/zz-siblings-before.log
echo "== .reduce alone, both samples, dual and primal on every seed"
for from in 0 122400; do
  echo "from $from: start $(date -u +%H:%M:%S) $(uptime)"
  { time (ZZ_FROM=$from ZZ_PER=5100 swift test --skip-build --filter 'zzTheFamilyBehindReduce' 2>&1 | strip > $L/zz-reduce-before-$from.log) ; } 2>&1 | tail -1
  grep "Test run with" $L/zz-reduce-before-$from.log | grep -v " 0 tests"
done
echo "== the family's own test on the second sample $(date -u +%H:%M:%S) $(uptime)"
MPR03_FROM=122400 MPR03_PER=5100 swift test --skip-build --filter 'withTheRuleTheSearchAnswersWhatItAnswersWithoutIt' 2>&1 | strip > $L/fam-fresh-before.log
grep "Test run with" $L/fam-fresh-before.log
echo "family done $(date -u +%H:%M:%S) $(uptime)"
swift test --skip-build --filter 'ReducedEnds|PlainEnds|ReviewMPR03|ReviewMPR04|PresolveMILP|HandedOnEnds|KnownEnds|OpenEnds|ReviewUNB01' 2>&1 | strip > $L/filter-before.log
zsh $N/tools/names.sh $L/filter-before.log > $L/filter-names-before.txt
echo "filter done $(date -u +%H:%M:%S) $(uptime)"; grep "Test run with" $L/filter-before.log
wc -l < $L/filter-names-before.txt
zsh $N/tools/build_lock.sh release reduce21b
