#!/bin/zsh
# Build 1: the package as it is (S/base), then the red-before run of the two findings and the filters of the pieces.
T=/private/tmp/claude-501/s/149215044765/scratchpad/tools
S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin
PKG=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
until zsh $T/build_lock.sh take thin; do sleep 1; done
cd $PKG
date -u; uptime
( time swift build --build-tests ) > $S/logs/build-1.log 2>&1
r=$?
date -u; uptime
echo "build exit $r"; tail -5 $S/logs/build-1.log
if [ $r -eq 0 ]; then
  swift test --skip-build --filter 'CertifiedPostsolveRepairFindingTests|ThinFallSearchFindingTests' > $S/logs/red-before.log 2>&1
  zsh $T/names.sh $S/logs/red-before.log | tee $S/logs/red-before-names.txt
  date -u
fi
zsh $T/build_lock.sh release thin
