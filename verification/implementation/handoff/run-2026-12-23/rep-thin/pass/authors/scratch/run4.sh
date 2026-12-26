#!/bin/zsh
A=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/authors/scratch; T=/private/tmp/claude-501/s/149215044765/scratchpad/tools; L=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/logs
out=$(zsh $T/build_lock.sh take thin); echo "$out"; [[ "$out" == *"LOCK taken"* ]] || exit 3
{
  ALT=$A/mod1 zsh $A/probe.sh probe3 $A/probe3.swift $A/families.swift $A/look.swift $A/runon.swift $A/cone.swift && {
    uptime
    $A/probe3 thin 0 120 > $L/probe3-thin.log 2>&1 &
    CONFIGS=primal $A/probe3 planted 10000 1115 > $L/probe3-planted.log 2>&1 &
    wait; date -u "+thin and planted %H:%M:%S"; uptime
  }
} always { zsh $T/build_lock.sh release thin }
