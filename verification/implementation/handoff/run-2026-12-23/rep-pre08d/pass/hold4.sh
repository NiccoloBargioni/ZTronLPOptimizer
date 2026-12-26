#!/bin/zsh
PKG=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre08d
L=/private/tmp/claude-501/s/149215044765/scratchpad/tools/build_lock.sh
R=$S/authors/scratch/run.sh
W=$S/authors/scratch/whole.sh
until zsh $L take pre2; do sleep 1; done
cd $PKG
t0=$(date +%s)
swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $S/logs/build4.log
echo "build4: $(tail -1 $S/logs/build4.log) [$(( $(date +%s) - t0 )) s, $(date -u +%H:%M:%S)]"
grep -a "error:" $S/logs/build4.log | sort -u | head -20
if ! grep -aq "error:" $S/logs/build4.log; then
  zsh $R b4-finding-core 'ZTronLPCoreTests\.PresolveReviewFindingTests/aSlackOfTheSizeOfRounding'
  zsh $R b4-mine-core 'ZTronLPCoreTests\.GivenUpSlack'
  zsh $R b4-mine-simplex 'ZTronLPSimplexTests\.GivenUpSlack'
  zsh $R b4-mine-ipm 'ZTronLPInteriorPointTests\.GivenUpSlack'
  zsh $R b4-search 'GivenUpSlackSearchTests'
  zsh $R b4-other 'SubstitutedSideFindingTests'
  zsh $R b4-real 'ZZDiagGivenUp/realModels'
  zsh $W b4-whole-core 'ZTronLPCoreTests\.'
  zsh $W b4-whole-ipm 'ZTronLPInteriorPointTests\.'
  zsh $W b4-whole-simplex 'ZTronLPSimplexTests\.'
  zsh $R b4-corpus 'NetlibCorpusTests'
fi
zsh $L release pre2
