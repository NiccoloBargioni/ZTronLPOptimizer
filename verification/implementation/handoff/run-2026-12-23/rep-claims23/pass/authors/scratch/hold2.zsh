#!/bin/zsh
# hold 2: the counts of before, on the copy of build 1 (the untouched sources): the places of samples 1 to 3, the programs without an optimum,
# netlib, and the whole solves of samples 2 and 1
N=/private/tmp/claude-501/s/523035753280/scratchpad/run; S=$N/rep-claims23; B=$S/authors/scratch/bundle-before; R=$S/authors/scratch/run-bundle.zsh
until zsh $N/tools/build_lock.sh take claims23; do echo again; done
for k in 1 2 3; do
  ZZ_TAG=places-$k ZZ_SAMPLE=$k zsh $R $B 'ZZ23PlaceTests' > $S/logs/places-$k.log 2>&1
  echo "PLACES $k: $(grep -h 'Test run with' $S/logs/places-$k.log) $(cat $S/logs/places-$k/places-*.txt | grep -c .) $(date -u +%H:%M:%S) [$(uptime | sed 's/.*load averages*: //')]"
done
ZZ_TAG=before zsh $R $B 'ZZ23NoOptimumTests' 'ZZ23NetlibTests' > $S/logs/none-before.log 2>&1
echo "NONE: $(grep -h 'Test run with' $S/logs/none-before.log) $(date -u +%H:%M:%S)"
for k in 2 1; do
  echo "start $k $(date -u +%H:%M:%S) [$(uptime | sed 's/.*load averages*: //')]"
  ZZ_TAG=before-$k ZZ_SAMPLE=$k zsh $R $B 'ZZ23BaselineTests' > $S/logs/baseline-before-$k.log 2>&1
  echo "BEFORE $k: $(grep -h 'Test run with' $S/logs/baseline-before-$k.log) $(cat $S/logs/before-$k/baseline-*.txt | grep -c .) $(date -u +%H:%M:%S) [$(uptime | sed 's/.*load averages*: //')]"
done
zsh $N/tools/build_lock.sh release claims23
