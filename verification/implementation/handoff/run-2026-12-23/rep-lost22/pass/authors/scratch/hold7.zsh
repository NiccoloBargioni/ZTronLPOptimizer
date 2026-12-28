#!/bin/zsh
# hold 7: on the build of hold 5: the six parts of the branch-and-bound target against the lists of before
N=/private/tmp/claude-501/s/523035753280/scratchpad/run; PKG=$N/lane/pkg; S=$N/rep-lost22
H=/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/run-2026-12-23/rep-cuts/prove
cd $PKG || exit 2
until zsh $N/tools/build_lock.sh take lost22; do echo again; done
k=0
for part in '[A-E]' '[F-N]' '([O-QS-Z]|[a-z_])' 'Review[A-M]' 'Review[N-Z0-9]' 'R(?!eview)'; do
  k=$(( k + 1 ))
  { date -u; uptime; swift test --skip-build --skip ReviewSPX01GroupSearch --skip SimplexOlderFinding --filter "ZTronLPBranchAndBoundTests\\.$part" 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/whole-bb$k-after.log
  zsh $N/tools/names.sh $S/logs/whole-bb$k-after.log | sort -u > $S/logs/whole-bb$k-after-names.txt
  echo "bb$k: $(grep -E 'Test run with' $S/logs/whole-bb$k-after.log | tail -1 | cut -c3-130) | red names $(grep -c . $S/logs/whole-bb$k-after-names.txt) [$(date -u +%H:%M:%S); $(uptime | sed 's/.*load averages*: //')]"
done
zsh $N/tools/build_lock.sh release lost22
cat $S/logs/whole-bb[1-6]-after-names.txt | sort -u > $S/logs/whole-bb-after-names.txt
echo "bb gone: $(comm -23 <(sort -u $H/whole-bb-names.txt) $S/logs/whole-bb-after-names.txt | tr '\n' ' ')"; echo "bb new: $(comm -13 <(sort -u $H/whole-bb-names.txt) $S/logs/whole-bb-after-names.txt | tr '\n' ' ')"
