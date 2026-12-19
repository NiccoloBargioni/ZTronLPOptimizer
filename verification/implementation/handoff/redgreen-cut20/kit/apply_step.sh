#!/bin/zsh
# apply_step.sh <k>: one step of group CUT-20 in the checkout. Checks that every file the step
# writes is, in the checkout, the file of the step before (for the files the group shares with
# other work: that the checkout's file is the scratch baseline's), then start, red run (the
# step's stub), green run (the step's final files), done. Logs go to handoff/redgreen-cut20/.
set -u
k=$1
S=/private/tmp/claude-501/s/600476338267/scratchpad
R=/Users/admin/Documents/ZTronLPOptimizer
H=$R/verification/implementation/handoff/redgreen-cut20
mkdir -p $H
cd $R || exit 2
refuse() { echo "REFUSED: $1"; exit 3 }
prev=$S/kit/steps/20.$((k - 1))/final
[ $k = 1 ] && prev=$S/kit/base
# Every file of the step must be, in the checkout, what the step before left (or the baseline).
(cd $S/kit/steps/20.$k/final && find . -type f | sed 's|^\./||') | while read f; do
  if [ -e $prev/$f ]; then expected=$prev/$f; else expected=$S/kit/base/$f; fi
  cmp -s $f $expected || { echo "REFUSED: $f is not the file the step was written for"; exit 3 }
done || exit 3
python3 -I Scripts/step.py start CUT-20.$k || exit 4
put() { (cd $1 && find . -type f) | while read f; do mkdir -p "$(dirname $f)"; cmp -s $1/$f $f || cp $1/$f $f; done }
run() {
  swift test --filter ZTronLPBranchAndBoundTests.MIRCutTests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $H/cut20.$k-$1.log
  local code=${pipestatus[1]}
  echo "$1: exit $code | $(grep -E 'Test run with|error:' $H/cut20.$k-$1.log | head -3 | cut -c1-220)"
  return $code
}
put $S/kit/steps/20.$k/final
put $S/kit/steps/20.$k/stub
run red; red=$?
grep -q "Test run with" $H/cut20.$k-red.log || { echo "NOT DONE: the red run did not get to the tests"; exit 5; }
put $S/kit/steps/20.$k/final
run green; green=$?
if [ $red != 0 ] && [ $green = 0 ]; then
  python3 -I Scripts/step.py done CUT-20.$k --no-build; echo "done: exit $?"
else
  echo "NOT DONE: red exit $red, green exit $green"
fi
echo "failed tests of the red run: $(grep -c '^✘ Test .* failed' $H/cut20.$k-red.log); issues: $(grep -c '^✘ Test .* recorded an issue' $H/cut20.$k-red.log)"
tail -2 verification/implementation/STEPS.jsonl | cut -c1-200
