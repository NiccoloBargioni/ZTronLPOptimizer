H=/private/tmp/claude-501/s/225754098142/scratchpad/heu; S=$H/steps/SPX-04.5c; P=$H/steps/SPX-04.4/files
D=Sources/ZTronLPSimplex/SimplexEngine+Driver.swift
cd $H/spx || exit 1
show() { grep "✘" $1 | grep -v "^\[" | grep "theTreeStartsFromTheNumbersOfTheLoopsLastReSolve\|aSearchWithoutCutsIsWhatItWasBeforeTheLoop\|Test run\|Suite " | sed 's/ after [0-9.]* seconds//' | cut -c1-420; grep "Test run with\|error:" $1 | grep -v "^\[" | tail -2 | cut -c1-200; }
date +%s
swift test --filter BranchAndBoundCutWiringTests > $S/records-as-built.log 2>&1; echo "as built: exit $?"; show $S/records-as-built.log
for m in a b c; do
  python3 -I $S/work/mutate.py $m $D || { cp $P/$D $D; echo "mutant $m did not apply"; continue; }
  diff $P/$D $D > $S/records-mutant-$m.diff
  swift test --filter BranchAndBoundCutWiringTests > $S/records-mutant-$m.log 2>&1; echo "mutant $m: exit $?"
  cp $P/$D $D; cmp $P/$D $D && echo "mutant $m put back, cmp equal"
  show $S/records-mutant-$m.log
done
date +%s
