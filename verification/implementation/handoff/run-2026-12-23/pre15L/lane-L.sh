#!/bin/zsh
# lane-L.sh [folder of the lists of before] (2026-12-25): the default reading of near multiples among duplicate
# columns (rule P8) turned to `.left` in the second lane, one task:
#   0. the lane brought up to the checkout (Sources, Tests, Package.swift; the README, the specification, the folder
#      of proofs and the scripts too, which tests read), no diagnostic file in the way;
#   1. the default turned in the lane's Presolve.swift (one line), the two probe files copied in, one build, and the
#      lane's release runner built from the same sources (tests of the integration target compare it with the library);
#   2. the probes run (each reading is named in them, so their lines do not depend on the default), analysed;
#   3. the probe files taken out of the lane;
#   4. the filter of the suites on near multiples, then every whole-target list against the lists of before.
# Nothing is written into the checkout. The lane keeps the turned default at the end (the kit is made from it).
R=/Users/admin/Documents/ZTronLPOptimizer
P=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
N=/private/tmp/claude-501/s/149215044765/scratchpad; W=/private/tmp/claude-501/s/509051758066/scratchpad
L=$N/tools/build_lock.sh; NAME=sess-low2; O=$W/pre15L
BEFORE=${1:-$R/verification/implementation/handoff/run-2026-12-23/pre15c/lists}
F='RoundedCostRepair|RepairPRE15|NearMultiple|ReviewPRE15Group|PRE15|PRE16|DuplicateColumn|PresolveReviewFinding|netlib|Netlib|miplib3'
cd $P || exit 2
zz=($P/Tests/*/ZZ*(N)); [ ${#zz} -eq 0 ] || { echo "a diagnostic file is in the way: $zz"; exit 3 }
echo "start-lane-L $(date -u +%H:%M:%S) UTC; lists of before: $BEFORE"
build() { # $1 = tag
  while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
  local t0=$(date +%s)
  swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $O/build-$1.log
  zsh $L release $NAME > /dev/null 2>&1
  if grep -q "error:" $O/build-$1.log; then grep -E "error:" $O/build-$1.log | sort -u | head -12 | cut -c1-300; echo "BUILD FAILED ($1)"; return 1; fi
  echo "built $1 in $(( $(date +%s) - t0 )) s [$(date -u +%H:%M:%S)]"
}
run() { # $1 = name, then the arguments of swift test; in the lane
  local name=$1; shift
  while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
  local t1=$(date +%s)
  swift test --skip-build "$@" 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $O/$name.log
  zsh $L release $NAME > /dev/null 2>&1
  zsh $N/tools/names.sh $O/$name.log | sort -u > $O/$name-names.txt
  echo "$name: $(grep -E 'Test run with' $O/$name.log | tail -1 | cut -c3-100) | red names $(grep -c . $O/$name-names.txt) [$(( $(date +%s) - t1 )) s, $(date -u +%H:%M:%S)]"
}
# 0. the lane is the checkout
for d in Sources Tests; do rsync -a --delete --exclude .DS_Store $R/$d/ $P/$d/; done
cp $R/Package.swift $P/Package.swift
cp $R/README.md $R/SPECIFICATION-v0.2.md $P/
mkdir -p $P/verification/lean
rsync -a --delete --exclude .DS_Store $R/verification/lean/ $P/verification/lean/
rsync -a --exclude .build --exclude __pycache__ --exclude .DS_Store $R/Scripts/ $P/Scripts/
d=$( ( diff -rq $R/Sources $P/Sources; diff -rq $R/Tests $P/Tests ) | grep -v DS_Store )
[ -z "$d" ] || { echo "STOPPED: the lane is not the checkout:"; echo "$d" | head -12; exit 4 }
# 1. the default turned, the probes in
python3 -I - $P/Sources/ZTronLPCore/Model/Presolve.swift <<'PY' || { echo "THE DEFAULT WAS NOT TURNED"; exit 6 }
import io, sys
p = sys.argv[1]
s = io.open(p, encoding='utf-8').read()
old = '            nearDuplicateColumns: NearDuplicateColumns = .acceptedInsideRange,\n'
assert s.count(old) == 1
io.open(p, 'w', encoding='utf-8').write(s.replace(old, '            nearDuplicateColumns: NearDuplicateColumns = .left,\n'))
PY
cp $O/probe/ZZLeftProbeSimplexTests.swift $P/Tests/ZTronLPSimplexTests/
cp $O/probe/ZZLeftProbeInteriorPointTests.swift $P/Tests/ZTronLPInteriorPointTests/
out() { rm -f $P/Tests/ZTronLPSimplexTests/ZZLeftProbeSimplexTests.swift $P/Tests/ZTronLPInteriorPointTests/ZZLeftProbeInteriorPointTests.swift }
trap out EXIT INT TERM
build turned || exit 5
while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
t0=$(date +%s)
( cd $P/Scripts/miplib && swift build -c release 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $O/build-runner.log )
zsh $L release $NAME > /dev/null 2>&1
if grep -q "error:" $O/build-runner.log; then grep -E "error:" $O/build-runner.log | sort -u | head -8; echo "RUNNER BUILD FAILED (the runner tests of the integration target will say so)"; else echo "release runner of the lane built in $(( $(date +%s) - t0 )) s [$(date -u +%H:%M:%S)]"; fi
# 2. the probes
run probe-simplex --filter 'ZZLeftProbeSimplexTests'
run probe-interior --filter 'ZZLeftProbeInteriorPointTests'
grep -h -E "^LEFT" $O/probe-simplex.log > $O/left-simplex.tsv
grep -h -E "^LEFT" $O/probe-interior.log > $O/left-interior.tsv
echo "probe lines: $(grep -c . $O/left-simplex.tsv) of the simplex, $(grep -c . $O/left-interior.tsv) of the interior point"
python3 -I $O/analyse-left.py $O/left-simplex.tsv $O/left-interior.tsv > $O/analysis.txt 2>&1
head -150 $O/analysis.txt | cut -c1-420
# 3. the probe files out
out
zz=($P/Tests/*/ZZ*(N)); [ ${#zz} -eq 0 ] && echo "the probe files are out of the lane"
sleep 10
# 4. the filter, then the lists (the built bundles still hold the probes: skipped by name)
S=(--skip ZZLeftProbe)
run l-filter $S --filter "$F"
echo "   red in the filter: $(tr '\n' ' ' < $O/l-filter-names.txt)"
grep -E "recorded an issue" $O/l-filter.log | sed 's/^[^T]*Test //' | cut -c1-300 | sort -u | head -60
sleep 10
run whole-Simplex $S --filter 'ZTronLPSimplexTests\.'; sleep 20
run whole-Core $S --filter 'ZTronLPCoreTests\.'; sleep 20
run whole-InteriorPoint $S --filter 'ZTronLPInteriorPointTests\.'; sleep 20
k=0
for part in '[A-E]' '[F-N]' '([O-QS-Z]|[a-z_])' 'Review[A-M]' 'Review[N-Z0-9]' 'R(?!eview)'; do
  k=$(( k + 1 ))
  run whole-bb$k $S --skip ReviewSPX01GroupSearch --skip SimplexOlderFinding --filter "ZTronLPBranchAndBoundTests\\.$part"; sleep 20
done
cat $O/whole-bb[1-6]-names.txt | sort -u > $O/whole-bb-names.txt
run whole-Optimizer $S --filter 'ZTronLPOptimizerTests\.'; sleep 20
for T in CPSAT Integration; do run whole-$T $S --filter "ZTronLP${T}Tests\\."; sleep 20; done
run whole-pins $S --filter 'ReviewSPX01GroupSearch|HandedOnEnds'; sleep 20
for T in Conditioning Liveness Numerics TestSupport; do run whole-$T $S --filter "ZTronLP${T}Tests\\."; sleep 20; done
echo "LISTS DONE $(date -u +%H:%M:%S)"
{
echo "The lane with the default of nearDuplicateColumns turned to .left (lists of $(date -u +%Y-%m-%d), lane-L.sh) against the lists of before ($BEFORE)."
for name in Simplex Core InteriorPoint bb Optimizer CPSAT Integration pins Conditioning Liveness Numerics TestSupport; do
  a=$BEFORE/whole-$name-names.txt; b=$O/whole-$name-names.txt
  [ -f $a ] || { echo "$name: no list of before"; continue }
  echo "$name: before ($(grep -c . $a) names) -> turned ($(grep -c . $b))"
  echo "   GONE ($(comm -23 $a $b | grep -c .)): $(comm -23 $a $b | tr '\n' ' ')"
  echo "   NEW ($(comm -13 $a $b | grep -c .)): $(comm -13 $a $b | tr '\n' ' ')"
done
} | tee $O/compare-with-before.txt
echo "the lane keeps the turned default; done-lane-L $(date -u +%H:%M:%S) UTC"
