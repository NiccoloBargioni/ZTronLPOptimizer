#!/bin/zsh
# advance_def04.sh: takes in the DEF-04 step reviews that are back (N/def04/review/returned.txt:
# lines "<k> <red tests>") in the journal's order: the review of step k is recorded once step k
# is done, then step k+1 is applied (steps 2 to 5 by apply_def04_scripts.sh; 6 and later by hand).
N=/private/tmp/claude-501/s/149215044765/scratchpad; R=/Users/admin/Documents/ZTronLPOptimizer
T=/private/tmp/claude-501/s/509051758066/scratchpad/tools; RET=$N/def04/review/returned.txt; REC=$N/def04/review/recorded.txt
cd $R || exit 2; touch $REC
for k in 1 2 3 4 5 6 7 8 9; do
  grep -q "^$k\$" $REC && continue
  red=$(awk -v k=$k '$1==k{print $2}' $RET | tail -1)
  [ -n "$red" ] || { echo "waiting: the review of DEF-04.$k is not back"; break; }
  grep -q "\"step\": \"DEF-04.$k\", \"event\": \"done\"" verification/implementation/STEPS.jsonl || { echo "waiting: DEF-04.$k is not applied"; break; }
  G=$N/def04/review/step$k; H=$R/verification/implementation/handoff/run-2026-12-23/def04/step$k
  mkdir -p $H; cp $G/report.md $G/review.log $H/ 2>/dev/null; cp $G/findings/* $H/ 2>/dev/null
  python3 -I Scripts/step.py review DEF-04.$k --by "Opus 5.6" --effort high --findings $red --fixed 0 > /dev/null 2>&1 && { echo $k >> $REC; echo "review DEF-04.$k recorded ($red red)"; } || { echo "review DEF-04.$k: step.py refused"; break; }
  if [ $k -lt 5 ]; then zsh $T/apply_def04_scripts.sh $((k+1)) $((k+1)) 2>&1 | grep -E "DEF-04|STOP|REFUSED" | cut -c1-120 | head -4; grep -q "\"step\": \"DEF-04.$((k+1))\", \"event\": \"done\"" verification/implementation/STEPS.jsonl || break; fi
done
