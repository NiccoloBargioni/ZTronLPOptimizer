#!/bin/bash
# Two-stage check of a PI-03 package: the self-test with the package's cases against the
# lint.sh from before the package (expect N new "FAILED  not rejected"), then with the package's lint.sh.
# usage: stage-lint.sh PACKAGE-ID
set -u
REPO=/Users/admin/Documents/ZTronLPOptimizer
ID="$1"
cd "$REPO" || exit 1
S=/private/tmp/claude-501/-Users-admin--claude-spares-spare-pQijBB/ccd3bac0-c2d0-43c1-8122-14ad5ace4e6e/scratchpad
cp Scripts/lint.sh "$S/lint.sh.$ID.new"
cp "verification/implementation/backups/$ID/files/Scripts/lint.sh" Scripts/lint.sh
echo "--- self-test against the lint.sh from before $ID"
bash Scripts/lint-selftest.sh > "$S/selftest-$ID-before.log" 2>&1; echo "exit $?"
grep -c "FAILED  not rejected" "$S/selftest-$ID-before.log"
grep "FAILED" "$S/selftest-$ID-before.log" | head -12
cp "$S/lint.sh.$ID.new" Scripts/lint.sh
echo "--- self-test and lint with $ID's lint.sh"
bash Scripts/lint-selftest.sh 2>&1 | tail -2
Scripts/lint.sh 2>&1 | tail -1
