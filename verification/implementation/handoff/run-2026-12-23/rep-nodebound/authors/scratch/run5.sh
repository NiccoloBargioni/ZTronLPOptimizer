#!/bin/zsh
# build 5: the sources as they were (cmp against S/base), the new tests and the finding's test
S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-nodebound; PKG=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
L=/private/tmp/claude-501/s/149215044765/scratchpad/tools/build_lock.sh
cp $S/base/Sources/ZTronLPSimplex/SimplexEngine.swift $PKG/Sources/ZTronLPSimplex/SimplexEngine.swift
n=0; bad=0; for f in $(cd $S/base && find Sources -type f ! -name .DS_Store); do n=$((n+1)); cmp -s $S/base/$f $PKG/$f || { echo "DIFFERS $f"; bad=1; }; done; echo "cmp: $n source files, different: $bad"
[ $bad = 0 ] || exit 1
until zsh $L take search4; do [ $? = 3 ] || exit 1; done
cd $PKG
date -u; swift build --build-tests > $S/logs/build5.log 2>&1; r=$?; echo "build 5 exit $r"; grep -E "error:" $S/logs/build5.log | cut -c1-300 | sort -u | head; tail -1 $S/logs/build5.log | cut -c1-200
if [ $r = 0 ]; then
  date -u; swift test --skip-build --filter 'NodeBoundExactTests' > $S/logs/green-after.log 2>&1; echo "new tests: exit $?"
  date -u; swift test --skip-build --filter 'ReviewDEF01GroupFindingTests/noBoundOfAnOptimalNodeIsAboveTheNodesOptimum' > $S/logs/finding-after.log 2>&1; echo "the finding's test: exit $?"
fi
date -u; zsh $L release search4; echo DONE5
