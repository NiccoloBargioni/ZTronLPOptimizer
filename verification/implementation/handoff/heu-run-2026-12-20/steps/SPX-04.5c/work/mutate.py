import sys
which, path = sys.argv[1], sys.argv[2]
lines = open(path).read().split("\n")
start = next(i for i, l in enumerate(lines) if "mutating func keepFactorization(takingStatusesOf parent: Basis)" in l)
body = lines[start:start + 12]
def drop(texts):
    global body
    for t in texts:
        hits = [i for i, l in enumerate(body) if l.strip() == t]
        assert len(hits) == 1, (t, hits)
        del body[hits[0]]
if which in ("a", "b", "c"):
    # a: the hot start keeps the primal pricing weights.
    drop(["resetPricingWeights()"])
if which in ("b", "c"):
    # b: and keeps the dual weights that primal pivots left behind.
    drop(["if dualWeightsStale {", "for k in 0..<m { dse[k] = 1 }", "dualWeightsStale = false"])
    i = next(i for i, l in enumerate(body) if l.strip() == "rebuildHash()")
    assert body[i - 1].strip() == "}" and body[i - 2].strip() == "}", body
    del body[i - 1]
lines[start:start + 12] = body
if which == "c":
    # c: and is taken only when the parent lists the basic columns in the engine's order.
    hits = [i for i, l in enumerate(lines) if l.strip() == "if holdsBasicSet(of: parent) {"]
    assert len(hits) == 1, hits
    lines[hits[0]] = lines[hits[0]].replace("if holdsBasicSet(of: parent) {", "if holdsBasicSet(of: parent) && parent.basic == head {")
open(path, "w").write("\n".join(lines))
