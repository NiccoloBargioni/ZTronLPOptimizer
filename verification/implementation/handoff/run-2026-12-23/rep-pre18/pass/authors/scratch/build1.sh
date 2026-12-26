#!/bin/zsh
# Build 1: the package as it is (S/base), then the red-before run of the finding and the filters of the pieces.
T=/private/tmp/claude-501/s/149215044765/scratchpad/tools
S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre18
PKG=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
L=$S/logs
until zsh $T/build_lock.sh take pre18; do sleep 1; done
cd $PKG
date -u; uptime
( time swift build --build-tests ) > $L/build-1.log 2>&1
r=$?
date -u; uptime
echo "build exit $r"; tail -5 $L/build-1.log
if [ $r -eq 0 ]; then
  swift test --skip-build --filter 'ReviewPRE18|PresolveCertificateTests|ReviewDEF00Group|ReviewPRE14GroupMergedScale' > $L/red-before.log 2>&1
  zsh $T/names.sh $L/red-before.log | tee $L/red-before-names.txt
  date -u; uptime
  swift test --skip-build --filter 'ZTronLP(Core|InteriorPoint|Integration)Tests\..*(PRE18|PRE14|Certificate|Farkas|UnboundedPresolveRecord|CarriedMiss|ReviewDEF01Group|netlib)' > $L/filter-before.log 2>&1
  zsh $T/names.sh $L/filter-before.log > $L/filter-before-names.txt
  tail -2 $L/filter-before.log; wc -l $L/filter-before-names.txt; date -u; uptime
fi
zsh $T/build_lock.sh release pre18
