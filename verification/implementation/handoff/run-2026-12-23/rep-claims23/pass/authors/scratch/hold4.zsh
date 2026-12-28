#!/bin/zsh
# hold 4: build 3 (the sources of the kit with every mutant behind a switch that nothing sets, and the diagnostic), the findings and the
# tests of the repair, a copy of the bundle, and from the copy the counts of after: sample 2, sample 1, netlib, the programs without an optimum
N=/private/tmp/claude-501/s/523035753280/scratchpad/run; PKG=$N/lane/pkg; S=$N/rep-claims23; cd $PKG || exit 2
OWN='LostAnswersFinding|ProofBesideAnAnswer|ClaimOfTheScaledRunFinding|ProvedAnswers'
until zsh $N/tools/build_lock.sh take claims23; do echo again; sleep 2; done
{ date -u; uptime; swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/build-3.log
echo "BUILD 3: $(grep -E 'Build complete|error:' $S/logs/build-3.log | head -12)"
if grep -q 'Build complete' $S/logs/build-3.log; then
  B=$S/authors/scratch/bundle-after; mkdir -p $B; cp -R $PKG/.build/out/Products/Debug/ZTronLPSimplexTests.xctest $PKG/.build/out/Products/Debug/*.bundle $B/ 2>/dev/null
  echo "COPIED $(ls $B | wc -l) $(date -u +%H:%M:%S)"
  R=$S/authors/scratch/run-bundle.zsh
  { date -u; uptime; zsh $R $B "$OWN" 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/own-3.log
  echo "OWN $(grep 'Test run with' $S/logs/own-3.log) $(date -u +%H:%M:%S)"
  ZZ_TAG=after-2 ZZ_SAMPLE=2 zsh $R $B 'ZZ23BaselineTests' > $S/logs/baseline-after-2.log 2>&1
  echo "AFTER 2: $(grep -h 'Test run with' $S/logs/baseline-after-2.log) $(cat $S/logs/after-2/baseline-*.txt | grep -c .) $(date -u +%H:%M:%S) [$(uptime | sed 's/.*load averages*: //')]"
  ZZ_TAG=after-1 ZZ_SAMPLE=1 zsh $R $B 'ZZ23BaselineTests' > $S/logs/baseline-after-1.log 2>&1
  echo "AFTER 1: $(grep -h 'Test run with' $S/logs/baseline-after-1.log) $(cat $S/logs/after-1/baseline-*.txt | grep -c .) $(date -u +%H:%M:%S) [$(uptime | sed 's/.*load averages*: //')]"
  ZZ_TAG=after zsh $R $B 'ZZ23NetlibTests' > $S/logs/netlib-after.log 2>&1
  ZZ_TAG=after zsh $R $B 'ZZ23NoOptimumTests' > $S/logs/none-after.log 2>&1
  echo "NONE AFTER: $(grep -h 'Test run with' $S/logs/none-after.log) $(date -u +%H:%M:%S)"
fi
zsh $N/tools/build_lock.sh release claims23
echo DONE
