#!/bin/zsh
T=/private/tmp/claude-501/s/149215044765/scratchpad/tools
S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre18; A=$S/authors/scratch; L=$S/logs
until zsh $T/build_lock.sh take pre18; do sleep 1; done
$A/probe3 decimals 0 60 dual v | cut -c1-300 | grep -E "^  (0|5|24|49|59):"
$A/probe5 decimals 0 1000 dual
zsh $T/build_lock.sh release pre18
