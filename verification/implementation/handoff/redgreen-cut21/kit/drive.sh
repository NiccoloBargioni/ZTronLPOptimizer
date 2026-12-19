#!/bin/zsh
# drive.sh <k>...: steps of CUT-21 in the checkout, each after the review of the step before is
# recorded with 0 fixed (the reviews read the steps' own cuts, kit/steps: the same bytes, checked
# here against the checkout before the record). Stops when a step is not done or ran past the
# step limit of 480 s.
set -u
S=/private/tmp/claude-501/s/522799068946/scratchpad
R=/Users/admin/Documents/ZTronLPOptimizer
cd $R || exit 2
typeset -A findings; findings=(1 8 2 4 3 5 4 3 5 4)
files=(Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift Sources/ZTronLPBranchAndBound/Constants.swift Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift)
same() { for f in $files; do cmp -s $f $S/review/21.$1/after/$f || { echo "the checkout's $f is not what the review of 21.$1 read"; return 1; }; done }
for k in "$@"; do
  prev=$((k - 1))
  same $prev || exit 3
  python3 -I Scripts/step.py review CUT-21.$prev --by "Opus 5.5" --effort high --findings ${findings[$prev]} --fixed 0 || exit 3
  zsh $S/kit/apply_step.sh $k 2>&1 | grep -E "^(red|green|done|NOT DONE|REFUSED|CUT-21|failed tests)" | cut -c1-220
  grep -q '"step": "CUT-21.'$k'", "event": "done"' verification/implementation/STEPS.jsonl || { echo "step $k not done: stopping"; exit 5; }
  secs=$(python3 -I -c "
import json
for l in open('verification/implementation/STEPS.jsonl'):
    e = json.loads(l)
    if e.get('step') == 'CUT-21.$k' and e.get('event') == 'done': s = e['seconds']
print(s)")
  echo "step $k: $secs s"
  [ $secs -le 480 ] || { echo "step $k ran past the limit: stopping"; exit 6; }
done
echo "drive: $@ applied"
