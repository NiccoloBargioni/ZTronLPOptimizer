#!/bin/bash
# usage: apply_step.sh <step-id>
# Journal start, copy the lane's files from the author's scratch copy into the checkout,
# journal done with the CutTests filter (which runs swift test in the checkout).
set -uo pipefail
REPO=/Users/admin/Documents/ZTronLPOptimizer
PKG=/private/tmp/claude-501/s/496794050816/scratchpad/pkg
id=$1
# a step delivered while the author already works on the next one is applied from its snapshot
SNAP=/private/tmp/claude-501/s/496794050816/scratchpad/kits/$id/files
files=(Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift Sources/ZTronLPBranchAndBound/Cuts/GomoryCuts.swift Sources/ZTronLPBranchAndBound/Cuts/Cut.swift Sources/ZTronLPBranchAndBound/Constants.swift Tests/ZTronLPBranchAndBoundTests/CutTests.swift Sources/ZTronLPBranchAndBound/Cuts/GomorySeparation.swift Tests/ZTronLPBranchAndBoundTests/CutTests+Separation.swift Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift Tests/ZTronLPBranchAndBoundTests/CutTests+Knapsack.swift Tests/ZTronLPBranchAndBoundTests/CutTests+Cover.swift)
cd "$REPO" || exit 2
# nothing but the lane's files may differ between the scratch copy and the checkout
if [ -d "$SNAP" ]; then PKG=$SNAP; echo "applying from the snapshot $SNAP"; else
other=$(diff -rq "$PKG/Sources" "$REPO/Sources"; diff -rq "$PKG/Tests" "$REPO/Tests")
for f in "${files[@]}"; do other=$(printf '%s\n' "$other" | grep -v "$(basename "$f")" || true); done
if [ -n "$other" ]; then echo "files outside the lane differ:"; echo "$other"; exit 3; fi
fi
python3 -I Scripts/step.py start "$id"; rc=$?; echo "start exit $rc"; [ $rc -eq 0 ] || exit $rc
for f in "${files[@]}"; do
  if ! cmp -s "$PKG/$f" "$REPO/$f"; then [ -f "$PKG/$f" ] && cp "$PKG/$f" "$REPO/$f" && echo "copied $f"; fi
done
K=/private/tmp/claude-501/s/496794050816/scratchpad/kits/$id
# `done --no-build` does not run the filter: run it here, and record done only when it is green
swift test --filter 'ZTronLPBranchAndBoundTests.CutTests' > "$K/checkout-green.log" 2>&1; rc=$?
tail -3 "$K/checkout-green.log"; echo "checkout test exit $rc"
[ $rc -eq 0 ] || { echo "NOT recorded as done"; exit $rc; }
python3 -I Scripts/step.py done "$id" --filter CutTests --no-build > "$K/checkout-done.log" 2>&1; rc=$?
tail -6 "$K/checkout-done.log"
echo "done exit $rc"
exit $rc
