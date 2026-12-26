#!/bin/zsh
# apply_def04_swift.sh <k>: step DEF-04.9 or DEF-04.10 (the final check in the search and in the
# portfolio) into the checkout. Step 9: BranchAndBound.swift and Constants.swift of the search are
# the three-way result of the checkout (which holds today's repairs), the group's base and kit 9
# (git merge-file, checked for no conflict); FinalCheck.swift and its tests are the kit's. Step 10:
# the kit's files (FinalCheck.swift, Portfolio.swift, the two test files); the two merged files
# are the same in kits 9 and 10.
N=/private/tmp/claude-501/s/149215044765/scratchpad; S=$N/def04
R=/Users/admin/Documents/ZTronLPOptimizer; H=$R/verification/implementation/handoff/redgreen-def-04
W=/private/tmp/claude-501/s/509051758066/scratchpad/def04-apply/merge-now
k=$1; K=$S/kits/DEF-04.$k; mkdir -p $H $W; cd $R || exit 2
B=Sources/ZTronLPBranchAndBound
if [ $k = 9 ]; then
  for f in $B/BranchAndBound.swift $B/Constants.swift; do
    mkdir -p $W/$(dirname $f); git merge-file -p $f $S/base/$f $K/$f > $W/$f || { echo "REFUSED: $f does not merge"; exit 3; }
    grep -q '^<<<<<<<\|^>>>>>>>' $W/$f && { echo "REFUSED: conflict markers in $f"; exit 3; }
  done
  for f in $B/FinalCheck.swift Tests/ZTronLPBranchAndBoundTests/FinalCheckTests.swift; do [ ! -e $f ] || { echo "REFUSED: $f is already there"; exit 3; }; done
  filter="FinalCheckTests"
else
  P=$S/kits/DEF-04.9
  for f in $B/FinalCheck.swift Tests/ZTronLPBranchAndBoundTests/FinalCheckTests.swift; do cmp -s $f $P/$f || { echo "REFUSED: $f is not the file of step 9"; exit 3; }; done
  cmp -s Sources/ZTronLPOptimizer/Portfolio.swift $S/base/Sources/ZTronLPOptimizer/Portfolio.swift || { echo "REFUSED: Portfolio.swift is not the base's"; exit 3; }
  for f in $B/BranchAndBound.swift $B/Constants.swift; do cmp -s $K/$f $P/$f || { echo "REFUSED: $f differs between kits 9 and 10"; exit 3; }; done
  [ ! -e Tests/ZTronLPOptimizerTests/PortfolioFinalCheckTests.swift ] || { echo "REFUSED: PortfolioFinalCheckTests.swift is already there"; exit 3; }
  filter="FinalCheckTests|PortfolioFinalCheckTests"
fi
python3 -I Scripts/step.py start DEF-04.$k > /dev/null || exit 4
if [ $k = 9 ]; then
  for f in $B/BranchAndBound.swift $B/Constants.swift; do cp $W/$f $f; echo "merged $f"; done
  for f in $B/FinalCheck.swift Tests/ZTronLPBranchAndBoundTests/FinalCheckTests.swift; do cp $K/$f $f; echo "copied $f"; done
else
  for f in $B/FinalCheck.swift Tests/ZTronLPBranchAndBoundTests/FinalCheckTests.swift Sources/ZTronLPOptimizer/Portfolio.swift Tests/ZTronLPOptimizerTests/PortfolioFinalCheckTests.swift; do cp $K/$f $f; echo "copied $f"; done
fi
t0=$(date +%s); swift build --build-tests 2>&1 | tail -8 > $H/checkout-DEF-04.$k-build.log; e=${pipestatus[1]}; echo "build exit $e after $(( $(date +%s) - t0 )) s"
[ $e = 0 ] || { echo "STOP at DEF-04.$k: the checkout does not build"; grep -E "error:" $H/checkout-DEF-04.$k-build.log | head -5; exit 1; }
swift test --skip-build --filter "$filter" 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $H/checkout-DEF-04.$k.log
last=$(grep -E "Test run with" $H/checkout-DEF-04.$k.log | tail -1); echo "DEF-04.$k: $last"
case "$last" in
  *passed*) python3 -I Scripts/step.py done DEF-04.$k --no-build | tail -1 | cut -c1-80 ;;
  *) echo "STOP at DEF-04.$k: the filter run did not pass"; grep -E "✘" $H/checkout-DEF-04.$k.log | head -6 | cut -c1-200; exit 1 ;;
esac
