#!/bin/zsh
G=/private/tmp/claude-501/s/149215044765/scratchpad/spx01/review/group
cd $G/tree
t() { /usr/bin/time -p swift test --skip-build --filter "$1" > "$2" 2>&1; echo "$(date +%H:%M:%S) ${2:t} exit $? $(grep -E '^real' $2)" >> $G/chain-tree2.status }
t ReviewSPX01GroupStateProbe $G/state.log
t ReviewSPX01GroupBeforeAfterProbe/theSameRunSeveralTimes $G/same-after.log
REVIEW_OUT=$G/out/after REVIEW_ORACLE=1 t "ReviewSPX01GroupSearchProbe/every(Search|AuditedSearch)" $G/search-after.log
REVIEW_OUT=$G/out/after t ReviewSPX01GroupSearchProbe/everyHardAuditedSearch $G/hard-after.log
REVIEW_OLD_ORDER=1 REVIEW_OUT=$G/out/oldorder t ReviewSPX01GroupBeforeAfterProbe/primalAndDualRunsOfTheHealthyFamilies $G/ba-oldorder.log
REVIEW_OLD_ORDER=1 REVIEW_OUT=$G/out/oldorder t ReviewSPX01GroupSearchProbe/everySearch $G/search-oldorder.log
export REVIEW_OLD_ORDER=1 REVIEW_OLD_DUAL_CHECK=1 REVIEW_OLD_PRIMAL_CHECK=1 REVIEW_OLD_PRIMAL_ARRAYS=1
REVIEW_OUT=$G/out/allold t ReviewSPX01GroupSearchProbe/everySearch $G/search-allold.log
REVIEW_OUT=$G/out/allold t ReviewSPX01GroupSearchProbe/everyHardAuditedSearch $G/hard-allold.log
echo done >> $G/chain-tree2.status
