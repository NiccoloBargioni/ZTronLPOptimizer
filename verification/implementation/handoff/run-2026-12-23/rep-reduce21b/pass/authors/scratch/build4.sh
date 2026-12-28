#!/bin/zsh
# build 4: the kit's sources as they are (no switch), with the diagnosis beside its tests for the count of instructions: its tests, the filter of the brief in a hold of its own, the other searches behind
# .reduce, the family's own test on both samples
N=/private/tmp/claude-501/s/523035753280/scratchpad/run
S=$N/rep-reduce21b; PKG=$N/lane/pkg; L=$S/logs; B=$1
R=/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/run-2026-12-23/rep-lost22/prove
strip() { sed 's/\x1b\[[0-9;]*m//g'; }
take() { while ! zsh $N/tools/build_lock.sh take reduce21b; do sleep 5; done; }
give() { zsh $N/tools/build_lock.sh release reduce21b; }
cd $PKG
take
echo "$B start $(date -u +%H:%M:%S) $(uptime)"
swift build --build-tests 2>&1 | strip > $L/$B.log
if grep -q "error:" $L/$B.log; then grep "error:" $L/$B.log | sort -u | head -40; echo "BUILD FAILED $(date -u +%H:%M:%S)"; give; exit 1; fi
echo "$B done $(date -u +%H:%M:%S) $(uptime)"; echo "warnings: $(grep -c 'warning:' $L/$B.log)"
T='ReducedAnswersThatStay|ReducedEndsFinding|SecondReducedRunTests|CoarseEndNote|ReducedEndsParts|OnePointThroughPrimalNodes'
swift test --skip-build --filter "$T" 2>&1 | strip > $L/$B-tests.log
grep "Test run with" $L/$B-tests.log; echo "red: $(zsh $N/tools/names.sh $L/$B-tests.log | tr '\n' ' ')"
grep "recorded an issue" $L/$B-tests.log | cut -c1-300 | sort -u | head -20
zsh $S/authors/scratch/count.sh kit
give
sleep 2
take
echo "filter start $(date -u +%H:%M:%S) $(uptime)"
swift test --skip-build --filter 'ReducedEnds|PlainEnds|ReviewMPR03|ReviewMPR04|PresolveMILP|HandedOnEnds|KnownEnds|OpenEnds|ReviewUNB01' 2>&1 | strip > $L/filter-after.log
zsh $N/tools/names.sh $L/filter-after.log > $L/filter-names-after.txt
echo "filter done $(date -u +%H:%M:%S) $(uptime)"; grep "Test run with" $L/filter-after.log
echo "red before $(wc -l < $L/filter-names-before.txt), after $(wc -l < $L/filter-names-after.txt)"
echo "gone: $(comm -23 $L/filter-names-before.txt $L/filter-names-after.txt | tr '\n' ' ')"; echo "new: $(comm -13 $L/filter-names-before.txt $L/filter-names-after.txt | tr '\n' ' ')"
give
sleep 2
take
echo "searches start $(date -u +%H:%M:%S) $(uptime)"
swift test --skip-build --filter 'AdmittedOptimum|CliqueCut|FinalCheckRepairFinding|PresolveGrowthRepairFindingSearch|ReducedRootAskedAgain|ReducedSearch|ReviewCUT23|ReviewDEF00Group|ReviewDEF04Step9|ReviewMPR02|ReviewPRE23|ReviewTRE01|ReviewTRE02|SearchRepair[345]|SideReadingSearch|UnboundedRelaxationTests|WholeRowsRepair|WholeRowsRule|DoubletonRepair|LargeSidesRepair|PresolveActivity|ReviewPRB02|ReviewDEF01Step7|BeyondTheLimit|PlainJudge' 2>&1 | strip > $L/searches-after.log
zsh $N/tools/names.sh $L/searches-after.log > $L/searches-names-after.txt
echo "searches done $(date -u +%H:%M:%S) $(uptime)"; grep "Test run with" $L/searches-after.log
cat $R/whole-*-names.txt | sort -u > $L/whole-names-before.txt
echo "red after $(wc -l < $L/searches-names-after.txt); not in any whole list of before: $(comm -13 $L/whole-names-before.txt $L/searches-names-after.txt | tr '\n' ' ')"
give
for from in 0 122400; do
  sleep 2
  take
  echo "family $from start $(date -u +%H:%M:%S) $(uptime)"
  MPR03_FROM=$from MPR03_PER=5100 swift test --skip-build --filter 'withTheRuleTheSearchAnswersWhatItAnswersWithoutIt' 2>&1 | strip > $L/fam-after-$from.log
  echo "family $from done $(date -u +%H:%M:%S) $(uptime)"; grep "Test run with" $L/fam-after-$from.log
  give
done
