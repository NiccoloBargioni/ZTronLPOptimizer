#!/bin/zsh
# Rehearses the steps of CUT-20 in the scratch copy: for each step the stub (red) and then the
# final version (green), each with the step's own cut of the files. Writes rehearse/summary.txt.
S=/private/tmp/claude-501/s/600476338267/scratchpad
mkdir -p $S/rehearse
cd $S/pkg || exit 2
put() { # put <dir>: copies every file of <dir> over the package, only where it differs
  (cd $1 && find . -type f) | while read f; do
    mkdir -p "$(dirname $f)"; cmp -s $1/$f $f || cp $1/$f $f
  done
}
for k in ${@:-1 2 3 4 5 6}; do
  for v in stub final; do
    put $S/kit/steps/20.$k/final
    [ $v = stub ] && put $S/kit/steps/20.$k/stub
    start=$(date +%s)
    swift test --filter ZTronLPBranchAndBoundTests.MIRCutTests > $S/rehearse/20.$k-$v.log 2>&1
    code=$?
    echo "20.$k $v exit $code $(( $(date +%s) - start ))s | $(sed 's/\x1b\[[0-9;]*m//g' $S/rehearse/20.$k-$v.log | grep -E 'Test run with|error:' | head -3 | tr '\n' ' ')" >> $S/rehearse/summary.txt
  done
done
echo "done: $*" >> $S/rehearse/summary.txt
