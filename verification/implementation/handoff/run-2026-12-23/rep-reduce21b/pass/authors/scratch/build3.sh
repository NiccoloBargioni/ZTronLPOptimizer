#!/bin/zsh
# build 3: the repair with the switches, the tests as they go into the kit, the diagnosis
N=/private/tmp/claude-501/s/523035753280/scratchpad/run
S=$N/rep-reduce21b; PKG=$N/lane/pkg; L=$S/logs; B=$1
strip() { sed 's/\x1b\[[0-9;]*m//g'; }
cd $PKG
while ! zsh $N/tools/build_lock.sh take reduce21b; do sleep 5; done
echo "$B start $(date -u +%H:%M:%S) $(uptime)"
swift build --build-tests 2>&1 | strip > $L/$B.log
if grep -q "error:" $L/$B.log; then grep "error:" $L/$B.log | sort -u | head -40; echo "BUILD FAILED $(date -u +%H:%M:%S)"; zsh $N/tools/build_lock.sh release reduce21b; exit 1; fi
echo "$B done $(date -u +%H:%M:%S) $(uptime)"; grep "warning:" $L/$B.log | sort -u | head
T='ReducedAnswersThatStay|ReducedEndsFinding|SecondReducedRunTests|CoarseEndNote|ReducedEndsParts'
swift test --skip-build --filter "$T|OnePointThroughPrimalNodes" 2>&1 | strip > $L/$B-tests.log
grep "Test run with" $L/$B-tests.log; echo "red: $(zsh $N/tools/names.sh $L/$B-tests.log | tr '\n' ' ')"
grep "recorded an issue" $L/$B-tests.log | cut -c1-300 | sort -u | head -20
for m in note-never note-always after-a-limit after-optimal lost-point worse-point contradiction as-reduced no-singleton-note; do
  ZZ_MUTANT=$m swift test --skip-build --filter "$T" 2>&1 | strip > $L/$B-mutant-$m.log
  echo "$m: $(zsh $N/tools/names.sh $L/$B-mutant-$m.log | tr '\n' ' ')"
done
for from in 0 122400; do for m in note-never -; do
  echo "sample $from, $m: start $(date -u +%H:%M:%S) $(uptime)"
  { time (ZZ_MUTANT=$m ZZ_FROM=$from ZZ_PER=5100 swift test --skip-build --filter 'zzTheFamilyBehindReduce' 2>&1 | strip > $L/$B-zz-$from-$m.log) ; } 2>&1 | tail -1
  grep "Test run with 1 test" $L/$B-zz-$from-$m.log
done; done
echo "samples done $(date -u +%H:%M:%S) $(uptime)"
zsh $N/tools/build_lock.sh release reduce21b
