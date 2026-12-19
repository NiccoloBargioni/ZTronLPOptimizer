#!/bin/bash
# apply-step6.sh check|write : step PRE-16.6 as rehearsed in a scratch copy on 2026-12-14, rebuilt
# the same day on top of the rule on bounds that cross (handoff/redgreen-crossed-bounds/): the
# kit as it was before that rule is in superseded-2026-12-14-before-the-crossing-rule/.
# check: every file of the kit is, in the checkout, what it was when the kit was made (before/).
# write: the same check, then `step.py start PRE-16.6`, the files of after/ copied in, the
#        filter of the row run, and `step.py done` when it is green.
# With the rule on bounds that cross in the checkout the step turns no test red outside its
# filter, as measured in the scratch copy (whole suite: handoff/redgreen-crossed-bounds/).
set -uo pipefail
K="$(cd "$(dirname "$0")" && pwd)"
R="$(cd "$K/../../../../.." && pwd)"
mode="${1:-check}"
cd "$R" || exit 2
bad=0
while read -r f; do
  [ -n "$f" ] || continue
  cmp -s "$K/before/$f" "$R/$f" || { echo "changed since the kit was made: $f"; bad=1; }
done < "$K/files.txt"
[ $bad -eq 0 ] || exit 1
echo "check: $(grep -c . "$K/files.txt") files are as the kit expects"
[ "$mode" = write ] || exit 0
python3 -I Scripts/step.py start PRE-16.6 || { echo "start refused"; exit 1; }
while read -r f; do [ -n "$f" ] && cp "$K/after/$f" "$R/$f"; done < "$K/files.txt"
L="$K/../apply-16.6.log"
swift test --filter ZTronLPCoreTests.PresolveTests > "$L" 2>&1; status=$?
grep -E "Test run with|error:" "$L" | tail -3
if [ $status -eq 0 ]; then python3 -I Scripts/step.py done PRE-16.6 --filter ZTronLPCoreTests.PresolveTests --no-build; else echo "not green: step left open"; exit 1; fi
