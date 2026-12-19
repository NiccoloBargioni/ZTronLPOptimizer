#!/bin/zsh
cd /private/tmp/claude-501/s/917492272677/scratchpad/review-pre08/pkg
out=../probes/mutants2.out
: > $out
swift build --build-tests 2>&1 | grep -E "error|Build complete" | tail -3 >> $out
for m in none M26 M29a M29b M30a M30b; do
  echo "=== $m" >> $out
  PRE08_MUTANT=$m swift test --skip-build --filter 'ZTronLPCoreTests\.(PresolveTests|Pre08Kill)' 2>&1 | grep -E "^✘ Test [a-zA-Z0-9_]+\(\) failed|Test run with|error:" | sed -E 's/ after [0-9.]+ seconds//' | sort -u >> $out
done
echo "=== done" >> $out
