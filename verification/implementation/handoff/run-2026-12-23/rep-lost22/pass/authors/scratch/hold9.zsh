#!/bin/zsh
# hold 9: the MPS files of the new answers of the two families (build 6), the proof run (the fix taken out: the kit's tests, the finding's,
# the re-read pins, the two families solve by solve), then every other mutant on the real source file, then the kit's files back without the
# diagnostic, the last build and the kit's tests on it. $1 = the list for ZZ_MPS
N=/private/tmp/claude-501/s/523035753280/scratchpad/run; PKG=$N/lane/pkg; S=$N/rep-lost22; K=$S/authors/kit-sources
M=$S/authors/mutants; L=$S/logs/mutants; mkdir -p $L; cd $PKG || exit 2
PINS='noPlantedProblemIsAskedAgainForItsForcingRows|onlyTheWordDiffersAndOnlyBeyondTheCheck|theModelsWhoseTermsCancelKeepTheirOptima|theWidePlantedModelsKeepTheirOptima|whatTheReviewsReadingCountsOnWideProblemsIsNotTheRules|onTheSeededNearMultiplesTheDefaultAnswersAsWithoutPresolve'
KIT='ProvedAnswersTests|SecondSolveLostAnswerFindingTests'
typeset -A MUTANT_NAMES; source $M/prove-names.zsh
back() { ( cd $K && find Sources Tests -type f ) | while read f; do cmp -s $K/$f $PKG/$f || cp $K/$f $PKG/$f; done }
until zsh $N/tools/build_lock.sh take lost22; do echo again; done
[ -n "$1" ] && ZZ_MPS=$1 swift test --skip-build --filter 'ZZLost22FamiliesTests/mps' > $S/logs/probe-6-mps.log 2>&1
for name in fix-out unproved status claim-of-run limit-of-run limit-of-solve scale-factors claim-without-presolve audit own-step; do
  back
  ( cd $M/$name && find . -type f | sed 's#^\./##' ) | while read f; do cp $M/$name/$f $PKG/$f; done
  { date -u; uptime; swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' } > $L/$name-build.log
  if ! grep -q 'Build complete' $L/$name-build.log; then echo "$name: DOES NOT BUILD $(grep error: $L/$name-build.log | head -3)"; continue; fi
  if [ $name = fix-out ]; then skip=(); filter="$KIT|$PINS"; else skip=(--skip aHealthyAnswerIsNotLostToTheRunWithoutScaling); filter=$KIT; fi
  { date -u; uptime; swift test --skip-build --filter "ZTronLPSimplexTests\..*($filter)" $skip 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $L/$name.log
  zsh $N/tools/names.sh $L/$name.log | sort -u > $L/$name-names.txt
  echo "$name: $(grep -E 'Test run with' $L/$name.log | cut -c3-90) | red: $(tr '\n' ' ' < $L/$name-names.txt)| owed and GREEN: $(printf '%s\n' ${=MUTANT_NAMES[$name]} | sort -u | comm -13 $L/$name-names.txt - | tr '\n' ' ')| $(grep -E 'unexpected signal|Fatal error|crashed' $L/$name.log | head -2 | cut -c1-200) [$(date -u +%H:%M:%S)]"
  if [ $name = fix-out ]; then
    ZZ_TAG=families-before swift test --skip-build --filter 'ZZLost22FamiliesTests' > $S/logs/probe-7-families-before.log 2>&1
    rm $PKG/Tests/ZTronLPSimplexTests/ZZLost22Tests.swift
  fi
done
back
for f in $(cd $K && find Sources Tests -type f); do cmp $K/$f $PKG/$f || echo "NOT BACK: $f"; done
{ date -u; uptime; swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/build-final.log
echo "LAST BUILD: $(grep -E 'Build complete|error:' $S/logs/build-final.log | head -5) warnings in the kit's files: $(grep 'warning:' $S/logs/build-final.log | grep -c 'ProvedAnswers\|LostAnswers')"
{ date -u; uptime; swift test --skip-build --filter "ZTronLPSimplexTests\..*($KIT|LostAnswersFindingTests|aWithdrawnClaimOfThePresolvedProblemIsNotTheAnswer|$PINS)" 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/kit-tests-final.log
zsh $N/tools/names.sh $S/logs/kit-tests-final.log | sort -u > $S/logs/kit-tests-final-names.txt
echo "KIT TESTS FINAL: $(grep -E 'Test run with' $S/logs/kit-tests-final.log | cut -c3-120) | red: $(tr '\n' ' ' < $S/logs/kit-tests-final-names.txt) [$(date -u +%H:%M:%S); $(uptime | sed 's/.*load averages*: //')]"
zsh $N/tools/build_lock.sh release lost22
