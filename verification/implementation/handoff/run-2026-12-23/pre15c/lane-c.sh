#!/bin/zsh
# lane-c.sh (2026-12-24): the kit REP-C (the repair of finding C of the closing review of group PRE-15 alone, split
# by the session out of the pass's kit REP-BC) in the second lane, one task:
#   0. the lane is the checkout, file for file (the switch is in both);
#   1. the filter of the finding in the lane as it is (before);
#   2. the kit copied in, built, the filter (kit);
#   3. the fix taken out (dropRoundedCost never drops), built, the filter (mutant); the kit's file back;
#   4. built again, the filter (after), then every whole-target list, against the lists with the switch (W/switch).
# Nothing is written into the checkout.
R=/Users/admin/Documents/ZTronLPOptimizer
P=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
N=/private/tmp/claude-501/s/149215044765/scratchpad; W=/private/tmp/claude-501/s/509051758066/scratchpad
L=$N/tools/build_lock.sh; NAME=sess-low2; O=$W/pre15c; K=$O/kit; SW=$W/switch
F='RoundedCostRepair|RepairPRE15|NearMultipleRepair|NearMultipleExchangeNote|ReviewPRE15Group|PresolveReviewFinding|PRE16Note|ReviewMPR04Step4|PresolveRayCheck|CertifiedPostsolveTable|slackColumnsKeepTheRowDual|theFingerprint|aRunWithoutProbingIsWhatItWasBeforeTheGroup|theDefaultPathsAreThoseOfBeforeTheGroupBitForBit|aLinearProgramIsNotAskedForWholeValues|UnboundedPresolveRecord|theThinFalls|theCountIsWhatItsDocumentationSays|aModelWithAnOptimumGetsNoColumnThatImprovesForever|aRecordedImprovingColumnAfterAMergeCarriesARay'
MUT=Sources/ZTronLPCore/Model/PresolveRules+FreeColumnSingletons.swift
cd $P || exit 2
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
# 0. the lane is the checkout
d=$( ( diff -rq $R/Sources $P/Sources; diff -rq $R/Tests $P/Tests ) | grep -v DS_Store )
[ -z "$d" ] || { echo "STOPPED: the lane is not the checkout:"; echo "$d" | head -12; exit 4 }
bad=0
for f in $(cat $K/files.txt); do
  if [ -e $O/base/$f ]; then cmp -s $P/$f $O/base/$f || { echo "NOT THE BASE: $f"; bad=1 }
  else [ ! -e $P/$f ] || { echo "ALREADY IN THE LANE: $f"; bad=1 }; fi
done
[ $bad = 0 ] || { echo "STOPPED: nothing written"; exit 4 }
# 1. before
build before || exit 5
run c-before --filter "$F"
echo "   red before: $(tr '\n' ' ' < $O/c-before-names.txt)"
sleep 10
# 2. the kit
for f in $(cat $K/files.txt); do mkdir -p $P/$(dirname $f); cp $K/$f $P/$f; done
build kit || exit 5
run c-kit --filter "$F"
echo "   red with the kit: $(tr '\n' ' ' < $O/c-kit-names.txt)"
echo "   GONE with the kit: $(comm -23 $O/c-before-names.txt $O/c-kit-names.txt | tr '\n' ' ')"
echo "   NEW with the kit: $(comm -13 $O/c-before-names.txt $O/c-kit-names.txt | tr '\n' ' ')"
grep -E "recorded an issue" $O/c-kit.log | sed 's/^[^T]*Test //' | cut -c1-330 | sort -u | head -40
grep -E "ROUNDEDCOSTS|ReviewPRE15 finding" $O/c-kit.log | cut -c1-300 | head -12
sleep 10
# 3. the fix taken out
restore() { cp $K/$MUT $P/$MUT }
trap restore EXIT INT TERM
python3 -I - $P/$MUT <<'PY' || { echo "MUTANT NOT WRITTEN"; exit 6 }
import io, sys
p = sys.argv[1]
s = io.open(p, encoding='utf-8').read()
old = '        guard known.isFinite, c[k].magnitude <= known else { return false }\n'
assert s.count(old) == 1
io.open(p, 'w', encoding='utf-8').write(s.replace(old, '        guard known.isFinite, c[k].magnitude < 0 else { return false }\n'))
PY
if build mutant; then
  run c-mutant --filter "$F"
  echo "   red without the fix: $(tr '\n' ' ' < $O/c-mutant-names.txt)"
  echo "   red without the fix and green with it: $(comm -23 $O/c-mutant-names.txt $O/c-kit-names.txt | tr '\n' ' ')"
