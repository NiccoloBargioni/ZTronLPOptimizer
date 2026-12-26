#!/bin/zsh
A=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/authors/scratch; T=/private/tmp/claude-501/s/149215044765/scratchpad/tools; L=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/logs; P=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
out=$(zsh $T/build_lock.sh take thin); echo "$out"; [[ "$out" == *"LOCK taken"* ]] || exit 3
{
  zsh $A/alt.sh $A/mod2 $P ZTronLPSimplex ZTronLPInteriorPoint ZTronLPBranchAndBound && ALT=$A/mod2 zsh $A/probe.sh probe5 $A/probe5.swift $A/families.swift && {
    uptime; $A/probe5 findings > $L/probe5-findings.log 2>&1; $A/probe5 thin 0 200 > $L/probe5-thin.log 2>&1; date -u "+done %H:%M:%S"; uptime
  }
} always { zsh $T/build_lock.sh release thin }
