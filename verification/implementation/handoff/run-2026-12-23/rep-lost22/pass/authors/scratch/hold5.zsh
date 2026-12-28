#!/bin/zsh
# hold 5: the sources as they are handed in. The kit's tests, the 23,280 solves again (ZZ_TAG=after).
N=/private/tmp/claude-501/s/523035753280/scratchpad/run; PKG=$N/lane/pkg; S=$N/rep-lost22
cd $PKG || exit 2
until zsh $N/tools/build_lock.sh take lost22; do echo again; done
{ date -u; uptime; swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/build-5.log
echo "BUILD 5: $(grep -E 'Build complete|error:' $S/logs/build-5.log | head -12)"
if ! grep -q 'Build complete' $S/logs/build-5.log; then zsh $N/tools/build_lock.sh release lost22; exit 1; fi
{ date -u; uptime; ZZ_TAG=after swift test --skip-build --filter 'ZZLost22BaselineTests|ZZLost22MPSTests|ZZLost22CandidateTests/netlib' 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/probe-3-after.log
echo "BASELINE AFTER done $(date -u)"; grep -E 'Test run with' $S/logs/probe-3-after.log | cut -c1-200; uptime
zsh $N/tools/build_lock.sh release lost22
