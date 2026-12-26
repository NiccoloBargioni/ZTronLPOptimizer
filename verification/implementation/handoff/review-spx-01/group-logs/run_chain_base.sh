#!/bin/zsh
G=/private/tmp/claude-501/s/149215044765/scratchpad/spx01/review/group
cd $G/tree-base
t() { /usr/bin/time -p swift test --skip-build --filter "$1" > "$2" 2>&1; echo "$(date +%H:%M:%S) $2 exit $? $(grep -E '^real' $2)" >> $G/chain-base.status }
REVIEW_OUT=$G/out/base t ReviewSPX01GroupBeforeAfterProbe $G/ba-base.log
REVIEW_OUT=$G/out/base t ReviewSPX01GroupSearchProbe $G/search-base.log
echo done >> $G/chain-base.status
