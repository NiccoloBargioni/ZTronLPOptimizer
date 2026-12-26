#!/bin/zsh
R=/private/tmp/claude-501/s/149215044765/scratchpad/mpr03/review/step6
cd $R/tree
swift build --build-tests > $R/probe/build.log 2>&1 || { grep -a "error:" $R/probe/build.log | cut -c1-400 | head -20; exit 1; }
[ -n "$1" ] && swift test --skip-build --filter "$1" > $2 2>&1
swift test --skip-build --filter ZTronLPCoreTests.ReviewMPR03Step6 > $R/review.log 2>&1
