#!/bin/zsh
cd /private/tmp/claude-501/s/894850763072/scratchpad/pre22/review/pkg
for m in MA MC ME MF; do
  python3 -I ../scripts/mutate.py apply $m || { echo "apply failed $m"; continue; }
  caffeinate -i swift test --filter "ZTronLPCoreTests.PresolveMILPTests|ZTronLPCoreTests.PresolveTests|ZTronLPCoreTests.ReviewPRE22ConfirmationTests|ZTronLPCoreTests.BoundTighteningRepairTests|ZTronLPCoreTests.BoundTighteningToleranceSwitchTests|ZTronLPCoreTests.ReviewPRE14GroupGapTests" > ../logs/mutant-$m.log 2>&1
  python3 -I ../scripts/mutate.py restore $m
  cmp Sources/ZTronLPCore/Model/PresolveWorkspace.swift ../mutants/pristine-PresolveWorkspace.swift && cmp "Sources/ZTronLPCore/Model/PresolveRules+MILP.swift" "../mutants/pristine-PresolveRules+MILP.swift" && echo "$m restored identical"
done
echo ALLDONE
