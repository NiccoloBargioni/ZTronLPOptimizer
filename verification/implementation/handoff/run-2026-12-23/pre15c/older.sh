#!/bin/zsh
# older.sh (2026-12-25): are the red names that come with the kit REP-C older than the kit, and is the one search
# test that was newly red in the whole run a test of the clock? One task, in the second lane:
#   1. with the kit: `theSearchForAPointFindsThePointOfParityModels` alone, five times; the two clock tests once;
#   2. the kit's four sources back to the checkout's (base), the kit's test files that need the kit's code moved
#      aside, built, the four names asked (expected: all four red, so none of them is the kit's own);
#   3. the kit back, built, compared with the kit file for file, the filter of the finding again;
#   4. only if 2 and 3 are as expected: apply-c.sh (the kit into the checkout).
R=/Users/admin/Documents/ZTronLPOptimizer
P=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
N=/private/tmp/claude-501/s/149215044765/scratchpad; W=/private/tmp/claude-501/s/509051758066/scratchpad
L=$N/tools/build_lock.sh; NAME=sess-low2; O=$W/pre15c; K=$O/kit; A=$O/aside
eval "$(grep '^F=' $O/lane-c.sh)"
SRC=(Sources/ZTronLPCore/Model/PresolveRules+FreeColumnSingletons.swift Sources/ZTronLPCore/Model/PresolveRules+DominatedColumns.swift Sources/ZTronLPCore/Model/PresolveWorkspace.swift Sources/ZTronLPCore/Model/Presolve.swift)
NEWTESTS=(Tests/ZTronLPCoreTests/RoundedCostRepairTests.swift Tests/ZTronLPCoreTests/RepairPRE15FindingTests.swift Tests/ZTronLPCoreTests/RepairPRE15UnitTests.swift Tests/ZTronLPSimplexTests/NearMultipleRepairSimplexTests.swift Tests/ZTronLPInteriorPointTests/NearMultipleRepairInteriorPointTests.swift Tests/ZTronLPCoreTests/NearMultipleExchangeNoteTests.swift)
HOLD=(Tests/ZTronLPCoreTests/RepairPRE15FindingTests.swift Tests/ZTronLPSimplexTests/NearMultipleRepairSimplexTests.swift Tests/ZTronLPInteriorPointTests/NearMultipleRepairInteriorPointTests.swift)
cd $P || exit 2
for f in $(cat $K/files.txt); do cmp -s $P/$f $K/$f || { echo "STOPPED: the lane does not have the kit's $f"; exit 4 }; done
build() { # $1 = tag
  while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
  local t0=$(date +%s)
  swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $O/build-$1.log
  zsh $L release $NAME > /dev/null 2>&1
  if grep -q "error:" $O/build-$1.log; then echo "build $1: errors [$(date -u +%H:%M:%S)]"; return 1; fi
  echo "built $1 in $(( $(date +%s) - t0 )) s [$(date -u +%H:%M:%S)]"
}
run() { # $1 = name, then the arguments of swift test; in the lane
  local name=$1; shift
  while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
  local t1=$(date +%s)
  swift test --skip-build "$@" 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $O/$name.log
  zsh $L release $NAME > /dev/null 2>&1
  zsh $N/tools/names.sh $O/$name.log | sort -u > $O/$name-names.txt
  echo "$name: $(grep -E 'Test run with' $O/$name.log | tail -1 | cut -c3-100) | red names $(grep -c . $O/$name-names.txt): $(tr '\n' ' ' < $O/$name-names.txt | cut -c1-400) [$(( $(date +%s) - t1 )) s, $(date -u +%H:%M:%S)]"
}
# 1. with the kit, alone
for i in 1 2 3 4 5; do run parity-alone-$i --filter 'theSearchForAPointFindsThePointOfParityModels'; sleep 3; done
run clock-alone --filter 'theCertificateSolveKeepsTheTimeLimitOfTheFirst|aDeadlineEndsTheRun'
# 2. without the kit's sources
restore() {
  for f in $SRC; do cp $K/$f $P/$f; done
  for f in $NEWTESTS; do [ -e $A/$f ] && mv $A/$f $P/$f; done
  return 0
}
trap restore EXIT INT TERM
aside() { mkdir -p $A/$(dirname $1); mv $P/$1 $A/$1; echo "   moved aside for the build without the kit's sources: $1" }
for f in $SRC; do cp $O/base/$f $P/$f; done
aside Tests/ZTronLPCoreTests/RepairPRE15UnitTests.swift
ok=0
for try in 1 2 3; do
  if build older-$try; then ok=1; break; fi
  moved=0
  for f in $NEWTESTS; do
    if [ -e $P/$f ] && grep -q "$(basename $f):[0-9]*:[0-9]*: error:" $O/build-older-$try.log; then
      if (( ${HOLD[(Ie)$f]} )); then echo "STOPPED: $f does not build against the sources of before"; grep "$(basename $f):.*error:" $O/build-older-$try.log | sort -u | head -5 | cut -c1-300; restore; exit 6; fi
      aside $f; moved=1
    fi
  done
  [ $moved = 1 ] || { echo "STOPPED: the build without the kit's sources fails elsewhere:"; grep -E "error:" $O/build-older-$try.log | sort -u | head -8 | cut -c1-300; restore; exit 6 }
