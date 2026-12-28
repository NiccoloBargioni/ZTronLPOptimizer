#!/bin/zsh
# with build 5: the presolve of mode .reduceMILP on the model of 115,000 entries, alone, with the fix taken out and with it
N=/private/tmp/claude-501/s/523035753280/scratchpad/run
S=$N/rep-reduce21; PKG=$N/lane/pkg; L=$S/logs
cd $PKG
while ! zsh $N/tools/build_lock.sh take reduce21; do sleep 5; done
for m in "" fix-out; do
  echo "${m:-kit}: start $(date -u +%H:%M:%S) $(uptime)"
  ZZ_MUTANT=$m swift test --skip-build --filter 'whatTheRuleCostsOnAModelOfAHundredThousandEntries' 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $L/cost-5-${m:-kit}.log
  grep "@@T\|Test run with" $L/cost-5-${m:-kit}.log
done
echo "cost done $(date -u +%H:%M:%S) $(uptime)"
zsh $N/tools/build_lock.sh release reduce21
