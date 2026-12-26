#!/bin/zsh
# apply_def00.sh: group DEF-00's six kits into the checkout, step by step.
N=/private/tmp/claude-501/s/149215044765/scratchpad
R=/Users/admin/Documents/ZTronLPOptimizer
cd $R || exit 2
C=ZTronLPCoreTests.DefenseRecordTests; X=ZTronLPSimplexTests.DefenseRecordSimplexTests; T=ZTronLPBranchAndBoundTests.DefenseRecordSearchTests
for k in 1 2 3 4 5 6; do
  case $k in 5) f="$C|$X";; 6) f="$C|$X|$T";; *) f=$C;; esac
  out=$(zsh $N/tools/apply_step.sh $N/def00 DEF-00 $k "$f" 2>&1)
  echo "$out" | grep -E "REFUSED|NOT DONE|^DEF-00.$k:|done: exit|error" | cut -c1-200
  echo "$out" | grep -q "done: exit 0" || { echo "STOP at DEF-00.$k ($(date -u +%H:%M))"; exit 1 }
done
echo "GROUP DEF-00 applied ($(date -u +%H:%M))"
python3 -I Scripts/step.py status | head -2
