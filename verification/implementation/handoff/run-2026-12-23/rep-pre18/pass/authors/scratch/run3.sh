#!/bin/zsh
T=/private/tmp/claude-501/s/149215044765/scratchpad/tools
S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre18; A=$S/authors/scratch; L=$S/logs
until zsh $T/build_lock.sh take pre18; do sleep 1; done
date -u; uptime
zsh $A/alt.sh $A/mod1 $A/src ZTronLPSimplex ZTronLPInteriorPoint 2>&1 | grep -v "warning\|note:" | tail -30
G="$A/gens.swift $A/thin.swift $A/gapmodel.swift"
ALT=$A/mod1 zsh $A/probe.sh probe3 ${=G} $A/probe3.swift 2>&1 | grep -v "warning:" | tail -30
E=dual,primal,interior
$A/probe3 merged 0 2 $E > $L/probe3-merged.log 2>&1; cat $L/probe3-merged.log
$A/probe3 random 0 600 $E > $L/probe3-random.log 2>&1; cat $L/probe3-random.log
$A/probe3 plants 0 100 $E > $L/probe3-plants.log 2>&1; cat $L/probe3-plants.log
$A/probe3 gap 0 3000 $E > $L/probe3-gap.log 2>&1; cat $L/probe3-gap.log
$A/probe3 parallel 0 6000 $E > $L/probe3-parallel.log 2>&1; cat $L/probe3-parallel.log
date -u; uptime
zsh $T/build_lock.sh release pre18
