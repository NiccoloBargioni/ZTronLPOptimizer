#!/bin/zsh
# prove-unb-2.sh (2026-12-25): after prove-unb.sh showed that the caller-limit tests on the pass's long model (100
# binary columns in 20 rows) are red inside whole runs (the limit comes before the root LP is solved): the long model
# is now the parity over 25 binary columns (one row). One task, in the pass's lane: the kit's files copied in again,
# built, the tests of the repair, the pass's search filter, and the two parts of the search target that hold the
# tests on the caller's limits, against the lists of before. Nothing is written into the checkout.
R=/Users/admin/Documents/ZTronLPOptimizer
P=/private/tmp/claude-501/s/642156962994/scratchpad/pre/pkg
N=/private/tmp/claude-501/s/149215044765/scratchpad; W=/private/tmp/claude-501/s/509051758066/scratchpad
S=$N/rep-unb; L=$N/tools/build_lock.sh; NAME=session; O=$W/unb; K=$O/kit
H=$R/verification/implementation/handoff/run-2026-12-23; BEFORE=$H/pre15c/lists
eval "$(grep -E "^(F3|FM|F4|FB)=" $O/prove-unb.sh)"
cd $P || exit 2
echo "prove-unb-2 starts $(date -u +%H:%M:%S) UTC"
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
for f in $(cat $K/files.txt); do mkdir -p $P/$(dirname $f); cp $K/$f $P/$f; done
build kit2 || exit 5
echo "   warnings that name a file of the kit: $(grep -E 'warning:' $O/build-kit2.log | grep -cE 'PointSearch|BranchAndBound/Constants|BranchAndBound/BranchAndBound.swift|PointReading|DeterministicSearchEnds|ReviewUNB01(Group|Step3)Tests|UnboundedRelaxationTests')"
for i in 1 2 3; do run k2-findings-alone-$i --filter "$F3"; echo "   red: $(tr '\n' ' ' < $O/k2-findings-alone-$i-names.txt)"; sleep 3; done
run k2-mine --filter "$FM"; echo "   red: $(tr '\n' ' ' < $O/k2-mine-names.txt)"
grep -E "recorded an issue" $O/k2-mine.log | sed 's/^[^T]*Test //' | cut -c1-330 | sort -u | head -12
sleep 5
for i in 1 2 3; do
  run k2-moved-alone-$i --filter "$F4"; echo "   red: $(tr '\n' ' ' < $O/k2-moved-alone-$i-names.txt)"
  grep -E "recorded an issue" $O/k2-moved-alone-$i.log | sed 's/^[^T]*Test //' | cut -c1-330 | sort -u | head -8
  sleep 3
done
sleep 10
run k2-bb-filter --filter "$FB"
echo "   search filter: before $(grep -c . $O/bb-filter-before-names.txt) names (the pass's run on the base) -> now $(grep -c . $O/k2-bb-filter-names.txt)"
echo "   GONE: $(comm -23 $O/bb-filter-before-names.txt $O/k2-bb-filter-names.txt | tr '\n' ' ')"
echo "   NEW: $(comm -13 $O/bb-filter-before-names.txt $O/k2-bb-filter-names.txt | tr '\n' ' ')"
sleep 20
run k2-whole-bb3 --skip ReviewSPX01GroupSearch --skip SimplexOlderFinding --filter 'ZTronLPBranchAndBoundTests\.([O-QS-Z]|[a-z_])'; sleep 20
run k2-whole-bb5 --skip ReviewSPX01GroupSearch --skip SimplexOlderFinding --filter 'ZTronLPBranchAndBoundTests\.Review[N-Z0-9]'
for k in 3 5; do
  a=$BEFORE/whole-bb$k-names.txt; b=$O/k2-whole-bb$k-names.txt
  echo "bb$k: before ($(grep -c . $a) names) -> with the kit ($(grep -c . $b))"
  echo "   GONE ($(comm -23 $a $b | grep -c .)): $(comm -23 $a $b | tr '\n' ' ')"
  echo "   NEW ($(comm -13 $a $b | grep -c .)): $(comm -13 $a $b | tr '\n' ' ')"
done
for t in aLimitOfTheCallerLeavesTheOldAnswer whatACallerSeesOfASearchForAPointThatDoesNotEnd theCallersTimeEndsALongSearch aLongSearchHasWhatIsLeftOfTheCallersTime aCancellationEndsALongSearch theSearchForAPointHasWhatIsLeftOfTheCallersTime aCancellationEndsTheSearchForAPointWithTheOldAnswer; do
  echo "   $t: $(grep -h "Test $t() \(passed\|failed\)" $O/k2-bb-filter.log $O/k2-whole-bb3.log $O/k2-whole-bb5.log | sed 's/^[^T]*Test [A-Za-z]*() //' | tr '\n' ';' | cut -c1-200)"
done
for f in $(cat $K/files.txt); do cmp -s $P/$f $K/$f || { echo "THE LANE DOES NOT HAVE THE KIT'S: $f"; exit 7 }; done
echo "the lane has the kit's files, 11 of 11, and its binaries are theirs"
echo "done-prove-unb-2 $(date -u +%H:%M:%S) UTC"