done
[ $ok = 1 ] || { echo "STOPPED: no build without the kit's sources"; restore; exit 6 }
run older --filter 'aNearMultipleThatWasMergedKeepsTheSignOfItsReducedCost|aProblemWhosePointNeedsAllOfThreeNearMultiplesIsAnswered|noReducedCostOfTheAnswerNamesABoundThatItsColumnIsNotOn'
grep -E "recorded an issue" $O/older.log | sed 's/^[^T]*Test //' | cut -c1-330 | sort -u | head -16
printf '%s\n' 'aNearMultipleThatWasMergedKeepsTheSignOfItsReducedCost(costOfM:)' 'aProblemWhosePointNeedsAllOfThreeNearMultiplesIsAnswered(_:)' 'noReducedCostOfTheAnswerNamesABoundThatItsColumnIsNotOn(_:_:)' 'noReducedCostOfTheAnswerNamesABoundThatItsColumnIsNotOn(costOfM:)' | sort -u > $O/older-wanted.txt
older=0; cmp -s $O/older-wanted.txt $O/older-names.txt && older=1
[ $older = 1 ] && echo "   the four names are red without the kit's sources: none of them is the kit's own" || { echo "   NOT the four names:"; diff $O/older-wanted.txt $O/older-names.txt }
# 3. the kit back
restore
trap - EXIT INT TERM
for f in $(cat $K/files.txt); do cmp -s $P/$f $K/$f || { echo "NOT RESTORED: $f"; exit 7 }; done
left=($A/**/*.swift(N)); [ ${#left} -eq 0 ] || { echo "NOT RESTORED, still aside: $left"; exit 7 }
build again || { grep -E "error:" $O/build-again.log | sort -u | head -8 | cut -c1-300; exit 5 }
run c-again --filter "$F"
again=0; cmp -s $O/c-after-names.txt $O/c-again-names.txt && again=1
[ $again = 1 ] && echo "   the filter of the finding: the same red names as after the kit" || { echo "   NOT the names of after the kit:"; diff $O/c-after-names.txt $O/c-again-names.txt | head -8 }
# 4. the checkout, only if everything is as expected
if [ $older = 1 ] && [ $again = 1 ]; then
  echo "== apply-c.sh [$(date -u +%H:%M:%S) UTC]"
  zsh $O/apply-c.sh
else
  echo "NOT APPLIED: read the lines above"
fi
echo "done-older $(date -u +%H:%M:%S) UTC"
