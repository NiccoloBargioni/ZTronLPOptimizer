#!/bin/zsh
cd /private/tmp/claude-501/s/917492272677/scratchpad/review-pre08/pkg
out=../probes/kills.out
: > $out
swift build --build-tests 2>&1 | grep -E "error|Compiling|Build complete" | tail -3 >> $out
for m in none M4a M4b M16 M21 M17; do
  echo "=== $m" >> $out
  PRE08_MUTANT=$m swift test --skip-build --filter 'ZTronLPCoreTests\.(Pre08Kill|Pre08Defects)' 2>&1 | grep -E "^(✘|✔) Test [a-zA-Z0-9_]+\(\) (failed|passed)|Test run with|error:" | sed -E 's/ after [0-9.]+ seconds//' | sort -u >> $out
done
