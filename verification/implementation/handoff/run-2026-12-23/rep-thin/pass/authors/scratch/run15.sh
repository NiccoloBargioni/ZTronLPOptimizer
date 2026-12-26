#!/bin/zsh
# the changed modules apart, the type check of my tests, the thin models that are left, the findings
A=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/authors/scratch; T=/private/tmp/claude-501/s/149215044765/scratchpad/tools; L=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/logs; P=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
out=$(zsh $T/build_lock.sh take thin); echo "$out"; [[ "$out" == *"LOCK taken"* ]] || exit 3
{
  zsh $A/alt.sh $A/mod4 $P ZTronLPSimplex ZTronLPInteriorPoint ZTronLPBranchAndBound || exit 1
  python3 -I $A/typecheck.py; echo "type check exit $?"
  ALT=$A/mod4 zsh $A/probe.sh probe9c $A/probe9.swift $A/thinmodels.swift $A/families.swift || exit 1
  $A/probe9c > $L/probe9-final.log 2>&1; date -u; uptime
} always { zsh $T/build_lock.sh release thin }
