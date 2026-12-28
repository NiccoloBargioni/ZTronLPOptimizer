#!/bin/zsh
# again.zsh <tag> <file of seeds> <bundle>: whole solves of the seeds in the file, on a copied bundle (under the place that hold 4 has)
S=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-claims23
ZZ_TAG=$1 ZZ_SAMPLE=$2 zsh $S/authors/scratch/run-bundle.zsh $S/authors/scratch/$3 'ZZ23BaselineTests' > $S/logs/baseline-$1.log 2>&1
echo "$1: $(grep -h 'Test run with' $S/logs/baseline-$1.log) $(cat $S/logs/$1/baseline-*.txt | grep -c .) $(date -u +%H:%M:%S)"
