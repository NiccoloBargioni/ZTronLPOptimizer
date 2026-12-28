#!/bin/zsh
# filter.sh <tag> [filter] [args]: the filter of the search target in one hold, its names, and what moved against the run before.
N=/private/tmp/claude-501/s/523035753280/scratchpad/run; S=$N/rep-cuts; PKG=$N/lane/pkg; tag=$1; shift
F='ZTronLPBranchAndBoundTests\..*(Cut|Gomory|MIR|Clique|Knapsack|Tableau)'
cd $PKG || exit 2
while ! zsh $N/tools/build_lock.sh take cuts > /dev/null 2>&1; do sleep 5; done
uptime | sed 's/.*load/load/' > $S/logs/cut-filter-$tag.uptime
swift test --skip-build --filter "$F" --skip ZZCutsFamily "$@" 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $S/logs/cut-filter-$tag.log
zsh $N/tools/build_lock.sh release cuts > /dev/null
uptime | sed 's/.*load/load/' >> $S/logs/cut-filter-$tag.uptime
zsh $N/tools/names.sh $S/logs/cut-filter-$tag.log | sort -u > $S/logs/cut-filter-$tag-names.txt
grep 'Test run with' $S/logs/cut-filter-$tag.log | tail -1; cat $S/logs/cut-filter-$tag.uptime
sort -u $S/logs/cut-filter-before-names.txt > $S/logs/.before; 
echo "red before and green now:"; comm -23 $S/logs/.before $S/logs/cut-filter-$tag-names.txt
echo "red now and not before:"; comm -13 $S/logs/.before $S/logs/cut-filter-$tag-names.txt
echo "done $(date -u +%H:%M:%S) UTC"
