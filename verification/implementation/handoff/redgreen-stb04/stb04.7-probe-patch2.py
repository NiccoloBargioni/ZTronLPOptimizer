import sys, pathlib
root = pathlib.Path(sys.argv[1])
p = root / "Sources/ZTronLPSimplex/SimplexEngine+Driver.swift"
s = p.read_text()
old = "    mutating func probeLoop(_ label: String) {\n        let startX = x\n"
assert s.count(old) == 1
new = """    mutating func probeLoop(_ label: String) {
        if faults.probeMode >= 3 {
            let strictKeep = faults.probeMode == 4
            let r0 = probeResidualNorm()
            let b0 = probeBoundExcess()
            let first = x
            var kept = x
            var keptCount = 0
            var previous = Double.infinity
            var seq: [Double] = []
            for pass in 0..<3 {
                let candidate = x
                let optimal = primalInfeasibility().max == 0
                let residual = residualCorrection()
                seq.append(residual)
                guard optimal, residual.isFinite else { break }
                if strictKeep {
                    guard residual < previous else { break }
                    kept = candidate
                    keptCount = pass
                    guard residual <= previous / 4 else { break }
                } else {
                    guard residual <= previous / 4 else { break }
                    kept = candidate
                    keptCount = pass
                }
                previous = residual
            }
            x = kept
            var moved = 0.0
            for j in 0..<total { moved = Swift.max(moved, Swift.abs(x[j] - first[j]) / (1 + Swift.abs(first[j]))) }
            probeLog.append("loop \\(label) guarded seq=\\(seq) keptCorrections=\\(keptCount) r:\\(r0)->\\(probeResidualNorm()) boundExcess:\\(b0)->\\(probeBoundExcess()) moved=\\(moved) pinf=\\(primalInfeasibility().max)")
            return
        }
        let startX = x
"""
p.write_text(s.replace(old, new))
t = root / "Tests/ZTronLPSimplexTests/ProbeTests.swift"
s = t.read_text()
old = "for (placement, mode) in [(0, 0), (2, 0), (2, 1), (2, 2), (1, 0), (3, 0)] {"
assert s.count(old) == 1
s = s.replace(old, "for (placement, mode) in [(0, 0), (2, 0), (2, 3), (2, 4)] {")
old = "        for order in 6...10 {"
assert s.count(old) == 1
s = s.replace(old, "        for order in 6...14 {")
t.write_text(s)
print("ok")
