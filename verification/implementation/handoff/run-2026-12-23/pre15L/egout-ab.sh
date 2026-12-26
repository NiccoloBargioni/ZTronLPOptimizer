#!/bin/zsh
# egout-ab.sh (2026-12-25): the three corpus tests that were red in the whole run of the integration target with the
# default turned (all three on egout, at the test's limit of 240 s), alone, in both lanes one after the other:
# the pass's lane (the checkout's sources, the old default) and lane 2 (the same sources, the default turned).
N=/private/tmp/claude-501/s/149215044765/scratchpad; W=/private/tmp/claude-501/s/509051758066/scratchpad
L=$N/tools/build_lock.sh; NAME=sess-low2; O=$W/pre15L
F='keptCutsHoldAtTheKnownOptimum|keptDualRootCutsHoldAtTheKnownOptimum|miplib3OptimaHoldOnTheReducedProblem'
echo "egout-ab starts $(date -u +%H:%M:%S) UTC"
for pair in "old /private/tmp/claude-501/s/642156962994/scratchpad/pre/pkg" "turned /private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg" "old2 /private/tmp/claude-501/s/642156962994/scratchpad/pre/pkg" "turned2 /private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg"; do
  tag=${pair%% *}; P=${pair#* }
  cd $P || exit 2
  grep -c "nearDuplicateColumns: NearDuplicateColumns = .left," $P/Sources/ZTronLPCore/Model/Presolve.swift | sed "s/^/$tag: the default is .left in this lane's source (1 = yes): /"
  while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
  t1=$(date +%s)
  swift test --skip-build --skip ZZLeftProbe --filter "$F" 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $O/egout-$tag.log
  zsh $L release $NAME > /dev/null 2>&1
  echo "$tag: $(grep -E 'Test run with' $O/egout-$tag.log | tail -1 | cut -c3-110) [$(( $(date +%s) - t1 )) s, $(date -u +%H:%M:%S)]"
  grep -h "Test [a-zA-Z0-9]*(_:) with .* after" $O/egout-$tag.log | sed 's/^[^T]*Test /   /' | cut -c1-120
  grep -h "egout.*nodes" $O/egout-$tag.log | sed 's/^/   /' | cut -c1-230
  sleep 15
done
echo "done-egout-ab $(date -u +%H:%M:%S) UTC"
