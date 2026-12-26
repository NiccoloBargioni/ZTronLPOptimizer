#!/bin/zsh
# supportcase35: the relaxation with optimized modules, base and repaired, both methods, limit 120 s
A=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/authors/scratch; T=/private/tmp/claude-501/s/149215044765/scratchpad/tools; S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin; L=$S/logs; P=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
zsh $A/altO.sh $A/modO $P ZTronLPNumerics ZTronLPCore ZTronLPSimplex || exit 1
mkdir -p $A/modObase; for m in ZTronLPNumerics ZTronLPCore; do for e in swiftmodule o; do cp $A/modO/$m.$e $A/modObase/; done; done
zsh $A/altO.sh $A/modObase $S/base ZTronLPSimplex || exit 1
ALT=$A/modO zsh $A/probeO.sh probe7new $A/probe7.swift && ALT=$A/modObase zsh $A/probeO.sh probe7base $A/probe7.swift || exit 1
date -u; uptime
$A/probe7new $A/sc35/supportcase35.mps 120 > $L/probe7-new.log 2>&1 & x=$!
$A/probe7base $A/sc35/supportcase35.mps 120 > $L/probe7-base.log 2>&1 & y=$!
echo "supportcase35 processes $x $y"; wait $x $y
date -u; uptime
