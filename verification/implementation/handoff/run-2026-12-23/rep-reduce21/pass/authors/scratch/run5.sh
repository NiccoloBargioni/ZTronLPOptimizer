#!/bin/zsh
# with build 5: sizes and nodes of the family, and the corpus, with the fix taken out and with it
N=/private/tmp/claude-501/s/523035753280/scratchpad/run
S=$N/rep-reduce21; PKG=$N/lane/pkg; L=$S/logs
strip() { sed 's/\x1b\[[0-9;]*m//g'; }
cd $PKG
while ! zsh $N/tools/build_lock.sh take reduce21; do sleep 5; done
for m in fix-out ""; do
  echo "${m:-kit}: start $(date -u +%H:%M:%S) $(uptime)"
  ZZ_MUTANT=$m MPR03_CORPUS=$PKG/.corpora/miplib3 swift test --skip-build --filter 'howOftenTheRuleFiresOnTheCorpus' 2>&1 | strip > $L/corpus-5-${m:-kit}.log
  echo "${m:-kit}: corpus done $(date -u +%H:%M:%S)"
  ZZ_MUTANT=$m ZZ_FAMILY=5100 ZZ_LIMITS=0:1 swift test --skip-build --filter 'ZZReduceDiagnosis.*theFamily' 2>&1 | strip > $L/zz-size-5-${m:-kit}.log
  echo "${m:-kit}: family done $(date -u +%H:%M:%S) $(uptime)"
done
zsh $N/tools/build_lock.sh release reduce21
