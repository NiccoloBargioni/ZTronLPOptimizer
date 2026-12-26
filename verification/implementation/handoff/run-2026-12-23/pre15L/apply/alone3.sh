#!/bin/zsh
# alone3.sh (2026-12-25): the names that were red in both lists taken with the default turned (kit-prove.sh and
# lane-L.sh) and green in the list of before, none of them in a file the kit touches, asked alone in the checkout
# after the kit is in it (already built): two tests that count allocations and three clock tests.
R=/Users/admin/Documents/ZTronLPOptimizer
N=/private/tmp/claude-501/s/149215044765/scratchpad; D=$R/verification/implementation/handoff/run-2026-12-23/pre15L/apply
L=$N/tools/build_lock.sh; NAME=session
cd $R || exit 2
echo "start alone3 $(date -u +%H:%M:%S) UTC; $(uptime | sed 's/.*load/load/')"
for pair in "alone-allocations:anIterationOfTheDualLoopAsksForNoArrayBesideTheThreeOfItsWeightUpdate|anIterationOfThePrimalLoopAsksForNoArray" "alone-clocks:aDeadlineEndsTheRun|aDeadlineReturnsTheCandidatesFoundSoFar|theSearchForAPointHoldsOnMixedModelsAndWithSeveralWorkers"; do
  name=${pair%%:*}; filter=${pair#*:}
  for k in 1 2; do
    while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
    t1=$(date +%s)
    swift test --skip-build --filter "$filter" 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $D/$name-$k.log
    zsh $L release $NAME > /dev/null 2>&1
    zsh $N/tools/names.sh $D/$name-$k.log | sort -u > $D/$name-$k-names.txt
    echo "$name run $k: $(grep -E 'Test run with' $D/$name-$k.log | tail -1 | cut -c3-110) | red names $(grep -c . $D/$name-$k-names.txt) $(tr '\n' ' ' < $D/$name-$k-names.txt) [$(( $(date +%s) - t1 )) s, $(date -u +%H:%M:%S)]"
  done
done
# the corpus tests of the integration target that ended at their time limit inside the whole target (load average 28
# on 8 processors, other projects' test runs), each asked alone, one after the other
for filter in 'branchAndBoundWithBothStrategies\\(' 'keptCutsHoldAtTheKnownOptimum' 'keptDualRootCutsHoldAtTheKnownOptimum' 'miplib3OptimaHoldOnTheReducedProblem' 'miplib3WithCutsDualNodes' 'miplib3WithCutsPrimalNodes'; do
  name="alone-corpus-${filter%%\\*}"
  while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
  t1=$(date +%s)
  swift test --skip-build --filter "$filter" 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $D/$name.log
  zsh $L release $NAME > /dev/null 2>&1
  zsh $N/tools/names.sh $D/$name.log | sort -u > $D/$name-names.txt
  echo "$name: $(grep -E 'Test run with' $D/$name.log | tail -1 | cut -c3-110) | red names $(grep -c . $D/$name-names.txt) $(tr '\n' ' ' < $D/$name-names.txt) [$(( $(date +%s) - t1 )) s, $(date -u +%H:%M:%S); $(uptime | sed 's/.*load/load/')]"
done
echo "done alone3 $(date -u +%H:%M:%S) UTC"
