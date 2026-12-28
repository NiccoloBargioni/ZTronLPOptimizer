#!/bin/zsh
# the clean kit on seeds of the family that no step of the pass has looked at: 122,400 more
N=/private/tmp/claude-501/s/523035753280/scratchpad/run
S=$N/rep-reduce21; PKG=$N/lane/pkg; L=$S/logs
cd $PKG
while ! zsh $N/tools/build_lock.sh take reduce21; do sleep 5; done
echo "fresh seeds: start $(date -u +%H:%M:%S) $(uptime)"
MPR03_DUMP=1 MPR03_FROM=122400 MPR03_PER=5100 swift test --skip-build --filter 'withTheRuleTheSearchAnswersWhatItAnswersWithoutIt' 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $L/fam-fresh-after.log
grep "Test run with" $L/fam-fresh-after.log
echo "fresh seeds: done $(date -u +%H:%M:%S) $(uptime)"
zsh $N/tools/build_lock.sh release reduce21
