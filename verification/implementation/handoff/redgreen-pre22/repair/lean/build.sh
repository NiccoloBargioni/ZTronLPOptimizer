#!/bin/bash
# Splice the section parts into the baseline before `end BoundRulesAsBounds` (line 1764),
# append the new #print axioms lines, compile the candidate with the 4.36.0 binary directly.
# Usage: build.sh part1 [part2 ...]   -> writes cand.lean, cand.out; exit code of lean
cd /private/tmp/claude-501/s/894850763072/scratchpad/pre22/repair/lean || exit 99
head -n 1763 BoundRulesAsBounds.orig.lean > cand.lean
for p in "$@"; do cat "$p" >> cand.lean; done
tail -n +1764 BoundRulesAsBounds.orig.lean >> cand.lean
for p in "$@"; do
  a="${p%.part}.axioms"
  [ -f "$a" ] && cat "$a" >> cand.lean
done
~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean cand.lean > cand.out 2>&1
rc=$?
echo "exit $rc"
exit $rc
