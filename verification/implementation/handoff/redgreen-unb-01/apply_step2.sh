#!/bin/zsh
# apply_step.sh <group> <k> <filter> [prev-kit-name]: step <group>.<k> on the checkout, from
# its kit: checks that every file it replaces is the file of the kit before (or of the
# base), then start, the kit's files, the filter run, done. Logs go to handoff/redgreen-<group>/.
set -u
g=$1; k=$2; filter=$3
S=/private/tmp/claude-501/s/642156962994/scratchpad/unb01
R=/Users/admin/Documents/ZTronLPOptimizer
H=$R/verification/implementation/handoff/redgreen-${g:l}
K=$S/kits-apply/$g.$k
P=$S/kits-apply/${4:-$g.$((k-1))}
mkdir -p $H
cd $R || exit 2
refuse() { echo "REFUSED: $1"; exit 3 }
[ -d $K ] || refuse "no kit $K"
grep -v "^DELETED" $K/files.txt | while read f; do
  if [ -e "$P/$f" ]; then prev="$P/$f"; else prev="$S/base/$f"; fi
  if [ -e "$prev" ]; then cmp -s "$f" "$prev" || refuse "$f is not the file of the step before"
  else [ ! -e "$f" ] || refuse "$f is new in the kit and already there"; fi
done || exit 3
python3 -I Scripts/step.py start $g.$k || exit 4
grep -v "^DELETED" $K/files.txt | while read f; do mkdir -p "$(dirname $f)"; cmp -s "$K/$f" "$f" || cp "$K/$f" "$f"; done
swift test --filter "$filter" 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $H/filter-checkout-$g.$k.log
last=$(grep -E "Test run with" $H/filter-checkout-$g.$k.log | tail -1)
echo "$g.$k: $last"
case "$last" in
  *passed*) python3 -I Scripts/step.py done $g.$k --no-build; echo "done: exit $?" ;;
  *) echo "NOT DONE: the filter run did not pass"; grep -E "error:" $H/filter-checkout-$g.$k.log | head -5 ;;
esac
tail -1 verification/implementation/STEPS.jsonl | cut -c1-220
