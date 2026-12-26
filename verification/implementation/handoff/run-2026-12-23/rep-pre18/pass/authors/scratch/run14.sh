#!/bin/zsh
T=/private/tmp/claude-501/s/149215044765/scratchpad/tools
S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre18; A=$S/authors/scratch; L=$S/logs
until zsh $T/build_lock.sh take pre18; do sleep 1; done
G="$A/gens.swift $A/thin.swift $A/gapmodel.swift $A/bigmodel.swift"
ALT=$A/modkit zsh $A/probe.sh probe9 ${=G} $A/probe9.swift 2>&1 | grep -E "error|compiled"
$A/probe9 cancel 0 4000; $A/probe9 cancel 0 30 | cut -c1-600; $A/probe9 gap 0 3000
zsh $T/build_lock.sh release pre18
