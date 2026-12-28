#!/bin/zsh
# hold 1: build 1 (the untouched sources with the diagnostic), the three cases, the filter of before
N=/private/tmp/claude-501/s/523035753280/scratchpad/run; PKG=$N/lane/pkg; S=$N/rep-claims23; cd $PKG || exit 2
FILTER='SecondSolve|ReviewDEF01Group|CertifiedPostsolve|PresolveCertificate|netlibIsNotSolvedAgain|Unbounded|ProvedAnswers|LostAnswers|GivenUpSlack|WithinTheCheck|BeyondTheCheckSwitch|NearMultipleMeasureNote|DefaultLeavesNearMultiples'
until zsh $N/tools/build_lock.sh take claims23; do echo again; done
{ date -u; uptime; swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/build-1.log
echo "BUILD 1: $(grep -E 'Build complete|error:' $S/logs/build-1.log | head -8)"
if grep -q 'Build complete' $S/logs/build-1.log; then
  ZZ_TAG=cases swift test --skip-build --filter 'ZTronLPSimplexTests.ZZ23CaseTests' 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $S/logs/cases.log
  echo "CASES $(grep 'Test run with' $S/logs/cases.log) $(date -u +%H:%M:%S)"
  { date -u; uptime; swift test --skip-build --filter "ZTronLPSimplexTests\..*($FILTER)" --skip ZZ23 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/filter-before.log
  zsh $N/tools/names.sh $S/logs/filter-before.log | sort -u > $S/logs/filter-before-names.txt
  echo "FILTER BEFORE $(grep 'Test run with' $S/logs/filter-before.log) red $(grep -c . $S/logs/filter-before-names.txt) $(date -u +%H:%M:%S)"
fi
zsh $N/tools/build_lock.sh release claims23
