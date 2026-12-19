#!/bin/bash
# Runs a test filter serially in the scratch copy; when the process traps, the last test that
# started is put on a skip list and the run is made again, until a run ends without a trap.
S=/private/tmp/claude-501/s/665872153694/scratchpad/pre16
P=$S/review/step5/pkg
RED=/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/review-pre10/red.py
filter="$1"; tag="$2"
cd "$P" || exit 2
: > $S/step6-$tag-trapped.txt
for round in 1 2 3 4 5 6 7 8 9 10 11 12; do
  skips=""
  while read -r name; do [ -n "$name" ] && skips="$skips --skip $name"; done < $S/step6-$tag-trapped.txt
  swift test --no-parallel --filter "$filter" $skips > $S/step6-$tag-round$round.log 2>&1
  if grep -q "Fatal error" $S/step6-$tag-round$round.log; then
    last=$(grep -E "^◇ Test [A-Za-z0-9_]+\(.*\) started" $S/step6-$tag-round$round.log | tail -1 | sed -E 's/^◇ Test ([A-Za-z0-9_]+)\(.*/\1/')
    echo "round $round: trap in $last: $(grep -m1 'Fatal error' $S/step6-$tag-round$round.log | cut -c1-120)"
    echo "$last" >> $S/step6-$tag-trapped.txt
  else
    echo "round $round: no trap; $(grep -E 'Test run with' $S/step6-$tag-round$round.log | tail -1 | cut -c1-160)"
    python3 -I $RED $S/step6-$tag-round$round.log > $S/step6-$tag-red.txt
    echo "red: $(wc -l < $S/step6-$tag-red.txt | tr -d ' ') names; trapped: $(wc -l < $S/step6-$tag-trapped.txt | tr -d ' ')"
    exit 0
  fi
done
echo "still trapping after 12 rounds"; exit 1
