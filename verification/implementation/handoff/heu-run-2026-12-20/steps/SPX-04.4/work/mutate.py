import re, sys
which, path = sys.argv[1], sys.argv[2]
s = open(path).read()
if which == "1":
    # The hot start keeps the engine's own statuses and placements, not the parent's.
    new, n = re.subn(r"for j in 0\.\.<total where pos\[j\] < 0 \{\s+status\[j\] = nonbasicStatus\(j, preferred: parent\.status\[j\]\)\s+placeNonbasic\(j\)\s+\}\n", "", s)
elif which == "2":
    # The primal loop does not mark the dual weights as left behind.
    new, n = re.subn(r"\n[ ]+dualWeightsStale = true\n([ ]+iterations \+= 1\n)", r"\n\1", s)
elif which == "3":
    # The hot start throws the factorization away.
    new, n = re.subn(r"(resetPricingWeights\(\)\n([ ]+)rebuildHash\(\)\n)(\s+\}\n)", r"\1\2hasFactor = false\n\3", s)
assert n == 1, (which, n)
open(path, "w").write(new)
