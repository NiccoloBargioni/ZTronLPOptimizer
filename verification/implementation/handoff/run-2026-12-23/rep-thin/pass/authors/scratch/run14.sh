#!/bin/zsh
# the proof: the two files that call the repair as S/base has them (the other two only add functions and constants that nothing calls then, and my tests need
# them to compile), my tests kept; the red names; then the kit's files back and every file compared
A=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/authors/scratch; T=/private/tmp/claude-501/s/149215044765/scratchpad/tools; S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin; L=$S/logs; P=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg; K=$S/kits/REP-final
[ -f $K/files.txt ] || { echo "no kit"; exit 2; }
out=$(zsh $T/build_lock.sh take thin); echo "$out"; [[ "$out" == *"LOCK taken"* ]] || exit 3
{
  cd $P; date -u; uptime
  for f in Sources/ZTronLPSimplex/Simplex.swift Sources/ZTronLPBranchAndBound/BranchAndBound.swift; do cp $S/base/$f $P/$f; cmp $S/base/$f $P/$f && echo "as S/base: $f"; done
  ( time swift build --build-tests ) > $L/build-proof.log 2>&1; r=$?
  echo "build exit $r"; tail -2 $L/build-proof.log; date -u; uptime
  if [ $r -eq 0 ]; then
    swift test --skip-build --filter 'ThinFall|CertifiedPostsolveRepairFindingTests' > $L/proof-red.log 2>&1
    echo "test exit $?"; zsh $T/names.sh $L/proof-red.log | tee $L/proof-red-names.txt; date -u; uptime
  fi
} always {
  for f in Sources/ZTronLPSimplex/Simplex.swift Sources/ZTronLPBranchAndBound/BranchAndBound.swift; do cp $K/$f $P/$f; done
  while read -r f; do cmp $K/$f $P/$f && echo "same as the kit: $f"; done < $K/files.txt
  zsh $T/build_lock.sh release thin
}
