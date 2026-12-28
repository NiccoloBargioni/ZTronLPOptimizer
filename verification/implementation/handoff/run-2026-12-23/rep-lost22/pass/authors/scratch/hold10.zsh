#!/bin/zsh
# hold 10: the mutant claim-of-solve; the kit's files back, built, their tests; then the six parts of the branch-and-bound target on that
# build against the lists of before
N=/private/tmp/claude-501/s/523035753280/scratchpad/run; PKG=$N/lane/pkg; S=$N/rep-lost22; K=$S/authors/kit-sources; M=$S/authors/mutants; L=$S/logs/mutants
H=/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/run-2026-12-23/rep-cuts/prove
cd $PKG || exit 2
typeset -A MUTANT_NAMES; source $M/prove-names.zsh
back() { ( cd $K && find Sources Tests -type f ) | while read f; do cmp -s $K/$f $PKG/$f || cp $K/$f $PKG/$f; done }
until zsh $N/tools/build_lock.sh take lost22; do echo again; done
name=claim-of-solve
( cd $M/$name && find . -type f | sed 's#^\./##' ) | while read f; do cp $M/$name/$f $PKG/$f; done
{ date -u; uptime; swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' } > $L/$name-build.log
{ date -u; uptime; swift test --skip-build --filter 'ZTronLPSimplexTests\..*(ProvedAnswersTests|SecondSolveLostAnswerFindingTests)' --skip aHealthyAnswerIsNotLostToTheRunWithoutScaling 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $L/$name.log
zsh $N/tools/names.sh $L/$name.log | sort -u > $L/$name-names.txt
echo "$name: $(grep -E 'Build complete|error:' $L/$name-build.log | head -2) $(grep -E 'Test run with' $L/$name.log | cut -c3-90) | red: $(tr '\n' ' ' < $L/$name-names.txt)| owed and GREEN: $(printf '%s\n' ${=MUTANT_NAMES[$name]} | sort -u | comm -13 $L/$name-names.txt - | tr '\n' ' ')| [$(date -u +%H:%M:%S)]"
back
for f in $(cd $K && find Sources Tests -type f); do cmp $K/$f $PKG/$f || echo "NOT BACK: $f"; done
{ date -u; uptime; swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/build-last.log
echo "LAST BUILD: $(grep -E 'Build complete|error:' $S/logs/build-last.log | head -5)"
{ date -u; uptime; swift test --skip-build --filter 'ZTronLPSimplexTests\..*(ProvedAnswersTests|LostAnswersFindingTests|SecondSolveLostAnswerFindingTests|aWithdrawnClaimOfThePresolvedProblemIsNotTheAnswer)' 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/kit-tests-last.log
zsh $N/tools/names.sh $S/logs/kit-tests-last.log | sort -u > $S/logs/kit-tests-last-names.txt
echo "KIT TESTS LAST: $(grep -E 'Test run with' $S/logs/kit-tests-last.log | cut -c3-120) | red: $(tr '\n' ' ' < $S/logs/kit-tests-last-names.txt) [$(date -u +%H:%M:%S)]"
k=0
for part in '[A-E]' '[F-N]' '([O-QS-Z]|[a-z_])' 'Review[A-M]' 'Review[N-Z0-9]' 'R(?!eview)'; do
  k=$(( k + 1 ))
  { date -u; uptime; swift test --skip-build --skip ReviewSPX01GroupSearch --skip SimplexOlderFinding --filter "ZTronLPBranchAndBoundTests\\.$part" 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/whole-bb$k-after.log
  zsh $N/tools/names.sh $S/logs/whole-bb$k-after.log | sort -u > $S/logs/whole-bb$k-after-names.txt
  echo "bb$k: $(grep -E 'Test run with' $S/logs/whole-bb$k-after.log | tail -1 | cut -c3-130) | red names $(grep -c . $S/logs/whole-bb$k-after-names.txt) [$(date -u +%H:%M:%S); $(uptime | sed 's/.*load averages*: //')]"
  echo "   gone: $(comm -23 <(sort -u $H/whole-bb$k-names.txt) $S/logs/whole-bb$k-after-names.txt | tr '\n' ' ')| new: $(comm -13 <(sort -u $H/whole-bb$k-names.txt) $S/logs/whole-bb$k-after-names.txt | tr '\n' ' ')"
done
zsh $N/tools/build_lock.sh release lost22
