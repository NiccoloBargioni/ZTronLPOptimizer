#!/bin/zsh
# probe 6 on the base and on the repaired modules, the type check of my tests, then build 2 and the findings with my tests
A=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/authors/scratch; T=/private/tmp/claude-501/s/149215044765/scratchpad/tools; L=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/logs; P=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
out=$(zsh $T/build_lock.sh take thin); echo "$out"; [[ "$out" == *"LOCK taken"* ]] || exit 3
{
  zsh $A/probe.sh probe6base $A/probe6.swift $A/families.swift && $A/probe6base > $L/probe6-base.log 2>&1
  ALT=$A/mod2 zsh $A/probe.sh probe6new $A/probe6.swift $A/families.swift && $A/probe6new > $L/probe6-new.log 2>&1
  date -u; python3 -I $A/typecheck.py; echo "type check exit $?"; date -u; uptime
} always { zsh $T/build_lock.sh release thin }
