#!/bin/zsh
# probe3.sh (2026-12-25): the probe "why a merge is not made under left" in lane 2, built, run alone, taken out again.
N=/private/tmp/claude-501/s/149215044765/scratchpad; W=/private/tmp/claude-501/s/509051758066/scratchpad
P=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
L=$N/tools/build_lock.sh; NAME=sess-low2; O=$W/pre15L/probe2
cd $P || exit 2
echo "probe3 starts $(date -u +%H:%M:%S) UTC"
cp $O/ZZLeftWhyProbe.swift $P/Tests/ZTronLPSimplexTests/ZZLeftWhyProbe.swift
cp $O/ZZLeftStepsProbe.swift $P/Tests/ZTronLPBranchAndBoundTests/ZZLeftStepsProbe.swift
while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
t0=$(date +%s)
swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $O/build3.log
zsh $L release $NAME > /dev/null 2>&1
if grep -q "error:" $O/build3.log; then grep -E "error:" $O/build3.log | sort -u | head -12; echo "BUILD FAILED"; rm -f $P/Tests/ZTronLPSimplexTests/ZZLeftWhyProbe.swift $P/Tests/ZTronLPBranchAndBoundTests/ZZLeftStepsProbe.swift; exit 6; fi
echo "built in $(( $(date +%s) - t0 )) s [$(date -u +%H:%M:%S)]"
while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
t1=$(date +%s)
swift test --skip-build --filter 'ZZLeftWhyProbe|ZZLeftStepsProbe' 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $O/probe3.log
zsh $L release $NAME > /dev/null 2>&1
echo "run: $(grep -E 'Test run with' $O/probe3.log | tail -1 | cut -c3-100) [$(( $(date +%s) - t1 )) s, $(date -u +%H:%M:%S)]"
grep -h "^WHY|\|^STEPS|" $O/probe3.log > $O/probe3-lines.txt
echo "lines kept: $(grep -c . $O/probe3-lines.txt)"
rm -f $P/Tests/ZTronLPSimplexTests/ZZLeftWhyProbe.swift $P/Tests/ZTronLPBranchAndBoundTests/ZZLeftStepsProbe.swift
zz=($P/Tests/*/ZZ*(N)); echo "probe files left in the lane: ${#zz}"
echo "done-probe3 $(date -u +%H:%M:%S) UTC"
