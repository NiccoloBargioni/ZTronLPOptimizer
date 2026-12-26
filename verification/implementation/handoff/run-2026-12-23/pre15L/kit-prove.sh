#!/bin/zsh
# kit-prove.sh (2026-12-25): the proof of the kit of §13.17 item 106 (the default of
# Presolve.Options.nearDuplicateColumns turned to .left) in the second lane, one task:
#   1. the kit in the lane with its one line turned BACK (the mutant: the default as before, every test of the kit
#      in place), built, the kit's tests asked: the tests that hold the turn have to be red, the pins of the reading
#      of before green;
#   2. the kit as it is, built, the kit's tests asked, then every whole-target list against the lists of before the
#      turn (and against the lists of the lane with the one line turned and none of the kit's tests).
# Nothing is written into the checkout. The lane keeps the kit at the end.
R=/Users/admin/Documents/ZTronLPOptimizer
P=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
N=/private/tmp/claude-501/s/149215044765/scratchpad; W=/private/tmp/claude-501/s/509051758066/scratchpad
L=$N/tools/build_lock.sh; NAME=sess-low2; O=$W/pre15L; K=$O/kit; M=$O/prove
BEFORE=$O/before; TURNED=$O
mkdir -p $M
F='DefaultLeavesNearMultiples|NearMultipleRepair|RepairPRE15|NearMultipleMeasureNote|ForcingRowSlackSolveTests|PRE15SwitchTests|ReviewPRE15GroupFindingTests|ReviewPRE15GroupGapTests|NearMultipleExchangeNote|RoundedCostRepairTests|aLinearProgramIsNotAskedForWholeValues|aRunWithoutProbingIsWhatItWasBeforeTheGroup|theDefaultPathsAreThoseOfBeforeTheGroupBitForBit|theFingerprintOfTheLinearProgramsWithTheDoubletonRule|theFingerprintOfProbingsFamiliesWithTheDoubletonRule|aNearMultipleColumnIsFixedOnlyInsideItsRange|eachMergeTestRefusesItsPair|theVerdictsOfTheRuleOnTheFamilies'
cd $P || exit 2
zz=($P/Tests/*/ZZ*(N)); [ ${#zz} -eq 0 ] || { echo "a diagnostic file is in the way: $zz"; exit 3 }
echo "start kit-prove $(date -u +%H:%M:%S) UTC"
( cd $O/base && find . -type f | sort ) | while read f; do cmp -s $O/base/$f $R/$f || echo "THE CHECKOUT MOVED: $f"; done
( cd $K && find . -type f | sed 's#^\./##' | sort ) > $K.files.txt
build() { # $1 = tag
  while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
  local t0=$(date +%s)
  swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $M/build-$1.log
  zsh $L release $NAME > /dev/null 2>&1
  if grep -q "error:" $M/build-$1.log; then grep -E "error:" $M/build-$1.log | sort -u | head -20 | cut -c1-400; echo "BUILD FAILED ($1)"; return 1; fi
  echo "built $1 in $(( $(date +%s) - t0 )) s [$(date -u +%H:%M:%S)]"
}
run() { # $1 = name, then the arguments of swift test; in the lane
  local name=$1; shift
  while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
  local t1=$(date +%s)
  swift test --skip-build "$@" 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $M/$name.log
  zsh $L release $NAME > /dev/null 2>&1
  zsh $N/tools/names.sh $M/$name.log | sort -u > $M/$name-names.txt
  echo "$name: $(grep -E 'Test run with' $M/$name.log | tail -1 | cut -c3-100) | red names $(grep -c . $M/$name-names.txt) [$(( $(date +%s) - t1 )) s, $(date -u +%H:%M:%S)]"
}
kitin() { while read f; do mkdir -p $P/${f:h}; cp $K/$f $P/$f; done < $K.files.txt }
# 1. the mutant
kitin
python3 -I - $P/Sources/ZTronLPCore/Model/Presolve.swift <<'PY' || { echo "THE MUTANT WAS NOT MADE"; exit 6 }
import io, sys
p = sys.argv[1]
s = io.open(p, encoding='utf-8').read()
old = '            nearDuplicateColumns: NearDuplicateColumns = .left,\n'
assert s.count(old) == 1
io.open(p, 'w', encoding='utf-8').write(s.replace(old, '            nearDuplicateColumns: NearDuplicateColumns = .acceptedInsideRange,\n'))
PY
echo "the mutant differs from the kit in: $(while read f; do cmp -s $K/$f $P/$f || echo -n "$f "; done < $K.files.txt)"
build mutant || exit 5
run mutant-filter --filter "$F"
echo "   red under the mutant: $(tr '\n' ' ' < $M/mutant-filter-names.txt)"
grep -h -E "^NEARDEFAULT|^ROUNDEDCOSTS|^MPR-0|ReviewPRE14GroupMeasurementTests: verdicts" $M/mutant-filter.log | cut -c1-700
grep -E "recorded an issue" $M/mutant-filter.log | sed 's/^[^T]*Test //' | cut -c1-330 | sort -u | head -90
# 2. the kit as it is
kitin
bad=$(while read f; do cmp -s $K/$f $P/$f || echo -n "$f "; done < $K.files.txt); [ -z "$bad" ] || { echo "THE LANE DOES NOT HAVE THE KIT'S: $bad"; exit 7 }
d=$( ( diff -rq $R/Sources $P/Sources; diff -rq $R/Tests $P/Tests ) | grep -v DS_Store | sed -E "s#^Files $R/([^ ]+) and .*#\1#; s#^Only in $P/([^:]+): (.*)#\1/\2#; s#^Only in $R/([^:]+): (.*)#ONLY-IN-THE-CHECKOUT \1/\2#" | sort )
if [ "$d" = "$(cat $K.files.txt)" ]; then echo "the lane differs from the checkout in the kit's $(grep -c . $K.files.txt) files and in no other"; else echo "THE LANE AND THE CHECKOUT DIFFER OTHERWISE:"; diff <(echo "$d") $K.files.txt | head; fi
build kit || exit 5
run kit-filter --filter "$F"
echo "   red with the kit: $(tr '\n' ' ' < $M/kit-filter-names.txt)"
grep -h -E "^NEARDEFAULT|^NEARMEASURE|^ROUNDEDCOSTS|^MPR-0|ReviewPRE14GroupMeasurementTests: verdicts" $M/kit-filter.log | cut -c1-800
grep -E "recorded an issue" $M/kit-filter.log | sed 's/^[^T]*Test //' | cut -c1-330 | sort -u | head -40
echo "   red under the mutant and not with the kit: $(comm -23 $M/mutant-filter-names.txt $M/kit-filter-names.txt | tr '\n' ' ')"
echo "   red with the kit and not under the mutant: $(comm -13 $M/mutant-filter-names.txt $M/kit-filter-names.txt | tr '\n' ' ')"
# The four names that are red with the kit on purpose (three of the older readings, one of the engine alone; the
# finding tests of the older readings name their reading since the kit). Any other red name here is the kit's own: stop before the long lists.
printf '%s\n' 'aNearMultipleFixedThroughTheRangeKeepsTheSignOfItsReducedCost(costOfM:)' 'aNearMultipleThatWasMergedKeepsTheSignOfItsReducedCost(costOfM:)' 'aProblemWhosePointNeedsAllOfThreeNearMultiplesIsAnswered(_:)' 'severalNearMultiplesIntoOneColumnStayInsideTheRowToleranceWhereTheyAreTaken(_:)' | sort -u > $M/expected-red.txt
other=$(comm -23 $M/kit-filter-names.txt $M/expected-red.txt | tr '\n' ' ')
missing=$(comm -13 $M/kit-filter-names.txt $M/expected-red.txt | tr '\n' ' ')
echo "   red with the kit beyond the four that are red on purpose: ${other:-none}; of the four, green: ${missing:-none}"
[ -z "$other" ] || { echo "STOPPED BEFORE THE LISTS: the kit has a red test of its own"; exit 8 }
sleep 10
run whole-Simplex --filter 'ZTronLPSimplexTests\.'; sleep 20
run whole-Core --filter 'ZTronLPCoreTests\.'; sleep 20
run whole-InteriorPoint --filter 'ZTronLPInteriorPointTests\.'; sleep 20
k=0
for part in '[A-E]' '[F-N]' '([O-QS-Z]|[a-z_])' 'Review[A-M]' 'Review[N-Z0-9]' 'R(?!eview)'; do
  k=$(( k + 1 ))
  run whole-bb$k --skip ReviewSPX01GroupSearch --skip SimplexOlderFinding --filter "ZTronLPBranchAndBoundTests\\.$part"; sleep 20
done
cat $M/whole-bb[1-6]-names.txt | sort -u > $M/whole-bb-names.txt
run whole-Optimizer --filter 'ZTronLPOptimizerTests\.'; sleep 20
for T in CPSAT Integration; do run whole-$T --filter "ZTronLP${T}Tests\\."; sleep 20; done
run whole-pins --filter 'ReviewSPX01GroupSearch|HandedOnEnds'; sleep 20
for T in Conditioning Liveness Numerics TestSupport; do run whole-$T --filter "ZTronLP${T}Tests\\."; sleep 20; done
# the three corpus tests that a loaded machine turns red, alone
run alone-egout --filter 'keptCutsHoldAtTheKnownOptimum|keptDualRootCutsHoldAtTheKnownOptimum|miplib3OptimaHoldOnTheReducedProblem'
echo "LISTS DONE $(date -u +%H:%M:%S)"
{
echo "The lane with the kit of item 106 (lists of $(date -u +%Y-%m-%d), kit-prove.sh) against the lists of before the turn ($BEFORE) and against the lists of the lane with the one line turned and no test of the kit ($TURNED)."
for name in Simplex Core InteriorPoint bb Optimizer CPSAT Integration pins Conditioning Liveness Numerics TestSupport; do
  a=$BEFORE/whole-$name-names.txt; b=$M/whole-$name-names.txt; t=$TURNED/whole-$name-names.txt
  [ -f $a ] || { echo "$name: no list of before"; continue }
  echo "$name: before ($(grep -c . $a) names) -> with the kit ($(grep -c . $b)); with the line alone $(grep -c . $t)"
  echo "   GONE since before ($(comm -23 $a $b | grep -c .)): $(comm -23 $a $b | tr '\n' ' ')"
  echo "   NEW since before ($(comm -13 $a $b | grep -c .)): $(comm -13 $a $b | tr '\n' ' ')"
  echo "   red with the line alone and green with the kit ($(comm -23 $t $b | grep -c .)): $(comm -23 $t $b | tr '\n' ' ')"
done
} | tee $M/compare.txt
echo "the lane keeps the kit; done kit-prove $(date -u +%H:%M:%S) UTC"
