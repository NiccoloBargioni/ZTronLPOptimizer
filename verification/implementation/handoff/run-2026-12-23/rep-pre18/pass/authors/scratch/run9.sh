#!/bin/zsh
# run9.sh "<family> <first> <count> <engine>" …: base and kit answers, side by side, at most 7 programs at a time
T=/private/tmp/claude-501/s/149215044765/scratchpad/tools
S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre18; A=$S/authors/scratch; L=$S/logs/answers
until zsh $T/build_lock.sh take pre18; do sleep 1; done
date -u; uptime
for w in base kit; do for job in "$@"; do
  while [ $(jobs -r | wc -l) -ge 7 ]; do sleep 0.2; done
  n=${job// /-}
  [ $w = base ] && [ -s $L/$w-$n.log ] && continue
  $A/answers$w ${=job} > $L/$w-$n.log 2> $L/$w-$n.err &
done; done
wait
for job in "$@"; do n=${job// /-}; python3 -I $A/compare.py $L/base-$n.log $L/kit-$n.log; done
date -u; uptime
zsh $T/build_lock.sh release pre18
