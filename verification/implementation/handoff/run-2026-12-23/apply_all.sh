#!/bin/zsh
# apply_all.sh [from-group]: the five groups built on 2026-12-22 into the checkout, kit by kit,
# with the step reviews recorded. Stops at the first step that is not done.
N=/private/tmp/claude-501/s/149215044765/scratchpad
R=/Users/admin/Documents/ZTronLPOptimizer
cd $R || exit 2
from=${1:-SPX-01}
step() { # dir group k filter
  local out; out=$(zsh $N/tools/apply_step.sh $N/$1 $2 $3 "$4" 2>&1)
  echo "$out" | grep -E "REFUSED|NOT DONE|^$2.$3:|done: exit|error" | cut -c1-200
  echo "$out" | grep -q "done: exit 0" || { echo "STOP at $2.$3 ($(date -u +%H:%M))"; exit 1 }
}
rev() { python3 -I Scripts/step.py review $1 --by "$2" --effort $3 --findings $4 --fixed 0 > /dev/null 2>&1; echo "  review $1: exit $?" }
group() { # dir group last filter findings...
  local d=$1 g=$2 last=$3 filter=$4; shift 4; local f=("$@")
  for k in $(seq 1 $last); do
    local fl=$filter
    [ $g = TRE-01 ] && [ $k = 7 ] && cp $N/tre01/base/Tests/ZTronLPBranchAndBoundTests/NodePropagationFindingTests.swift Tests/ZTronLPBranchAndBoundTests/
    [ $g = TRE-02 ] && [ $k = 5 ] && fl="$filter|ZTronLPCoreTests.PropagationTests"
    [ $g = MPR-04 ] && [ $k = 4 ] && fl="$filter|ZTronLPSimplexTests.DoubletonRoundTripTests"
    step $d $g $k "$fl"
    [ $k -le ${#f} ] && rev $g.$k "Opus 5.6" high $f[$k]
  done
  echo "GROUP $g applied ($(date -u +%H:%M))"
}
go=0
for spec in "spx01 SPX-01 7 ZTronLPSimplexTests.DualLoopTests 2 3 2 0 0 5" \
            "tre01 TRE-01 7 ZTronLPBranchAndBoundTests.NodePropagationTests 3 1 2 4 2 3" \
            "tre02 TRE-02 8 ZTronLPBranchAndBoundTests.DualProofTests 3 2 2 3 4 3 6" \
            "mpr03 MPR-03 7 ZTronLPCoreTests.PresolveMILPTests 3 3 5 7 7 6" \
            "mpr04 MPR-04 4 ZTronLPCoreTests.PresolveTests 4 4 5 6"; do
  set -- ${=spec}
  [ $2 = $from ] && go=1
  [ $go = 1 ] || continue
  group "$@" || exit 1
  [ $2 = SPX-01 ] && { python3 -I Scripts/step.py review SPX-01.7 --by "Fable 5.2" --effort xhigh --findings 2 --fixed 0 >/dev/null 2>&1; echo "  group review SPX-01.7: exit $?" }
done
python3 -I Scripts/step.py status | head -2
