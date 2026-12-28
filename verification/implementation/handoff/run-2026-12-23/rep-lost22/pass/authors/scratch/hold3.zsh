#!/bin/zsh
# hold 3: the repair with its tests, then the 23,280 solves and netlib again (ZZ_TAG=after)
N=/private/tmp/claude-501/s/523035753280/scratchpad/run; PKG=$N/lane/pkg; S=$N/rep-lost22
T=${1:-3}
cd $PKG || exit 2
until zsh $N/tools/build_lock.sh take lost22; do echo again; done
{ date -u; uptime; swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/build-$T.log
echo "BUILD $T: $(grep -E 'Build complete|error:' $S/logs/build-$T.log | head -12)"
if ! grep -q 'Build complete' $S/logs/build-$T.log; then zsh $N/tools/build_lock.sh release lost22; exit 1; fi
{ date -u; uptime; swift test --skip-build --filter 'ProvedAnswersTests|LostAnswersFindingTests|SecondSolveLostAnswerFindingTests' 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/kit-tests-$T.log
echo "KIT TESTS done $(date -u)"; grep -E 'Test run with|recorded an issue|^PROVED' $S/logs/kit-tests-$T.log | cut -c1-420 | head -60
zsh $N/tools/build_lock.sh release lost22
