#!/bin/zsh
# with build 3 (every change of authors/mutants behind a switch): the suites under each, then the whole filter and the family
N=/private/tmp/claude-501/s/523035753280/scratchpad/run
S=$N/rep-reduce21; PKG=$N/lane/pkg; L=$S/logs
strip() { sed 's/\x1b\[[0-9;]*m//g'; }
cd $PKG
while ! zsh $N/tools/build_lock.sh take reduce21; do sleep 5; done
echo "mutants start $(date -u +%H:%M:%S) $(uptime)"
for m in fix-out every-end run-half beyond worth meet-always meet-units meet-tolerance engine-known inherited near run-side no-halves side-half terms-half own-half moved-side carry; do
  ZZ_MUTANT=$m swift test --skip-build --filter 'OpenEnds|ReducedEnds' 2>&1 | strip > $L/mutants/$m.log
  echo "== $m: $(zsh $N/tools/names.sh $L/mutants/$m.log | tr '\n' ' ')"
done
echo "mutants done $(date -u +%H:%M:%S)"
swift test --skip-build --filter 'ReducedEnds|PlainEnds|ReviewMPR03|ReviewMPR04|PresolveMILP|HandedOnEnds|KnownEnds|OpenEnds' 2>&1 | strip > $L/filter-b3.log
zsh $N/tools/names.sh $L/filter-b3.log > $L/filter-names-b3.txt
echo "filter done $(date -u +%H:%M:%S) $(uptime)"; grep "Test run with" $L/filter-b3.log
echo "red now and not before:"; comm -13 $L/filter-names-before.txt $L/filter-names-b3.txt
echo "red before and not now:"; comm -23 $L/filter-names-before.txt $L/filter-names-b3.txt
MPR03_DUMP=1 MPR03_PER=5100 swift test --skip-build --filter 'withTheRuleTheSearchAnswersWhatItAnswersWithoutIt' 2>&1 | strip > $L/fam-b3.log
echo "family done $(date -u +%H:%M:%S) $(uptime)"; grep "Test run with" $L/fam-b3.log
zsh $N/tools/build_lock.sh release reduce21
