#!/bin/zsh
# build 5: the kit's final sources and tests (the diagnosis beside them): its tests, then the family behind .reduce whole, both samples, both engines on every seed
N=/private/tmp/claude-501/s/523035753280/scratchpad/run
S=$N/rep-reduce21b; PKG=$N/lane/pkg; L=$S/logs; B=build-5
X=/Applications/Xcode.app/Contents/Developer
H=$X/Toolchains/XcodeDefault.xctoolchain/usr/libexec/swift/pm/swiftpm-testing-helper
P=$PKG/.build/out/Products/Debug; T=$P/ZTronLPOptimizerTests.xctest/Contents/MacOS/ZTronLPOptimizerTests
strip() { sed 's/\x1b\[[0-9;]*m//g'; }
cd $PKG
while ! zsh $N/tools/build_lock.sh take reduce21b; do sleep 5; done
echo "$B start $(date -u +%H:%M:%S) $(uptime)"
swift build --build-tests 2>&1 | strip > $L/$B.log
if grep -q "error:" $L/$B.log; then grep "error:" $L/$B.log | sort -u | head -40; echo "BUILD FAILED $(date -u +%H:%M:%S)"; zsh $N/tools/build_lock.sh release reduce21b; exit 1; fi
echo "$B done $(date -u +%H:%M:%S) $(uptime)"; echo "warnings: $(grep -c 'warning:' $L/$B.log)"
swift test --skip-build --filter 'ReducedAnswersThatStay|ReducedEndsFinding|SecondReducedRunTests|CoarseEndNote|ReducedEndsParts|OnePointThroughPrimalNodes' 2>&1 | strip > $L/$B-tests.log
grep "Test run with" $L/$B-tests.log; echo "red: $(zsh $N/tools/names.sh $L/$B-tests.log | tr '\n' ' ')"
grep "recorded an issue" $L/$B-tests.log | cut -c1-400 | sort -u | head -20
echo "tests done $(date -u +%H:%M:%S)"
for from in 0 122400; do
  u0=$(uptime | sed 's/.*averages*: //')
  /usr/bin/time /usr/bin/env DYLD_FRAMEWORK_PATH=$X/Platforms/MacOSX.platform/Developer/Library/Frameworks:$X/Platforms/MacOSX.platform/Developer/Library/PrivateFrameworks \
    DYLD_LIBRARY_PATH=$P:$X/Platforms/MacOSX.platform/Developer/usr/lib ZZ_FROM=$from ZZ_PER=5100 \
    $H --test-bundle-path $T --filter zzTheFamilyBehindReduce $T --testing-library swift-testing > $L/final-zz-$from.log 2> $L/final-zz-$from.err
  echo "family $from: $(grep -c '@@Q' $L/final-zz-$from.log) models, $(grep -E ' real ' $L/final-zz-$from.err | tr -s ' '), load $u0 to $(uptime | sed 's/.*averages*: //')"
done
zsh $N/tools/build_lock.sh release reduce21b
for from in 0 122400; do echo "== $from"; python3 $S/authors/scratch/same.py $L/zz-reduce-before-$from.log $L/final-zz-$from.log | cut -c1-400; done
echo "all done $(date -u +%H:%M:%S)"
