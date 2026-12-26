#!/bin/zsh
T=/private/tmp/claude-501/s/149215044765/scratchpad/tools
S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre18; A=$S/authors/scratch; L=$S/logs
until zsh $T/build_lock.sh take pre18; do sleep 1; done
date -u; uptime
G="$A/gens.swift $A/thin.swift $A/gapmodel.swift $A/bigmodel.swift"
for w in base kit; do cp $A/steps.swift $A/steps$w.swift; ALT=$A/mod$w zsh $A/probe.sh steps$w ${=G} $A/steps$w.swift 2>&1 | grep -E "error|compiled"; done
$A/stepsbase > $L/steps-base.log 2>/dev/null; $A/stepskit > $L/steps-kit.log 2>/dev/null
date -u; uptime
zsh $T/build_lock.sh release pre18
