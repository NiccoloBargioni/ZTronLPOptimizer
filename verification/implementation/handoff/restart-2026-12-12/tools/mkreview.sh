#!/bin/bash
# usage: mkreview.sh <old-ref> <new-ref> <outdir> [paths...]
# Frozen copies of the lane's files at two refs plus a unified diff, for a read-only reviewer.
set -euo pipefail
REPO=/Users/admin/Documents/ZTronLPOptimizer
old=$1; new=$2; out=$3; shift 3
paths=("$@")
if [ ${#paths[@]} -eq 0 ]; then
  paths=(Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift Sources/ZTronLPBranchAndBound/Cuts/GomoryCuts.swift Sources/ZTronLPBranchAndBound/Cuts/Cut.swift Sources/ZTronLPBranchAndBound/Constants.swift Tests/ZTronLPBranchAndBoundTests/CutTests.swift)
fi
rm -rf "$out"; mkdir -p "$out/old" "$out/new"
: > "$out/step.diff"
for p in "${paths[@]}"; do
  b=$(basename "$p")
  git -C "$REPO" show "$old:$p" > "$out/old/$b" 2>/dev/null || : > "$out/old/$b"
  git -C "$REPO" show "$new:$p" > "$out/new/$b" 2>/dev/null || : > "$out/new/$b"
  diff -u "$out/old/$b" "$out/new/$b" >> "$out/step.diff" || true
done
wc -l "$out/step.diff" "$out"/new/*
