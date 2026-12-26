#!/bin/zsh
T=/private/tmp/claude-501/s/149215044765/scratchpad/tools
S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre18; A=$S/authors/scratch; L=$S/logs
until zsh $T/build_lock.sh take pre18; do sleep 1; done
date -u; uptime
G="$A/gens.swift $A/thin.swift $A/gapmodel.swift $A/bigmodel.swift"
for w in base kit; do ALT=$A/mod$w zsh $A/probe.sh cost$w ${=G} $A/cost$w.swift 2>&1 | grep -E "error|compiled"; done
for w in base kit; do echo "== $w"; $A/cost$w; done
date -u; uptime
zsh $T/build_lock.sh release pre18
