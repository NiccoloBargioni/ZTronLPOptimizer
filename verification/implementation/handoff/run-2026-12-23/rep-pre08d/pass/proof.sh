#!/bin/zsh
# proof.sh <kit> : the proof build. The kit's changed sources go back to S/base, the tests stay, the names go to the logs;
# then the kit's files come back and every one is compared.
PKG=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre08d
L=/private/tmp/claude-501/s/149215044765/scratchpad/tools/build_lock.sh
R=$S/authors/scratch/run.sh
K=$S/kits/$1
[ -s $K/files.txt ] || { echo "no kit $1"; exit 2; }
ASIDE=(Tests/ZTronLPCoreTests/GivenUpSlackPresolveTests.swift Tests/ZTronLPSimplexTests/GivenUpSlackStepTests.swift)
until zsh $L take pre2; do sleep 1; done
cd $PKG
grep '^Sources/' $K/files.txt | while read f; do cp $S/base/$f $f && echo "base: $f"; done
for f in $ASIDE; do cp $f $S/authors/scratch/aside/ && mv $f $S/authors/scratch/aside/$(basename $f).away && echo "aside: $f"; done
diff -rq $S/base/Sources Sources && echo "Sources are S/base's"
t0=$(date +%s)
swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $S/logs/build-proof.log
echo "build-proof: $(tail -1 $S/logs/build-proof.log) [$(( $(date +%s) - t0 )) s, $(date -u +%H:%M:%S)]"
grep -a "error:" $S/logs/build-proof.log | sort -u | head -20
if ! grep -aq "error:" $S/logs/build-proof.log; then
  zsh $R p-finding-core 'ZTronLPCoreTests\.PresolveReviewFindingTests/aSlackOfTheSizeOfRounding'
  zsh $R p-mine-core 'ZTronLPCoreTests\.(GivenUpSlack|SubstitutedSide)'
  zsh $R p-mine-simplex 'ZTronLPSimplexTests\.GivenUpSlack'
  zsh $R p-mine-ipm 'ZTronLPInteriorPointTests\.GivenUpSlack'
  zsh $R p-search 'GivenUpSlackSearchTests'
  for i in 1 2 3; do zsh $R p-netlib-time$i 'ReviewPRE16GroupNetlibMeasurementTests'; done
  zsh $R p-corpus 'NetlibCorpusTests'
fi
zsh $L release pre2
while read f; do cp $K/$f $f; done < $K/files.txt
n=0; bad=0
while read f; do if cmp -s $K/$f $f; then n=$((n+1)); else bad=$((bad+1)); echo "DIFFERS $f"; fi; done < $K/files.txt
echo "restored: $n files are the kit's, $bad differ"
diff -rq $S/base/Sources Sources | sed 's/^Files .* and //; s/ differ$//'
diff -rq $S/base/Tests Tests
