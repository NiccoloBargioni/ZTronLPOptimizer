#!/bin/zsh
# build 2: the package with the repair and my tests; then the findings, my tests and the neighbours that bind the design
A=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/authors/scratch; T=/private/tmp/claude-501/s/149215044765/scratchpad/tools; L=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/logs; P=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
out=$(zsh $T/build_lock.sh take thin); echo "$out"; [[ "$out" == *"LOCK taken"* ]] || exit 3
{
  cd $P; date -u; uptime
  ( time swift build --build-tests ) > $L/build-2.log 2>&1; r=$?
  echo "build exit $r"; tail -4 $L/build-2.log; grep -n "error:\|warning:" $L/build-2.log | head -20; date -u; uptime
  if [ $r -eq 0 ]; then
    swift test --skip-build --filter 'ThinFall|CertifiedPostsolveRepairFindingTests|UnboundedPresolveRecord|UnboundedClaimTests' > $L/focus-2.log 2>&1
    echo "test exit $?"; zsh $T/names.sh $L/focus-2.log; date -u; uptime
  fi
} always { zsh $T/build_lock.sh release thin }
