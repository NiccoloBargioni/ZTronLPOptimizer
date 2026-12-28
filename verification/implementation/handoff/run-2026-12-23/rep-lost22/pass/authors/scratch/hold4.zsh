#!/bin/zsh
# hold 4: the repair as it is handed in, its tests, the 23,280 solves again (ZZ_TAG=after), netlib again
N=/private/tmp/claude-501/s/523035753280/scratchpad/run; PKG=$N/lane/pkg; S=$N/rep-lost22
cd $PKG || exit 2
until zsh $N/tools/build_lock.sh take lost22; do echo again; done
{ date -u; uptime; swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/build-4.log
echo "BUILD 4: $(grep -E 'Build complete|error:' $S/logs/build-4.log | head -12)"
if ! grep -q 'Build complete' $S/logs/build-4.log; then zsh $N/tools/build_lock.sh release lost22; exit 1; fi
{ date -u; uptime; swift test --skip-build --filter 'ProvedAnswersTests|LostAnswersFindingTests|SecondSolveLostAnswerFindingTests' 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/kit-tests-4.log
echo "KIT TESTS done $(date -u)"; grep -E 'Test run with|recorded an issue|^PROVED' $S/logs/kit-tests-4.log | cut -c1-420 | head -60
{ date -u; uptime; ZZ_TAG=after swift test --skip-build --filter 'ZZLost22CandidateTests/netlib|ZZLost22BaselineTests' 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/probe-3-after.log
echo "BASELINE AFTER done $(date -u)"; grep -E 'Test run with' $S/logs/probe-3-after.log | cut -c1-200; uptime
zsh $N/tools/build_lock.sh release lost22
