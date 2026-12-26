#!/bin/zsh
# build 6 (the one on top): the kit's own bytes, compiled and run
S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-nodebound; PKG=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
L=/private/tmp/claude-501/s/149215044765/scratchpad/tools/build_lock.sh
until zsh $L take search4; do [ $? = 3 ] || exit 1; done
cd $PKG
date -u; swift build --build-tests > $S/logs/build6.log 2>&1; r=$?; echo "build 6 exit $r"; grep -E "error:|warning:.*NodeBoundExact" $S/logs/build6.log | cut -c1-300 | sort -u | head; tail -1 $S/logs/build6.log | cut -c1-200
[ $r = 0 ] && { swift test --skip-build --filter 'NodeBoundExactTests|ReviewDEF01GroupFindingTests/noBoundOfAnOptimalNodeIsAboveTheNodesOptimum' > $S/logs/final.log 2>&1; echo "final: exit $?"; }
date -u; zsh $L release search4; echo DONE6
