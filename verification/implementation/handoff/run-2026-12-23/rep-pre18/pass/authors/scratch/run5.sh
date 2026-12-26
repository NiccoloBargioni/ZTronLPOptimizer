#!/bin/zsh
T=/private/tmp/claude-501/s/149215044765/scratchpad/tools
S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre18; A=$S/authors/scratch; L=$S/logs
until zsh $T/build_lock.sh take pre18; do sleep 1; done
date -u; uptime
zsh $A/alt.sh $A/mod1 $A/src ZTronLPSimplex ZTronLPInteriorPoint 2>&1 | grep -v "warning\|note:" | tail -30
G="$A/gens.swift $A/thin.swift $A/gapmodel.swift"
ALT=$A/mod1 zsh $A/probe.sh probe5 ${=G} $A/probe5.swift 2>&1 | grep -v "warning:" | tail -30
( $A/probe5 plants 0 200 dual; $A/probe5 random 0 600 dual; $A/probe5 decimals 0 1000 dual; $A/probe5 gap 0 3000 dual ) > $L/probe5-healthy.log 2>&1; cat $L/probe5-healthy.log
( $A/probe5 parallel 0 6000 dual,interior ) > $L/probe5-parallel.log 2>&1; cat $L/probe5-parallel.log
$A/probe5 thin 0 700 interior > $L/probe5-thin-ip.log 2>&1 &
$A/probe5 thin 0 700 dual > $L/probe5-thin-dual.log 2>&1 &
$A/probe5 thin 0 700 primal > $L/probe5-thin-primal.log 2>&1 &
wait
cat $L/probe5-thin-*.log
date -u; uptime
zsh $T/build_lock.sh release pre18
