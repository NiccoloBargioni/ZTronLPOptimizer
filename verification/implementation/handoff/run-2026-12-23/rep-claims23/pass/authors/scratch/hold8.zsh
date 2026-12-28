#!/bin/zsh
# build 5 (under the place that hold 4 has, or a new one): the kit as it is, without the diagnostic; the findings, the tests of the repair and
# the filter of the brief
N=/private/tmp/claude-501/s/523035753280/scratchpad/run; PKG=$N/lane/pkg; S=$N/rep-claims23; cd $PKG || exit 2
FILTER='SecondSolve|ReviewDEF01Group|CertifiedPostsolve|PresolveCertificate|netlibIsNotSolvedAgain|Unbounded|ProvedAnswers|LostAnswers|GivenUpSlack|WithinTheCheck|BeyondTheCheckSwitch|NearMultipleMeasureNote|DefaultLeavesNearMultiples'
OWN='LostAnswersFinding|ProofBesideAnAnswer|ClaimOfTheScaledRunFinding|ProvedAnswers'
[ -e $PKG/Tests/ZTronLPSimplexTests/ZZClaims23Tests.swift ] && { echo "the diagnostic is still in the lane"; exit 3; }
for f in $S/authors/kit-sources/Sources/ZTronLPSimplex/*.swift; do cmp $f $PKG/Sources/ZTronLPSimplex/${f:t} || exit 4; done
{ date -u; uptime; swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/build-5.log
echo "BUILD 5: $(grep -E 'Build complete|error:' $S/logs/build-5.log | grep -v 'SwiftCompile normal' | head -12) $(date -u +%H:%M:%S)"
grep -q 'Build complete' $S/logs/build-5.log || exit 1
{ date -u; uptime; swift test --skip-build --filter "ZTronLPSimplexTests\..*($OWN)" 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/own-5.log
echo "OWN $(grep 'Test run with' $S/logs/own-5.log) $(date -u +%H:%M:%S)"
zsh $N/tools/names.sh $S/logs/own-5.log
{ date -u; uptime; swift test --skip-build --filter "ZTronLPSimplexTests\..*($FILTER)" 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/filter-after.log
zsh $N/tools/names.sh $S/logs/filter-after.log | sort -u > $S/logs/filter-after-names.txt
echo "FILTER AFTER $(grep 'Test run with' $S/logs/filter-after.log) red $(grep -c . $S/logs/filter-after-names.txt) $(date -u +%H:%M:%S)"
diff $S/logs/filter-before-names.txt $S/logs/filter-after-names.txt
echo DONE
