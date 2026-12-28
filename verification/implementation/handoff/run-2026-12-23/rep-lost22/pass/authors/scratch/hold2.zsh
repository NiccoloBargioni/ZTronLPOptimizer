#!/bin/zsh
# hold 2: the candidates at every place where the run without scaling is made (sources unchanged)
N=/private/tmp/claude-501/s/523035753280/scratchpad/run; PKG=$N/lane/pkg; S=$N/rep-lost22
cd $PKG || exit 2
until zsh $N/tools/build_lock.sh take lost22; do echo again; done
{ date -u; uptime; swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/build-2.log
echo "BUILD: $(grep -E 'Build complete|error:' $S/logs/build-2.log | head -5)"
if ! grep -q 'Build complete' $S/logs/build-2.log; then zsh $N/tools/build_lock.sh release lost22; exit 1; fi
{ date -u; uptime; ZZ_TAG=before swift test --skip-build --filter 'ZZLost22CandidateTests' 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/probe-2-candidates.log
echo "CANDIDATES done $(date -u)"
zsh $N/tools/build_lock.sh release lost22
