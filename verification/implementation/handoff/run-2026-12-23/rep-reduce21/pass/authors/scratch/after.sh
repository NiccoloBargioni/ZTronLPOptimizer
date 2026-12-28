#!/bin/zsh
# the proof run: the clean kit is built and run (build 6, the one more that the rules allow for it)
N=/private/tmp/claude-501/s/523035753280/scratchpad/run
S=$N/rep-reduce21; PKG=$N/lane/pkg; L=$S/logs
strip() { sed 's/\x1b\[[0-9;]*m//g'; }
cd $PKG
if [ -e Sources/ZTronLPCore/Model/ZZSwitch.swift -o -e Tests/ZTronLPOptimizerTests/ZZReduceDiagnosis.swift ] || grep -rq ZZSwitch Sources; then echo "PKG is not clean"; exit 1; fi
while ! zsh $N/tools/build_lock.sh take reduce21; do sleep 5; done
echo "proof build start $(date -u +%H:%M:%S) $(uptime)"
swift build --build-tests 2>&1 | strip > $L/build-6.log
if grep -q "error:" $L/build-6.log; then grep "error:" $L/build-6.log | sort -u | head -20; echo "BUILD FAILED $(date -u +%H:%M:%S)"; zsh $N/tools/build_lock.sh release reduce21; exit 1; fi
echo "proof build done $(date -u +%H:%M:%S) $(uptime)"; grep "warning:" $L/build-6.log | sort -u | head
MPR03_SEEDS=94423,78427,5911,5347 swift test --skip-build --filter 'whatHappensOnTheModelsNamed' 2>&1 | strip > $L/named-after.log
echo "named done $(date -u +%H:%M:%S)"
swift test --skip-build --filter 'ReducedEnds|PlainEnds|ReviewMPR03|ReviewMPR04|PresolveMILP|HandedOnEnds|KnownEnds|OpenEnds|OnePointThroughPrimalNodes' 2>&1 | strip > $L/green-after.log
zsh $N/tools/names.sh $L/green-after.log > $L/filter-names-after.txt
echo "filter done $(date -u +%H:%M:%S) $(uptime)"; grep "Test run with" $L/green-after.log
echo "red now and not before:"; comm -13 $L/filter-names-before.txt $L/filter-names-after.txt
echo "red before and not now:"; comm -23 $L/filter-names-before.txt $L/filter-names-after.txt
MPR03_DUMP=1 MPR03_PER=5100 swift test --skip-build --filter 'withTheRuleTheSearchAnswersWhatItAnswersWithoutIt' 2>&1 | strip > $L/fam-after.log
echo "family done $(date -u +%H:%M:%S) $(uptime)"; grep "Test run with" $L/fam-after.log
MPR03_CORPUS=$PKG/.corpora/miplib3 swift test --skip-build --filter 'howOftenTheRuleFiresOnTheCorpus' 2>&1 | strip > $L/corpus-after.log
echo "corpus done $(date -u +%H:%M:%S)"
swift test --skip-build --filter 'BoundTighteningRepair|CrossedBoundsRule|DoubletonRepair|DuplicateRowsMovedEnd|ForcingRowSlack|GivenUpSlackPresolve|LargeSidesRepair|OutwardEnds|PRE15|PresolveM2|PresolveReviewFinding|PresolveTests|Probing|ReduceMILPFinding|ReviewMPR01|ReviewPRE14|ReviewPRE16Group(Gap|Test)|ReviewPRE17Gap|ReviewPRE22|ReviewPRE23|RoundedCost|CostLoss|PresolveGrowth|ReducedRoot|ReducedSearch|WholeRowsRepair|AdmittedOptimum|GivenUpSlackSearch|PlainJudge|BeyondTheLimit' 2>&1 | strip > $L/wider-after.log
zsh $N/tools/names.sh $L/wider-after.log > $L/wider-names-after.txt
echo "wider done $(date -u +%H:%M:%S) $(uptime)"; grep "Test run with" $L/wider-after.log
cat /Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/run-2026-12-23/rep-lost22/prove/whole-*-names.txt | sort -u > $L/whole-names-before.txt
echo "red in the wider filter and in no whole list of before:"; comm -13 $L/whole-names-before.txt <(sort -u $L/wider-names-after.txt)
zsh $N/tools/build_lock.sh release reduce21
