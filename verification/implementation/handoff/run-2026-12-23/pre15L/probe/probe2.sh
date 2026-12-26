#!/bin/zsh
# probe2.sh (2026-12-25): the two probes of the session in lane 2 (the checkout's sources with the default turned),
# built, run alone, and taken out of the lane again. Copies are kept beside the script.
N=/private/tmp/claude-501/s/149215044765/scratchpad; W=/private/tmp/claude-501/s/509051758066/scratchpad
P=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
L=$N/tools/build_lock.sh; NAME=sess-low2; O=$W/pre15L/probe2
cd $P || exit 2
echo "probe2 starts $(date -u +%H:%M:%S) UTC"
cp $O/probe2-lines.txt $O/probe2-lines-first.txt
cp $O/ZZLeftVerdictProbe.swift $P/Tests/ZTronLPBranchAndBoundTests/ZZLeftVerdictProbe.swift
while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
t0=$(date +%s)
swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $O/build.log
zsh $L release $NAME > /dev/null 2>&1
if grep -q "error:" $O/build.log; then grep -E "error:" $O/build.log | sort -u | head -12; echo "BUILD FAILED"; rm -f $P/Tests/ZTronLPSimplexTests/ZZLeftKindsProbe.swift $P/Tests/ZTronLPBranchAndBoundTests/ZZLeftVerdictProbe.swift; exit 6; fi
echo "built in $(( $(date +%s) - t0 )) s [$(date -u +%H:%M:%S)]"
while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
t1=$(date +%s)
swift test --skip-build --filter ZZLeftVerdictProbe 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $O/probe2.log
zsh $L release $NAME > /dev/null 2>&1
echo "run: $(grep -E 'Test run with' $O/probe2.log | tail -1 | cut -c3-100) [$(( $(date +%s) - t1 )) s, $(date -u +%H:%M:%S)]"
grep -h "^KINDS|\|^VERDICT|" $O/probe2.log > $O/probe2-lines.txt
echo "lines kept: $(grep -c . $O/probe2-lines.txt)"
rm -f $P/Tests/ZTronLPSimplexTests/ZZLeftKindsProbe.swift $P/Tests/ZTronLPBranchAndBoundTests/ZZLeftVerdictProbe.swift
zz=($P/Tests/*/ZZ*(N)); echo "probe files left in the lane: ${#zz}"
echo "done-probe2 $(date -u +%H:%M:%S) UTC"
