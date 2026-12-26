#!/bin/zsh
G=/private/tmp/claude-501/s/149215044765/scratchpad/spx01/review/group
cd $G/tree
t() { /usr/bin/time -p swift test --skip-build --filter "$1" > "$2" 2>&1; echo "$(date +%H:%M:%S) $2 exit $? $(grep -E '^real' $2)" >> $G/chain-tree.status }
t ReviewSPX01GroupMutantProbe $G/mutant-probe.log
REVIEW_OUT=$G/out/after t ReviewSPX01GroupBeforeAfterProbe $G/ba-after.log
REVIEW_OUT=$G/out/after REVIEW_ORACLE=1 t ReviewSPX01GroupSearchProbe $G/search-after.log
export REVIEW_OLD_ORDER=1 REVIEW_OLD_DUAL_CHECK=1 REVIEW_OLD_PRIMAL_CHECK=1 REVIEW_OLD_PRIMAL_ARRAYS=1
REVIEW_OUT=$G/out/allold t ReviewSPX01GroupBeforeAfterProbe $G/ba-allold.log
REVIEW_OUT=$G/out/allold t ReviewSPX01GroupSearchProbe $G/search-allold.log
echo done >> $G/chain-tree.status
