#!/bin/zsh
# run20.sh: the time of the finding's random models and of the plants, base and kit in turn, one program at a time
T=/private/tmp/claude-501/s/149215044765/scratchpad/tools
S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre18; A=$S/authors/scratch; L=$S/logs/timing; mkdir -p $L
until zsh $T/build_lock.sh take pre18; do sleep 1; done
date -u; uptime
for round in 1 2 3; do for w in base kit; do for job in "random 0 600 dual" "random 0 600 primal" "random 0 600 interior" "plants 0 100 dual" "plants 0 100 primal" "plants 0 100 interior"; do
  $A/answers$w ${=job} > $L/$w-${job// /-}-$round.log 2>/dev/null
done; done; done
uptime
for job in "random 0 600 dual" "random 0 600 primal" "random 0 600 interior" "plants 0 100 dual" "plants 0 100 primal" "plants 0 100 interior"; do for w in base kit; do for round in 1 2 3; do
  awk -v n="$w $job round $round" 'NF == 11 {s += $NF; k++; a += $6} END {printf "%s: %d solves, %d solved again, %.3f s\n", n, k, a, s}' $L/$w-${job// /-}-$round.log
done; done; done
date -u
zsh $T/build_lock.sh release pre18
