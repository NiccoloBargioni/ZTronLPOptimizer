#!/bin/zsh
# apply_step.sh <k>: one step of group CUT-19 in the checkout: checks that the files it
# replaces are the ones it expects, then start, red run (the step's stub), green run (the
# step's final files), done. Logs go to handoff/redgreen-cut19/.
set -u
k=$1
S=/private/tmp/claude-501/s/102467468737/scratchpad
R=/Users/admin/Documents/ZTronLPOptimizer
H=$R/verification/implementation/handoff/redgreen-cut19
cd $R || exit 2
E=Sources/ZTronLPTestSupport/Enumeration.swift
M=Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift
C=Sources/ZTronLPBranchAndBound/Constants.swift
T=Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift
refuse() { echo "REFUSED: $1"; exit 3 }
expect() { cmp -s "$1" "$2" || refuse "$1 is not the file of the step before" }
constants_block() { # the checkout's Constants.swift is the scratch one less the 11 lines of step 5
  [ "$(diff $C $S/steps/19.5/final/$C | grep -c '^<')" = 0 ] && [ "$(diff $C $S/steps/19.5/final/$C | grep -c '^>')" = 11 ]
}
case $k in
  1) git diff --quiet HEAD -- $E || refuse "$E differs from HEAD"
     [ ! -e $M ] && [ ! -e $T ] || refuse "a new file is already there" ;;
  2) expect $E $S/steps/19.1/final/$E; expect $T $S/steps/19.1/final/$T; [ ! -e $M ] || refuse "$M is there" ;;
  3) expect $E $S/steps/19.2/final/$E; expect $T $S/steps/19.2/final/$T; [ ! -e $M ] || refuse "$M is there" ;;
  4) expect $M $S/steps/19.3/final/$M; expect $T $S/steps/19.3/final/$T ;;
  5) expect $M $S/steps/19.4/final/$M; expect $T $S/steps/19.4/final/$T
     constants_block || refuse "$C is not the file the block was written for" ;;
  6) expect $M $S/steps/19.5/final/$M; expect $T $S/steps/19.5/final/$T; expect $C $S/steps/19.5/final/$C ;;
  *) refuse "no step $k" ;;
esac
python3 -I Scripts/step.py start CUT-19.$k || exit 4
put() { (cd $1 && find . -type f) | while read f; do mkdir -p "$(dirname $f)"; cmp -s $1/$f $f || cp $1/$f $f; done }
run() {
  swift test --filter ZTronLPBranchAndBoundTests.MIRCutTests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $H/cut19.$k-$1.log
  local code=${pipestatus[1]}
  echo "$1: exit $code | $(grep -E 'Test run with|error:' $H/cut19.$k-$1.log | head -3 | cut -c1-220)"
  return $code
}
put $S/steps/19.$k/final
put $S/steps/19.$k/stub
run red; red=$?
grep -q "Test run with" $H/cut19.$k-red.log || { echo "NOT DONE: the red run did not get to the tests"; exit 5; }
put $S/steps/19.$k/final
run green; green=$?
if [ $red != 0 ] && [ $green = 0 ]; then
  python3 -I Scripts/step.py done CUT-19.$k --no-build; echo "done: exit $?"
else
  echo "NOT DONE: red exit $red, green exit $green"
fi
echo "failed tests of the red run: $(grep -c '^✘ Test .* failed' $H/cut19.$k-red.log)"
tail -2 verification/implementation/STEPS.jsonl | cut -c1-200
