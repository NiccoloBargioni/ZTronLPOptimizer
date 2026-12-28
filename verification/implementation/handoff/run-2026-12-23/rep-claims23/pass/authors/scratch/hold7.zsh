#!/bin/zsh
# the proof run (under the place that hold 4 has): the fix taken out, the tests of the kit
N=/private/tmp/claude-501/s/523035753280/scratchpad/run; PKG=$N/lane/pkg; S=$N/rep-claims23; cd $PKG || exit 2
{ date -u; uptime; swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/build-fix-out.log
echo "BUILD FIX-OUT: $(grep -E 'Build complete|error:' $S/logs/build-fix-out.log | grep -v 'SwiftCompile normal' | head -12) $(date -u +%H:%M:%S)"
grep -q 'Build complete' $S/logs/build-fix-out.log || exit 1
B=$S/authors/scratch/bundle-fix-out; mkdir -p $B; cp -R $PKG/.build/out/Products/Debug/ZTronLPSimplexTests.xctest $PKG/.build/out/Products/Debug/*.bundle $B/ 2>/dev/null
echo "COPIED $(date -u +%H:%M:%S)"
{ date -u; uptime; zsh $S/authors/scratch/run-bundle.zsh $B 'ProofBesideAnAnswerTests|ProvedAnswersTests|LostAnswersFindingTests|ClaimOfTheScaledRunFindingTests|SecondSolveLostAnswerFindingTests' 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/fix-out.log
echo "FIX-OUT $(grep 'Test run with' $S/logs/fix-out.log) $(date -u +%H:%M:%S)"
zsh $N/tools/names.sh $S/logs/fix-out.log
echo DONE
