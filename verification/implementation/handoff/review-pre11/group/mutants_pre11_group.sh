#!/bin/bash
# The session's own run of the closing reviewer's six mutants (A to F) of group PRE-11, in
# the reviewer's copy of the package: the gap tests on the code, then each mutant applied
# with patch, the gap tests again, the file restored from the checkout. One line per run.
set -uo pipefail
G=/private/tmp/claude-501/s/917492272677/scratchpad/review-pre11/group
C=/Users/admin/Documents/ZTronLPOptimizer
OUT=$G/session-mutants; mkdir -p $OUT
cd $G/pkg || exit 2
cp $G/mutants/tests/ReviewPRE11GroupCoreGapTests.swift Tests/ZTronLPCoreTests/
cp $G/mutants/tests/ReviewPRE11GroupSimplexGapTests.swift Tests/ZTronLPSimplexTests/
cp $G/mutants/tests/ReviewPRE11GroupInteriorPointGapTests.swift Tests/ZTronLPInteriorPointTests/
for f in Sources/ZTronLPSimplex/Simplex.swift Sources/ZTronLPInteriorPoint/InteriorPoint.swift Sources/ZTronLPCore/Model/PresolveRules+FreeColumnSingletons.swift; do cmp -s $f $C/$f || { echo "pkg's $f is not the checkout's"; exit 3; }; done
run() { swift test --filter 'ReviewPRE11Group.*GapTests' > "$1" 2>&1; }
summ() { grep -E "^(✘|✔) Test .*(passed|failed) after" "$1" | sed -E 's/ after [0-9.]+ seconds//' | sed -E 's/^(.) Test ([A-Za-z0-9_]+).*(passed|failed)(.*)$/\1 \2\4/' | sort | tr '\n' ';'; }
run $OUT/code.log; echo "CODE: $(summ $OUT/code.log)"
for d in A-postsolve-does-not-refuse B-second-solve-drops-the-warm-start C-simplex-checks-at-the-default-tolerance D-interior-point-warns-of-integer-columns-twice E-interior-point-checks-at-the-default-tolerance F-a-singleton-without-cost-is-not-exact; do
  rel=$(grep -m1 '^+++ ' $G/mutants/$d.diff | awk '{print $2}' | sed 's|^pkg/||')
  patch -s $rel < $G/mutants/$d.diff || { echo "$d: PATCH FAILED"; cp $C/$rel $rel; continue; }
  run $OUT/$d.log; echo "$d: $(summ $OUT/$d.log)"
  cp $C/$rel $rel
done
run $OUT/code-after.log; echo "CODE AFTER: $(summ $OUT/code-after.log)"
for f in Sources/ZTronLPSimplex/Simplex.swift Sources/ZTronLPInteriorPoint/InteriorPoint.swift Sources/ZTronLPCore/Model/PresolveRules+FreeColumnSingletons.swift; do cmp -s $f $C/$f && echo "restored $f"; done
