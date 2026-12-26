#!/bin/zsh
# apply-pre15L.sh (2026-12-25): the session's kit of §13.17 item 106 (the default of
# Presolve.Options.nearDuplicateColumns turned to .left, with its tests) from the second lane into the checkout, then
# the checkout built, the release runner rebuilt, the kit's tests asked there, and the lint. It stops before it writes
# anything if a file of the checkout is not what the kit was built on. Nothing is committed.
R=/Users/admin/Documents/ZTronLPOptimizer
P=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
N=/private/tmp/claude-501/s/149215044765/scratchpad; W=/private/tmp/claude-501/s/509051758066/scratchpad
L=$N/tools/build_lock.sh; NAME=session; O=$W/pre15L; K=$O/kit
H=$R/verification/implementation/handoff/run-2026-12-23; D=$H/pre15L; mkdir -p $D/kit $D/apply
F='DefaultLeavesNearMultiples|NearMultipleRepair|RepairPRE15|NearMultipleMeasureNote|ForcingRowSlackSolveTests|PRE15SwitchTests|ReviewPRE15GroupFindingTests|ReviewPRE15GroupGapTests|NearMultipleExchangeNote|RoundedCostRepairTests|aLinearProgramIsNotAskedForWholeValues|aRunWithoutProbingIsWhatItWasBeforeTheGroup|theDefaultPathsAreThoseOfBeforeTheGroupBitForBit|theFingerprintOfTheLinearProgramsWithTheDoubletonRule|theFingerprintOfProbingsFamiliesWithTheDoubletonRule|aNearMultipleColumnIsFixedOnlyInsideItsRange|eachMergeTestRefusesItsPair|theVerdictsOfTheRuleOnTheFamilies'
cd $R || exit 2
echo "apply-pre15L starts $(date -u +%H:%M:%S) UTC"
zz=($P/Tests/*/ZZ*(N) $R/Tests/*/ZZ*(N)); [ ${#zz} -eq 0 ] || { echo "a diagnostic file is in the way: $zz"; exit 3 }
( cd $K && find . -type f | sed 's#^\./##' | sort ) > $K.files.txt
( diff -rq $R/Sources $P/Sources; diff -rq $R/Tests $P/Tests ) | grep -v DS_Store \
  | sed -E "s#^Files $R/([^ ]+) and .*#\1#; s#^Only in $P/([^:]+): (.*)#\1/\2#; s#^Only in $R/([^:]+): (.*)#ONLY-IN-THE-CHECKOUT \1/\2#" | sort > $O/differ-now.txt
cmp -s $O/differ-now.txt $K.files.txt || { echo "STOPPED: the lane and the checkout differ in other files than the kit's; nothing written"; diff $K.files.txt $O/differ-now.txt | head -20; exit 4 }
bad=0
for f in $(cat $K.files.txt); do
  cmp -s $P/$f $K/$f || { echo "THE LANE DOES NOT HAVE THE KIT'S: $f"; bad=1 }
  if [ -e $O/base/$f ]; then cmp -s $R/$f $O/base/$f || { echo "NOT THE BASE: $f"; bad=1 }
  else [ ! -e $R/$f ] || { echo "ALREADY IN THE CHECKOUT: $f"; bad=1 }; fi
done
[ $bad = 0 ] || { echo "STOPPED: nothing written"; exit 4 }
for f in $(cat $K.files.txt); do
  mkdir -p $D/kit/$(dirname $f) $R/$(dirname $f)
  cp $K/$f $D/kit/$f; cp $K/$f $R/$f
done
cp $K.files.txt $D/kit/files.txt
d1=$(diff -rq $R/Sources $P/Sources | grep -v DS_Store); d2=$(diff -rq $R/Tests $P/Tests | grep -v DS_Store)
if [ -n "$d1$d2" ]; then echo "THE CHECKOUT IS NOT THE LANE:"; echo "$d1"; echo "$d2"; exit 5; fi
echo "applied $(grep -c . $K.files.txt) files; Sources and Tests of the checkout are those of the lane, file for file [$(date -u +%H:%M:%S) UTC]"
while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
t0=$(date +%s)
swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $D/apply/build.log
zsh $L release $NAME > /dev/null 2>&1
if grep -q "error:" $D/apply/build.log; then grep -E "error:" $D/apply/build.log | sort -u | head -8; echo "BUILD FAILED (checkout)"; exit 6; fi
echo "checkout built in $(( $(date +%s) - t0 )) s [$(date -u +%H:%M:%S)]"
while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
t0=$(date +%s)
( cd $R/Scripts/miplib && swift build -c release 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $D/apply/build-runner.log )
zsh $L release $NAME > /dev/null 2>&1
if grep -q "error:" $D/apply/build-runner.log; then grep -E "error:" $D/apply/build-runner.log | sort -u | head -8; echo "RUNNER BUILD FAILED"; else echo "release runner built in $(( $(date +%s) - t0 )) s [$(date -u +%H:%M:%S)]"; fi
sleep 10
run() { # $1 = name, then the arguments of swift test; in the checkout
  local name=$1; shift
  while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
  local t1=$(date +%s)
  swift test --skip-build "$@" 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $D/apply/$name.log
  zsh $L release $NAME > /dev/null 2>&1
  zsh $N/tools/names.sh $D/apply/$name.log | sort -u > $D/apply/$name-names.txt
  echo "$name: $(grep -E 'Test run with' $D/apply/$name.log | tail -1 | cut -c3-100) | red names $(grep -c . $D/apply/$name-names.txt): $(tr '\n' ' ' < $D/apply/$name-names.txt | cut -c1-400) [$(( $(date +%s) - t1 )) s, $(date -u +%H:%M:%S)]"
}
run checkout-filter --filter "$F"
grep -h -E "^NEARDEFAULT|^ROUNDEDCOSTS|^MPR-0|ReviewPRE14GroupMeasurementTests: verdicts" $D/apply/checkout-filter.log | cut -c1-800
echo "   the filter in the checkout against the lane's: GONE $(comm -23 $O/prove/kit-filter-names.txt $D/apply/checkout-filter-names.txt | tr '\n' ' ') | NEW $(comm -13 $O/prove/kit-filter-names.txt $D/apply/checkout-filter-names.txt | tr '\n' ' ')"
sleep 5
# the runner tests of the integration target (the lane's runner could not be rebuilt) and the three corpus tests
run checkout-integration --filter 'ZTronLPIntegrationTests\.'
bash Scripts/lint.sh > $D/apply/lint-after.txt 2>&1
cp $O/lint-before.txt $D/apply/lint-before.txt
echo "lint: before $(grep -c . $D/apply/lint-before.txt) lines, after $(grep -c . $D/apply/lint-after.txt); lines that are new:"
diff <(sort $D/apply/lint-before.txt) <(sort $D/apply/lint-after.txt) | grep '^>' | head -8
echo "done-apply-pre15L $(date -u +%H:%M:%S) UTC"
