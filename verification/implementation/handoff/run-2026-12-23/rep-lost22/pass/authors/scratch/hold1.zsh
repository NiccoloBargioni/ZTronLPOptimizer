#!/bin/zsh
# hold 1: the first build (incremental, with the diagnostic file), the anatomy of the 19, the base counts, the filter before
N=/private/tmp/claude-501/s/523035753280/scratchpad/run; PKG=$N/lane/pkg; S=$N/rep-lost22
F='SecondSolve|ReviewDEF01Group|CertifiedPostsolve|PresolveCertificate|netlibIsNotSolvedAgain|Unbounded'
cd $PKG || exit 2
until zsh $N/tools/build_lock.sh take lost22; do echo again; done
{ date -u; uptime; swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/build-1.log
echo "BUILD: $(grep -E 'Build complete|error:' $S/logs/build-1.log | head -5)"
if ! grep -q 'Build complete' $S/logs/build-1.log; then zsh $N/tools/build_lock.sh release lost22; exit 1; fi
{ date -u; uptime; ZZ_TAG=before swift test --skip-build --filter 'ZZLost22AnatomyTests' 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/probe-1-anatomy.log
echo "ANATOMY done $(date -u)"
{ date -u; uptime; swift test --skip-build --filter "ZTronLPSimplexTests\..*($F)" --skip ZZLost22 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/filter-before.log
echo "FILTER done $(date -u)"
{ date -u; uptime; ZZ_TAG=before swift test --skip-build --filter 'ZZLost22BaselineTests' 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/probe-1-baseline.log
echo "BASELINE done $(date -u)"
zsh $N/tools/build_lock.sh release lost22
