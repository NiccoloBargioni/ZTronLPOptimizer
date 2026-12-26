#!/bin/zsh
# inside run19's hold (after its build): the lines behind the two pins with the code of before (PKG's objects are then S/base's) and with the final sources (mod4)
A=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/authors/scratch; L=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/logs
for i in $(seq 1 100); do grep -q "^build exit" $A/run19.out && break; sleep 4; done
grep -q "^build exit 0" $A/run19.out || { echo "no build"; exit 1; }
zsh $A/probe.sh probe11base $A/pins/probe11.swift || exit 1
ALT=$A/mod4 zsh $A/probe.sh probe11final $A/pins/probe11.swift || exit 1
date -u; uptime
$A/probe11base small > $L/pins-small-base.log 2>&1 & a=$!
$A/probe11final small > $L/pins-small-final.log 2>&1 & b=$!
$A/probe11base large > $L/pins-large-base.log 2>&1 & c=$!
$A/probe11final large > $L/pins-large-final.log 2>&1 & d=$!
echo "processes $a $b $c $d"
wait $a $b; date -u "+small done %H:%M:%S"
wait $c $d; date -u "+large done %H:%M:%S"; uptime
