#!/bin/zsh
A=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/authors/scratch; T=/private/tmp/claude-501/s/149215044765/scratchpad/tools; L=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/logs
out=$(zsh $T/build_lock.sh take thin); echo "$out"; [[ "$out" == *"LOCK taken"* ]] || exit 3
{
  ALT=$A/mod1 zsh $A/probe.sh probe4 $A/probe4.swift $A/families.swift $A/look.swift $A/runon.swift $A/cone.swift $A/bound4.swift && {
    uptime
    $A/probe4 thin 0 200 > $L/probe4-thin.log 2>&1 &
    CONFIGS=primal,dual $A/probe4 planted 10000 1115 > $L/probe4-planted.log 2>&1 &
    CONFIGS=primal,dual $A/probe4 netlib > $L/probe4-netlib.log 2>&1 &
    wait; date -u "+done %H:%M:%S"; uptime
  }
} always { zsh $T/build_lock.sh release thin }
