#!/bin/zsh
# the mutants, each by its switch, on the copy of the bundle of build 3 (under the place that hold 4 has)
N=/private/tmp/claude-501/s/523035753280/scratchpad/run; S=$N/rep-claims23; B=$S/authors/scratch/bundle-after; R=$S/authors/scratch/run-bundle.zsh
F='ProofBesideAnAnswerTests|ProvedAnswersTests/(anAnswerOfTheRunWithoutScalingIsLeftAsItIs|anOptimumThatNoDualsProveIsNotTaken|whatTheFurtherRunsProveIsTheOptimumOnASeededFamily)|LostAnswersFindingTests/(aHealthyProgramIsNotCalledInfeasible|anAnswerOfTheRunWithoutScalingIsNotOffByMoreThanTheCheckAllows)'
for name in none after-a-proof without-the-checker without-the-duals any-proof claim-unasked scaled-claim no-warning no-floors stored-sides no-reach proved-claim own-step v01-step standing-step no-scale-guard no-stop-guard long-doubt; do
  ZZ_MUTANT=$name zsh $R $B "$F" 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $S/logs/build-3-mutant-$name.log
  echo "$name: $(grep 'Test run with' $S/logs/build-3-mutant-$name.log | cut -c1-90) $(date -u +%H:%M:%S) RED $(zsh $N/tools/names.sh $S/logs/build-3-mutant-$name.log | tr '\n' ' ')"
done
echo DONE
