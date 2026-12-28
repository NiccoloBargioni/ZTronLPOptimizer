#!/bin/zsh
# hold 6: on the build of hold 5: the kit's tests, the brief's filter, the whole simplex target, the interior point's
N=/private/tmp/claude-501/s/523035753280/scratchpad/run; PKG=$N/lane/pkg; S=$N/rep-lost22
H=/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/run-2026-12-23/rep-cuts/prove
cd $PKG || exit 2
until zsh $N/tools/build_lock.sh take lost22; do echo again; done
run() { # name, arguments of swift test
  local name=$1; shift
  { date -u; uptime; swift test --skip-build --skip ZZLost22 "$@" 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/$name.log
  zsh $N/tools/names.sh $S/logs/$name.log | sort -u > $S/logs/$name-names.txt
  echo "$name: $(grep -E 'Test run with' $S/logs/$name.log | tail -1 | cut -c3-130) | red names $(grep -c . $S/logs/$name-names.txt) [$(date -u +%H:%M:%S); $(uptime | sed 's/.*load averages*: //')]"
}
run kit-tests-5 --filter 'ProvedAnswersTests|LostAnswersFindingTests|SecondSolveLostAnswerFindingTests'
run filter-after --filter 'SecondSolve|ReviewDEF01Group|CertifiedPostsolve|PresolveCertificate|netlibIsNotSolvedAgain|Unbounded'
echo "  gone: $(comm -23 $S/logs/filter-before-names.txt $S/logs/filter-after-names.txt | tr '\n' ' ')"; echo "  new: $(comm -13 $S/logs/filter-before-names.txt $S/logs/filter-after-names.txt | tr '\n' ' ')"
for T in Simplex InteriorPoint; do
  run whole-$T-after --filter "ZTronLP${T}Tests\\."
  echo "  gone: $(comm -23 <(sort -u $H/whole-$T-names.txt) $S/logs/whole-$T-after-names.txt | tr '\n' ' ')"; echo "  new: $(comm -13 <(sort -u $H/whole-$T-names.txt) $S/logs/whole-$T-after-names.txt | tr '\n' ' ')"
done
zsh $N/tools/build_lock.sh release lost22
