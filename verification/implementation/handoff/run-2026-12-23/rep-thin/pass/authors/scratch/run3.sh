#!/bin/zsh
A=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/authors/scratch; T=/private/tmp/claude-501/s/149215044765/scratchpad/tools; L=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/logs
out=$(zsh $T/build_lock.sh take thin); echo "$out"; [[ "$out" == *"LOCK taken"* ]] || exit 3
{
  uptime
  $A/probe2 planted 10000 1115 $L/planted-before-a.txt > $L/planted-before-a.log 2>&1 &
  $A/probe2 planted 11115 1115 $L/planted-before-b.txt > $L/planted-before-b.log 2>&1 &
  $A/probe2 planted 12230 1110 $L/planted-before-c.txt > $L/planted-before-c.log 2>&1 &
  wait; date -u "+planted %H:%M:%S"; uptime
} always { zsh $T/build_lock.sh release thin }
