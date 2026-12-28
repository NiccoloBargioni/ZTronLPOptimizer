#!/bin/zsh
N=/private/tmp/claude-501/s/523035753280/scratchpad/run
S=$N/rep-reduce21; PKG=$N/lane/pkg; L=$S/logs
strip() { sed 's/\x1b\[[0-9;]*m//g'; }
cd $PKG
while ! zsh $N/tools/build_lock.sh take reduce21; do sleep 5; done
echo "build 3 start $(date -u +%H:%M:%S) $(uptime)"
swift build --build-tests 2>&1 | strip > $L/build-3.log
if grep -q "error:" $L/build-3.log; then grep "error:" $L/build-3.log | sort -u | head -20; echo "BUILD FAILED $(date -u +%H:%M:%S)"; zsh $N/tools/build_lock.sh release reduce21; exit 1; fi
echo "build 3 done $(date -u +%H:%M:%S) $(uptime)"; grep "warning:" $L/build-3.log | sort -u | head
swift test --skip-build --filter 'OpenEnds|ReducedEnds' 2>&1 | strip > $L/b3-ends.log
echo "ends done $(date -u +%H:%M:%S)"; grep "Test run with\|^ends as\|^behind large\|^the point\|^pinned" $L/b3-ends.log; zsh $N/tools/names.sh $L/b3-ends.log
ZZ_OTHERS=1 swift test --skip-build --filter 'ZZReduceDiagnosis.*theOtherSiblings' 2>&1 | strip > $L/b3-others.log
ZZ_MUTANT=fix-out ZZ_OTHERS=1 swift test --skip-build --filter 'ZZReduceDiagnosis.*theOtherSiblings' 2>&1 | strip > $L/b3-others-out.log
echo "others done $(date -u +%H:%M:%S)"
ZZ_NAMED=94423,78427,5911,57091,68983,81379,114211,80326,45679,73939,69688,58531 ZZ_LIMITS=1:1 swift test --skip-build --filter 'theEndsOfTheModelsNamed' 2>&1 | strip > $L/b3-named.log
echo "named done $(date -u +%H:%M:%S)"
zsh $N/tools/build_lock.sh release reduce21
