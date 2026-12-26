#!/bin/zsh
# the planted list with the repaired modules (three processes) beside build 3; then my tests and the whole simplex target
A=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/authors/scratch; T=/private/tmp/claude-501/s/149215044765/scratchpad/tools; L=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/logs; P=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
out=$(zsh $T/build_lock.sh take thin); echo "$out"; [[ "$out" == *"LOCK taken"* ]] || exit 3
{
  date -u; uptime
  ALT=$A/mod2 zsh $A/probe.sh probe5b $A/probe5.swift $A/families.swift || exit 1
  $A/probe5b list 10000 1115 $L/planted-before-a.txt $L/planted-before-b.txt $L/planted-before-c.txt > $L/planted-after-a.log 2>&1 & a=$!
  $A/probe5b list 11115 1110 $L/planted-before-a.txt $L/planted-before-b.txt $L/planted-before-c.txt > $L/planted-after-b.log 2>&1 & b=$!
  $A/probe5b list 12225 1115 $L/planted-before-a.txt $L/planted-before-b.txt $L/planted-before-c.txt > $L/planted-after-c.log 2>&1 & c=$!
  echo "list processes $a $b $c"
  cd $P
  ( time swift build --build-tests ) > $L/build-3.log 2>&1; r=$?
  echo "build exit $r"; tail -3 $L/build-3.log; grep -n "error:\|warning:" $L/build-3.log | head -20; date -u; uptime
  if [ $r -eq 0 ]; then
    swift test --skip-build --filter 'ZTronLPSimplexTests\.' > $L/whole-Simplex-after.log 2>&1
    echo "simplex target exit $?"; zsh $T/names.sh $L/whole-Simplex-after.log > $L/whole-Simplex-after-names.txt; wc -l $L/whole-Simplex-after-names.txt; date -u; uptime
  fi
  wait $a $b $c; date -u "+lists done %H:%M:%S"; uptime
} always { zsh $T/build_lock.sh release thin }
