#!/bin/zsh
PKG=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre08d
L=/private/tmp/claude-501/s/149215044765/scratchpad/tools/build_lock.sh
R=$S/authors/scratch/run.sh
until zsh $L take pre2; do sleep 1; done
cd $PKG
t0=$(date +%s)
swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $S/logs/build3.log
echo "build3: $(tail -1 $S/logs/build3.log) [$(( $(date +%s) - t0 )) s, $(date -u +%H:%M:%S)]"
grep -a "error:" $S/logs/build3.log | sort -u | head -20
if ! grep -aq "error:" $S/logs/build3.log; then
  zsh $R b3-finding-core 'ZTronLPCoreTests\.PresolveReviewFindingTests/aSlackOfTheSizeOfRounding'
  zsh $R b3-mine-core 'ZTronLPCoreTests\.GivenUpSlack'
  zsh $R b3-mine-simplex 'ZTronLPSimplexTests\.GivenUpSlack'
  zsh $R b3-mine-ipm 'ZTronLPInteriorPointTests\.GivenUpSlack'
  zsh $R b3-search 'GivenUpSlackSearchFindingTests'
  zsh $R b3-other 'SubstitutedSideFindingTests'
  zsh $R b3-family 'ZZDiagGivenUp/secondSolves'
  zsh $R b3-ipm 'ZZDiagGivenUpInterior'
  zsh $R b3-planted 'ZZDiagGivenUp/plantedStatuses'
  zsh $R b3-forcing 'ForcingRowSlackTests|ForcingRowSlackSolveTests'
  zsh $R b3-pins 'theWidePlantedModelsKeepTheirOptima|whatHoldsByTheCheckersRuleIsAnOptimalPair'
fi
zsh $L release pre2
