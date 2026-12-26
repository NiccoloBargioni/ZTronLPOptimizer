#!/bin/zsh
# apply_def04_runner.sh <k>: step DEF-04.<k> (6, 7 or 8: the runner, the verdicts, the store) into the
# checkout: the kit's files, the runner rebuilt where main.swift changed, the author's check script of
# the step run from the checkout (copies in A, only their folder of logs and models changed), the journal.
N=/private/tmp/claude-501/s/149215044765/scratchpad; S=$N/def04
A=/private/tmp/claude-501/s/509051758066/scratchpad/def04-apply
R=/Users/admin/Documents/ZTronLPOptimizer; H=$R/verification/implementation/handoff/redgreen-def-04
mkdir -p $H; cd $R || exit 2
k=$1; K=$S/kits/DEF-04.$k; P=$S/kits/DEF-04.$((k-1)); bad=0
grep "^Scripts/" $K/files.txt > $A/files-$k.txt
while read f; do
  if [ -e "$P/$f" ]; then prev="$P/$f"; else prev="$S/base/$f"; fi
  if [ -e "$prev" ]; then cmp -s "$f" "$prev" || { echo "REFUSED: $f is not the file of the step before"; bad=1; }
  else [ ! -e "$f" ] || { echo "REFUSED: $f is new in the kit and already there"; bad=1; }; fi
done < $A/files-$k.txt
[ $bad = 0 ] || exit 3
python3 -I Scripts/step.py start DEF-04.$k > /dev/null || exit 4
rebuilt=0
while read f; do mkdir -p "$(dirname $f)"; cmp -s "$K/$f" "$f" || { cp -p "$K/$f" "$f"; echo "copied $f"; [ "$f" = Scripts/miplib/Sources/Runner/main.swift ] && rebuilt=1; }; done < $A/files-$k.txt
L=$H/checkout-DEF-04.$k.log; : > $L
if [ $rebuilt = 1 ]; then t0=$(date +%s); swift build -c release --package-path Scripts/miplib --disable-automatic-resolution --skip-update > $H/checkout-DEF-04.$k-runner-build.log 2>&1; e=$?; echo "runner rebuilt: exit $e after $(( $(date +%s) - t0 )) s" | tee -a $L; [ $e = 0 ] || { echo "STOP at DEF-04.$k: the runner does not build"; tail -5 $H/checkout-DEF-04.$k-runner-build.log; exit 1; }; fi
zsh $A/t$k.sh >> $L 2>&1
python3 -I Scripts/miplib/test_watchdog.py > $H/checkout-DEF-04.$k-watchdog.log 2>&1; w=$?
grep -q "^DEF-04.$k: GREEN" $L && ok=1 || ok=0
echo "DEF-04.$k: as the row says: $ok; test_watchdog.py exit $w ($(tail -1 $H/checkout-DEF-04.$k-watchdog.log))"
if [ $ok = 1 ] && [ $w = 0 ]; then python3 -I Scripts/step.py done DEF-04.$k --no-build | tail -1 | cut -c1-80; else echo "STOP at DEF-04.$k"; grep -E "NOT MET|RED" $L | head -8; exit 1; fi
