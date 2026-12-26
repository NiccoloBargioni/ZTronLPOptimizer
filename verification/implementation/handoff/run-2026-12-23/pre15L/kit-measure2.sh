#!/bin/zsh
# kit-measure.sh (2026-12-25): the kit of §13.17 item 106 in the second lane, a first run to read numbers that
# the kit's tests still hold as placeholders. One task. Nothing is written into the checkout.
R=/Users/admin/Documents/ZTronLPOptimizer
P=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
N=/private/tmp/claude-501/s/149215044765/scratchpad; W=/private/tmp/claude-501/s/509051758066/scratchpad
L=$N/tools/build_lock.sh; NAME=sess-low2; O=$W/pre15L; K=$O/kit; M=$O/measure2
mkdir -p $M
cd $P || exit 2
zz=($P/Tests/*/ZZ*(N)); [ ${#zz} -eq 0 ] || { echo "a diagnostic file is in the way: $zz"; exit 3 }
echo "start kit-measure2 $(date -u +%H:%M:%S) UTC"
# the lane is the checkout but for the one line of the turned default
d=$( ( diff -rq $R/Sources $P/Sources; diff -rq $R/Tests $P/Tests ) | grep -v DS_Store )
echo "the lane against the checkout before this copy of the kit: $(echo "$d" | grep -c .) files differ or are new (the first copy of the kit is in it)"
# the checkout is still what the kit was made from
( cd $O/base && find . -type f | sort ) | while read f; do cmp -s $O/base/$f $R/$f || echo "THE CHECKOUT MOVED: $f"; done
# the kit in
( cd $K && find . -type f | sort ) > $M/files.txt
while read f; do mkdir -p $P/${f:h}; cp $K/$f $P/$f; done < $M/files.txt
echo "kit files copied: $(grep -c . $M/files.txt)"
while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
t0=$(date +%s)
swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $M/build.log
zsh $L release $NAME > /dev/null 2>&1
if grep -q "error:" $M/build.log; then grep -E "error:" $M/build.log | sort -u | head -30 | cut -c1-400; echo "BUILD FAILED"; exit 5; fi
echo "built in $(( $(date +%s) - t0 )) s [$(date -u +%H:%M:%S)]; warnings in the kit's files: $(grep -E 'warning:' $M/build.log | grep -c -E 'DefaultLeavesNearMultiples|PRE15Switch|ReviewPRE15Group|NearMultiple|RepairPRE15|RoundedCostRepair|PresolveMILPTests|PresolveTests|ProbingTests|ReviewMPR01Confirmation|ForcingRowSlackSolve|ReviewPRE14GroupMeasurement|DuplicateColumns|Presolve.swift')"
grep -E 'warning:' $M/build.log | grep -E 'DefaultLeavesNearMultiples|PRE15Switch|ReviewPRE15Group|NearMultiple|RepairPRE15|RoundedCostRepair|PresolveMILPTests|PresolveTests|ProbingTests|ReviewMPR01Confirmation|ForcingRowSlackSolve|ReviewPRE14GroupMeasurement|DuplicateColumns|Presolve.swift' | sort -u | head -10 | cut -c1-300
F='DefaultLeavesNearMultiples|NearMultipleRepair|RepairPRE15|NearMultipleMeasureNote|ForcingRowSlackSolveTests|PRE15SwitchTests|ReviewPRE15GroupFindingTests|ReviewPRE15GroupGapTests|NearMultipleExchangeNote|RoundedCostRepairTests|aLinearProgramIsNotAskedForWholeValues|aRunWithoutProbingIsWhatItWasBeforeTheGroup|theDefaultPathsAreThoseOfBeforeTheGroupBitForBit|theFingerprintOfTheLinearProgramsWithTheDoubletonRule|theFingerprintOfProbingsFamiliesWithTheDoubletonRule|aNearMultipleColumnIsFixedOnlyInsideItsRange|eachMergeTestRefusesItsPair|theVerdictsOfTheRuleOnTheFamilies'
while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
t1=$(date +%s)
swift test --skip-build --filter "$F" 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $M/filter.log
zsh $L release $NAME > /dev/null 2>&1
zsh $N/tools/names.sh $M/filter.log | sort -u > $M/filter-names.txt
echo "filter: $(grep -E 'Test run with' $M/filter.log | tail -1 | cut -c3-100) | red names $(grep -c . $M/filter-names.txt) [$(( $(date +%s) - t1 )) s, $(date -u +%H:%M:%S)]"
echo "   red: $(tr '\n' ' ' < $M/filter-names.txt)"
grep -h -E "^NEARDEFAULT|ReviewPRE14GroupMeasurementTests: verdicts" $M/filter.log | cut -c1-900
grep -E "recorded an issue" $M/filter.log | sed 's/^[^T]*Test //' | cut -c1-1500 | sort -u | head -70
grep -E "^↳ " $M/filter.log | grep -v "^↳ ///\|^↳ //" | sort -u | head -40 | cut -c1-300
echo "done kit-measure2 $(date -u +%H:%M:%S) UTC"
