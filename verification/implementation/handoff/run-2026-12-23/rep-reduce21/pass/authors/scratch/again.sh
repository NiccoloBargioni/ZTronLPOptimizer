#!/bin/zsh
# the family once more on the clean kit, for the time alone; then the type check of the kit's core tests against fix-out
N=/private/tmp/claude-501/s/523035753280/scratchpad/run
S=$N/rep-reduce21; PKG=$N/lane/pkg; L=$S/logs
while ! grep -q "LOCK released" $L/after.out; do sleep 2; done
NAMES=fix-out WITHTESTS=1 zsh $S/authors/scratch/typecheck.sh > $L/typecheck-3.out 2>&1
cd $PKG
while ! zsh $N/tools/build_lock.sh take reduce21; do sleep 5; done
echo "family again: start $(date -u +%H:%M:%S) $(uptime)"
ps -Ao pcpu,comm | sort -rn | head -4
time (MPR03_DUMP=1 MPR03_PER=5100 swift test --skip-build --filter 'withTheRuleTheSearchAnswersWhatItAnswersWithoutIt' 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $L/fam-after-2.log)
grep "Test run with" $L/fam-after-2.log
echo "family again: done $(date -u +%H:%M:%S) $(uptime)"
zsh $N/tools/build_lock.sh release reduce21
