#!/bin/zsh
G=/private/tmp/claude-501/s/917492272677/scratchpad/review-pre11/group
cd $G/pkg
run() { # name file diffname
  name=$1; rel=$2; dn=$3
  cp $G/orig/$rel $rel
  python3 -I $G/probes/mutate.py $name $rel || { echo "MUTATE FAILED $name"; return; }
  (cd $G && diff -u orig/$rel pkg/$rel > mutants/$dn.diff)
  swift test --filter 'ReviewPRE11Group.*GapTests|PresolveRayCheck|FreeColumnSingletons|SlackColumnsReviewGapTests|UnboundedClaimTests|ZTronLPCoreTests.PresolveTests' 2>&1 | grep -v "^\[" > $G/logs/mutant-$dn.txt
  cp $G/orig/$rel $rel
  echo "DONE $name $(date +%H:%M:%S)"
}
S=Sources/ZTronLPSimplex/Simplex.swift
I=Sources/ZTronLPInteriorPoint/InteriorPoint.swift
R=Sources/ZTronLPCore/Model/PresolveRules+FreeColumnSingletons.swift
run A $S A-postsolve-does-not-refuse
run B $S B-second-solve-drops-the-warm-start
run C $S C-simplex-checks-at-the-default-tolerance
run Z $S Z-confirmation-first-place-does-not-ask
run D $I D-interior-point-warns-of-integer-columns-twice
run E $I E-interior-point-checks-at-the-default-tolerance
run F $R F-a-singleton-without-cost-is-not-exact
echo ALLDONE
