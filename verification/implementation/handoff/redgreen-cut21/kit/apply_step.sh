#!/bin/zsh
# apply_step.sh <k>: one step of group CUT-21 in the checkout. Checks that every file the step
# writes is, in the checkout, the file of the step before (for the first step that writes it:
# the baseline the kit was cut from), then start, red run (the step's stub), green run (the
# step's final files), done. Logs go to handoff/redgreen-cut21/. Step 6 writes a test alone:
# its red run is against step 4's aggregate without the row's right-hand side.
set -u
k=$1
S=/private/tmp/claude-501/s/522799068946/scratchpad
R=/Users/admin/Documents/ZTronLPOptimizer
H=$R/verification/implementation/handoff/redgreen-cut21
mkdir -p $H
cd $R || exit 2
# What the checkout must hold for file f before step k: the latest earlier step's final, else the baseline.
expected() {
  local f=$1 j=$((k - 1))
  while [ $j -ge 1 ]; do
    [ -e $S/kit/steps/21.$j/final/$f ] && { echo $S/kit/steps/21.$j/final/$f; return; }
    j=$((j - 1))
  done
  echo $S/kit/base/$f
}
{ (cd $S/kit/steps/21.$k/final && find . -type f | sed 's|^\./||'); (cd $S/kit/steps/21.$k/stub && find . -type f | sed 's|^\./||') } | sort -u | while read f; do
  cmp -s $f $(expected $f) || { echo "REFUSED: $f is not the file the step was written for"; exit 3 }
done || exit 3
python3 -I Scripts/step.py start CUT-21.$k || exit 4
put() { (cd $1 && find . -type f) | while read f; do mkdir -p "$(dirname $f)"; cmp -s $1/$f $f || cp $1/$f $f; done }
run() {
  swift test --filter ZTronLPBranchAndBoundTests.MIRCutTests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $H/cut21.$k-$1.log
  local code=${pipestatus[1]}
  echo "$1: exit $code | $(grep -E 'Test run with|error:' $H/cut21.$k-$1.log | head -3 | cut -c1-220)"
  return $code
}
put $S/kit/steps/21.$k/final
put $S/kit/steps/21.$k/stub
run red; red=$?
grep -q "Test run with" $H/cut21.$k-red.log || { echo "NOT DONE: the red run did not get to the tests"; exit 5; }
# Back to the step's final files: the stub's file is the final one of this step or of an earlier one.
(cd $S/kit/steps/21.$k/stub && find . -type f | sed 's|^\./||') | while read f; do
  if [ -e $S/kit/steps/21.$k/final/$f ]; then cp $S/kit/steps/21.$k/final/$f $f; else cp $(expected $f) $f; fi
done
put $S/kit/steps/21.$k/final
run green; green=$?
if [ $red != 0 ] && [ $green = 0 ]; then
  python3 -I Scripts/step.py done CUT-21.$k --no-build; echo "done: exit $?"
else
  echo "NOT DONE: red exit $red, green exit $green"
fi
echo "failed tests of the red run: $(grep -c '^✘ Test .* failed' $H/cut21.$k-red.log); issues: $(grep -c '^✘ Test .* recorded an issue' $H/cut21.$k-red.log)"
tail -2 verification/implementation/STEPS.jsonl | cut -c1-200
