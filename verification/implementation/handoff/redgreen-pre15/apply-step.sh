#!/bin/bash
# apply-step.sh <k> : start PRE-15.<k> in the journal, apply its kit, run the suite, close it.
set -uo pipefail
S=/private/tmp/claude-501/s/665872153694/scratchpad/pre15
R=/Users/admin/Documents/ZTronLPOptimizer
H=$R/verification/implementation/handoff/redgreen-pre15
k="$1"; id="PRE-15.$k"; prev=""
if [ "$k" -gt 1 ]; then prev="PRE-15.$((k-1))"; fi
cd "$R" || exit 2
python3 -I "$S/apply.py" $id $prev check > "$H/apply-15.$k.log" 2>&1 || { echo "apply check failed"; cat "$H/apply-15.$k.log"; exit 1; }
python3 -I Scripts/step.py start $id >> "$H/apply-15.$k.log" 2>&1 || { echo "start refused"; tail -5 "$H/apply-15.$k.log"; exit 1; }
python3 -I "$S/apply.py" $id $prev write >> "$H/apply-15.$k.log" 2>&1 || { echo "apply failed"; exit 1; }
swift test --filter ZTronLPCoreTests.PresolveTests >> "$H/apply-15.$k.log" 2>&1
status=$?
echo "swift test exit $status" >> "$H/apply-15.$k.log"
grep -E "Test run with|error:|warning:" "$H/apply-15.$k.log" | tail -5
if [ $status -ne 0 ]; then echo "suite not green: step left open"; exit 1; fi
python3 -I Scripts/step.py done $id --filter ZTronLPCoreTests.PresolveTests --no-build; echo "done exit $?"
gzip -f "$H/apply-15.$k.log"
