#!/bin/zsh
# apply-kit.sh <config>: a proven repair kit from the second lane into the checkout; then the checkout built, the
# release runner rebuilt, the kit's filter asked there and compared with the lane's, the integration target, the lint.
# It stops before it writes anything if the lane is not the checkout with the kit, or if a file of the checkout is
# not what the kit was built on. Nothing is committed. The config is the one of prove-kit.sh.
# (Written 2026-12-25; recovered on 2026-12-28 from the sessions' transcripts after a restart of the machine
# emptied /private/tmp. Only the two lines that set N and P are new: they were absolute scratch paths.)
R=/Users/admin/Documents/ZTronLPOptimizer
N=${0:A:h:h}   # the run folder this script's tools folder lies in (make-run-folder.sh makes it)
P=$N/lane/pkg
H=$R/verification/implementation/handoff/run-2026-12-23
L=$N/tools/build_lock.sh; NAME=session
EXPECTED=(); MUTANT_RED=(); MUTANT_BACK=(); ALONE=''; MUTANTS=(); typeset -A MUTANT_FILES MUTANT_NAMES
source $1 || { echo "no config $1"; exit 2 }
K=$S/kits/$KIT; D=$H/$TAG; M=$D/prove; mkdir -p $D/kit $D/apply
cd $R || exit 2
echo "apply-kit $TAG/$KIT starts $(date -u +%H:%M:%S) UTC; $(uptime | sed 's/.*load/load/')"
[ -f $M/kit-filter-names.txt ] || { echo "no proof run on file ($M): nothing written"; exit 3 }
zz=($P/Tests/*/ZZ*(N) $P/Sources/*/ZZ*(N) $R/Tests/*/ZZ*(N) $R/Sources/*/ZZ*(N)); [ ${#zz} -eq 0 ] || { echo "a diagnostic file is in the way: $zz"; exit 3 }
grep -v '^DELETED ' $K/files.txt | grep . | sort > $D/apply/kit-files.txt
grep '^DELETED ' $K/files.txt | sed 's/^DELETED //' | sort > $D/apply/kit-deleted.txt
( diff -rq $R/Sources $P/Sources; diff -rq $R/Tests $P/Tests ) | grep -v DS_Store \
  | sed -E "s#^Files $R/([^ ]+) and .*#\1#; s#^Only in $P/([^:]+): (.*)#\1/\2#; s#^Only in $R/([^:]+): (.*)#\1/\2#" | sort > $D/apply/differ-now.txt
cat $D/apply/kit-files.txt $D/apply/kit-deleted.txt | grep . | sort > $D/apply/kit-all.txt
cmp -s $D/apply/differ-now.txt $D/apply/kit-all.txt || { echo "STOPPED: the lane and the checkout differ in other files than the kit's; nothing written"; diff $D/apply/kit-all.txt $D/apply/differ-now.txt | head -20; exit 4 }
bad=0
while read f; do
  cmp -s $P/$f $K/$f || { echo "THE LANE DOES NOT HAVE THE KIT'S: $f"; bad=1 }
  if [ -e $S/base/$f ]; then cmp -s $R/$f $S/base/$f || { echo "NOT THE BASE: $f"; bad=1 }
  else [ ! -e $R/$f ] || { echo "ALREADY IN THE CHECKOUT: $f"; bad=1 }; fi
done < $D/apply/kit-files.txt
while read f; do cmp -s $R/$f $S/base/$f || { echo "NOT THE BASE (a file the kit deletes): $f"; bad=1 }; done < $D/apply/kit-deleted.txt
[ $bad = 0 ] || { echo "STOPPED: nothing written"; exit 4 }
bash Scripts/lint.sh > $D/apply/lint-before.txt 2>&1
mkdir -p $D/before-the-kit
while read f; do
  if [ -e $R/$f ]; then mkdir -p $D/before-the-kit/${f:h}; cp $R/$f $D/before-the-kit/$f; fi
  mkdir -p $D/kit/${f:h} $R/${f:h}
  cp $K/$f $D/kit/$f; cp $K/$f $R/$f
done < $D/apply/kit-files.txt
while read f; do mkdir -p $D/before-the-kit/${f:h}; cp $R/$f $D/before-the-kit/$f; rm -f $R/$f; done < $D/apply/kit-deleted.txt
cp $K/files.txt $D/kit/files.txt
d1=$(diff -rq $R/Sources $P/Sources | grep -v DS_Store); d2=$(diff -rq $R/Tests $P/Tests | grep -v DS_Store)
if [ -n "$d1$d2" ]; then echo "THE CHECKOUT IS NOT THE LANE:"; echo "$d1"; echo "$d2"; exit 5; fi
echo "applied $(grep -c . $D/apply/kit-files.txt) files, $(grep -c . $D/apply/kit-deleted.txt) deleted; Sources and Tests of the checkout are those of the lane, file for file [$(date -u +%H:%M:%S) UTC]"
while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
t0=$(date +%s)
swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $D/apply/build.log
zsh $L release $NAME > /dev/null 2>&1
if grep -q "error:" $D/apply/build.log; then grep -E "error:" $D/apply/build.log | sort -u | head -8; echo "BUILD FAILED (checkout)"; exit 6; fi
echo "checkout built in $(( $(date +%s) - t0 )) s [$(date -u +%H:%M:%S)]"
if grep -q '^Sources/' $D/apply/kit-all.txt; then
  while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
  t0=$(date +%s)
  ( cd $R/Scripts/miplib && swift build -c release 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $D/apply/build-runner.log )
  zsh $L release $NAME > /dev/null 2>&1
  if grep -q "error:" $D/apply/build-runner.log; then grep -E "error:" $D/apply/build-runner.log | sort -u | head -8; echo "RUNNER BUILD FAILED"; else echo "release runner built in $(( $(date +%s) - t0 )) s [$(date -u +%H:%M:%S)]"; fi
fi
sleep 10
run() { # $1 = name, then the arguments of swift test; in the checkout
  local name=$1; shift
  while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
  local t1=$(date +%s)
  swift test --skip-build "$@" 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $D/apply/$name.log
  zsh $L release $NAME > /dev/null 2>&1
  zsh $N/tools/names.sh $D/apply/$name.log | sort -u > $D/apply/$name-names.txt
  echo "$name: $(grep -E 'Test run with' $D/apply/$name.log | tail -1 | cut -c3-100) | red names $(grep -c . $D/apply/$name-names.txt): $(tr '\n' ' ' < $D/apply/$name-names.txt | cut -c1-600) [$(( $(date +%s) - t1 )) s, $(date -u +%H:%M:%S); $(uptime | sed 's/.*load averages*: //' | cut -d' ' -f1)]"
}
run checkout-filter --filter "$F"
echo "   the filter in the checkout against the lane's: GONE $(comm -23 $M/kit-filter-names.txt $D/apply/checkout-filter-names.txt | tr '\n' ' ')| NEW $(comm -13 $M/kit-filter-names.txt $D/apply/checkout-filter-names.txt | tr '\n' ' ')(end)"
sleep 5
# the runner tests of the integration target (the lane's runner cannot be rebuilt) and the corpus tests
run checkout-integration --filter 'ZTronLPIntegrationTests\.'
[ -f $M/whole-Integration-names.txt ] && echo "   integration in the checkout against the lane's list: GONE $(comm -23 $M/whole-Integration-names.txt $D/apply/checkout-integration-names.txt | tr '\n' ' ')| NEW $(comm -13 $M/whole-Integration-names.txt $D/apply/checkout-integration-names.txt | tr '\n' ' ')(end)"
bash Scripts/lint.sh > $D/apply/lint-after.txt 2>&1
echo "lint: before $(grep -c . $D/apply/lint-before.txt) lines, after $(grep -c . $D/apply/lint-after.txt); lines that are new:"
diff <(sort $D/apply/lint-before.txt) <(sort $D/apply/lint-after.txt) | grep '^>' | head -8
echo "done apply-kit $TAG $(date -u +%H:%M:%S) UTC"
