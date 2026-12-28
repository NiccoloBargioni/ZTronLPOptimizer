#!/bin/zsh
N=/private/tmp/claude-501/s/523035753280/scratchpad/run
S=$N/rep-reduce21; PKG=$N/lane/pkg; L=$S/logs
cd $PKG
while ! zsh $N/tools/build_lock.sh take reduce21; do sleep 5; done
echo "build 2 start $(date -u +%H:%M:%S) $(uptime)"
swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $L/build-2.log
if grep -q "error:" $L/build-2.log; then grep "error:" $L/build-2.log | sort -u | head -20; echo "BUILD FAILED $(date -u +%H:%M:%S)"; zsh $N/tools/build_lock.sh release reduce21; exit 1; fi
echo "build 2 done $(date -u +%H:%M:%S) $(uptime)"
ZZ_NAMED=94423,78427,5911,s256,s322,s0,s1,s3,57091,68983,81379,114211,80326,45679,73939 ZZ_LIMITS=1e-9:1,1e-9:2 swift test --skip-build --filter 'theEndsOfTheModelsNamed' 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $L/zz-named-3.log
echo "named done $(date -u +%H:%M:%S)"
ZZ_SIBLINGS=1 ZZ_LIMITS=1e-9:1,1e-9:2,1e-9:1:c,1e-8:1,1e-7:1 swift test --skip-build --filter 'ZZReduceDiagnosis.*theSiblings' 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $L/zz-siblings-2.log
echo "siblings done $(date -u +%H:%M:%S)"; grep "@@S" $L/zz-siblings-2.log
ZZ_FAMILY=5100 ZZ_LIMITS=1e-9:1,1e-9:2,1e-9:1:c,1e-8:1 swift test --skip-build --filter 'ZZReduceDiagnosis.*theFamily' 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $L/zz-family-2.log
echo "family done $(date -u +%H:%M:%S) $(uptime)"; grep "@@P" $L/zz-family-2.log | cut -c1-220 | head -3
zsh $N/tools/build_lock.sh release reduce21
