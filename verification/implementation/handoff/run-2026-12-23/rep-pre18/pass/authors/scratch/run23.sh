#!/bin/zsh
T=/private/tmp/claude-501/s/149215044765/scratchpad/tools
S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre18; A=$S/authors/scratch; L=$S/logs
until zsh $T/build_lock.sh take pre18; do sleep 1; done
G="$A/gens.swift $A/thin.swift $A/gapmodel.swift $A/bigmodel.swift"
ALT=$A/modkit zsh $A/probe.sh dump6 ${=G} $A/dump6.swift 2>&1 | grep -E "error|compiled"
$A/dump6 4445 5130 11599 12701 14481 15347 15704 16886 18897 19303 19695 19915 > $L/exact-models.json
zsh $T/build_lock.sh release pre18
