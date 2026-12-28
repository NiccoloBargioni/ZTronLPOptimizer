#!/bin/zsh
# run2.sh <build tag>: one hold of the lock: build, the finding tests and mine, then the diagnostic family.
N=/private/tmp/claude-501/s/523035753280/scratchpad/run; S=$N/rep-cuts; PKG=$N/lane/pkg; tag=$1
cd $PKG || exit 2
while ! zsh $N/tools/build_lock.sh take cuts > /dev/null 2>&1; do sleep 5; done
t0=$(date +%s)
swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $S/logs/build-$tag.log
echo "build $tag: $(( $(date +%s) - t0 )) s, errors $(grep -c 'error:' $S/logs/build-$tag.log), $(tail -1 $S/logs/build-$tag.log)"
if grep -q 'error:' $S/logs/build-$tag.log; then
  grep -E 'error:' $S/logs/build-$tag.log | sort -u | head -30 | cut -c1-300
  zsh $N/tools/build_lock.sh release cuts; exit 1
fi
grep -E 'warning:' $S/logs/build-$tag.log | grep -E 'JointPay|GomoryCuts|Cut.swift|Constants|ZZCuts' | sort -u | cut -c1-300 | head
swift test --skip-build --filter 'CutJointPay|CutSupportLimit|freeColumnsThatOnlyTwoRowsTogetherCanPayKeepTheirCut|coefficientsRaisedForNothingDoNotCostTheCutItsSupport' 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $S/logs/mine-$tag.log
grep -E 'Test run with|CutJointPayTests:' $S/logs/mine-$tag.log; zsh $N/tools/names.sh $S/logs/mine-$tag.log
C6_PATH=$S/authors/scratch/after-$tag-2026.jsonl C6_COUNT=4000 C6_SEED=2026 swift test --skip-build --filter 'ZZCutsFamily' 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $S/logs/diagnostic-$tag.log
grep -v -E '^(◇|↳|✔|Test Suite|\[)' $S/logs/diagnostic-$tag.log | cut -c1-400 | head -60
zsh $N/tools/build_lock.sh release cuts
echo "done $(date -u +%H:%M:%S) UTC; $(uptime | sed 's/.*load/load/')"
