#!/bin/zsh
# Runs the 92 tests of PresolveTests plus the proposed kill tests under each switchable mutant.
cd /private/tmp/claude-501/s/917492272677/scratchpad/review-pre08/pkg
out=../probes/mutants.out
: > $out
swift build --build-tests 2>&1 | tail -2 >> $out
for m in "$@"; do
  echo "=== $m $(date +%H:%M:%S)" >> $out
  PRE08_MUTANT=$m swift test --skip-build --filter 'ZTronLPCoreTests\.(PresolveTests|Pre08Kill)' 2>&1 | grep -E "^✘ Test [a-zA-Z0-9_]+\(\) (failed|recorded)|Test run with|error:" | sed -E 's/ after [0-9.]+ seconds//' | sort -u >> $out
done
echo "=== done $(date +%H:%M:%S)" >> $out
