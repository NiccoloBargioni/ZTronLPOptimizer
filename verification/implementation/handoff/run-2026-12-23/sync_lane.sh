#!/bin/zsh
# sync_lane.sh <lane-pkg> <dir> <base|ref>: the lane's Sources, Tests and Package.swift become the
# checkout's (its .build is kept), its corpus links and Scripts are refreshed, and <dir>/<base|ref>
# becomes a copy of that state. For a repair pass <dir> is S (with kits, logs, authors/scratch,
# lean); for a review it is G (with scratch).
R=/Users/admin/Documents/ZTronLPOptimizer
H=$R/verification/implementation/handoff/run-2026-12-23
L=$1; D=$2; K=$3
[ -d $L/Sources ] || { echo "no lane $L"; exit 2 }
for d in Sources Tests; do rsync -a --delete --exclude .DS_Store $R/$d/ $L/$d/; done
cp $R/Package.swift $L/Package.swift
zsh $H/lane_corpus.sh $L > /dev/null
mkdir -p $D/$K
for d in Sources Tests; do rsync -a --delete --exclude .DS_Store $L/$d/ $D/$K/$d/; done
cp $L/Package.swift $D/$K/Package.swift
if [ "$K" = base ]; then mkdir -p $D/kits $D/logs $D/authors/scratch $D/lean; else mkdir -p $D/scratch; fi
rm -f $L/Highs.log
echo "lane $L = the checkout of $(date -u +%H:%M) UTC: $(find $L/Sources $L/Tests -name '*.swift' | wc -l | tr -d ' ') swift files; $D/$K written; differences from the checkout: $(diff -rq $R/Sources $L/Sources | wc -l | tr -d ' ') in Sources, $(diff -rq $R/Tests $L/Tests | wc -l | tr -d ' ') in Tests"
