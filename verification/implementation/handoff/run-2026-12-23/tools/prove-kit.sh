#!/bin/zsh
# prove-kit.sh <config>: the proof of a repair kit in the second lane, one task, everything in sequence.
#   1. the mutant: the kit's tests with the fix taken out (the files of MUTANT_BACK as S/base has them), built, the
#      kit's filter asked: every name of MUTANT_RED has to be red;
#   2. the kit as it is: the lane has to differ from the checkout in the kit's files and in no other; built; the
#      filter asked: no red name beyond EXPECTED, or the script stops before the long lists;
#   3. every whole-target list of TARGETS against the lists of BEFORE, name by name; then the names of ALONE alone.
# Nothing is written into the checkout. The lane keeps the kit at the end.
# The config (a zsh file) sets: TAG, S, KIT, F, EXPECTED (array), MUTANT_RED (array), BEFORE, and may set
# MUTANT_BACK (array of paths), TARGETS (array), ALONE (a filter), BBSKIP (array of --skip names).
# Several mutants, each the kit with a few of its own files changed: MUTANTS=(A B), MUTANT_FILES[A]=<folder with
# the changed files under their package paths>, MUTANT_NAMES[A]='name1 name2' (the names that have to be red).
# (Written 2026-12-25; recovered on 2026-12-28 from the sessions' transcripts after a restart of the machine
# emptied /private/tmp. Only the two lines that set N and P are new: they were absolute scratch paths.)
R=/Users/admin/Documents/ZTronLPOptimizer
N=${0:A:h:h}   # the run folder this script's tools folder lies in (make-run-folder.sh makes it)
P=$N/lane/pkg
H=$R/verification/implementation/handoff/run-2026-12-23
L=$N/tools/build_lock.sh; NAME=session
TARGETS=(Simplex Core InteriorPoint bb Optimizer CPSAT Integration pins Conditioning Liveness Numerics TestSupport)
MUTANT_BACK=(); ALONE=''; EXPECTED=(); MUTANT_RED=(); MUTANTS=(); typeset -A MUTANT_FILES MUTANT_NAMES
source $1 || { echo "no config $1"; exit 2 }
K=$S/kits/$KIT; M=$H/$TAG/prove; mkdir -p $M
[ -f $K/files.txt ] || { echo "no kit $K"; exit 2 }
cd $P || exit 2
echo "prove-kit $TAG/$KIT starts $(date -u +%H:%M:%S) UTC; $(uptime | sed 's/.*load/load/')"
zz=($P/Tests/*/ZZ*(N) $P/Sources/*/ZZ*(N)); [ ${#zz} -eq 0 ] || { echo "a diagnostic file is in the way: $zz"; exit 3 }
grep -v '^DELETED ' $K/files.txt | grep . > $M/kit-files.txt
grep '^DELETED ' $K/files.txt | sed 's/^DELETED //' > $M/kit-deleted.txt
echo "the kit: $(grep -c . $M/kit-files.txt) files ($(grep -c '^Sources/' $M/kit-files.txt) sources), $(grep -c . $M/kit-deleted.txt) deleted"
moved=0
while read f; do
  if [ -e $S/base/$f ]; then cmp -s $S/base/$f $R/$f || { echo "THE CHECKOUT MOVED: $f"; moved=1 }
  else [ ! -e $R/$f ] || { echo "ALREADY IN THE CHECKOUT: $f"; moved=1 }; fi
done < $M/kit-files.txt
while read f; do cmp -s $S/base/$f $R/$f || { echo "THE CHECKOUT MOVED (a file the kit deletes): $f"; moved=1 }; done < $M/kit-deleted.txt
[ $moved = 0 ] || { echo "STOPPED: the kit was not made on the checkout as it is"; exit 4 }
build() { # $1 = tag
  while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
  local t0=$(date +%s)
  swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $M/build-$1.log
  zsh $L release $NAME > /dev/null 2>&1
  if grep -q "error:" $M/build-$1.log; then grep -E "error:" $M/build-$1.log | sort -u | head -20 | cut -c1-400; echo "BUILD FAILED ($1)"; return 1; fi
  echo "built $1 in $(( $(date +%s) - t0 )) s, warnings in the kit's files: $(grep -E 'warning:' $M/build-$1.log | grep -c -F -f $M/kit-files.txt) [$(date -u +%H:%M:%S)]"
}
run() { # $1 = name, then the arguments of swift test; in the lane
  local name=$1; shift
  while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
  local t1=$(date +%s)
  swift test --skip-build "$@" 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $M/$name.log
  zsh $L release $NAME > /dev/null 2>&1
  zsh $N/tools/names.sh $M/$name.log | sort -u > $M/$name-names.txt
  echo "$name: $(grep -E 'Test run with' $M/$name.log | tail -1 | cut -c3-100) | red names $(grep -c . $M/$name-names.txt) [$(( $(date +%s) - t1 )) s, $(date -u +%H:%M:%S); $(uptime | sed 's/.*load averages*: //' | cut -d' ' -f1)]"
}
kitin() {
  while read f; do mkdir -p $P/${f:h}; cp $K/$f $P/$f; done < $M/kit-files.txt
  while read f; do rm -f $P/$f; done < $M/kit-deleted.txt
}
# 1. the mutants: one for each name of MUTANTS (the kit with the files of the folder MUTANT_FILES[name] over it; the
#    names of MUTANT_NAMES[name], separated by spaces, have to be red), or the one of MUTANT_BACK and MUTANT_RED
onemutant() { # $1 = tag ('' or -name), $2 = the names that have to be red, separated by spaces
  if build mutant$1; then
    run mutant$1-filter --filter "$F"
    echo "   red under the mutant$1 ($(grep -c . $M/mutant$1-filter-names.txt)): $(tr '\n' ' ' < $M/mutant$1-filter-names.txt)"
    printf '%s\n' ${=2} | grep . | sort -u > $M/mutant$1-must-be-red.txt
    echo "   of the names that have to be red under the mutant$1, GREEN: $(comm -13 $M/mutant$1-filter-names.txt $M/mutant$1-must-be-red.txt | tr '\n' ' ')(end)"
    grep -E "recorded an issue" $M/mutant$1-filter.log | sed 's/^[^T]*Test //' | cut -c1-300 | sort -u | head -60
    grep -E "unexpected signal|signal code|Fatal error|crashed" $M/mutant$1-filter.log | cut -c1-300 | head -5
  else
    echo "THE MUTANT$1 DOES NOT BUILD: the kit's tests need what the fix adds; another mutant is owed"
  fi
}
if [ ${#MUTANTS} -gt 0 ]; then
  for name in $MUTANTS; do
    kitin
    D=$MUTANT_FILES[$name]
    [ -d "$D" ] || { echo "no folder for the mutant $name: $D"; exit 2 }
    ( cd $D && find . -type f | sed 's#^\./##' | sort ) > $M/mutant-$name-files.txt
    while read f; do
      grep -q -x -F "$f" $M/kit-files.txt || { echo "the mutant $name changes a file that is not the kit's: $f"; exit 2 }
      cp $D/$f $P/$f
    done < $M/mutant-$name-files.txt
    echo "the mutant $name is the kit with these files changed: $(tr '\n' ' ' < $M/mutant-$name-files.txt)"
    onemutant -$name "$MUTANT_NAMES[$name]"
  done
else
  kitin
  if [ ${#MUTANT_BACK} -eq 0 ]; then MUTANT_BACK=($(grep '^Sources/' $M/kit-files.txt | while read f; do [ -e $S/base/$f ] && echo $f; done)); fi
  for f in $MUTANT_BACK; do cp $S/base/$f $P/$f; done
  while read f; do case $f in Sources/*) mkdir -p $P/${f:h}; cp $S/base/$f $P/$f;; esac; done < $M/kit-deleted.txt
  echo "the mutant has these files as before the kit: $MUTANT_BACK"
  onemutant '' "$MUTANT_RED"
fi
# 2. the kit as it is
kitin
bad=$(while read f; do cmp -s $K/$f $P/$f || echo -n "$f "; done < $M/kit-files.txt); [ -z "$bad" ] || { echo "THE LANE DOES NOT HAVE THE KIT'S: $bad"; exit 7 }
d=$( ( diff -rq $R/Sources $P/Sources; diff -rq $R/Tests $P/Tests ) | grep -v DS_Store | sed -E "s#^Files $R/([^ ]+) and .*#\1#; s#^Only in $P/([^:]+): (.*)#\1/\2#; s#^Only in $R/([^:]+): (.*)#\1/\2#" | sort )
if [ "$d" = "$(cat $M/kit-files.txt $M/kit-deleted.txt | grep . | sort)" ]; then echo "the lane differs from the checkout in the kit's files and in no other"; else echo "THE LANE AND THE CHECKOUT DIFFER OTHERWISE:"; diff <(echo "$d") <(cat $M/kit-files.txt $M/kit-deleted.txt | grep . | sort) | head -20; exit 7; fi
build kit || exit 5
run kit-filter --filter "$F"
echo "   red with the kit ($(grep -c . $M/kit-filter-names.txt)): $(tr '\n' ' ' < $M/kit-filter-names.txt)"
grep -E "recorded an issue" $M/kit-filter.log | sed 's/^[^T]*Test //' | cut -c1-300 | sort -u | head -40
for mf in $M/mutant*-filter-names.txt(N); do
  echo "   red under ${${mf:t}%-filter-names.txt} and not with the kit: $(comm -23 $mf $M/kit-filter-names.txt | tr '\n' ' ')"
  echo "   red with the kit and not under ${${mf:t}%-filter-names.txt}: $(comm -13 $mf $M/kit-filter-names.txt | tr '\n' ' ')"
done
printf '%s\n' $EXPECTED | grep . | sort -u > $M/expected-red.txt
other=$(comm -23 $M/kit-filter-names.txt $M/expected-red.txt | tr '\n' ' ')
missing=$(comm -13 $M/kit-filter-names.txt $M/expected-red.txt | tr '\n' ' ')
echo "   red with the kit beyond the names that are red on purpose: ${other:-none}; of those, green: ${missing:-none}"
[ -z "$other" ] || { echo "STOPPED BEFORE THE LISTS: the kit has a red test that is not expected"; [ -n "$GOON" ] && echo "   (GOON is set: the lists are run all the same)" || exit 8 }
sleep 10
for T in $TARGETS; do
  case $T in
    bb)
      k=0
      for part in '[A-E]' '[F-N]' '([O-QS-Z]|[a-z_])' 'Review[A-M]' 'Review[N-Z0-9]' 'R(?!eview)'; do
        k=$(( k + 1 ))
        run whole-bb$k --skip ReviewSPX01GroupSearch --skip SimplexOlderFinding --filter "ZTronLPBranchAndBoundTests\\.$part"; sleep 15
      done
      cat $M/whole-bb[1-6]-names.txt | sort -u > $M/whole-bb-names.txt;;
    pins) run whole-pins --filter 'ReviewSPX01GroupSearch|HandedOnEnds'; sleep 15;;
    *) run whole-$T --filter "ZTronLP${T}Tests\\."; sleep 15;;
  esac
done
echo "LISTS DONE $(date -u +%H:%M:%S)"
{
echo "The lane with the kit $TAG/$KIT (lists of $(date -u +%Y-%m-%d), prove-kit.sh) against the lists of before ($BEFORE)."
for name in $TARGETS; do
  a=$BEFORE/whole-$name-names.txt; b=$M/whole-$name-names.txt
  [ -f $a ] || { echo "$name: no list of before"; continue }
  echo "$name: before ($(grep -c . $a) names) -> with the kit ($(grep -c . $b))"
  echo "   GONE since before ($(comm -23 $a $b | grep -c .)): $(comm -23 $a $b | tr '\n' ' ')"
  echo "   NEW since before ($(comm -13 $a $b | grep -c .)): $(comm -13 $a $b | tr '\n' ' ')"
done
} | tee $M/compare.txt
# every name that is new in a list, alone, once (a name that flips with the load is green here)
new=$(for name in $TARGETS; do a=$BEFORE/whole-$name-names.txt; b=$M/whole-$name-names.txt; [ -f $a ] && comm -13 $a $b; done | sed -E 's/\(.*$//' | sort -u | grep -v -x -F -f <(printf '%s\n' $EXPECTED | sed -E 's/\(.*$//') | tr '\n' '|' | sed 's/|$//')
if [ -n "$new" ]; then
  run alone-new --filter "($new)\\("
  echo "   the names that are new in a list, asked alone, red: $(tr '\n' ' ' < $M/alone-new-names.txt)(end)"
fi
[ -z "$ALONE" ] || { run alone-asked --filter "$ALONE"; echo "   asked alone, red: $(tr '\n' ' ' < $M/alone-asked-names.txt)(end)" }
echo "the lane keeps the kit; done prove-kit $(date -u +%H:%M:%S) UTC; $(uptime | sed 's/.*load/load/')"
