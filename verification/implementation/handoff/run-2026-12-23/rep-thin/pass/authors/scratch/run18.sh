#!/bin/zsh
# with optimized modules of the final sources: supportcase35 again and the cost on the first third of the planted list (called inside run17's hold)
A=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/authors/scratch; L=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/logs; P=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
zsh $A/altO.sh $A/modO2 $P ZTronLPNumerics ZTronLPCore ZTronLPSimplex || exit 1
ALT=$A/modO2 zsh $A/probeO.sh probe7final $A/probe7.swift || exit 1
ALT=$A/modO2 zsh $A/probe.sh probe5Of $A/probe5.swift $A/families.swift || exit 1
zsh $A/alt.sh $A/modsolve $A/srcsolve ZTronLPSimplex ZTronLPInteriorPoint ZTronLPBranchAndBound || exit 1
ALT=$A/modsolve zsh $A/probe.sh probe6solve $A/probe6.swift $A/families.swift && $A/probe6solve > $L/probe6-solve-only.log 2>&1
ALT=$A/mod4 zsh $A/probe.sh probe6final $A/probe6.swift $A/families.swift && $A/probe6final > $L/probe6-final.log 2>&1
date -u; uptime
$A/probe7final $A/sc35/supportcase35.mps 120 > $L/probe7-final.log 2>&1
$A/probe5Of list 10000 1115 $L/planted-before-a.txt $L/planted-before-b.txt $L/planted-before-c.txt > $L/cost-O-final.log 2>&1
date -u; uptime
