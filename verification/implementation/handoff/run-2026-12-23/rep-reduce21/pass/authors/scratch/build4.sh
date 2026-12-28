#!/bin/zsh
N=/private/tmp/claude-501/s/523035753280/scratchpad/run
S=$N/rep-reduce21; PKG=$N/lane/pkg; L=$S/logs
strip() { sed 's/\x1b\[[0-9;]*m//g'; }
cd $PKG; mkdir -p $L/mutants-4
while ! zsh $N/tools/build_lock.sh take reduce21; do sleep 5; done
echo "build 4 start $(date -u +%H:%M:%S) $(uptime)"
swift build --build-tests 2>&1 | strip > $L/build-4.log
if grep -q "error:" $L/build-4.log; then grep "error:" $L/build-4.log | sort -u | head -20; echo "BUILD FAILED $(date -u +%H:%M:%S)"; zsh $N/tools/build_lock.sh release reduce21; exit 1; fi
echo "build 4 done $(date -u +%H:%M:%S) $(uptime)"; grep "warning:" $L/build-4.log | sort -u | head
swift test --skip-build --filter 'OpenEnds|ReducedEnds' 2>&1 | strip > $L/b4-ends.log
echo "ends done $(date -u +%H:%M:%S)"; grep "Test run with\|^ends as\|^behind large\|^the point\|^pinned\|^a forcing" $L/b4-ends.log; zsh $N/tools/names.sh $L/b4-ends.log
for m in "" forcing-bounds fix-out; do
ZZ_MUTANT=$m ZZ_OTHERS=1 swift test --skip-build --filter 'ZZReduceDiagnosis.*theOtherSiblings' 2>&1 | strip > $L/b4-others-${m:-none}.log
echo "others $m"; grep "@@O" $L/b4-others-${m:-none}.log | grep -v ": \[:\] off 0 refused 0" | cut -c1-300
done
for m in fix-out every-end run-half beyond worth meet-always meet-units meet-tolerance engine-known cap kept upward inherited near run-side side-half terms-half own-half moved-side carry placed-distance placed-nothing dominated-distance duplicate-distance forced-distance forcing-bounds forcing-near; do
  ZZ_MUTANT=$m swift test --skip-build --filter 'OpenEnds|ReducedEnds' 2>&1 | strip > $L/mutants-4/$m.log
  echo "== $m: $(zsh $N/tools/names.sh $L/mutants-4/$m.log | tr '\n' ' ')"
done
echo "mutants done $(date -u +%H:%M:%S)"
MPR03_DUMP=1 MPR03_PER=5100 swift test --skip-build --filter 'withTheRuleTheSearchAnswersWhatItAnswersWithoutIt' 2>&1 | strip > $L/fam-b4.log
echo "family done $(date -u +%H:%M:%S) $(uptime)"; grep "Test run with" $L/fam-b4.log
zsh $N/tools/build_lock.sh release reduce21
