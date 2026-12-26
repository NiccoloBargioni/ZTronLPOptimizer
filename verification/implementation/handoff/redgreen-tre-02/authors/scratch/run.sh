#!/bin/zsh
# run.sh <step> <phase> <filter>: one `swift test --filter` in PKG, logged to S/logs/<step>-<phase>.log,
# with its seconds in S/logs/clock.txt and the failing names printed.
set -u
S=/private/tmp/claude-501/s/149215044765/scratchpad/tre02
PKG=/private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg
step=$1; phase=$2; filter=$3
log=$S/logs/$step-$phase.log
cd $PKG
t0=$(date +%s)
swift test --filter "$filter" > $log 2>&1
code=$?
t1=$(date +%s)
echo "$step $phase: run $((t1 - t0)) s (exit $code), load $(uptime | sed 's/.*load averages: //')" | tee -a $S/logs/clock.txt
sed 's/\x1b\[[0-9;]*m//g' $log | grep -E "error:|Test run with" | head -30
zsh /private/tmp/claude-501/s/894850763072/scratchpad/pre22/names.sh $log | head -60
