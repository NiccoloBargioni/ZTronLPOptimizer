#!/bin/zsh
P=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
N=/private/tmp/claude-501/s/149215044765/scratchpad; O=/private/tmp/claude-501/s/509051758066/scratchpad/pre15L/probe5
L=$N/tools/build_lock.sh; NAME=sess-low2
cd $P || exit 2
cp $O/ZZAbovePlantedProbe.swift $P/Tests/ZTronLPSimplexTests/
out() { rm -f $P/Tests/ZTronLPSimplexTests/ZZAbovePlantedProbe.swift }
trap out EXIT INT TERM
while ! zsh $L take $NAME > /dev/null 2>&1; do sleep 7; done
t0=$(date +%s)
swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $O/build.log
if grep -q "error:" $O/build.log; then grep -E "error:" $O/build.log | sort -u | head -12 | cut -c1-300; echo "BUILD FAILED"; zsh $L release $NAME > /dev/null 2>&1; exit 5; fi
echo "built in $(( $(date +%s) - t0 )) s"
swift test --skip-build --filter 'ZZAbovePlantedProbe' 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $O/probe5.log
zsh $L release $NAME > /dev/null 2>&1
grep -h "^ABOVEP" $O/probe5.log | wc -l
out
zz=($P/Tests/*/ZZ*(N)); echo "probe files left in the lane: ${#zz}; $(date -u +%H:%M:%S) UTC"
