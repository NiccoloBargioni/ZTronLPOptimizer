#!/bin/zsh
T=/private/tmp/claude-501/s/149215044765/scratchpad/tools
S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre18; A=$S/authors/scratch; L=$S/logs
until zsh $T/build_lock.sh take pre18; do sleep 1; done
date -u; uptime
zsh $A/alt.sh $A/modmut $A/mutroot ZTronLPSimplex ZTronLPInteriorPoint > $L/modmut.log 2>&1; grep -E "error|compiled" $L/modmut.log | head
G="$A/gens.swift $A/thin.swift $A/gapmodel.swift $A/bigmodel.swift"
ALT=$A/modmut zsh $A/probe.sh answersmut ${=G} $A/answers.swift 2>&1 | grep -E "error|compiled"
for e in dual primal interior; do for job in "merged 0 2" "wholly 29 1" "parallel 0 6000"; do
  n=${job// /-}; $A/answersmut ${=job} $e > $L/answers/mut-$n-$e.log 2>/dev/null
  $A/answerskit ${=job} $e > $L/answers/fin-$n-$e.log 2>/dev/null
done; done
date -u; uptime
zsh $T/build_lock.sh release pre18
