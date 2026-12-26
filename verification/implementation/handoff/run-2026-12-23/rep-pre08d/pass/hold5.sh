#!/bin/zsh
PKG=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre08d
L=/private/tmp/claude-501/s/149215044765/scratchpad/tools/build_lock.sh
R=$S/authors/scratch/run.sh
W=$S/authors/scratch/whole.sh
until zsh $L take pre2; do sleep 1; done
cd $PKG
T="python3 -I $S/authors/scratch/typecheck.py"
{ ${=T} ZTronLPSimplexTests GivenUpSlackTests.swift GivenUpSlackStepTests.swift GivenUpSlackFindingTests.swift ZZDiagGivenUp.swift
  ${=T} ZTronLPCoreTests GivenUpSlackPresolveTests.swift SubstitutedSideFindingTests.swift
  ${=T} ZTronLPBranchAndBoundTests GivenUpSlackSearchTests.swift
  ${=T} ZTronLPInteriorPointTests GivenUpSlackInteriorPointTests.swift ZZDiagGivenUpInterior.swift } > $S/logs/typecheck5.log 2>&1
cat $S/logs/typecheck5.log
if grep -aq "error:\|exit 1" $S/logs/typecheck5.log; then zsh $L release pre2; exit 1; fi
t0=$(date +%s)
swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $S/logs/build5.log
echo "build5: $(tail -1 $S/logs/build5.log) [$(( $(date +%s) - t0 )) s, $(date -u +%H:%M:%S)]"
grep -a "error:" $S/logs/build5.log | sort -u | head -20
if ! grep -aq "error:" $S/logs/build5.log; then
  zsh $R b5-finding-core 'ZTronLPCoreTests\.PresolveReviewFindingTests/aSlackOfTheSizeOfRounding'
  zsh $R b5-mine-core 'ZTronLPCoreTests\.GivenUpSlack'
  zsh $R b5-mine-simplex 'ZTronLPSimplexTests\.GivenUpSlack'
  zsh $R b5-mine-ipm 'ZTronLPInteriorPointTests\.GivenUpSlack'
  zsh $R b5-search 'GivenUpSlackSearchTests'
  zsh $R b5-other 'SubstitutedSideFindingTests'
  for i in 1 2 3; do zsh $R b5-netlib-time$i 'ReviewPRE16GroupNetlibMeasurementTests'; done
  zsh $W b5-whole-core 'ZTronLPCoreTests\.'
  zsh $W b5-whole-ipm 'ZTronLPInteriorPointTests\.'
  zsh $W b5-whole-simplex 'ZTronLPSimplexTests\.'
  zsh $R b5-corpus 'NetlibCorpusTests'
  zsh $R b5-real 'ZZDiagGivenUp/realModels'
fi
zsh $L release pre2
