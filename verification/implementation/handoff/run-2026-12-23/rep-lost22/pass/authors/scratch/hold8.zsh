#!/bin/zsh
# hold 8: the sources as they are handed in (the presolved problem's unproved "unbounded" left to its own step): the kit's tests,
# the 11,640 default solves again (ZZ_TAG=final, ZZ_ONLY=P), the brief's filter, the whole simplex target, the interior point's
N=/private/tmp/claude-501/s/523035753280/scratchpad/run; PKG=$N/lane/pkg; S=$N/rep-lost22
H=/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/run-2026-12-23/rep-cuts/prove
cd $PKG || exit 2
until zsh $N/tools/build_lock.sh take lost22; do echo again; done
{ date -u; uptime; swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/build-6.log
echo "BUILD 6: $(grep -E 'Build complete|error:' $S/logs/build-6.log | head -12)"
if ! grep -q 'Build complete' $S/logs/build-6.log; then zsh $N/tools/build_lock.sh release lost22; exit 1; fi
run() { # name, arguments of swift test
  local name=$1; shift
  { date -u; uptime; swift test --skip-build --skip ZZLost22 "$@" 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/$name.log
  zsh $N/tools/names.sh $S/logs/$name.log | sort -u > $S/logs/$name-names.txt
  echo "$name: $(grep -E 'Test run with' $S/logs/$name.log | cut -c3-130 | tr '\n' ';') | red names $(grep -c . $S/logs/$name-names.txt) [$(date -u +%H:%M:%S); $(uptime | sed 's/.*load averages*: //')]"
}
run kit-tests-6 --filter 'ProvedAnswersTests|LostAnswersFindingTests|SecondSolveLostAnswerFindingTests|aWithdrawnClaimOfThePresolvedProblemIsNotTheAnswer'
grep -E 'recorded an issue' $S/logs/kit-tests-6.log | cut -c1-260
{ date -u; uptime; ZZ_TAG=final ZZ_ONLY=P swift test --skip-build --filter 'ZZLost22BaselineTests' 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/probe-4-final.log
echo "BASELINE FINAL: $(grep -E 'Test run with' $S/logs/probe-4-final.log | cut -c3-130) [$(date -u +%H:%M:%S)]"
{ date -u; uptime; ZZ_TAG=families-after swift test --skip-build --filter 'ZZLost22FamiliesTests' 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/probe-5-families.log
echo "FAMILIES: $(grep -E 'Test run with' $S/logs/probe-5-families.log | cut -c3-130) [$(date -u +%H:%M:%S)]"
run filter-final --filter "ZTronLPSimplexTests\..*(SecondSolve|ReviewDEF01Group|CertifiedPostsolve|PresolveCertificate|netlibIsNotSolvedAgain|Unbounded)"
echo "  gone: $(comm -23 $S/logs/filter-before-names.txt $S/logs/filter-final-names.txt | tr '\n' ' ')"; echo "  new: $(comm -13 $S/logs/filter-before-names.txt $S/logs/filter-final-names.txt | tr '\n' ' ')"
for T in Simplex InteriorPoint; do
  run whole-$T-final --filter "ZTronLP${T}Tests\\."
  echo "  gone: $(comm -23 <(sort -u $H/whole-$T-names.txt) $S/logs/whole-$T-final-names.txt | tr '\n' ' ')"; echo "  new: $(comm -13 <(sort -u $H/whole-$T-names.txt) $S/logs/whole-$T-final-names.txt | tr '\n' ' ')"
done
zsh $N/tools/build_lock.sh release lost22
