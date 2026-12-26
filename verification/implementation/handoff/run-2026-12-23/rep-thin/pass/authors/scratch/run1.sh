#!/bin/zsh
A=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/authors/scratch; T=/private/tmp/claude-501/s/149215044765/scratchpad/tools; L=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/logs
out=$(zsh $T/build_lock.sh take thin); echo "$out"; [[ "$out" == *"LOCK taken"* ]] || exit 3
{
  zsh $A/alt.sh $A/mod1 $A/src1 ZTronLPSimplex && ALT=$A/mod1 zsh $A/probe.sh probe1 $A/probe1.swift $A/families.swift $A/look.swift && {
    uptime; $A/probe1 findings > $L/probe1-findings.log 2>&1; date -u "+findings %H:%M:%S"
    $A/probe1 thin 0 300 > $L/probe1-thin.log 2>&1; date -u "+thin %H:%M:%S"
    $A/probe1 planted 10000 170 $L/probe1-planted-small.txt > $L/probe1-planted-small.log 2>&1; date -u "+planted small %H:%M:%S"; uptime
  }
} always { zsh $T/build_lock.sh release thin }
