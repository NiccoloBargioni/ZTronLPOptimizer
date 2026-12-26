#!/bin/zsh
# alone2.sh (2026-12-25): the two names that were red in the lists of kit-prove.sh, are on no list of known
# flipping tests and are in no file the kit touches, asked alone in the lane that holds the kit (already built).
P=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
N=/private/tmp/claude-501/s/149215044765/scratchpad; M=/private/tmp/claude-501/s/509051758066/scratchpad/pre15L/prove
L=$N/tools/build_lock.sh; NAME=sess-low2
cd $P || exit 2
echo "start alone2 $(date -u +%H:%M:%S) UTC"
for pair in "alone-gomory-mir:theSearchWithGomoryAndMIREnds" "alone-corpus-bb:branchAndBoundWithBothStrategies\\("; do
  name=${pair%%:*}; filter=${pair#*:}
  for k in 1 2 3; do
    while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
    t1=$(date +%s)
    swift test --skip-build --filter "$filter" 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $M/$name-$k.log
    zsh $L release $NAME > /dev/null 2>&1
    zsh $N/tools/names.sh $M/$name-$k.log | sort -u > $M/$name-$k-names.txt
    echo "$name run $k: $(grep -E 'Test run with' $M/$name-$k.log | tail -1 | cut -c3-110) | red names $(grep -c . $M/$name-$k-names.txt) $(tr '\n' ' ' < $M/$name-$k-names.txt) [$(( $(date +%s) - t1 )) s, $(date -u +%H:%M:%S)]"
    [ "$name" = "alone-corpus-bb" ] && break
  done
done
uptime
echo "done alone2 $(date -u +%H:%M:%S) UTC"
