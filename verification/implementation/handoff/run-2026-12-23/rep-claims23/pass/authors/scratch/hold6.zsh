#!/bin/zsh
# build 4 (under the place that hold 4 has): the sources of the kit as they are now, with every mutant behind a switch, the tests of now and the
# diagnostic; the tests of the repair, then the switches that build 3 did not have
N=/private/tmp/claude-501/s/523035753280/scratchpad/run; PKG=$N/lane/pkg; S=$N/rep-claims23; cd $PKG || exit 2
zsh $N/tools/build_lock.sh check
{ date -u; uptime; swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/build-4.log
echo "BUILD 4: $(grep -E 'Build complete|error:' $S/logs/build-4.log | head -12) $(date -u +%H:%M:%S)"
grep -q 'Build complete' $S/logs/build-4.log || exit 1
B=$S/authors/scratch/bundle-4; mkdir -p $B; cp -R $PKG/.build/out/Products/Debug/ZTronLPSimplexTests.xctest $PKG/.build/out/Products/Debug/*.bundle $B/ 2>/dev/null
echo "COPIED $(date -u +%H:%M:%S)"
R=$S/authors/scratch/run-bundle.zsh
{ date -u; uptime; zsh $R $B 'LostAnswersFinding|ProofBesideAnAnswer|ClaimOfTheScaledRunFinding|ProvedAnswers' 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/own-4.log
echo "OWN $(grep 'Test run with' $S/logs/own-4.log) $(date -u +%H:%M:%S) RED $(zsh $N/tools/names.sh $S/logs/own-4.log | tr '\n' ' ')"
F='ProofBesideAnAnswerTests'
for name in identity-too optimum-twice claim-twice old-standing half-record no-own-floor own-floor-only other-floor-only; do
  ZZ_MUTANT=$name zsh $R $B "$F" 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > $S/logs/build-4-mutant-$name.log
  echo "$name: $(grep 'Test run with' $S/logs/build-4-mutant-$name.log | cut -c1-90) $(date -u +%H:%M:%S) RED $(zsh $N/tools/names.sh $S/logs/build-4-mutant-$name.log | tr '\n' ' ')"
done
echo DONE
