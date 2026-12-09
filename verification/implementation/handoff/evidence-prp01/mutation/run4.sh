#!/bin/zsh
# usage: run3full.sh ID [ID ...] -- third build: applies each mutant of mutants2.py to clone c3,
# builds, runs `--filter PropagationTests` (PropagationTests, Defects, FixFindings, SecondFindings, Mutants: 71 tests)
# with a 300 s limit, one line per mutant in results4.tsv (logs in logs4/), kills any orphaned
# swiftpm-testing-helper of c3 after a timeout, restores c3's Propagation.swift after each and at the end.
MUT=/private/tmp/claude-501/s/998976848963/scratchpad/prp01/mut
CLONE=/private/tmp/claude-501/s/998976848963/scratchpad/prp01/clones/c3
OUT=${RESULTS:-$MUT/results4.tsv}
LOGS=${LOGDIR:-$MUT/logs4}
mkdir -p $LOGS
cd $CLONE || exit 1
for id in "$@"; do
  avail=$(df -k /System/Volumes/Data | awk 'NR==2{print $4}')
  if [ $avail -lt 3145728 ]; then echo "STOP before $id: $avail KiB free $(date)" >> $MUT/stops4.txt; break; fi
  python3 -I -B $MUT/apply2.py $id
  ae=$?
  if [ $ae -ne 0 ]; then echo "$id\tAPPLY_FAIL" >> $OUT; python3 -I -B $MUT/apply2.py restore; continue; fi
  t0=$(date +%s)
  swift build --build-tests > $LOGS/$id.build.log 2>&1
  be=$?
  t1=$(date +%s)
  if [ $be -ne 0 ]; then
    echo "$id\tbuild_exit=$be\tBUILD_FAIL\tbuild_s=$((t1-t0))" >> $OUT
    python3 -I -B $MUT/apply2.py restore
    continue
  fi
  rm -f $LOGS/$id-swift-testing.xml $LOGS/$id.xml
  timeout --kill-after=15 300 swift test --skip-build --filter PropagationTests --xunit-output $LOGS/$id.xml > $LOGS/$id.test.log 2>&1
  te=$?
  t2=$(date +%s)
  if [ $te -eq 124 ] || [ $te -eq 137 ]; then
    pkill -9 -f "swiftpm-testing-helper.*clones/c3/" ; pkill -9 -f "clones/c3/.build/.*PackageTests" ; sleep 1
  fi
  summary=$(python3 -I -B $MUT/parse.py $LOGS/$id-swift-testing.xml)
  echo "$id\tbuild_exit=$be\ttest_exit=$te\t$summary\tbuild_s=$((t1-t0))\ttest_s=$((t2-t1))" >> $OUT
  python3 -I -B $MUT/apply2.py restore
done
python3 -I -B $MUT/apply2.py restore
echo "done $(date)" >> $MUT/ended4.txt
