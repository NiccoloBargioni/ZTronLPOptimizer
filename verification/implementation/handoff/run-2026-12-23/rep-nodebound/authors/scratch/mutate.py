"""mutate.py <SimplexEngine.swift>: puts the mutants of the proof into `makeOutcome`, each behind a value of the
environment variable NODEBOUND_MUTANT. Without the variable the build behaves as before.
  early      a run that did not end optimal hands over the cost of the point it stands on
  objective  every run hands over the cost of its point
  tolerance  reduced costs within the dual tolerance are not charged
  dropped    the engine's older bound: what leans on a missing bound is left out"""
import sys
p = sys.argv[1]; s = open(p).read()
anchor = "        return SimplexOutcome(\n            status: status, finalMethod: lastMethod, objective: objective,\n"
assert s.count(anchor) == 1
s = s.replace(anchor, '''        // MUTANT: not for the kit.
        if missingBounds != nil, let raw = getenv("NODEBOUND_MUTANT") {
            switch String(cString: raw) {
            case "early": if status != .optimal { checkedBound = objective }
            case "objective": checkedBound = objective
            case "tolerance":
                if var bound = checkedBound {
                    for j in 0..<problem.n {
                        var d = problem.c[j]
                        for p in problem.a.colStart[j]..<problem.a.colStart[j + 1] {
                            d -= problem.a.values[p] * multipliers[Int(problem.a.rowIndex[p])]
                        }
                        let side = d > 0 ? problem.xl[j] : problem.xu[j]
                        if abs(d) <= tol.dualFeasibility, d != 0, side.isFinite { bound -= d * side }
                    }
                    checkedBound = bound
                }
            case "dropped": checkedBound = problem.dualBound(y: multipliers, tolerance: tol.dualFeasibility)?.bound
            default: fatalError("no such mutant")
            }
        }
''' + anchor)
assert s.count('import ZTronLPCore\n') == 1
s = s.replace('import ZTronLPCore\n', 'import Foundation  // MUTANT\nimport ZTronLPCore\n')
open(p, 'w').write(s)
