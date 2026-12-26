#!/bin/zsh
# apply_step.sh <k>: step PRE-22.<k> on the checkout, from its kit: checks that every file it
# replaces is the file of the step before (or of the base), then start, the kit's files, the
# suite's filter run, done. Logs go to handoff/redgreen-pre22/.
set -u
k=$1
S=/private/tmp/claude-501/s/894850763072/scratchpad/pre22
R=/Users/admin/Documents/ZTronLPOptimizer
H=$R/verification/implementation/handoff/redgreen-pre22
K=$S/kits/PRE-22.$k
P=$S/kits/PRE-22.$((k-1))
mkdir -p $H
cd $R || exit 2
refuse() { echo "REFUSED: $1"; exit 3 }
[ -d $K ] || refuse "no kit $K"
grep -v "^DELETED" $K/files.txt | while read f; do
  if [ $k -gt 1 ] && [ -e "$P/$f" ]; then prev="$P/$f"; else prev="$S/base/$f"; fi
  if [ -e "$prev" ]; then cmp -s "$f" "$prev" || refuse "$f is not the file of the step before"
  else [ ! -e "$f" ] || refuse "$f is new in the kit and already there"; fi
done || exit 3
python3 -I Scripts/step.py start PRE-22.$k || exit 4
grep -v "^DELETED" $K/files.txt | while read f; do mkdir -p "$(dirname $f)"; cmp -s "$K/$f" "$f" || cp "$K/$f" "$f"; done
swift test --filter ZTronLPCoreTests.PresolveMILPTests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $H/filter-checkout-PRE-22.$k.log
last=$(grep -E "Test run with" $H/filter-checkout-PRE-22.$k.log | tail -1)
echo "PRE-22.$k: $last"
case "$last" in
  *passed*) python3 -I Scripts/step.py done PRE-22.$k --no-build; echo "done: exit $?" ;;
  *) echo "NOT DONE: the filter run did not pass"; grep -E "error:" $H/filter-checkout-PRE-22.$k.log | head -5 ;;
esac
tail -1 verification/implementation/STEPS.jsonl | cut -c1-220
