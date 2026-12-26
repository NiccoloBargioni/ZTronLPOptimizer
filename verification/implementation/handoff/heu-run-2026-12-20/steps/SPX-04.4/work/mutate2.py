import re, sys
which, path = sys.argv[1], sys.argv[2]
s = open(path).read()
if which == "3":
    # The hot start throws the factorization away.
    new, n = re.subn(r"(dualWeightsStale = false\n\s+\}\n\s+resetPricingWeights\(\)\n([ ]+)rebuildHash\(\)\n)", r"\1\2hasFactor = false\n", s)
elif which == "4":
    # The hot start does not apply the child's bounds.
    new, n = re.subn(r"(coldStarts \+= 1\n([ ]+)loadBasis\(parent\)\n)([ ]+\}\n)\s+applyBoundChanges\(changes\)\n", r"\1\2applyBoundChanges(changes)\n\3", s)
assert n == 1, (which, n)
open(path, "w").write(new)
