#!/bin/zsh
# proof.sh: the one extra build: the kit's source files as S/base has them, my test files kept. GomoryJointPay.swift does not
# exist in S/base; the test file of the step itself is served by a copy of it in the test target (ZZJointPayMutants.swift),
# which is the kit's code without ZZ_MUTANT and one changed line with it. At the end the kit's files are put back.
N=/private/tmp/claude-501/s/523035753280/scratchpad/run; S=$N/rep-cuts; PKG=$N/lane/pkg; D=$S/authors/scratch
K=$S/kits/REP-final; T=$PKG/Tests/ZTronLPBranchAndBoundTests; L=$S/logs
[ -f $K/files.txt ] || { echo "no kit"; exit 2 }
cd $PKG || exit 2
while read f; do cmp -s $K/$f $PKG/$f || { echo "the lane differs from the kit: $f"; exit 2 }; done < $K/files.txt
while ! zsh $N/tools/build_lock.sh take cuts > /dev/null 2>&1; do sleep 5; done
restore() {
  while read f; do cp $K/$f $PKG/$f; done < $K/files.txt
  rm -f $T/ZZJointPayMutants.swift $T/ZZCutsFamily.swift
  zsh $N/tools/build_lock.sh release cuts
  while read f; do cmp $K/$f $PKG/$f && echo "same as the kit: $f"; done < $K/files.txt
  echo "files of the lane that differ from S/base:"; (cd $PKG; find Sources Tests -type f | sort | while read f; do cmp -s $f $S/base/$f || echo "  $f"; done)
  echo "done $(date -u +%H:%M:%S) UTC; $(uptime | sed 's/.*load/load/')"
}
mkdir -p $D/aside
grep '^Sources/' $K/files.txt | while read f; do
  if [ -e $S/base/$f ]; then cp $S/base/$f $PKG/$f; else mv $PKG/$f $D/aside/; fi
done
diff -rq $S/base/Sources $PKG/Sources && echo "the sources are those of S/base"
cp $D/ZZJointPayMutants.swift $D/ZZCutsFamily.swift $T/
t0=$(date +%s)
swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $L/build-proof.log
echo "proof build: $(( $(date +%s) - t0 )) s, errors $(grep -c 'error:' $L/build-proof.log), $(tail -1 $L/build-proof.log | cut -c1-200)"
if grep -q 'error:' $L/build-proof.log; then
  grep -E 'swift:[0-9]+:[0-9]+: error:' $L/build-proof.log | sort -u | head -30 | cut -c1-400
  restore; exit 1
fi
F='CutJointPay|CutSupportLimit|freeColumnsThatOnlyTwoRowsTogetherCanPayKeepTheirCut|coefficientsRaisedForNothingDoNotCostTheCutItsSupport|theBoundsHandedInAreTheOnesOfThePay|aFreeColumnWithARowOfItsOwnDoesNotSpendTheRowOfAnother|anExactTinyCoefficientOnAFreeColumnThatNoRowCanBringToZeroKeepsItsCut'
swift test --skip-build --filter $F 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $L/proof-base-sources.log
grep -E 'Test run with|CutJointPayTests:' $L/proof-base-sources.log
echo "RED with the sources of S/base:"; zsh $N/tools/names.sh $L/proof-base-sources.log
echo "GREEN with the sources of S/base:"; grep -E '^✔ Test [a-zA-Z0-9]+\(\)' $L/proof-base-sources.log | sed -E 's/^✔ Test //; s/ passed.*//' | sort -u
for m in margin side zero sign limit anyside scale closure residual untested transposed least; do
  ZZ_MUTANT=$m swift test --skip-build --filter 'CutJointPayParts' 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $L/proof-mutant-$m.log
  echo "MUTANT $m: $(grep -E 'Test run with|signal' $L/proof-mutant-$m.log | tail -1 | cut -c3-80) | red: $(zsh $N/tools/names.sh $L/proof-mutant-$m.log | tr '\n' ' ')"
done
C6_PATH=$D/base-2026.jsonl C6_COUNT=4000 C6_SEED=2026 swift test --skip-build --filter 'ZZCutsFamily' 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $L/diagnostic-base.log
C6_PATH=$D/base-777.jsonl C6_COUNT=2000 C6_SEED=777 swift test --skip-build --filter 'ZZCutsFamily/dump' 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $L/diagnostic-base-777.log
grep -h -E '^(ZZNETLIB cuts|C6SCRATCH)' $L/diagnostic-base.log $L/diagnostic-base-777.log
C6_SEARCH=$D/search-base.txt C6_COUNT=1500 C6_SEED=9000 swift test --skip-build --filter 'ZZCutsFamily/searches' 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $L/search-base.log
grep -h -E '^C6SEARCH' $L/search-base.log
restore
