#!/bin/zsh
# every mutant on the real source file, one by one: build, the kit's tests, the names that are red; then the kit's files back
N=/private/tmp/claude-501/s/523035753280/scratchpad/run; PKG=$N/lane/pkg; S=$N/rep-lost22; K=$S/authors/kit-sources
M=$S/authors/mutants; L=$S/logs/mutants; mkdir -p $L; cd $PKG || exit 2
typeset -A MUTANT_NAMES; source $M/prove-names.zsh
back() { ( cd $K && find Sources Tests -type f ) | while read f; do cmp -s $K/$f $PKG/$f || cp $K/$f $PKG/$f; done }
until zsh $N/tools/build_lock.sh take lost22; do echo again; done
for name in ${@}; do
  back
  ( cd $M/$name && find . -type f | sed 's#^\./##' ) | while read f; do cp $M/$name/$f $PKG/$f; done
  { date -u; uptime; swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' } > $L/$name-build.log
  if ! grep -q 'Build complete' $L/$name-build.log; then echo "$name: DOES NOT BUILD $(grep error: $L/$name-build.log | head -3)"; continue; fi
  if [ $name = fix-out ]; then skip=(); else skip=(--skip aHealthyAnswerIsNotLostToTheRunWithoutScaling); fi
  { date -u; uptime; swift test --skip-build --filter 'ProvedAnswersTests|SecondSolveLostAnswerFindingTests' $skip 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $L/$name.log
  zsh $N/tools/names.sh $L/$name.log | sort -u > $L/$name-names.txt
  echo "$name: $(grep -E 'Test run with' $L/$name.log | cut -c3-90) | red: $(tr '\n' ' ' < $L/$name-names.txt)| owed and GREEN: $(printf '%s\n' ${=MUTANT_NAMES[$name]} | sort -u | comm -13 $L/$name-names.txt - | tr '\n' ' ')| $(grep -E 'unexpected signal|Fatal error|crashed' $L/$name.log | head -2 | cut -c1-200)"
done
back
for f in $(cd $K && find Sources Tests -type f); do cmp $K/$f $PKG/$f || echo "NOT BACK: $f"; done
zsh $N/tools/build_lock.sh release lost22
