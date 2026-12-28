#!/bin/zsh
# make-run-folder.sh <N>: the run's scratch folder N made again from the repository's copies, after a restart
# of the machine has emptied /private/tmp (seen on 2026-12-28: every scratch folder of the earlier sessions,
# N, B, V and W of HANDOFF.md, was gone). It makes
#   N/tools    build_lock.sh, snap.sh, names.sh, start-pass.sh, prove-kit.sh, apply-kit.sh (those that the repository has),
#   N/briefs   every brief and rules file of handoff/run-2026-12-23/briefs, with the scratch path of the first
#              run folder (OLD below) replaced by N,
#   N/locks    the places of build_lock.sh,
#   N/lane/pkg the second lane: the checkout's Package.swift, Package.resolved, Sources, Tests, Scripts and
#              corpus links; the checkouts of the two dependencies are copied from the checkout's .build, so
#              the lane's first build downloads nothing. The lane has no build of its own yet.
# It makes nothing where N/tools exists.
set -u
R=/Users/admin/Documents/ZTronLPOptimizer
H=$R/verification/implementation/handoff/run-2026-12-23
OLD=/private/tmp/claude-501/s/149215044765/scratchpad
N=${1:-}
[ -n "$N" ] || { echo "usage: make-run-folder.sh <N>"; exit 2 }
[ -e $N/tools ] && { echo "$N/tools exists already: nothing made"; exit 3 }
mkdir -p $N/tools $N/briefs $N/locks $N/lane/pkg
for f in build_lock.sh snap.sh names.sh start-pass.sh prove-kit.sh apply-kit.sh; do
  [ -f $H/tools/$f ] && cp $H/tools/$f $N/tools/$f
done
chmod +x $N/tools/*.sh
for f in $H/briefs/*.md(N) $H/briefs/*.txt(N); do sed "s|$OLD|$N|g" $f > $N/briefs/${f:t}; done
L=$N/lane/pkg
for d in Sources Tests; do rsync -a --delete --exclude .DS_Store $R/$d/ $L/$d/; done
cp $R/Package.swift $R/Package.resolved $L/
zsh $H/lane_corpus.sh $L > /dev/null
# The documents that tests read from the package root, as links to the checkout (without them ten tests of the
# search target and one of the integration target are red in the lane: found at the proof of rep-def01h2, 2026-12-28).
ln -s $R/README.md $L/README.md; ln -s $R/SPECIFICATION-v0.2.md $L/SPECIFICATION-v0.2.md
mkdir -p $L/verification; ln -s $R/verification/lean $L/verification/lean
mkdir -p $L/.build
for d in checkouts repositories; do [ -d $R/.build/$d ] && rsync -a $R/.build/$d/ $L/.build/$d/; done
[ -f $R/.build/workspace-state.json ] && cp $R/.build/workspace-state.json $L/.build/workspace-state.json
echo "run folder $N: tools $(ls $N/tools | tr '\n' ' '); $(ls $N/briefs | wc -l | tr -d ' ') briefs; lane $L = the checkout of $(date -u +%H:%M) UTC on $(date -u +%Y-%m-%d): $(find $L/Sources $L/Tests -name '*.swift' | wc -l | tr -d ' ') swift files, differences from the checkout: $( ( diff -rq $R/Sources $L/Sources; diff -rq $R/Tests $L/Tests ) | grep -v DS_Store | wc -l | tr -d ' ')"
