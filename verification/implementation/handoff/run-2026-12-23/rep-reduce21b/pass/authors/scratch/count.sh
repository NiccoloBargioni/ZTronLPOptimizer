#!/bin/zsh
# count.sh <label>: the instructions that the family behind .reduce takes (a third of each sample, both engines, one after the other in one process),
# from the products as they are built; the lock is held by the caller
N=/private/tmp/claude-501/s/523035753280/scratchpad/run
S=$N/rep-reduce21b; PKG=$N/lane/pkg; L=$S/logs
X=/Applications/Xcode.app/Contents/Developer
H=$X/Toolchains/XcodeDefault.xctoolchain/usr/libexec/swift/pm/swiftpm-testing-helper
P=$PKG/.build/out/Products/Debug; T=$P/ZTronLPOptimizerTests.xctest/Contents/MacOS/ZTronLPOptimizerTests
cd $PKG
for from in 0 122400; do
  /usr/bin/time -l /usr/bin/env DYLD_FRAMEWORK_PATH=$X/Platforms/MacOSX.platform/Developer/Library/Frameworks:$X/Platforms/MacOSX.platform/Developer/Library/PrivateFrameworks \
    DYLD_LIBRARY_PATH=$P:$X/Platforms/MacOSX.platform/Developer/usr/lib ZZ_FROM=$from ZZ_PER=1700 \
    $H --test-bundle-path $T --filter zzTheFamilyBehindReduce $T --testing-library swift-testing > $L/count-$1-$from.log 2> $L/count-$1-$from.err
  echo "$1 $from: $(grep -c '@@Q' $L/count-$1-$from.log) models, $(grep 'instructions retired' $L/count-$1-$from.err | tr -s ' '), $(grep -E ' real ' $L/count-$1-$from.err | tr -s ' '), load $(uptime | sed 's/.*averages*: //')"
done
