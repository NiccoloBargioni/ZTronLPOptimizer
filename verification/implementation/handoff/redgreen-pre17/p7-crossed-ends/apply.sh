#!/bin/bash
# apply.sh check|write : the repair of rule P7's crossed ends, as built and run in a scratch copy
# on 2026-12-14 (the owner's word: "Repair duplicate row findings then PRE-17").
# check: the two new test files are not in the checkout yet (or are the kit's), and the six old
#        texts of the edit script occur once each in the rule's file (tried on a copy).
# write: the two test files copied in, the edits written, and the undo diff made
#        (undo: patch -R -p1 < p7-crossed-ends.sources.diff, and remove the two test files).
set -uo pipefail
K="$(cd "$(dirname "$0")" && pwd)"
R="$(cd "$K/../../../../.." && pwd)"
mode="${1:-check}"
F=Sources/ZTronLPCore/Model/PresolveRules+DuplicateRows.swift
T1=Tests/ZTronLPCoreTests/DuplicateRowsCrossedEndsTests.swift
T2=Tests/ZTronLPBranchAndBoundTests/DuplicateRowsCrossedEndsEngineTests.swift
cd "$R" || exit 2
tmp="$(mktemp -d)"; mkdir -p "$tmp/Sources/ZTronLPCore/Model"; cp "$F" "$tmp/$F"
python3 -I "$K/duplicate-rows-crossed-ends-edits.py" "$tmp" > /dev/null || { echo "the edits do not fit the checkout"; exit 1; }
for t in "$T1" "$T2"; do
  if [ -e "$t" ] && ! cmp -s "$t" "$K/tests/$(basename "$t")"; then echo "exists and differs: $t"; exit 1; fi
done
echo "check: the edits fit, the test files are free"
[ "$mode" = write ] || exit 0
cp "$F" "$K/PresolveRules+DuplicateRows.before.swift"
cp "$K/tests/$(basename "$T1")" "$T1"; cp "$K/tests/$(basename "$T2")" "$T2"
python3 -I "$K/duplicate-rows-crossed-ends-edits.py" "$R" || exit 1
mkdir -p "$tmp/a/$(dirname "$F")" "$tmp/b/$(dirname "$F")"
cp "$K/PresolveRules+DuplicateRows.before.swift" "$tmp/a/$F"; cp "$F" "$tmp/b/$F"
(cd "$tmp" && diff -u "a/$F" "b/$F") > "$K/p7-crossed-ends.sources.diff"
echo "written; undo diff: $(wc -l < "$K/p7-crossed-ends.sources.diff") lines"
