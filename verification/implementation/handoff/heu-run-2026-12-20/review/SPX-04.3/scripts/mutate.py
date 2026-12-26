import sys, subprocess, shutil, filecmp, os

COPY = "/private/tmp/claude-501/s/225754098142/scratchpad/heu/rev-SPX-04.3"
REV = "/private/tmp/claude-501/s/225754098142/scratchpad/heu/review/SPX-04.3"
DRV = "Sources/ZTronLPSimplex/SimplexEngine+Driver.swift"
PRI = "Sources/ZTronLPSimplex/SimplexEngine+Primal.swift"

KEEP_LOOP = """        for j in 0..<total where pos[j] < 0 {
            status[j] = nonbasicStatus(j, preferred: parent.status[j])
            placeNonbasic(j)
        }
        if dualWeightsStale {"""

MUTANTS = {
    "A-skip-placement": (DRV, KEEP_LOOP, "        if dualWeightsStale {"),
    "B-skip-rebuildHash": (DRV, """        resetPricingWeights()
        rebuildHash()
    }

    /// `.basis`: validates""", """        resetPricingWeights()
    }

    /// `.basis`: validates"""),
    "C-dse-parent-order": (DRV, """        if dualWeightsStale {
            for k in 0..<m { dse[k] = 1 }
            dualWeightsStale = false
        }
        resetPricingWeights()
        rebuildHash()""", """        if dualWeightsStale {
            for k in 0..<m { dse[k] = 1 }
            dualWeightsStale = false
        }
        if parent.basic.count == m { dse = parent.basic.map { dse[Int(pos[Int($0)])] } }
        resetPricingWeights()
        rebuildHash()"""),
    "D-keep-stale-weights": (DRV, """        if dualWeightsStale {
            for k in 0..<m { dse[k] = 1 }
            dualWeightsStale = false
        }
        resetPricingWeights()
        rebuildHash()""", """        resetPricingWeights()
        rebuildHash()"""),
    "E-skip-resetPricing": (DRV, """            dualWeightsStale = false
        }
        resetPricingWeights()
        rebuildHash()""", """            dualWeightsStale = false
        }
        rebuildHash()"""),
    "F-wrong-counter": (DRV, """                hotStarts += 1
                keepFactorization""", """                coldStarts += 1
                keepFactorization"""),
    "G-drop-resetBounds": (DRV, """            dualStartPending = false
            resetBoundsToProblem()
            if holdsBasicSet""", """            dualStartPending = false
            if holdsBasicSet"""),
    "H-resetBounds-after-hot": (DRV, """            dualStartPending = false
            resetBoundsToProblem()
            if holdsBasicSet(of: parent) {
                hotStarts += 1
                keepFactorization(takingStatusesOf: parent)
            } else {
                coldStarts += 1
                loadBasis(parent)
            }""", """            dualStartPending = false
            if holdsBasicSet(of: parent) {
                hotStarts += 1
                keepFactorization(takingStatusesOf: parent)
                resetBoundsToProblem()
            } else {
                resetBoundsToProblem()
                coldStarts += 1
                loadBasis(parent)
            }"""),
    "I-engine-status-preferred": (DRV, "            status[j] = nonbasicStatus(j, preferred: parent.status[j])\n            placeNonbasic(j)\n        }\n        if dualWeightsStale {",
                                   "            status[j] = nonbasicStatus(j, preferred: status[j])\n            placeNonbasic(j)\n        }\n        if dualWeightsStale {"),
    "J-primal-no-stale-flag": (PRI, """                // The exchange was made without the dual steepest-edge weights.
                dualWeightsStale = true
""", ""),
    "K-push-no-stale-flag": (DRV, """                    // The push exchanges basic columns without the dual weights.
                    dualWeightsStale = true
""", ""),
    "L-head-parent-order": (DRV, KEEP_LOOP, """        if parent.basic.count == m, Set(parent.basic).count == m {
            head = parent.basic
            for (k, c) in head.enumerated() { pos[Int(c)] = Int32(k) }
        }
""" + KEEP_LOOP),
}

def run(name, filt):
    path, old, new = MUTANTS[name]
    src = os.path.join(COPY, path)
    text = open(src).read()
    assert text.count(old) == 1, (name, text.count(old))
    open(src, "w").write(text.replace(old, new))
    log = os.path.join(REV, "mutants", name + ".log")
    try:
        with open(log, "w") as f:
            subprocess.run(["swift", "test", "--filter", filt], cwd=COPY, stdout=f, stderr=subprocess.STDOUT)
    finally:
        shutil.copy(os.path.join(REV, "after", path), src)
        assert filecmp.cmp(os.path.join(REV, "after", path), src, shallow=False)
    out = open(log).read().splitlines()
    summary = [l for l in out if "Test run with" in l or "error:" in l]
    print(name, "|", summary[-1] if summary else "NO SUMMARY")

if __name__ == "__main__":
    filt = sys.argv[1]
    for name in sys.argv[2:]:
        run(name, filt)
