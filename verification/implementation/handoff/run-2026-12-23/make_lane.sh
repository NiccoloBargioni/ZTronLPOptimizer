#!/bin/zsh
# make_lane.sh <lane-pkg> [S]: the lane copy becomes the checkout's Sources, Tests and
# Package.swift with the final files of the five groups' kits of 2026-12-22 on top (SPX-01,
# TRE-01, TRE-02, MPR-03, MPR-04) and their finding files that are in no kit. With S: S/base
# becomes a copy of that state (Sources and Tests) for snap.sh.
N=/private/tmp/claude-501/s/149215044765/scratchpad
R=/Users/admin/Documents/ZTronLPOptimizer
H=$R/verification/implementation/handoff
L=$1
[ -d $L/Sources ] || { echo "no lane $L"; exit 2 }
for d in Sources Tests; do rsync -a --delete --exclude .DS_Store $R/$d/ $L/$d/; done
cp $R/Package.swift $L/Package.swift
for g in spx01:SPX-01:7 tre01:TRE-01:7 tre02:TRE-02:8 mpr03:MPR-03:7 mpr04:MPR-04:4; do
  d=${g%%:*}; r=${g#*:}; G=${r%%:*}; last=${r##*:}
  for k in $(seq 1 $last); do
    K=$N/$d/kits/$G.$k
    while read f; do
      case "$f" in DELETED*) rm -f "$L/${f#DELETED }";; *) mkdir -p "$L/$(dirname $f)"; cmp -s "$K/$f" "$L/$f" || cp "$K/$f" "$L/$f";; esac
    done < $K/files.txt
  done
done
cp $H/redgreen-spx-01/in-no-kit/*.swift $L/Tests/ZTronLPSimplexTests/ 2>/dev/null
cp $H/redgreen-tre-02/in-no-kit/*.swift $L/Tests/ZTronLPBranchAndBoundTests/ 2>/dev/null
cp $H/redgreen-mpr-04/in-no-kit/*.swift $L/Tests/ZTronLPCoreTests/ 2>/dev/null
if [ -n "${2:-}" ]; then mkdir -p $2/base $2/kits $2/logs $2/authors; for d in Sources Tests; do rsync -a --delete $L/$d/ $2/base/$d/; done; fi
echo "lane $L: $(find $L/Sources $L/Tests -name '*.swift' | wc -l | tr -d ' ') swift files"
