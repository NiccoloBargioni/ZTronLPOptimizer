#!/bin/zsh
T=/private/tmp/claude-501/s/149215044765/scratchpad/tools
S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre18; A=$S/authors/scratch; L=$S/logs
until zsh $T/build_lock.sh take pre18; do sleep 1; done
date -u; uptime
G="$A/gens.swift $A/thin.swift $A/gapmodel.swift"
ALT=$A/mod1 zsh $A/probe.sh probe2 ${=G} $A/probe2.swift 2>&1 | grep -v "warning:" | tail -30
$A/probe2 gap 84 115 218 246 > $L/probe2-gap.log 2>&1; cat $L/probe2-gap.log
$A/probe2 parallel 60 146 147 161 > $L/probe2-parallel.log 2>&1; cat $L/probe2-parallel.log
$A/probe2 random 186 217 > $L/probe2-random.log 2>&1
date -u; uptime
zsh $T/build_lock.sh release pre18