fi
restore
cmp -s $K/$MUT $P/$MUT || { echo "NOT RESTORED"; exit 6 }
sleep 10
# 3b. the pass's repair of finding B laid over (the four source files of its kit REP-BC that the kit REP-C leaves
#     out or takes in part), built, the tests of B asked, and taken off again: what the session held it out for.
BK=/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre15
BOWN=(Sources/ZTronLPCore/Constants.swift Sources/ZTronLPCore/Model/PresolveRules+DuplicateColumns.swift)
BKIT=(Sources/ZTronLPCore/Model/Presolve.swift Sources/ZTronLPCore/Model/PresolveWorkspace.swift)
for f in $BOWN; do mkdir -p $O/keepB/$(dirname $f); cp $P/$f $O/keepB/$f; done
offB() { for f in $BOWN; do cp $O/keepB/$f $P/$f; done; for f in $BKIT; do cp $K/$f $P/$f; done; cp $K/$MUT $P/$MUT }
trap offB EXIT INT TERM
cp $BK/kits/REP-BC/Sources/ZTronLPCore/Constants.swift $P/Sources/ZTronLPCore/Constants.swift
cp $BK/kits/REP-BC/Sources/ZTronLPCore/Model/PresolveRules+DuplicateColumns.swift $P/Sources/ZTronLPCore/Model/PresolveRules+DuplicateColumns.swift
cp $BK/kits/REP-BC/Sources/ZTronLPCore/Model/Presolve.swift $P/Sources/ZTronLPCore/Model/Presolve.swift
cp $BK/authors/at-the-merge-BC/Sources/ZTronLPCore/Model/PresolveWorkspace.swift $P/Sources/ZTronLPCore/Model/PresolveWorkspace.swift
if build with-B; then
  run c-with-B --filter 'NearMultipleExchangeNote|RepairPRE15SimplexFinding|RepairPRE15InteriorPointFinding|ReviewPRE15GroupFinding|RepairPRE15FindingTests'
  echo "   red with the pass's repair of B laid over: $(tr '\n' ' ' < $O/c-with-B-names.txt)"
  grep -E "recorded an issue" $O/c-with-B.log | sed 's/^[^T]*Test //' | cut -c1-420 | sort -u | head -24
fi
offB
for f in $BOWN; do cmp -s $O/keepB/$f $P/$f || { echo "NOT RESTORED: $f"; exit 6 }; done
for f in $BKIT; do cmp -s $K/$f $P/$f || { echo "NOT RESTORED: $f"; exit 6 }; done
sleep 10
# 4. the kit again, the lists
build after || exit 5
run c-after --filter "$F"
cmp -s $O/c-kit-names.txt $O/c-after-names.txt && echo "   after: the same red names as with the kit" || { echo "   after: NOT the names of the kit's run:"; diff $O/c-kit-names.txt $O/c-after-names.txt | head }
sleep 10
run whole-Simplex --filter 'ZTronLPSimplexTests\.'; sleep 20
run whole-Core --filter 'ZTronLPCoreTests\.'; sleep 20
run whole-InteriorPoint --filter 'ZTronLPInteriorPointTests\.'; sleep 20
k=0
for part in '[A-E]' '[F-N]' '([O-QS-Z]|[a-z_])' 'Review[A-M]' 'Review[N-Z0-9]' 'R(?!eview)'; do
  k=$(( k + 1 ))
  run whole-bb$k --skip ReviewSPX01GroupSearch --skip SimplexOlderFinding --filter "ZTronLPBranchAndBoundTests\\.$part"; sleep 20
done
cat $O/whole-bb[1-6]-names.txt | sort -u > $O/whole-bb-names.txt
run whole-Optimizer --filter 'ZTronLPOptimizerTests\.'; sleep 20
for T in CPSAT Integration; do run whole-$T --filter "ZTronLP${T}Tests\\."; sleep 20; done
run whole-pins --filter 'ReviewSPX01GroupSearch|HandedOnEnds'; sleep 20
for T in Conditioning Liveness Numerics TestSupport; do run whole-$T --filter "ZTronLP${T}Tests\\."; sleep 20; done
echo "LISTS DONE $(date -u +%H:%M:%S)"
{
echo "The lane with the kit REP-C (lists of $(date -u +%Y-%m-%d), lane-c.sh) against the lane with the switch and without the kit (W/switch, lists of lane-prove.sh)."
for name in Simplex Core InteriorPoint bb Optimizer CPSAT Integration pins Conditioning Liveness Numerics TestSupport; do
  a=$SW/whole-$name-names.txt; b=$O/whole-$name-names.txt
  [ -f $a ] || { echo "$name: no list of before"; continue }
  echo "$name: before ($(grep -c . $a) names) -> with the kit ($(grep -c . $b))"
  echo "   GONE ($(comm -23 $a $b | grep -c .)): $(comm -23 $a $b | tr '\n' ' ')"
  echo "   NEW ($(comm -13 $a $b | grep -c .)): $(comm -13 $a $b | tr '\n' ' ')"
done
} | tee $O/compare-with-before.txt
echo "done-lane-c $(date -u +%H:%M:%S) UTC"
