#!/bin/zsh
# apply_def04_scripts.sh <from> <to>: steps DEF-04.<from>..<to> (1 to 5: the checker, Python only)
# into the checkout: the kit's files, the row's command, the journal.
N=/private/tmp/claude-501/s/149215044765/scratchpad; S=$N/def04
R=/Users/admin/Documents/ZTronLPOptimizer; H=$R/verification/implementation/handoff/redgreen-def-04
mkdir -p $H; cd $R || exit 2
C="python3 -I Scripts/miplib/check_solution.py"
for k in $(seq $1 $2); do
  K=$S/kits/DEF-04.$k; P=$S/kits/DEF-04.$((k-1))
  bad=0
  while read f; do
    if [ -e "$P/$f" ]; then prev="$P/$f"; else prev="$S/base/$f"; fi
    if [ -e "$prev" ]; then cmp -s "$f" "$prev" || { echo "REFUSED: $f is not the file of the step before"; bad=1; }
    else [ ! -e "$f" ] || { echo "REFUSED: $f is new in the kit and already there"; bad=1; }; fi
  done < $K/files.txt
  [ $bad = 0 ] || exit 3
  python3 -I Scripts/step.py start DEF-04.$k > /dev/null || exit 4
  while read f; do mkdir -p "$(dirname $f)"; cmp -s "$K/$f" "$f" || cp -p "$K/$f" "$f"; done < $K/files.txt
  L=$H/checkout-DEF-04.$k.log; ok=0
  case $k in
    1) ${=C} --dump Scripts/miplib/selftest/m1.mps > $L 2>&1; e=$?; sed -n '2,$p' $S/logs/DEF-04.1-green.log | sed -E '/^(exit|DEF-04|---)/,$d' > $L.want; [ $e = 0 ] && diff -q $L $L.want > /dev/null && ok=1 ;;
    2) ${=C} --dump Scripts/miplib/selftest/m2.mps > $L 2>&1; e=$?; [ $e = 0 ] && [ "$(grep -c '' Scripts/miplib/selftest/m2.expected)" = "$(grep -Fxf Scripts/miplib/selftest/m2.expected $L | wc -l | tr -d ' ')" ] && ok=1 ;;
    3) ${=C} --dump Scripts/miplib/selftest/m3.mps > $L 2>&1; e=$?; ${=C} --dump Scripts/miplib/selftest/m3-sc.mps >> $L.sc 2>&1; e2=$?; [ $e = 0 ] && [ $e2 = 2 ] && [ "$(grep -c '' Scripts/miplib/selftest/m3.expected)" = "$(grep -Fxf Scripts/miplib/selftest/m3.expected $L | wc -l | tr -d ' ')" ] && ok=1 ;;
    4) ${=C} Scripts/miplib/selftest/m1.mps Scripts/miplib/selftest/m1-good.sol > $L 2>&1; e=$?; [ $e = 0 ] && grep -q '"status": "feasible"' $L && grep -q '"objective": 7, "reported": 7' $L && ok=1 ;;
    5) Scripts/miplib/selftest-check.sh > $L 2>&1; e=$?; [ $e = 0 ] && grep -q "^12 of 12" $L && ok=1 ;;
  esac
  echo "DEF-04.$k: command exit $e, as the row says: $ok"
  if [ $ok = 1 ]; then python3 -I Scripts/step.py done DEF-04.$k --no-build | tail -1 | cut -c1-80; else echo "STOP at DEF-04.$k"; head -5 $L; exit 1; fi
done
python3 -I Scripts/step.py status | head -2
