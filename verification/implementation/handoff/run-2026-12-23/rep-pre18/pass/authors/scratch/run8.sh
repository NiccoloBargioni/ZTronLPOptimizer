#!/bin/zsh
T=/private/tmp/claude-501/s/149215044765/scratchpad/tools
S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre18; A=$S/authors/scratch; L=$S/logs; PKG=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
until zsh $T/build_lock.sh take pre18; do sleep 1; done
date -u; uptime
mkdir -p $A/modbase $A/modkit $L/answers
[ -e $A/modbase/ZTronLPInteriorPoint.o ] || zsh $A/alt.sh $A/modbase $S/base ZTronLPSimplex ZTronLPInteriorPoint 2>&1 | grep -v "warning:\|note:" | tail -12
zsh $A/alt.sh $A/modkit $PKG ZTronLPSimplex ZTronLPInteriorPoint > $L/modkit.log 2>&1; grep -E "error|compiled" $L/modkit.log | head -20
G="$A/gens.swift $A/thin.swift $A/gapmodel.swift $A/bigmodel.swift"
[ -e $A/answersbase ] && [ $A/answersbase -nt $A/answers.swift ] || ALT=$A/modbase zsh $A/probe.sh answersbase ${=G} $A/answers.swift 2>&1 | grep -E "error|compiled"
ALT=$A/modkit zsh $A/probe.sh answerskit ${=G} $A/answers.swift 2>&1 | grep -E "error|compiled"
date -u; uptime
zsh $T/build_lock.sh release pre18
