#!/bin/zsh
T=/private/tmp/claude-501/s/149215044765/scratchpad/tools
S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre18; A=$S/authors/scratch; L=$S/logs
until zsh $T/build_lock.sh take pre18; do sleep 1; done
date -u; uptime
G="$A/gens.swift $A/thin.swift $A/gapmodel.swift"
ALT=$A/mod1 zsh $A/probe.sh probe6 ${=G} $A/probe6.swift 2>&1 | grep -v "warning:" | tail -30
for e in interior dual primal; do for f in 1 32; do $A/probe6 0 500 $e $f > $L/probe6-$e-$f.log 2>&1 & done; done
wait
cat $L/probe6-*.log
date -u; uptime
zsh $T/build_lock.sh release pre18
