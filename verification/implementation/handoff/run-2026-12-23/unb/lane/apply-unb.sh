#!/bin/zsh
# apply-unb.sh (2026-12-25): the session's kit of the UNB-01 repair (W/unb/kit, 11 files: the pass's six with the
# session's changes, and five of the session's) from the pass's lane into the checkout, then the checkout built, the
# release runner rebuilt, the tests of the repair asked there, and the lint. It stops before it writes anything if a
# file of the checkout is not what the kit was built on. Nothing is committed.
R=/Users/admin/Documents/ZTronLPOptimizer
P=/private/tmp/claude-501/s/642156962994/scratchpad/pre/pkg
N=/private/tmp/claude-501/s/149215044765/scratchpad; W=/private/tmp/claude-501/s/509051758066/scratchpad
S=$N/rep-unb; L=$N/tools/build_lock.sh; NAME=session; O=$W/unb; K=$O/kit
H=$R/verification/implementation/handoff/run-2026-12-23; D=$H/unb; mkdir -p $D/kit
F3='theSearchForAPointEndsOnItsOwnOnAModelWithoutAnIntegerPoint|theSearchForAPointFindsThePointOfAFeasibleModel|withCutsAPointNear1e15DoesNotMakeAnOrdinaryModelWithoutIntegerPointsUnbounded'
FM='PointSearchTests|PointReadingTests|PointSearchLimitTests'
F4='aLimitOfTheCallerLeavesTheOldAnswer|theSearchForAPointHasWhatIsLeftOfTheCallersTime|aCancellationEndsTheSearchForAPointWithTheOldAnswer|whatACallerSeesOfASearchForAPointThatDoesNotEnd'
cd $R || exit 2
echo "apply-unb starts $(date -u +%H:%M:%S) UTC"
zz=($P/Tests/*/ZZ*(N) $R/Tests/*/ZZ*(N)); [ ${#zz} -eq 0 ] || { echo "a diagnostic file is in the way: $zz"; exit 3 }
( diff -rq $R/Sources $P/Sources; diff -rq $R/Tests $P/Tests ) | grep -v DS_Store \
  | sed -E "s#^Files $R/([^ ]+) and .*#\1#; s#^Only in $P/([^:]+): (.*)#\1/\2#; s#^Only in $R/([^:]+): (.*)#ONLY-IN-THE-CHECKOUT \1/\2#" | sort > $O/differ-now.txt
sort $K/files.txt > $O/files-sorted.txt
cmp -s $O/differ-now.txt $O/files-sorted.txt || { echo "STOPPED: the lane and the checkout differ in other files than the kit's; nothing written"; diff $O/files-sorted.txt $O/differ-now.txt | head -20; exit 4 }
bad=0
for f in $(cat $K/files.txt); do
  cmp -s $P/$f $K/$f || { echo "THE LANE DOES NOT HAVE THE KIT'S: $f"; bad=1 }
  if [ -e $S/base/$f ]; then cmp -s $R/$f $S/base/$f || { echo "NOT THE BASE: $f"; bad=1 }
  else [ ! -e $R/$f ] || { echo "ALREADY IN THE CHECKOUT: $f"; bad=1 }; fi
done
[ $bad = 0 ] || { echo "STOPPED: nothing written"; exit 4 }
for f in $(cat $K/files.txt); do
  mkdir -p $D/kit/$(dirname $f) $R/$(dirname $f)
  cp $K/$f $D/kit/$f; cp $K/$f $R/$f
done
cp $K/files.txt $D/kit/files.txt
d1=$(diff -rq $R/Sources $P/Sources | grep -v DS_Store); d2=$(diff -rq $R/Tests $P/Tests | grep -v DS_Store)
if [ -n "$d1$d2" ]; then echo "THE CHECKOUT IS NOT THE LANE:"; echo "$d1"; echo "$d2"; exit 5; fi
echo "applied $(grep -c . $K/files.txt) files; Sources and Tests of the checkout are those of the lane, file for file [$(date -u +%H:%M:%S) UTC]"
while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
t0=$(date +%s)
swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $D/build.log
zsh $L release $NAME > /dev/null 2>&1
if grep -q "error:" $D/build.log; then grep -E "error:" $D/build.log | sort -u | head -8; echo "BUILD FAILED (checkout)"; exit 6; fi
echo "checkout built in $(( $(date +%s) - t0 )) s [$(date -u +%H:%M:%S)]"
while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
t0=$(date +%s)
( cd $R/Scripts/miplib && swift build -c release 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $D/build-runner.log )
zsh $L release $NAME > /dev/null 2>&1
if grep -q "error:" $D/build-runner.log; then grep -E "error:" $D/build-runner.log | sort -u | head -8; echo "RUNNER BUILD FAILED"; else echo "release runner built in $(( $(date +%s) - t0 )) s [$(date -u +%H:%M:%S)]"; fi
sleep 10
run() { # $1 = name, then the arguments of swift test; in the checkout
  local name=$1; shift
  while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
  local t1=$(date +%s)
  swift test --skip-build "$@" 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $D/$name.log
  zsh $L release $NAME > /dev/null 2>&1
  zsh $N/tools/names.sh $D/$name.log | sort -u > $D/$name-names.txt
  echo "$name: $(grep -E 'Test run with' $D/$name.log | tail -1 | cut -c3-100) | red names $(grep -c . $D/$name-names.txt): $(tr '\n' ' ' < $D/$name-names.txt | cut -c1-300) [$(( $(date +%s) - t1 )) s, $(date -u +%H:%M:%S)]"
}
for i in 1 2 3; do run checkout-findings-alone-$i --filter "$F3"; sleep 3; done
run checkout-mine --filter "$FM"; sleep 3
run checkout-moved --filter "$F4"; sleep 3
run checkout-det --filter 'DeterministicSearchEndsFindingTests'; sleep 3
# the names that were red in the lane only because its README, specification, proof folder and runner are older
run checkout-lane-artifacts --filter 'theReadmeNamesTheFinalCheckAmongTheNumericalFailures|theRowsOfTheSpecificationSayWhatTheRepairBuilt|theTheoremsTheCommentsOfCleanedNameExist|aListOfFamiliesIsEchoed|cliqueIsANameOfTheList|eachNameTurnsOnItsOwnFamily'; sleep 3
# the README's sentence that the search does not decide which, corrected with this repair
run checkout-doc --filter 'noDocumentSaysThatTheSearchDoesNotDecide'; sleep 10
run checkout-bb-filter --filter 'ZTronLPBranchAndBoundTests\.(.*(UNB01|UnboundedRelaxation|UnboundedRoot|SearchRepair|ReviewTRE01Group|ReviewDEF04Group|LargeSidesRepair|HandedOnEnds|BeyondTheCheck))'
echo "   search filter in the checkout against the lane's second run: GONE $(comm -23 $O/k2-bb-filter-names.txt $D/checkout-bb-filter-names.txt | tr '\n' ' ') | NEW $(comm -13 $O/k2-bb-filter-names.txt $D/checkout-bb-filter-names.txt | tr '\n' ' ')"
bash Scripts/lint.sh > $D/lint-after.txt 2>&1
cp $O/lint-before.txt $D/lint-before.txt
echo "lint: before $(grep -c . $D/lint-before.txt) lines, after $(grep -c . $D/lint-after.txt); lines that are new:"
diff <(sort $D/lint-before.txt) <(sort $D/lint-after.txt) | grep '^>' | head -8
echo "done-apply-unb $(date -u +%H:%M:%S) UTC"
