#!/bin/zsh
# hold 12 (inside the hold taken at 16:23:17): the time of the solves of the seeds of sample 2 that the change reaches, without it (the proof
# build) and with it (build 4), one after the other and in both orders, with nothing else of mine running
S=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-claims23
until grep -q DONE $S/logs/hold11.out; do sleep 2; done
for t in before:bundle-fix-out after:bundle-4 after:bundle-4 before:bundle-fix-out; do
  n=$((n+1)); echo "$n ${t%%:*} $(date -u +%H:%M:%S) $(uptime | sed 's/.*averages: //')"
  zsh $S/authors/scratch/again.zsh time-$n-${t%%:*} $S/authors/scratch/seeds-asked-2.txt ${t##*:}
done
echo DONE
