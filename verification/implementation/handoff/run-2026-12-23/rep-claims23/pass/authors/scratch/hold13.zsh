#!/bin/zsh
# hold 13 (inside the hold taken at 16:23:17): the time of the solves of the 115 seeds that the change reaches on samples 1 and 2, without it (the
# proof build) and with it (build 4), one after the other and in both orders, with nothing else of mine running
S=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-claims23; n=0
for t in before:bundle-fix-out after:bundle-4 after:bundle-4 before:bundle-fix-out; do
  n=$((n+1)); echo "$n ${t%%:*} $(date -u +%H:%M:%S) $(uptime | sed 's/.*averages: //')"
  zsh $S/authors/scratch/again.zsh time-$n-${t%%:*} $S/authors/scratch/seeds-reached.txt ${t##*:}
done
echo DONE
