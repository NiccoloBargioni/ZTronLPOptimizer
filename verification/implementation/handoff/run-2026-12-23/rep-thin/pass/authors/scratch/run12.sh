#!/bin/zsh
# what the look costs with optimized modules: the planted list again, one process
A=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/authors/scratch; T=/private/tmp/claude-501/s/149215044765/scratchpad/tools; S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin; L=$S/logs; P=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
ALT=$A/modO zsh $A/probe.sh probe5O $A/probe5.swift $A/families.swift || exit 1
uptime; $A/probe5O list 10000 1115 $L/planted-before-a.txt $L/planted-before-b.txt $L/planted-before-c.txt > $L/cost-O-a.log 2>&1; uptime
