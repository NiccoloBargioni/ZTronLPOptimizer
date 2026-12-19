#!/bin/zsh
# drive.sh: steps 3 to 6 of CUT-20 in the checkout, each after the review of the step before is
# recorded (the reviews ran on the same bytes, from kit/steps) and its row amended.
set -u
S=/private/tmp/claude-501/s/600476338267/scratchpad
R=/Users/admin/Documents/ZTronLPOptimizer
H=$R/verification/implementation/handoff/redgreen-cut20
A=$R/verification/implementation/handoff/amendments
cd $R || exit 2
typeset -A findings; findings=(2 5 3 4 4 6 5 4)
counts() {  # "<issues> issues in <failing> tests of <total>" of a step's red run
  local log=$H/cut20.$1-red.log
  local total=$(grep -E "Test run with" $log | sed -E 's/.*with ([0-9]+) tests.*/\1/')
  local issues=$(grep -E "Test run with" $log | sed -E 's/.*with ([0-9,]+) issues.*/\1/')
  local failing=$(grep -cE "^✘ Test [A-Za-z_]+\(\) failed" $log)
  echo "$issues issues in $failing tests of $total"
}
green() { grep -E "Test run with" $H/cut20.$1-green.log | sed -E 's/.*with ([0-9]+) tests.*/\1 of \1 pass/' }
seconds() { python3 -I -c "
import json
for l in open('verification/implementation/STEPS.jsonl'):
    e = json.loads(l)
    if e.get('step') == 'CUT-20.$1' and e.get('event') == 'done': s = e['seconds']
print(s)" }
amend() {
  python3 -I $S/kit/make_amend.py $1 "$(counts $1)" "$(seconds $1)" "$(green $1)" > /dev/null || return 1
  python3 -I $A/amend_step.py $A/amend_cut20_$1_built.json write
}
for k in "$@"; do
  prev=$((k - 1))
  python3 -I Scripts/step.py review CUT-20.$prev --by "Opus 5.5" --effort high --findings ${findings[$prev]} --fixed 0 || exit 3
  if [ $prev -le 4 ]; then amend $prev || { echo "amendment of $prev failed"; exit 4; }; fi
  zsh $S/kit/apply_step.sh $k 2>&1 | grep -E "^(red|green|done|NOT DONE|REFUSED|CUT-20)" | cut -c1-200
  grep -q '"step": "CUT-20.'$k'", "event": "done"' verification/implementation/STEPS.jsonl || { echo "step $k not done: stopping"; exit 5; }
done
echo "drive: $@ applied"
