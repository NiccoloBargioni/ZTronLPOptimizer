#!/bin/zsh
# run4.sh <tag> [nobuild]: one hold: build, the finding tests and mine, then the family (two seeds), the netlib rows, the searches.
N=/private/tmp/claude-501/s/523035753280/scratchpad/run; S=$N/rep-cuts; PKG=$N/lane/pkg; tag=$1; D=$S/authors/scratch
cd $PKG || exit 2
while ! zsh $N/tools/build_lock.sh take cuts > /dev/null 2>&1; do sleep 5; done
if [ "${2:-}" != nobuild ]; then
  t0=$(date +%s)
  swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $S/logs/build-$tag.log
  echo "build $tag: $(( $(date +%s) - t0 )) s, errors $(grep -c 'error:' $S/logs/build-$tag.log), $(tail -1 $S/logs/build-$tag.log | cut -c1-200)"
  if grep -q 'error:' $S/logs/build-$tag.log; then
    grep -E 'swift:[0-9]+:[0-9]+: error:' $S/logs/build-$tag.log | sort -u | head -30 | cut -c1-400
    zsh $N/tools/build_lock.sh release cuts; exit 1
  fi
  grep -E 'swift:[0-9]+:[0-9]+: warning:' $S/logs/build-$tag.log | grep -E 'JointPay|GomoryCuts|Cut.swift|Constants|ZZCuts|ReviewGaps' | sort -u | cut -c1-300 | head
fi
swift test --skip-build --filter 'CutJointPay|CutSupportLimit|freeColumnsThatOnlyTwoRowsTogetherCanPayKeepTheirCut|coefficientsRaisedForNothingDoNotCostTheCutItsSupport|theBoundsHandedInAreTheOnesOfThePay' 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $S/logs/mine-$tag.log
grep -E 'Test run with|CutJointPayTests:' $S/logs/mine-$tag.log; echo "red:"; zsh $N/tools/names.sh $S/logs/mine-$tag.log
C6_PATH=$D/after-$tag-2026.jsonl C6_COUNT=4000 C6_SEED=2026 swift test --skip-build --filter 'ZZCutsFamily' 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $S/logs/diagnostic-$tag.log
C6_PATH=$D/after-$tag-777.jsonl C6_COUNT=2000 C6_SEED=777 swift test --skip-build --filter 'ZZCutsFamily/dump' 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $S/logs/diagnostic-$tag-777.log
grep -h -E '^(ZZNETLIB cuts|C6SCRATCH)' $S/logs/diagnostic-$tag.log $S/logs/diagnostic-$tag-777.log
C6_SEARCH=$D/search-$tag.txt C6_COUNT=1500 C6_SEED=9000 swift test --skip-build --filter 'ZZCutsFamily/searches' 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $S/logs/search-$tag.log
grep -h -E '^C6SEARCH|Test run with' $S/logs/search-$tag.log
zsh $N/tools/build_lock.sh release cuts
echo "done $(date -u +%H:%M:%S) UTC; $(uptime | sed 's/.*load/load/')"
