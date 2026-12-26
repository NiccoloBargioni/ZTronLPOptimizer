#!/bin/zsh
# prove-unb-3.sh (2026-12-25): the kit with the guards of the pass's tests at 120 s and without its second test on
# the time that a slow root leaves. One task, in the pass's lane:
#   1. the kit copied in, built; the suites of the repair; the four moved tests alone; part 3 of the search target
#      (where the suites of the repair are), against the list of before;
#   2. THE FIX TAKEN OUT: the two sources of the base back, PointSearch.swift and the two test files that name new
#      code moved aside, built, and the tests of the repair asked with the final test files (expected red: the three
#      finding tests and six of the pass's; green: the tests that guard healthy cases, and the four moved tests);
#   3. the kit back, built, compared file for file, the three finding tests once more.
# Nothing is written into the checkout.
R=/Users/admin/Documents/ZTronLPOptimizer
P=/private/tmp/claude-501/s/642156962994/scratchpad/pre/pkg
N=/private/tmp/claude-501/s/149215044765/scratchpad; W=/private/tmp/claude-501/s/509051758066/scratchpad
S=$N/rep-unb; L=$N/tools/build_lock.sh; NAME=session; O=$W/unb; K=$O/kit; A=$O/aside
H=$R/verification/implementation/handoff/run-2026-12-23; BEFORE=$H/pre15c/lists
eval "$(grep -E "^(F3|FM|F4|FB)=" $O/prove-unb.sh)"
SRC=(Sources/ZTronLPBranchAndBound/BranchAndBound.swift Sources/ZTronLPBranchAndBound/Constants.swift)
NEWCODE=(Sources/ZTronLPBranchAndBound/PointSearch.swift Tests/ZTronLPBranchAndBoundTests/PointReadingTests.swift Tests/ZTronLPBranchAndBoundTests/PointSearchLimitTests.swift)
cd $P || exit 2
echo "prove-unb-3 starts $(date -u +%H:%M:%S) UTC"
build() { # $1 = tag
  while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
  local t0=$(date +%s)
  swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $O/build-$1.log
  zsh $L release $NAME > /dev/null 2>&1
  if grep -q "error:" $O/build-$1.log; then grep -E "error:" $O/build-$1.log | sort -u | head -12 | cut -c1-300; echo "BUILD FAILED ($1)"; return 1; fi
  echo "built $1 in $(( $(date +%s) - t0 )) s [$(date -u +%H:%M:%S)]"
}
run() { # $1 = name, then the arguments of swift test; in the lane
  local name=$1; shift
  while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
  local t1=$(date +%s)
  swift test --skip-build "$@" 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $O/$name.log
  zsh $L release $NAME > /dev/null 2>&1
  zsh $N/tools/names.sh $O/$name.log | sort -u > $O/$name-names.txt
  echo "$name: $(grep -E 'Test run with' $O/$name.log | tail -1 | cut -c3-100) | red names $(grep -c . $O/$name-names.txt) [$(( $(date +%s) - t1 )) s, $(date -u +%H:%M:%S)]"
}
# 1. the kit
for f in $(cat $K/files.txt); do mkdir -p $P/$(dirname $f); cp $K/$f $P/$f; done
build kit3 || exit 5
echo "   warnings that name a file of the kit: $(grep -E 'warning:' $O/build-kit3.log | grep -cE 'PointSearch|BranchAndBound/Constants|BranchAndBound/BranchAndBound.swift|PointReading|DeterministicSearchEnds|ReviewUNB01(Group|Step3)Tests|UnboundedRelaxationTests')"
run k3-mine --filter "$FM"; echo "   red: $(tr '\n' ' ' < $O/k3-mine-names.txt)"
sleep 3
run k3-moved-alone --filter "$F4"; echo "   red: $(tr '\n' ' ' < $O/k3-moved-alone-names.txt)"
sleep 10
run k3-whole-bb3 --skip ReviewSPX01GroupSearch --skip SimplexOlderFinding --filter 'ZTronLPBranchAndBoundTests\.([O-QS-Z]|[a-z_])'
a=$BEFORE/whole-bb3-names.txt; b=$O/k3-whole-bb3-names.txt
echo "bb3: before ($(grep -c . $a) names) -> with the kit ($(grep -c . $b))"
echo "   GONE ($(comm -23 $a $b | grep -c .)): $(comm -23 $a $b | tr '\n' ' ')"
echo "   NEW ($(comm -13 $a $b | grep -c .)): $(comm -13 $a $b | tr '\n' ' ')"
grep -h "Test \(aModelWithoutAPointIsLeftOpenByTheSearchsOwnLimit\|theLimitProvesNothing\|theSeededModelsWhoseSearchWentOutwardAreUnbounded\|thePointOfTheWanderingModelIsFoundWhateverTheOrder\|theCallersTimeEndsALongSearch\|aCancellationEndsALongSearch\|aLimitOfTheCallerLeavesTheOldAnswer\).*\(passed\|failed\) after" $O/k3-whole-bb3.log | sed 's/^[^T]*Test /   in the whole run: /' | cut -c1-150
sleep 10
# 2. the fix taken out
restore() {
  for f in $SRC; do cp $K/$f $P/$f; done
  for f in $NEWCODE; do [ -e $A/$f ] && mv $A/$f $P/$f; done
  return 0
}
trap restore EXIT INT TERM
for f in $SRC; do cp $S/base/$f $P/$f; done
for f in $NEWCODE; do mkdir -p $A/$(dirname $f); mv $P/$f $A/$f; done
if build base; then
  run base-repair --filter "$F3|PointSearchTests|$F4|DeterministicSearchEndsFindingTests"
  echo "   red on the sources of before, with the final test files: $(tr '\n' ' ' < $O/base-repair-names.txt)"
  echo "   green there: $(grep -E '^✔ Test [a-zA-Z]' $O/base-repair.log | sed -E 's/^✔ Test //; s/ passed after.*//; s/ with [0-9]+ test cases?$//' | sort -u | tr '\n' ' ')"
fi
restore
trap - EXIT INT TERM
for f in $(cat $K/files.txt); do cmp -s $P/$f $K/$f || { echo "NOT RESTORED: $f"; exit 7 }; done
left=($A/**/*.swift(N)); [ ${#left} -eq 0 ] || { echo "NOT RESTORED, still aside: $left"; exit 7 }
# 3. the kit again
build again || exit 5
run k3-findings-alone --filter "$F3"; echo "   red: $(tr '\n' ' ' < $O/k3-findings-alone-names.txt)"
run k3-det --filter 'DeterministicSearchEndsFindingTests'; echo "   red (the pass's finding, expected): $(tr '\n' ' ' < $O/k3-det-names.txt)"
echo "the lane has the kit's files, 11 of 11, and its binaries are theirs"
echo "done-prove-unb-3 $(date -u +%H:%M:%S) UTC"
