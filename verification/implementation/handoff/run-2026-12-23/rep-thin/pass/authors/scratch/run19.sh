#!/bin/zsh
# the proof: the two files that call the repair as S/base has them (the other two only add functions and constants that nothing calls then, and my tests need them to
# compile), my tests kept; the red names; the test the kit turns red, and the one that flips, on that state; then the kit's files back and every file compared
A=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/authors/scratch; T=/private/tmp/claude-501/s/149215044765/scratchpad/tools; S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin; L=$S/logs; P=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg; K=$S/kits/REP-final
[ -f $K/files.txt ] || { echo "no kit"; exit 2; }
out=$(zsh $T/build_lock.sh take thin); echo "$out"; [[ "$out" == *"LOCK taken"* ]] || exit 3
{
  cd $P; date -u; uptime
  # Names that were new in a filter with the kit, asked alone on the build of the kit first.
  while read -r n; do swift test --skip-build --filter "$n" > $L/alone-$n.log 2>&1 < /dev/null; echo "alone with the kit, $n: exit $?"; done < $L/ask-alone.txt
  for f in Sources/ZTronLPSimplex/Simplex.swift Sources/ZTronLPBranchAndBound/BranchAndBound.swift; do cp $S/base/$f $P/$f; cmp $S/base/$f $P/$f && echo "as S/base: $f"; done
  ( time swift build --build-tests ) > $L/build-proof.log 2>&1; r=$?
  echo "build exit $r"; tail -2 $L/build-proof.log; date -u; uptime
  if [ $r -eq 0 ]; then
    swift test --skip-build --filter 'ThinFall|CertifiedPostsolveRepairFindingTests|withoutAProvedRayNothingIsCalledUnbounded' > $L/proof-red.log 2>&1
    echo "test exit $?"; zsh $T/names.sh $L/proof-red.log | tee $L/proof-red-names.txt; date -u; uptime
    for i in 1 2 3; do swift test --skip-build --filter 'searchesWithAnUnresolvedLeafAgree' > $L/proof-searches-$i.log 2>&1; echo "searchesWithAnUnresolvedLeafAgree on the code of before, run $i: exit $?"; done
    grep -v searchesWithAnUnresolvedLeafAgree $L/ask-alone.txt | while read -r n; do swift test --skip-build --filter "$n" > $L/alone-before-$n.log 2>&1 < /dev/null; echo "alone on the code of before, $n: exit $?"; done
  fi
} always {
  for f in Sources/ZTronLPSimplex/Simplex.swift Sources/ZTronLPBranchAndBound/BranchAndBound.swift; do cp $K/$f $P/$f; done
  grep -v "^DELETED" $K/files.txt | while read -r f; do cmp $K/$f $P/$f && echo "same as the kit: $f"; done
  zsh $T/build_lock.sh release thin
}
