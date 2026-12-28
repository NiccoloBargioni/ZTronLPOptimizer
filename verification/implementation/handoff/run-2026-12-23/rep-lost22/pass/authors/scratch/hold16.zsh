#!/bin/zsh
# hold 16: the kit after its last change (a comment of ProvedAnswersTests.swift): built, its tests and the re-read pins, compared with the kept sources
N=/private/tmp/claude-501/s/523035753280/scratchpad/run; PKG=$N/lane/pkg; S=$N/rep-lost22; K=$S/authors/kit-sources
PINS='noPlantedProblemIsAskedAgainForItsForcingRows|onlyTheWordDiffersAndOnlyBeyondTheCheck|theModelsWhoseTermsCancelKeepTheirOptima|theWidePlantedModelsKeepTheirOptima|whatTheReviewsReadingCountsOnWideProblemsIsNotTheRules|onTheSeededNearMultiplesTheDefaultAnswersAsWithoutPresolve'
cd $PKG || exit 2
until zsh $N/tools/build_lock.sh take lost22; do echo again; done
{ date -u; uptime; swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/build-last.log
echo "LAST BUILD: $(grep -E 'Build complete|error:' $S/logs/build-last.log | head -5)"
{ date -u; uptime; swift test --skip-build --filter "ZTronLPSimplexTests\..*(ProvedAnswersTests|LostAnswersFindingTests|SecondSolveLostAnswerFindingTests|aWithdrawnClaimOfThePresolvedProblemIsNotTheAnswer|$PINS)" 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/kit-tests-final.log
zsh $N/tools/names.sh $S/logs/kit-tests-final.log | sort -u > $S/logs/kit-tests-final-names.txt
echo "KIT TESTS FINAL: $(grep -E 'Test run with' $S/logs/kit-tests-final.log | cut -c3-120) | red: $(tr '\n' ' ' < $S/logs/kit-tests-final-names.txt) [$(date -u +%H:%M:%S); $(uptime | sed 's/.*load averages*: //')]"
for f in $(cd $K && find Sources Tests -type f); do cmp $K/$f $PKG/$f || echo "DIFFERS: $f"; done; echo "compared; diagnostics left: $(find $PKG/Tests $PKG/Sources -name 'ZZ*' | wc -l | tr -d ' ')"
zsh $N/tools/build_lock.sh release lost22
