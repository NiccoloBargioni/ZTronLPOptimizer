#!/bin/zsh
T=/private/tmp/claude-501/s/149215044765/scratchpad/tools
S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre18; A=$S/authors/scratch; L=$S/logs
until zsh $T/build_lock.sh take pre18; do sleep 1; done
date -u; uptime
zsh $A/alt.sh $A/mod1 $A/src ZTronLPInteriorPoint 2>&1 | grep -v "warning\|note:" | tail -30
G="$A/gens.swift $A/thin.swift $A/gapmodel.swift"
ALT=$A/mod1 zsh $A/probe.sh probe3 ${=G} $A/probe3.swift 2>&1 | grep -v "warning:" | tail -30
$A/probe3 parallel 0 3000 interior > $L/probe4-parallel-ip.log 2>&1; grep "today\|moved" $L/probe4-parallel-ip.log | cut -c1-300
$A/probe3 gap 0 1500 dual,interior v > $L/probe4-gap.log 2>&1; grep "    \|own [^0]" $L/probe4-gap.log | cut -c1-300 | head -60
$A/probe3 thin 0 200 dual,primal,interior > $L/probe4-thin.log 2>&1; cut -c1-400 $L/probe4-thin.log
$A/probe3 decimals 0 1000 dual,primal,interior > $L/probe4-decimals.log 2>&1; cut -c1-400 $L/probe4-decimals.log
date -u; uptime
$A/probe3 handed 0 400 dual,primal > $L/probe4-handed.log 2>&1; cut -c1-400 $L/probe4-handed.log
date -u; uptime
zsh $T/build_lock.sh release pre18
