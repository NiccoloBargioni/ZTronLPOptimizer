#!/bin/zsh
PKG=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre08d
L=/private/tmp/claude-501/s/149215044765/scratchpad/tools/build_lock.sh
R=$S/authors/scratch/run.sh
until zsh $L take pre2; do sleep 1; done
cd $PKG
t0=$(date +%s)
swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $S/logs/build1.log
echo "build1: $(tail -1 $S/logs/build1.log) [$(( $(date +%s) - t0 )) s, $(date -u +%H:%M:%S)]"
grep -a "error:" $S/logs/build1.log | head -20
if ! grep -aq "error:" $S/logs/build1.log; then
  zsh $R b1-finding-core 'ZTronLPCoreTests\.PresolveReviewFindingTests/aSlackOfTheSizeOfRounding'
  zsh $R b1-finding-mine 'GivenUpSlack.*FindingTests'
  zsh $R b1-secondsolves 'ZZDiagGivenUp/secondSolves'
  zsh $R b1-netlib 'ZZDiagGivenUp/netlibLosses'
  zsh $R b1-planted 'ZZDiagGivenUp/plantedStatuses'
  zsh $R b1-forcing 'ForcingRowSlackTests|ForcingRowSlackSolveTests'
  zsh $R b1-pins 'theWidePlantedModelsKeepTheirOptima|whatHoldsByTheCheckersRuleIsAnOptimalPair'
  zsh $R b1-corpus 'NetlibCorpusTests'
fi
zsh $L release pre2
