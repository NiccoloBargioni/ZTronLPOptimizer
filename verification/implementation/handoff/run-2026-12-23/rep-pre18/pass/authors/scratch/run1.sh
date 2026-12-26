#!/bin/zsh
# The two candidates against today's answers: the scratch engines compiled apart, then the seeded families.
T=/private/tmp/claude-501/s/149215044765/scratchpad/tools
S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre18; A=$S/authors/scratch; L=$S/logs
until zsh $T/build_lock.sh take pre18; do sleep 1; done
date -u; uptime
ln -sfn /private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg/.build/out/Products/Debug/ZTronLPOptimizer_ZTronLPTestSupport.bundle $A/ZTronLPOptimizer_ZTronLPTestSupport.bundle
zsh $A/alt.sh $A/mod1 $A/src ZTronLPSimplex ZTronLPInteriorPoint 2>&1 | grep -v "warning\|note:" | tail -30
ALT=$A/mod1 zsh $A/probe.sh probe1 $A/gens.swift $A/thin.swift $A/probe1.swift 2>&1 | grep -v "warning:" | tail -30
if [ -x $A/probe1 ]; then
  $A/probe1 finding 0 5 v > $L/probe1-finding.log 2>&1; tail -3 $L/probe1-finding.log
  $A/probe1 merged 0 2 v > $L/probe1-merged.log 2>&1; cat $L/probe1-merged.log
  $A/probe1 random 0 600 > $L/probe1-random.log 2>&1; cat $L/probe1-random.log
  $A/probe1 plants 0 60 > $L/probe1-plants.log 2>&1; cat $L/probe1-plants.log
  $A/probe1 parallel 0 1500 > $L/probe1-parallel.log 2>&1
  $A/probe1 gap 0 1500 > $L/probe1-gap.log 2>&1
  date -u; uptime
fi
zsh $T/build_lock.sh release pre18
