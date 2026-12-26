#!/bin/zsh
T=/private/tmp/claude-501/s/149215044765/scratchpad/tools
S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre18; A=$S/authors/scratch; L=$S/logs
until zsh $T/build_lock.sh take pre18; do sleep 1; done
G="$A/gens.swift $A/thin.swift $A/gapmodel.swift $A/bigmodel.swift"
ALT=$A/modkit zsh $A/probe.sh probe8 ${=G} $A/probe8.swift 2>&1 | grep -E "error|compiled"
for f in "decimals 0 1000" "gap 0 3000" "parallel 0 3000" "plants 0 100"; do $A/probe8 ${=f}; done
zsh $T/build_lock.sh release pre18
