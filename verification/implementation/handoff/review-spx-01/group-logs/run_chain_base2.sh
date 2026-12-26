#!/bin/zsh
G=/private/tmp/claude-501/s/149215044765/scratchpad/spx01/review/group
cd $G/tree-base
t() { /usr/bin/time -p swift test --skip-build --filter "$1" > "$2" 2>&1; echo "$(date +%H:%M:%S) ${2:t} exit $? $(grep -E '^real' $2)" >> $G/chain-base2.status }
t ReviewSPX01GroupAllocProbe $G/alloc-base.log
REVIEW_ALLOC_FLOOR=0 REVIEW_ALLOC_SHORTER=4 REVIEW_ALLOC_LONGER=8 t ReviewSPX01GroupAllocProbe $G/alloc-base-small.log
t ReviewSPX01GroupBeforeAfterProbe/theSameRunSeveralTimes $G/same-base.log
REVIEW_OUT=$G/out/base t "ReviewSPX01GroupSearchProbe/every(Search|AuditedSearch)" $G/search-base.log
echo done >> $G/chain-base2.status
