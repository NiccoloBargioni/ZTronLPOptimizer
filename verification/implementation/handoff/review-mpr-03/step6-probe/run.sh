#!/bin/zsh
cd /private/tmp/claude-501/s/149215044765/scratchpad/mpr03/review/step6/tree
swift build --build-tests > ../probe/build.log 2>&1 || { grep -a "error:" ../probe/build.log | cut -c1-400 | head -20; exit 1; }
swift test --skip-build --filter "$1" > $2 2>&1
