import sys, pathlib
root = pathlib.Path(sys.argv[1])
def sub(path, old, new, count=1):
    p = root / path
    s = p.read_text()
    assert s.count(old) == count, (path, old[:60], s.count(old))
    p.write_text(s.replace(old, new))

sub("Sources/ZTronLPSimplex/SimplexEngine.swift",
    "    package var stopInsideUnboundedRetry = false\n    package init() {}\n",
    "    package var stopInsideUnboundedRetry = false\n    package var probePlacement = 0\n    package var probeMode = 0\n    package init() {}\n")
sub("Sources/ZTronLPSimplex/SimplexEngine.swift",
    "    package var faults = SimplexFaultInjection()\n",
    "    package var faults = SimplexFaultInjection()\n    package var probeLog: [String] = []\n")

D = "Sources/ZTronLPSimplex/SimplexEngine+Driver.swift"
sub(D, "        let scales = refinementScales()\n        let roundoff = Self.refinementNoiseFactor * Double.ulpOfOne\n",
       "        if faults.probePlacement & 1 != 0 { probeLoop(\"A\") }\n        let scales = refinementScales()\n        let roundoff = Self.refinementNoiseFactor * Double.ulpOfOne\n")
sub(D, """                reinstate(updated)
                try await standOnUpdatedAnswer(because: Self.vertexNotOptimal)
            }
            await warnIfIllConditioned()
            return
        }
        let entry = tol
""", """                reinstate(updated)
                try await standOnUpdatedAnswer(because: Self.vertexNotOptimal)
                probeLog.append("path E2-stand")
            } else { probeEnd("E2") }
            await warnIfIllConditioned()
            return
        }
        let entry = tol
""")
sub(D, """            // Optimal at the tighter tolerances as well: the usual case.
            tol = entry
""", """            // Optimal at the tighter tolerances as well: the usual case.
            tol = entry
            probeEnd("E3")
""")
sub(D, "            if stopped { return }\n            try refactorize()\n",
       "            if stopped { probeLog.append(\"path E6\"); return }\n            try refactorize()\n")
sub(D, """            }
        }
        await warnIfIllConditioned()
    }

    /// Why `refine` falls back""", """            }
        }
        probeEnd(accepted ? "E4" : "E7")
        await warnIfIllConditioned()
    }

    func probeResidualNorm() -> Double {
        var rows = [CompensatedSum](repeating: CompensatedSum(), count: m)
        let a = lp.a
        for j in 0..<n {
            let xj = x[j]
            if xj == 0 { continue }
            for p in a.colStart[j]..<a.colStart[j + 1] { rows[Int(a.rowIndex[p])].addProduct(a.values[p], xj) }
        }
        var norm = 0.0
        for i in 0..<m {
            rows[i].add(-x[n + i])
            let residual = rows[i].value
            guard residual.isFinite else { return .infinity }
            norm = Swift.max(norm, Swift.abs(residual))
        }
        return norm
    }

    func probeBoundExcess() -> Double {
        var largest = -Double.infinity
        for k in 0..<m {
            let j = Int(head[k])
            largest = Swift.max(largest, lower[j] - x[j], x[j] - upper[j])
        }
        return largest
    }

    mutating func probeEnd(_ label: String) {
        probeLog.append("path \\(label) factor=\\(hasFactor) updates=\\(factor.updatesSinceRefactor) r=\\(probeResidualNorm()) boundExcess=\\(probeBoundExcess())")
        if faults.probePlacement & 2 != 0 { probeLoop(label) }
    }

    mutating func probeLoop(_ label: String) {
        let startX = x
        let r0 = probeResidualNorm()
        let b0 = probeBoundExcess()
        var seq: [Double] = []
        var previous = Double.infinity
        for _ in 0..<3 {
            let residual = residualCorrection()
            seq.append(residual)
            guard residual.isFinite, residual <= previous / 4 else { break }
            previous = residual
        }
        let r1 = probeResidualNorm()
        let b1 = probeBoundExcess()
        var moved = 0.0
        for j in 0..<total { moved = Swift.max(moved, Swift.abs(x[j] - startX[j]) / (1 + Swift.abs(startX[j]))) }
        let pinf = primalInfeasibility().max
        var kept = "kept"
        if faults.probeMode == 1, !(r1 <= r0) { x = startX; kept = "undone(residual)" }
        if faults.probeMode == 2, !(r1 <= r0) || pinf > 0 { x = startX; kept = "undone(residual or bounds)" }
        probeLog.append("loop \\(label) seq=\\(seq) r:\\(r0)->\\(r1) boundExcess:\\(b0)->\\(b1) moved=\\(moved) pinf=\\(pinf) \\(kept)")
    }

    /// Why `refine` falls back""")
print("patched")
