#!/bin/zsh
# the brief's filter of the search and integration targets, with the suites on unbounded roots; then supportcase35 and the cost with optimized modules
A=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/authors/scratch; T=/private/tmp/claude-501/s/149215044765/scratchpad/tools; S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin; L=$S/logs; P=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
out=$(zsh $T/build_lock.sh take thin); echo "$out"; [[ "$out" == *"LOCK taken"* ]] || exit 3
{
  cd $P; date -u; uptime
  ( time swift build --build-tests ) > $L/build-4.log 2>&1; r=$?
  echo "build exit $r"; tail -2 $L/build-4.log; grep -n "error:\|warning:" $L/build-4.log | head -20; date -u; uptime
  [ $r -eq 0 ] || exit 1
  zsh $A/probe.sh probe8 $A/probe8.swift $A/families.swift && $A/probe8 > $L/probe8.log 2>&1
  ( zsh $A/run11.sh; zsh $A/run12.sh ) > $A/run11-12.out 2>&1 & o=$!
  swift test --skip-build --filter 'ZTronLP(BranchAndBound|Integration)Tests\..*(ThinFall|UnboundedPresolveRecord|UNB01|Unbounded|CertifiedPostsolve|CarriedMiss|SearchRepair|netlib|UnverifiedRoot|UnverifiedNode|FinalCheckRoot|PointSearch|LeftOutColumnsFamilies|WithinTheCheckFamilies)|ZTronLPSimplexTests\..*(ThinFall|CertifiedPostsolveRepairFinding|UnboundedPresolveRecord|UnboundedClaim)' > $L/filter-after.log 2>&1
  echo "filter exit $?"; zsh $T/names.sh $L/filter-after.log > $L/filter-after-names.txt; wc -l $L/filter-after-names.txt; date -u; uptime
  wait $o; date -u; uptime
} always { zsh $T/build_lock.sh release thin }
