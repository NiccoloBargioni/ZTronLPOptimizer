#!/bin/zsh
# apply-c.sh (2026-12-24): the kit REP-C from the second lane into the checkout, then the checkout built, the release
# runner rebuilt, and the filter of the finding asked there. It stops before it writes anything if a file of the
# checkout is not what the lane was built on. Nothing is committed.
R=/Users/admin/Documents/ZTronLPOptimizer
P=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
N=/private/tmp/claude-501/s/149215044765/scratchpad; W=/private/tmp/claude-501/s/509051758066/scratchpad
L=$N/tools/build_lock.sh; NAME=session; S=$W/pre15c; K=$S/kit
H=$R/verification/implementation/handoff/run-2026-12-23; O=$H/pre15c; mkdir -p $O/kit
F='RoundedCostRepair|RepairPRE15|NearMultipleRepair|NearMultipleExchangeNote|ReviewPRE15Group|PresolveReviewFinding|PRE16Note|ReviewMPR04Step4|PresolveRayCheck|CertifiedPostsolveTable|slackColumnsKeepTheRowDual|theFingerprint|aRunWithoutProbingIsWhatItWasBeforeTheGroup|theDefaultPathsAreThoseOfBeforeTheGroupBitForBit|aLinearProgramIsNotAskedForWholeValues|UnboundedPresolveRecord|theThinFalls|theCountIsWhatItsDocumentationSays|aModelWithAnOptimumGetsNoColumnThatImprovesForever|aRecordedImprovingColumnAfterAMergeCarriesARay'
cd $R || exit 2
zz=($P/Tests/*/ZZ*(N) $R/Tests/*/ZZ*(N)); [ ${#zz} -eq 0 ] || { echo "a diagnostic file is in the way: $zz"; exit 3 }
( diff -rq $R/Sources $P/Sources; diff -rq $R/Tests $P/Tests ) | grep -v DS_Store \
  | sed -E "s#^Files $R/([^ ]+) and .*#\1#; s#^Only in $P/([^:]+): (.*)#\1/\2#; s#^Only in $R/([^:]+): (.*)#ONLY-IN-THE-CHECKOUT \1/\2#" | sort > $S/differ-now.txt
sort $K/files.txt > $S/files-sorted.txt
cmp -s $S/differ-now.txt $S/files-sorted.txt || { echo "STOPPED: the lane and the checkout differ in other files than the kit's; nothing written"; diff $S/files-sorted.txt $S/differ-now.txt | head -20; exit 4 }
bad=0
for f in $(cat $K/files.txt); do
  cmp -s $P/$f $K/$f || { echo "THE LANE DOES NOT HAVE THE KIT'S: $f"; bad=1 }
  if [ -e $S/base/$f ]; then cmp -s $R/$f $S/base/$f || { echo "NOT THE BASE: $f"; bad=1 }
  else [ ! -e $R/$f ] || { echo "ALREADY IN THE CHECKOUT: $f"; bad=1 }; fi
done
[ $bad = 0 ] || { echo "STOPPED: nothing written"; exit 4 }
for f in $(cat $K/files.txt); do
  mkdir -p $O/kit/$(dirname $f) $R/$(dirname $f)
  cp $K/$f $O/kit/$f; cp $K/$f $R/$f
done
cp $K/files.txt $O/kit/files.txt
d1=$(diff -rq $R/Sources $P/Sources | grep -v DS_Store); d2=$(diff -rq $R/Tests $P/Tests | grep -v DS_Store)
if [ -n "$d1$d2" ]; then echo "THE CHECKOUT IS NOT THE LANE:"; echo "$d1"; echo "$d2"; exit 5; fi
echo "applied $(grep -c . $K/files.txt) files; Sources and Tests of the checkout are those of the lane, file for file [$(date -u +%H:%M:%S) UTC]"
while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
t0=$(date +%s)
swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $O/build.log
zsh $L release $NAME > /dev/null 2>&1
if grep -q "error:" $O/build.log; then grep -E "error:" $O/build.log | sort -u | head -8; echo "BUILD FAILED (checkout)"; exit 6; fi
echo "checkout built in $(( $(date +%s) - t0 )) s [$(date -u +%H:%M:%S)]"
while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
t0=$(date +%s)
( cd $R/Scripts/miplib && swift build -c release 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $O/build-runner.log )
zsh $L release $NAME > /dev/null 2>&1
if grep -q "error:" $O/build-runner.log; then grep -E "error:" $O/build-runner.log | sort -u | head -8; echo "RUNNER BUILD FAILED"; else echo "release runner built in $(( $(date +%s) - t0 )) s [$(date -u +%H:%M:%S)]"; fi
sleep 10
while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
t1=$(date +%s)
swift test --skip-build --filter "$F" 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $O/checkout-c.log
zsh $L release $NAME > /dev/null 2>&1
zsh $N/tools/names.sh $O/checkout-c.log | sort -u > $O/checkout-c-names.txt
echo "checkout, the filter: $(grep -E 'Test run with' $O/checkout-c.log | tail -1 | cut -c3-110) | red names $(grep -c . $O/checkout-c-names.txt) [$(( $(date +%s) - t1 )) s, $(date -u +%H:%M:%S)]"
cmp -s $S/c-after-names.txt $O/checkout-c-names.txt && echo "   the same red names as in the lane" || { echo "   NOT the lane's names:"; diff $S/c-after-names.txt $O/checkout-c-names.txt | head -8 }
for f in c-before c-kit c-mutant c-after; do cp $S/$f-names.txt $O/ 2>/dev/null; done
cp $S/compare-with-before.txt $S/lane-c.out $O/ 2>/dev/null
echo "done-apply-c $(date -u +%H:%M:%S) UTC"
