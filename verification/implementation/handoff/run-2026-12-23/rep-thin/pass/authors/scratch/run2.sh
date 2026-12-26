#!/bin/zsh
A=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/authors/scratch; T=/private/tmp/claude-501/s/149215044765/scratchpad/tools; L=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/logs
out=$(zsh $T/build_lock.sh take thin); echo "$out"; [[ "$out" == *"LOCK taken"* ]] || exit 3
{
  ALT=$A/mod1 zsh $A/probe.sh probe2 $A/probe2.swift $A/families.swift $A/look.swift $A/runon.swift && {
    uptime; $A/probe2 findings > $L/probe2-findings.log 2>&1; date -u "+findings %H:%M:%S"
    $A/probe2 thin 0 60 verbose > $L/probe2-thin.log 2>&1; date -u "+thin %H:%M:%S"; uptime
  }
} always { zsh $T/build_lock.sh release thin }
