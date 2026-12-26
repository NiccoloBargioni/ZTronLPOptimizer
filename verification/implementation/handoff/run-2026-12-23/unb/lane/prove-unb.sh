#!/bin/zsh
# prove-unb.sh (2026-12-25): the repair of findings 1 to 3 of the review of group UNB-01 (the pass's kit REP-final with
# the session's changes on it: W/unb/kit, 11 files) in the pass's lane, one task:
#   0. the lane is the checkout with the pass's six files, and nothing else;
#   1. the session's kit copied in, built;
#   2. the three finding tests alone, three times; the pass's and the session's suites; the four older tests that
#      moved to the long tree, alone, three times; the finding of the pass (expected red); the parity test alone twice;
#   3. the search filter of the pass, against its list of before (S/logs/bb-filter-names-before.txt);
#   4. every whole-target list of a target that has the search in it, against the lists of the checkout of 00:19 UTC
#      (H/pre15c/lists);
#   5. the session's change taken out (a limit of 100,000 nodes where every column has an end, which is the pass's
#      kit as it was built), built, its test asked (expected red), the file put back.
# Nothing is written into the checkout.
R=/Users/admin/Documents/ZTronLPOptimizer
P=/private/tmp/claude-501/s/642156962994/scratchpad/pre/pkg
N=/private/tmp/claude-501/s/149215044765/scratchpad; W=/private/tmp/claude-501/s/509051758066/scratchpad
S=$N/rep-unb; L=$N/tools/build_lock.sh; NAME=session; O=$W/unb; K=$O/kit
H=$R/verification/implementation/handoff/run-2026-12-23; BEFORE=$H/pre15c/lists
F3='theSearchForAPointEndsOnItsOwnOnAModelWithoutAnIntegerPoint|theSearchForAPointFindsThePointOfAFeasibleModel|withCutsAPointNear1e15DoesNotMakeAnOrdinaryModelWithoutIntegerPointsUnbounded'
FM='PointSearchTests|PointReadingTests|PointSearchLimitTests'
F4='aLimitOfTheCallerLeavesTheOldAnswer|theSearchForAPointHasWhatIsLeftOfTheCallersTime|aCancellationEndsTheSearchForAPointWithTheOldAnswer|whatACallerSeesOfASearchForAPointThatDoesNotEnd'
FB='ZTronLPBranchAndBoundTests\.(.*(UNB01|UnboundedRelaxation|UnboundedRoot|SearchRepair|ReviewTRE01Group|ReviewDEF04Group|LargeSidesRepair|HandedOnEnds|BeyondTheCheck))'
MUT=Sources/ZTronLPBranchAndBound/PointSearch.swift
cd $P || exit 2
echo "prove-unb starts $(date -u +%H:%M:%S) UTC"
zz=($P/Tests/*/ZZ*(N)); [ ${#zz} -eq 0 ] || { echo "a diagnostic file is in the way: $zz"; exit 3 }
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
# 0. the lane is the checkout with the pass's six files
( diff -rq $R/Sources $P/Sources; diff -rq $R/Tests $P/Tests ) | grep -v DS_Store \
  | sed -E "s#^Files $R/([^ ]+) and .*#\1#; s#^Only in $P/([^:]+): (.*)#\1/\2#; s#^Only in $R/([^:]+): (.*)#ONLY-IN-THE-CHECKOUT \1/\2#" | sort > $O/differ-before.txt
sort $S/kits/REP-final/files.txt > $O/pass-files-sorted.txt
cmp -s $O/differ-before.txt $O/pass-files-sorted.txt || { echo "STOPPED: the lane is not the checkout with the pass's kit:"; diff $O/pass-files-sorted.txt $O/differ-before.txt | head -20; exit 4 }
for f in $(cat $S/kits/REP-final/files.txt); do cmp -s $P/$f $S/kits/REP-final/$f || { echo "STOPPED: the lane does not have the pass's $f"; exit 4 }; done
echo "0. the lane is the checkout with the pass's six files"
# 1. the session's kit
for f in $(cat $K/files.txt); do mkdir -p $P/$(dirname $f); cp $K/$f $P/$f; done
build kit || exit 5
grep -E "warning:" $O/build-kit.log | grep -E "PointSearch|BranchAndBound/Constants|BranchAndBound/BranchAndBound.swift|PointReading|DeterministicSearchEnds|ReviewUNB01(Group|Step3)Tests|UnboundedRelaxationTests" | sort -u | head -12 | cut -c1-260
echo "   warnings that name a file of the kit: $(grep -E 'warning:' $O/build-kit.log | grep -cE 'PointSearch|BranchAndBound/Constants|BranchAndBound/BranchAndBound.swift|PointReading|DeterministicSearchEnds|ReviewUNB01(Group|Step3)Tests|UnboundedRelaxationTests')"
# 2. the tests of the repair
for i in 1 2 3; do run findings-alone-$i --filter "$F3"; echo "   red: $(tr '\n' ' ' < $O/findings-alone-$i-names.txt)"; sleep 3; done
run mine --filter "$FM"; echo "   red: $(tr '\n' ' ' < $O/mine-names.txt)"
grep -E "recorded an issue" $O/mine.log | sed 's/^[^T]*Test //' | cut -c1-330 | sort -u | head -12
sleep 5
for i in 1 2 3; do
  run moved-alone-$i --filter "$F4"; echo "   red: $(tr '\n' ' ' < $O/moved-alone-$i-names.txt)"
  grep -E "recorded an issue" $O/moved-alone-$i.log | sed 's/^[^T]*Test //' | cut -c1-330 | sort -u | head -8
  sleep 3
done
run det --filter 'DeterministicSearchEndsFindingTests'; echo "   red (expected, the pass's finding): $(tr '\n' ' ' < $O/det-names.txt)"
grep -E "recorded an issue" $O/det.log | sed 's/^[^T]*Test //' | cut -c1-330 | sort -u | head -4
for i in 1 2; do run parity-alone-$i --filter 'theSearchForAPointFindsThePointOfParityModels'; echo "   red: $(tr '\n' ' ' < $O/parity-alone-$i-names.txt)"; sleep 3; done
sleep 10
# 3. the pass's search filter
run bb-filter --filter "$FB"
sort -u $S/logs/bb-filter-names-before.txt > $O/bb-filter-before-names.txt
echo "   search filter: before $(grep -c . $O/bb-filter-before-names.txt) names (the pass's run on the base) -> now $(grep -c . $O/bb-filter-names.txt)"
echo "   GONE: $(comm -23 $O/bb-filter-before-names.txt $O/bb-filter-names.txt | tr '\n' ' ')"
echo "   NEW: $(comm -13 $O/bb-filter-before-names.txt $O/bb-filter-names.txt | tr '\n' ' ')"
sleep 20
# 4. the lists
k=0
for part in '[A-E]' '[F-N]' '([O-QS-Z]|[a-z_])' 'Review[A-M]' 'Review[N-Z0-9]' 'R(?!eview)'; do
  k=$(( k + 1 ))
  run whole-bb$k --skip ReviewSPX01GroupSearch --skip SimplexOlderFinding --filter "ZTronLPBranchAndBoundTests\\.$part"; sleep 20
done
cat $O/whole-bb[1-6]-names.txt | sort -u > $O/whole-bb-names.txt
run whole-Optimizer --filter 'ZTronLPOptimizerTests\.'; sleep 20
run whole-Integration --filter 'ZTronLPIntegrationTests\.'; sleep 20
run whole-pins --filter 'ReviewSPX01GroupSearch|HandedOnEnds'; sleep 20
for T in Liveness TestSupport; do run whole-$T --filter "ZTronLP${T}Tests\\."; sleep 20; done
echo "LISTS DONE $(date -u +%H:%M:%S)"
{
echo "The pass's lane with the session's kit of the UNB-01 repair (lists of $(date -u +%Y-%m-%d), prove-unb.sh) against the checkout of 00:19 UTC, which is the kit's base in every file of the search (H/pre15c/lists)."
for name in bb bb1 bb2 bb3 bb4 bb5 bb6 Optimizer Integration pins Liveness TestSupport; do
  a=$BEFORE/whole-$name-names.txt; b=$O/whole-$name-names.txt
  [ -f $a ] || { echo "$name: no list of before"; continue }
  echo "$name: before ($(grep -c . $a) names) -> with the kit ($(grep -c . $b))"
  echo "   GONE ($(comm -23 $a $b | grep -c .)): $(comm -23 $a $b | tr '\n' ' ')"
  echo "   NEW ($(comm -13 $a $b | grep -c .)): $(comm -13 $a $b | tr '\n' ' ')"
done
} | tee $O/compare-with-before.txt
sleep 10
# 5. the session's change taken out
restore() { cp $K/$MUT $P/$MUT }
trap restore EXIT INT TERM
python3 -I - $P/$MUT <<'PY' || { echo "MUTANT NOT WRITTEN"; exit 6 }
import io, sys
p = sys.argv[1]
s = io.open(p, encoding='utf-8').read()
old = '        guard !openIntegerColumns.isEmpty else { return nil }\n'
assert s.count(old) == 1
io.open(p, 'w', encoding='utf-8').write(s.replace(old, '        guard !openIntegerColumns.isEmpty else { return BranchAndBoundConstants.pointSearchBoxedNodes }\n'))
PY
if build mutant; then
  run limit-mutant --filter 'PointSearchLimitTests'
  echo "   red with a limit of 100,000 nodes on every search (the pass's kit as built): $(tr '\n' ' ' < $O/limit-mutant-names.txt)"
  grep -E "recorded an issue" $O/limit-mutant.log | sed 's/^[^T]*Test //' | cut -c1-330 | sort -u | head -6
fi
restore
trap - EXIT INT TERM
for f in $(cat $K/files.txt); do cmp -s $P/$f $K/$f || { echo "NOT RESTORED: $f"; exit 7 }; done
echo "the lane has the kit's files again, 11 of 11 (its binaries are the mutant's: build before a run with --skip-build)"
echo "done-prove-unb $(date -u +%H:%M:%S) UTC"
