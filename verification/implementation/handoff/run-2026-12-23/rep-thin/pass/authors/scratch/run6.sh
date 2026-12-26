#!/bin/zsh
A=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/authors/scratch; T=/private/tmp/claude-501/s/149215044765/scratchpad/tools; L=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/logs
out=$(zsh $T/build_lock.sh take thin); echo "$out"; [[ "$out" == *"LOCK taken"* ]] || exit 3
{ uptime; $A/probe4 netlib > $L/probe4-netlib.log 2>&1; date -u "+done %H:%M:%S"; uptime
  $A/probe4 narrow 0 0 > /dev/null 2>&1
} always { zsh $T/build_lock.sh release thin }
