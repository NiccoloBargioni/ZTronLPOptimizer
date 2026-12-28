#!/bin/zsh
# hold 12: where the points of the 56 new default answers stand against the checker (a diagnostic beside the kit), then the kit alone again
N=/private/tmp/claude-501/s/523035753280/scratchpad/run; PKG=$N/lane/pkg; S=$N/rep-lost22; T=$PKG/Tests/ZTronLPSimplexTests
cd $PKG || exit 2
until zsh $N/tools/build_lock.sh take lost22; do echo again; done
cp $S/authors/scratch/ZZLost22NewAnswersTests.swift.txt $T/ZZLost22NewAnswersTests.swift
swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $S/logs/build-probe-8.log
echo "$(grep -E 'Build complete|error:' $S/logs/build-probe-8.log | head -5)"
{ date -u; uptime; swift test --skip-build --filter 'ZZLost22NewAnswersTests' 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/probe-8-new-answers.log
rm $T/ZZLost22NewAnswersTests.swift
{ date -u; uptime; swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/build-last.log
echo "LAST BUILD: $(grep -E 'Build complete|error:' $S/logs/build-last.log | head -5)"
for f in $(grep -v DELETED $S/kits/REP-final/files.txt); do cmp $S/kits/REP-final/$f $PKG/$f || echo "NOT THE KIT: $f"; done; echo "compared with the kit; diagnostics left: $(find $PKG/Tests $PKG/Sources -name 'ZZ*' | wc -l | tr -d ' ')"
zsh $N/tools/build_lock.sh release lost22
