#!/bin/zsh
# the baseline, on the build that stands in PKG (nothing changed yet)
N=/private/tmp/claude-501/s/523035753280/scratchpad/run
S=$N/rep-reduce21; PKG=$N/lane/pkg; L=$S/logs
cd $PKG
while ! zsh $N/tools/build_lock.sh take reduce21; do sleep 5; done
echo "start $(date -u +%H:%M:%S) $(uptime)"
MPR03_SEEDS=94423,78427,5911 swift test --skip-build --filter 'whatHappensOnTheModelsNamed' 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $L/named-before.log
echo "named done $(date -u +%H:%M:%S)"
swift test --skip-build --filter 'ReducedEnds|PlainEnds|ReviewMPR03|ReviewMPR04|PresolveMILP|HandedOnEnds|KnownEnds' 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $L/filter-before.log
zsh $N/tools/names.sh $L/filter-before.log > $L/filter-names-before.txt
echo "filter done $(date -u +%H:%M:%S) $(uptime)"; grep "Test run with" $L/filter-before.log
MPR03_DUMP=1 MPR03_PER=5100 swift test --skip-build --filter 'withTheRuleTheSearchAnswersWhatItAnswersWithoutIt' 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $L/fam-before.log
echo "family done $(date -u +%H:%M:%S) $(uptime)"; grep "Test run with" $L/fam-before.log
zsh $N/tools/build_lock.sh release reduce21
