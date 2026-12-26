#!/bin/zsh
PKG=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre08d
L=/private/tmp/claude-501/s/149215044765/scratchpad/tools/build_lock.sh
R=$S/authors/scratch/run.sh
until zsh $L take pre2; do sleep 1; done
cd $PKG
t0=$(date +%s)
swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $S/logs/build2.log
echo "build2: $(tail -1 $S/logs/build2.log) [$(( $(date +%s) - t0 )) s, $(date -u +%H:%M:%S)]"
grep -a "error:" $S/logs/build2.log | sort -u | head -20
if ! grep -aq "error:" $S/logs/build2.log; then
  zsh $R b2-finding-core 'ZTronLPCoreTests\.PresolveReviewFindingTests/aSlackOfTheSizeOfRounding'
  zsh $R b2-mine-core 'ZTronLPCoreTests\.GivenUpSlack'
  zsh $R b2-mine-simplex 'ZTronLPSimplexTests\.GivenUpSlack'
  zsh $R b2-mine-ipm 'ZTronLPInteriorPointTests\.GivenUpSlack'
  zsh $R b2-search 'GivenUpSlackSearchFindingTests'
  zsh $R b2-family 'ZZDiagGivenUp/secondSolves'
  zsh $R b2-written 'ZZDiagGivenUp/asWritten'
  zsh $R b2-ipm 'ZZDiagGivenUpInterior'
  zsh $R b2-planted 'ZZDiagGivenUp/plantedStatuses'
  zsh $R b2-forcing 'ForcingRowSlackTests|ForcingRowSlackSolveTests'
  zsh $R b2-pins 'theWidePlantedModelsKeepTheirOptima|whatHoldsByTheCheckersRuleIsAnOptimalPair'
fi
zsh $L release pre2
