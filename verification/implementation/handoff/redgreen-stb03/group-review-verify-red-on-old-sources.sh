#!/bin/bash
# Runs the finding suites against the sources as they were before the fix pass, then restores.
set -u
cd /Users/admin/Documents/ZTronLPOptimizer
S=/private/tmp/claude-501/s/118875092662/scratchpad
B=$S/before-group-fixes/Sources
A=$S/after-group-fixes
D=Sources/ZTronLPBranchAndBound
FILES="SearchTree TreeSearch NodeLPStrategy BranchAndBound"
mkdir -p "$A"
for f in $FILES; do cp "$D/$f.swift" "$A/$f.swift" || exit 1; done
for f in $FILES; do shasum -a 256 "$A/$f.swift" | cut -c1-16; done | paste -sd' ' - > "$S/after.sha"
restore() { for f in $FILES; do cp "$A/$f.swift" "$D/$f.swift"; done; }
trap restore EXIT
for f in $FILES; do cp "$B/$f.swift" "$D/$f.swift" || exit 1; done
FILTER='ZTronLPBranchAndBoundTests\.(ObjectiveStepBoundFindingTests|AcceptedBoundRefusalFindingTests|NodeBoundFindingTests|PlungingFindingTests|ProbePseudocostFindingTests|RefusalWarningFindingTests|AcceptedBoundFindingTests)/'
swift test --filter "$FILTER" 2>&1 | grep -v '^\[' > "$S/verify-red-on-old.txt"
restore
trap - EXIT
for f in $FILES; do shasum -a 256 "$D/$f.swift" | cut -c1-16; done | paste -sd' ' - > "$S/restored.sha"
