#!/bin/zsh
T=/private/tmp/claude-501/s/149215044765/scratchpad/tools
S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre18; A=$S/authors/scratch; L=$S/logs
until zsh $T/build_lock.sh take pre18; do sleep 1; done
date -u; uptime
for e in interior dual primal; do for f in 1024; do $A/probe6 0 500 $e $f > $L/probe6-$e-$f.log 2>&1 & done; done
$A/probe6 500 700 interior 64 > $L/probe6-interior-64b.log 2>&1 &
$A/probe6 500 700 dual 64 > $L/probe6-dual-64b.log 2>&1 &
wait
cat $L/probe6-*-1024.log $L/probe6-*-64b.log
date -u; uptime
zsh $T/build_lock.sh release pre18
