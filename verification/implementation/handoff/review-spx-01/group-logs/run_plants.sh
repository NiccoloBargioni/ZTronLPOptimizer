#!/bin/zsh
G=/private/tmp/claude-501/s/149215044765/scratchpad/spx01/review/group
cd $G/tree
summ() { grep -E '^✘ Test .* failed after|^✔ Test .* passed after' $1 | grep -v 'Test run' | sed -E 's/ (passed|failed) after.*/ \1/; s/^(.) Test /\1/; s/ with [0-9]+ test cases//' | tr '\n' ' ' }
for p in 0 1 2 3 4 5 6; do
  REVIEW_PLANT=$p swift test --skip-build --filter "ZTronLPSimplexTests.ReviewSPX01GroupConfirmationTests" > $G/plant-mine-$p.log 2>&1
  echo "MINE plant $p: $(summ $G/plant-mine-$p.log)" >> $G/plants.status
done
for v in REVIEW_OLD_ORDER REVIEW_OLD_PRIMAL_ARRAYS REVIEW_OLD_PRIMAL_CHECK REVIEW_OLD_DUAL_CHECK; do
  env $v=1 swift test --skip-build --filter "ZTronLPSimplexTests.ReviewSPX01GroupConfirmationTests" > $G/switch-mine-$v.log 2>&1
  echo "MINE $v=1: $(summ $G/switch-mine-$v.log)" >> $G/plants.status
done
for p in 2 3 4; do
  REVIEW_PLANT=$p swift test --skip-build --filter "ZTronLPSimplexTests.DualLoopTests" > $G/plant-dualloop-$p.log 2>&1
  echo "DUALLOOP plant $p: $(grep -E '^✘ Test .* failed after' $G/plant-dualloop-$p.log | grep -v 'Test run' | sed -E 's/ failed after.*//; s/^✘ Test //' | tr '\n' ' ') | $(grep -E 'Test run with' $G/plant-dualloop-$p.log | cut -c1-90)" >> $G/plants.status
done
swift test --skip-build --filter "ReviewSPX01GroupMutantProbe/theChecksThatWouldHaveFailed" > $G/faillook.log 2>&1
REVIEW_ALLOC_DUMP=phase1RatioTest REVIEW_ALLOC_FLOOR=0 REVIEW_ALLOC_SHORTER=4 REVIEW_ALLOC_LONGER=8 swift test --skip-build --filter ReviewSPX01GroupAllocProbe > $G/alloc-dump.log 2>&1
swift test --skip-build --filter "ZTronLPBranchAndBoundTests.ReviewSPX01GroupSearchConfirmationTests" > $G/search-suites-0.log 2>&1
echo done >> $G/plants.status
