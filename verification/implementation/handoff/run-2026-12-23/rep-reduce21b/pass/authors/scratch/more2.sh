#!/bin/zsh
# on the products of build 2 (third start): the mutants by their switches on my tests, the note's count, the family without the rows' note
N=/private/tmp/claude-501/s/523035753280/scratchpad/run
S=$N/rep-reduce21b; PKG=$N/lane/pkg; L=$S/logs; B=build-2c
strip() { sed 's/\x1b\[[0-9;]*m//g'; }
cd $PKG
while ! zsh $N/tools/build_lock.sh take reduce21b; do sleep 5; done
echo "more start $(date -u +%H:%M:%S) $(uptime)"
for m in note-never note-always after-a-limit after-optimal lost-point worse-point contradiction as-reduced no-singleton-note; do
  ZZ_MUTANT=$m swift test --skip-build --filter 'ReducedAnswersThatStay|ReducedEndsFinding|SecondReducedRunTests|CoarseEndNote|ReducedEndsParts' 2>&1 | strip > $L/$B-mutant-$m.log
  echo "$m: $(zsh $N/tools/names.sh $L/$B-mutant-$m.log | tr '\n' ' ')"
done
for from in 0 122400; do
  echo "note, sample $from: start $(date -u +%H:%M:%S) $(uptime)"
  ZZ_NOTE=1 ZZ_FROM=$from ZZ_PER=5100 swift test --skip-build --filter 'zzTheFamilyBehindReduce' 2>&1 | strip > $L/$B-zz-$from-note.log
  grep "Test run with 1 test" $L/$B-zz-$from-note.log
done
for from in 0 122400; do
  echo "no-singleton-note, sample $from: start $(date -u +%H:%M:%S) $(uptime)"
  ZZ_MUTANT=no-singleton-note ZZ_NOTE=1 ZZ_FROM=$from ZZ_PER=5100 swift test --skip-build --filter 'zzTheFamilyBehindReduce' 2>&1 | strip > $L/$B-zz-$from-nosn.log
  grep "Test run with 1 test" $L/$B-zz-$from-nosn.log
done
ZZ_MUTANT=no-singleton-note ZZ_SIBLINGS=1 swift test --skip-build --filter 'zzTheSiblings' 2>&1 | strip > $L/$B-siblings-nosn.log
grep "@@S" $L/$B-siblings-nosn.log | grep reduce
echo "more done $(date -u +%H:%M:%S) $(uptime)"
zsh $N/tools/build_lock.sh release reduce21b
