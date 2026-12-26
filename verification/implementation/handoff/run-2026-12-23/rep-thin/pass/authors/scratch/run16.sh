#!/bin/zsh
# build 5, the final sources: the planted list (three processes, the modules compiled apart from the same sources), the whole simplex target,
# the brief's filter of the search and integration targets with the suites on unbounded roots, and one flipping name alone
A=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/authors/scratch; T=/private/tmp/claude-501/s/149215044765/scratchpad/tools; L=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/logs; P=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
out=$(zsh $T/build_lock.sh take thin); echo "$out"; [[ "$out" == *"LOCK taken"* ]] || exit 3
{
  cd $P; date -u; uptime
  ( time swift build --build-tests ) > $L/build-5.log 2>&1; r=$?
  echo "build exit $r"; tail -2 $L/build-5.log; grep -n "error:\|warning:" $L/build-5.log | head -20; date -u; uptime
  [ $r -eq 0 ] || exit 1
  ALT=$A/mod4 zsh $A/probe.sh probe5c $A/probe5.swift $A/families.swift || exit 1
  B=($L/planted-before-a.txt $L/planted-before-b.txt $L/planted-before-c.txt)
  $A/probe5c list 10000 1115 $B > $L/planted-final-a.log 2>&1 & a=$!
  $A/probe5c list 11115 1110 $B > $L/planted-final-b.log 2>&1 & b=$!
  $A/probe5c list 12225 1115 $B > $L/planted-final-c.log 2>&1 & c=$!
  echo "list processes $a $b $c"
  swift test --skip-build --filter 'ZTronLP(BranchAndBound|Integration)Tests\..*(ThinFall|UnboundedPresolveRecord|UNB01|Unbounded|CertifiedPostsolve|CarriedMiss|SearchRepair|netlib|UnverifiedRoot|UnverifiedNode|FinalCheckRoot|PointSearch|LeftOutColumnsFamilies|WithinTheCheckFamilies)' > $L/filter-final.log 2>&1
  echo "filter exit $?"; zsh $T/names.sh $L/filter-final.log > $L/filter-final-names.txt; date -u; uptime
  swift test --skip-build --filter 'searchesWithAnUnresolvedLeafAgree' > $L/alone-searches.log 2>&1; echo "alone exit $?"
  swift test --skip-build --filter 'ZTronLPSimplexTests\.' > $L/whole-Simplex-final.log 2>&1
  echo "simplex target exit $?"; zsh $T/names.sh $L/whole-Simplex-final.log > $L/whole-Simplex-final-names.txt; date -u; uptime
  wait $a $b $c; date -u "+lists done %H:%M:%S"; uptime
} always { zsh $T/build_lock.sh release thin }
