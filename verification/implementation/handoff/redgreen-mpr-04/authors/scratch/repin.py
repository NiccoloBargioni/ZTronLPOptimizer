#!/usr/bin/env python3
"""repin.py <step> <old probing> <new probing> <old clique> <new clique>: writes the two fingerprints
that MPR-03's twins pin (they hash the dual and basis postsolve of mode .reduceMILP with the rule on)."""
import sys
step, op, np_, oc, nc = sys.argv[1:6]
def us(v):
    s = str(int(v)); out = ""
    while len(s) > 3: out = "_" + s[-3:] + out; s = s[:-3]
    return s + out
path = "/private/tmp/claude-501/s/642156962994/scratchpad/pre/pkg/Tests/ZTronLPCoreTests/PresolveMILPTests+Doubleton.swift"
t = open(path).read()
for old, new, what in ((op, np_, "probing"), (oc, nc, "clique")):
    if int(old) == int(new): continue
    a = "        #expect(hash == %s, \"the fingerprint with the rule is \\(hash)\")" % us(old)
    assert t.count(a) == 1, (what, t.count(a))
    note = "        // %s: the fingerprint holds the dual and the basis postsolve of mode `.reduceMILP`\n        // with the rule on, which this step changed; it was %s.\n" % (step, us(old))
    # one note per test: drop an earlier note of this kind directly above the line
    lines = t.split(a)
    head = lines[0]
    marker = ": the fingerprint holds the dual and the basis postsolve of mode `.reduceMILP`\n"
    k = head.rfind("        // MPR-04.")
    if k != -1 and head[k:].count("\n") in (2, 3) and marker in head[k:]:
        prev = head[k:]
        first = prev.split("it was")[1].replace("//", "").split(".")[0].strip()
        head = head[:k]
        note = "        // %s: the fingerprint holds the dual and the basis postsolve of mode `.reduceMILP`\n        // with the rule on, which steps MPR-04.1 to this one changed; before them it was\n        // %s.\n" % (step, first)
    t = head + note + "        #expect(hash == %s, \"the fingerprint with the rule is \\(hash)\")" % us(new) + lines[1]
open(path, "w").write(t)
print("repinned", us(np_), us(nc))
