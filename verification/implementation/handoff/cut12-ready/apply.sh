#!/bin/zsh
# Applies steps of group CUT-12 to the checkout, with the cut tests after each.
# usage: apply.sh 1 2 3 4 5 6 ; then step.py review ; then apply.sh review
set -e
K=${0:A:h}; R=${K:h:h:h:h}; H=$R/verification/implementation/handoff/redgreen-cut12
cd $R
for k in "$@"; do
  [ $k = review ] || python3 -I Scripts/step.py start CUT-12.$k
  python3 -I $K/build.py $k $R
  n=$k; [ $k = review ] && n=7
  swift test --filter ZTronLPBranchAndBoundTests.CutTests > $H/cut12.$n-checkout-green.log 2>&1 || { tail -30 $H/cut12.$n-checkout-green.log; exit 1 }
  grep "Test run with" $H/cut12.$n-checkout-green.log
  [ $k = review ] || python3 -I Scripts/step.py done CUT-12.$k --filter CutTests --no-build
done
