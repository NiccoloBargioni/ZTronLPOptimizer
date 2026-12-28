#!/bin/zsh
# hold 3: build 2 (the repair with its tests and the diagnostic), the findings and the new tests, the cases, the filter, and from a copy of
# the bundle the counts of after: samples 2 and 1, the programs without an optimum, netlib
N=/private/tmp/claude-501/s/523035753280/scratchpad/run; PKG=$N/lane/pkg; S=$N/rep-claims23; cd $PKG || exit 2
FILTER='SecondSolve|ReviewDEF01Group|CertifiedPostsolve|PresolveCertificate|netlibIsNotSolvedAgain|Unbounded|ProvedAnswers|LostAnswers|GivenUpSlack|WithinTheCheck|BeyondTheCheckSwitch|NearMultipleMeasureNote|DefaultLeavesNearMultiples'
OWN='LostAnswersFinding|ProofBesideAnAnswer|ClaimOfTheScaledRunFinding|ProvedAnswers'
until grep -q 'LOCK released' $S/logs/hold2.out || ! pgrep -f hold2.zsh > /dev/null; do sleep 3; done
until zsh $N/tools/build_lock.sh take claims23; do echo again; sleep 2; done
{ date -u; uptime; swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/build-2.log
echo "BUILD 2: $(grep -E 'Build complete|error:' $S/logs/build-2.log | head -12)"
if grep -q 'Build complete' $S/logs/build-2.log; then
  { date -u; uptime; swift test --skip-build --filter "ZTronLPSimplexTests\..*($OWN)" --skip ZZ23 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/own-2.log
  echo "OWN $(grep 'Test run with' $S/logs/own-2.log) $(date -u +%H:%M:%S)"
  ZZ_TAG=cases-after swift test --skip-build --filter 'ZTronLPSimplexTests.(ZZ23CaseTests|ZZ23ScaledClaimTests)' 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $S/logs/cases-after.log
  B=$S/authors/scratch/bundle-after-2; mkdir -p $B; cp -R $PKG/.build/out/Products/Debug/ZTronLPSimplexTests.xctest $PKG/.build/out/Products/Debug/*.bundle $B/ 2>/dev/null
  echo "COPIED $(ls $B | wc -l) $(date -u +%H:%M:%S)"
  R=$S/authors/scratch/run-bundle.zsh
  ZZ_TAG=after-2 ZZ_SAMPLE=2 zsh $R $B 'ZZ23BaselineTests' > $S/logs/baseline-after-2.log 2>&1
  echo "AFTER 2: $(grep -h 'Test run with' $S/logs/baseline-after-2.log) $(cat $S/logs/after-2/baseline-*.txt | grep -c .) $(date -u +%H:%M:%S) [$(uptime | sed 's/.*load averages*: //')]"
  { date -u; uptime; swift test --skip-build --filter "ZTronLPSimplexTests\..*($FILTER)" --skip ZZ23 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/filter-after-2.log
  zsh $N/tools/names.sh $S/logs/filter-after-2.log | sort -u > $S/logs/filter-after-2-names.txt
  echo "FILTER AFTER $(grep 'Test run with' $S/logs/filter-after-2.log) red $(grep -c . $S/logs/filter-after-2-names.txt) $(date -u +%H:%M:%S)"
  ZZ_TAG=after-1 ZZ_SAMPLE=1 zsh $R $B 'ZZ23BaselineTests' > $S/logs/baseline-after-1.log 2>&1
  echo "AFTER 1: $(grep -h 'Test run with' $S/logs/baseline-after-1.log) $(cat $S/logs/after-1/baseline-*.txt | grep -c .) $(date -u +%H:%M:%S) [$(uptime | sed 's/.*load averages*: //')]"
  ZZ_TAG=after zsh $R $B 'ZZ23NetlibTests' > $S/logs/netlib-after.log 2>&1
  ZZ_TAG=after zsh $R $B 'ZZ23NoOptimumTests' > $S/logs/none-after.log 2>&1
  echo "NONE AFTER: $(grep -h 'Test run with' $S/logs/none-after.log) $(date -u +%H:%M:%S)"
fi
zsh $N/tools/build_lock.sh release claims23
