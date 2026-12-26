# make_m1.py: writes mutant M1 (run-time switches back to the code before the group) from G/scratch.
import sys, os, re
G = "/private/tmp/claude-501/s/149215044765/scratchpad/spx01/review/group"
K6 = "/private/tmp/claude-501/s/149215044765/scratchpad/spx01/kits/SPX-01.6/Sources/ZTronLPSimplex/SimplexEngine+Primal.swift"
def rd(n): return open(os.path.join(G, "scratch", n)).read()
def once(text, old, new, name):
    c = text.count(old)
    if c != 1:
        sys.exit("%s: %d occurrences of %r" % (name, c, old[:60]))
    return text.replace(old, new)

# --- SimplexEngine.swift
s = rd("SimplexEngine.swift")
s = "import Foundation\n" + s
s = once(s, "    var residualCheckDue = false\n", "    var residualCheckDue = false\n    var iterationsSinceResidualCheck = 0\n", "engine var")
s = once(s, "        refactorizations += 1\n        residualCheckDue = false\n    }\n", "        refactorizations += 1\n        residualCheckDue = false\n        iterationsSinceResidualCheck = 0\n    }\n", "refactorize")
s = once(s, "        residualCheckDue = false\n        residualChecks += 1\n", "        residualCheckDue = false\n        iterationsSinceResidualCheck = 0\n        residualChecks += 1\n", "checkResidual")
s += '''
/// REVIEW MUTANT M1: run-time switches back to the code before group SPX-01.
package enum ReviewSwitch {
    static func env(_ name: String) -> Int { Int(ProcessInfo.processInfo.environment[name] ?? "0") ?? 0 }
    /// 0: the group's state. 1: the check every 50 iterations is back. 2: it only looks.
    nonisolated(unsafe) package static var oldPrimalCheck = env("REVIEW_OLD_PRIMAL_CHECK")
    nonisolated(unsafe) package static var oldDualCheck = env("REVIEW_OLD_DUAL_CHECK")
    /// The arrays of the primal loop made anew at each ratio test and scan (kit 6).
    nonisolated(unsafe) package static var oldPrimalArrays = env("REVIEW_OLD_PRIMAL_ARRAYS") == 1
    /// The order of the dual ratio test before SPX-01.1: stable sort by the ratio alone.
    nonisolated(unsafe) package static var oldTieOrder = env("REVIEW_OLD_ORDER") == 1
    /// A planted defect of step 7, by number (0: none).
    package static let plant = env("REVIEW_PLANT")
    nonisolated(unsafe) package static var due = 0
    nonisolated(unsafe) package static var wouldFail = 0
    nonisolated(unsafe) package static var failedAt: [Int] = []
    nonisolated(unsafe) package static var worst = 0.0
    /// `.cutoff` returned by the dual loop, and the updates its factorization carried.
    nonisolated(unsafe) package static var cutoffs = 0
    nonisolated(unsafe) package static var cutoffUpdates = 0
    nonisolated(unsafe) package static var cutoffMostUpdates = 0
}

extension SimplexEngine {
    /// max|B x_B - b| over 1e-6 (1 + max|b|): above 1 the residual check fails.
    func reviewResidualRatio() -> Double {
        var residual = [Double](repeating: 0, count: m)
        var rhs = [Double](repeating: 0, count: m)
        for j in 0..<n {
            let xj = x[j]
            if xj == 0 { continue }
            lp.a.axpy(column: j, xj, into: &residual)
            if pos[j] < 0 { lp.a.axpy(column: j, xj, into: &rhs) }
        }
        for i in 0..<m {
            residual[i] -= x[n + i]
            if pos[n + i] < 0 { rhs[i] -= x[n + i] }
        }
        return Vec.maxAbs(residual) / (1e-6 * (1 + Vec.maxAbs(rhs)))
    }
    mutating func reviewLook() {
        iterationsSinceResidualCheck = 0
        ReviewSwitch.due += 1
        let ratio = reviewResidualRatio()
        if !(ratio <= 1) { ReviewSwitch.wouldFail += 1; ReviewSwitch.failedAt.append(iterations) }
        if ratio > ReviewSwitch.worst { ReviewSwitch.worst = ratio }
    }
}
'''
open(os.path.join(G, "mutants/M1/SimplexEngine.swift"), "w").write(s)

# --- Driver
s = rd("SimplexEngine+Driver.swift")
s = once(s, "            refactorizations += 1\n            residualCheckDue = false\n", "            refactorizations += 1\n            residualCheckDue = false\n            iterationsSinceResidualCheck = 0\n", "driver")
open(os.path.join(G, "mutants/M1/SimplexEngine+Driver.swift"), "w").write(s)

# --- Crossover
s = rd("SimplexEngine+Crossover.swift")
s = once(s, "            placeNonbasic(k)\n            iterations += 1\n        }\n", "            placeNonbasic(k)\n            iterations += 1\n            iterationsSinceResidualCheck += 1\n        }\n", "crossover")
open(os.path.join(G, "mutants/M1/SimplexEngine+Crossover.swift"), "w").write(s)

# --- Dual
s = rd("SimplexEngine+Dual.swift")
s = once(s, "            } else if residualCheckDue {\n                // A check a small pivot made due (§6.3). Until SPX-01.6",
 "            } else if ReviewSwitch.oldDualCheck == 2 && !residualCheckDue && iterationsSinceResidualCheck >= 50 {\n                reviewLook()\n            } else if residualCheckDue || (ReviewSwitch.oldDualCheck == 1 && iterationsSinceResidualCheck >= 50) {\n                // A check a small pivot made due (§6.3). Until SPX-01.6", "dual branch")
s = once(s, "            if !exchange(q: q, r: r, leavingStatus: below ? .atLower : .atUpper) { forceRefactor = true }\n            iterations += 1\n",
 "            if !exchange(q: q, r: r, leavingStatus: below ? .atLower : .atUpper) { forceRefactor = true }\n            iterations += 1\n            iterationsSinceResidualCheck += 1\n", "dual pivot")
s = once(s, "objectiveValue() >= cutoff {\n                return .cutoff\n", "objectiveValue() >= cutoff {\n                ReviewSwitch.cutoffs += 1\n                ReviewSwitch.cutoffUpdates += factor.updatesSinceRefactor\n                ReviewSwitch.cutoffMostUpdates = Swift.max(ReviewSwitch.cutoffMostUpdates, factor.updatesSinceRefactor)\n                return .cutoff\n", "dual cutoff")
old_order = '''        if ReviewSwitch.oldTieOrder {
            // The routine before SPX-01.1: a stable sort by the ratio alone, a strictly larger
            // magnitude in the Harris pass, walking in sorted order.
            let feasibility = tol.primalFeasibility
            candidateBuffer.sort { $0.ratio < $1.ratio }
            flipBuffer.removeAll(keepingCapacity: true)
            var firstRemaining = 0
            while firstRemaining < candidateBuffer.count - 1 {
                let candidate = candidateBuffer[firstRemaining]
                let j = Int(candidate.column)
                let range = upper[j] - lower[j]
                guard status[j] != .free, range < .infinity else { break }
                let reduction = Swift.abs(candidate.entry) * range
                if gap - reduction <= feasibility { break }
                gap -= reduction
                flipBuffer.append(candidate.column)
                firstRemaining += 1
            }
            let dualTolerance = tol.dualFeasibility
            var ratioMax = Double.infinity
            for k in firstRemaining..<candidateBuffer.count {
                let limit = candidateBuffer[k].ratio + dualTolerance / Swift.abs(candidateBuffer[k].entry)
                if limit < ratioMax { ratioMax = limit }
            }
            var chosen = -1
            var bestMagnitude = 0.0
            for k in firstRemaining..<candidateBuffer.count where candidateBuffer[k].ratio <= ratioMax {
                let magnitude = Swift.abs(candidateBuffer[k].entry)
                if blandRemaining > 0 {
                    if chosen < 0 || candidateBuffer[k].column < candidateBuffer[chosen].column { chosen = k }
                } else if magnitude > bestMagnitude {
                    bestMagnitude = magnitude
                    chosen = k
                }
            }
            if chosen < 0 { chosen = firstRemaining }
            return Int(candidateBuffer[chosen].column)
        }
'''
s = once(s, "    mutating func chooseDualEntering(gap: inout Double) -> Int {\n", "    mutating func chooseDualEntering(gap: inout Double) -> Int {\n" + old_order, "dual order")
open(os.path.join(G, "mutants/M1/SimplexEngine+Dual.swift"), "w").write(s)

# --- Primal
s = rd("SimplexEngine+Primal.swift")
s = once(s, "            } else if residualCheckDue {\n                // A check a small pivot made due (§6.3). Until SPX-01.7",
 "            } else if ReviewSwitch.oldPrimalCheck == 2 && !residualCheckDue && iterationsSinceResidualCheck >= 50 {\n                reviewLook()\n            } else if residualCheckDue || (ReviewSwitch.oldPrimalCheck == 1 && iterationsSinceResidualCheck >= 50) {\n                // A check a small pivot made due (§6.3). Until SPX-01.7", "primal branch")
s = once(s, "                applyFlip(q: q, sigma: sigma, theta: theta)\n                iterations += 1\n", "                applyFlip(q: q, sigma: sigma, theta: theta)\n                iterations += 1\n                iterationsSinceResidualCheck += 1\n", "primal flip")
s = once(s, "                dualWeightsStale = true\n                iterations += 1\n", "                dualWeightsStale = true\n                iterations += 1\n                iterationsSinceResidualCheck += 1\n", "primal pivot")
s = once(s, "            var step = phase == 1 ? phase1RatioTest(q: q, sigma: sigma) : phase2RatioTest(q: q, sigma: sigma)\n",
 "            var step = phase == 1 ? (ReviewSwitch.oldPrimalArrays ? phase1RatioTestOld(q: q, sigma: sigma) : phase1RatioTest(q: q, sigma: sigma)) : phase2RatioTest(q: q, sigma: sigma)\n", "primal step")
s = once(s, "                    ? phase1RatioTest(q: q, sigma: sigma, pivotFactor: Self.fragilePivotFactor)\n",
 "                    ? (ReviewSwitch.oldPrimalArrays ? phase1RatioTestOld(q: q, sigma: sigma, pivotFactor: Self.fragilePivotFactor) : phase1RatioTest(q: q, sigma: sigma, pivotFactor: Self.fragilePivotFactor))\n", "primal second")
# the old ratio test, from kit 6, under another name
k6 = open(K6).read()
a = k6.index("    /// Long-step ratio test for the composite phase 1")
b = k6.index("    // MARK: - Updates")
old_rt = k6[a:b].replace("func phase1RatioTest(", "func phase1RatioTestOld(")
assert old_rt.count("phase1RatioTestOld") == 1
s = once(s, "    // MARK: - Updates\n", old_rt + "    // MARK: - Updates\n", "primal old rt")
# the old scan arrays
new_scan_start = "        // What the kernel is handed is written into the engine's buffers, n entries each: the\n"
a = s.index(new_scan_start)
b = s.index("        else { return nil }\n", a) + len("        else { return nil }\n")
new_block = s[a:b]
a6 = k6.index("        var eligibility = [UInt8](repeating: PricingEligibility.none, count: n)\n")
b6 = k6.index("        else { return nil }\n", a6) + len("        else { return nil }\n")
old_block = k6[a6:b6]
def indent(t): return "".join(("    " + l if l.strip() else l) for l in t.splitlines(True))
old_i = indent(old_block).replace("guard let candidates = await scanner.scan(", "guard let found = await scanner.scan(") + "            candidates = found\n"
new_i = indent(new_block).replace("guard let candidates = await scanner.scan(", "guard let found = await scanner.scan(") + "            candidates = found\n"
s = s[:a] + "        let candidates: [Int32]\n        if ReviewSwitch.oldPrimalArrays {\n" + old_i + "        } else {\n" + new_i + "        }\n" + s[b:]

# plants (REVIEW_PLANT): 1 breakpoints not emptied; 2 eligibility written for nonbasic columns only;
# 3 the scan's costs are the phase-2 costs in phase 1 too; 4 a due check is not served by the primal loop;
# 5 the breakpoint buffer is freed and reserved again at every test; 6 the scan's arrays are made anew.
s = once(s, "        primalBreakpoints.removeAll(keepingCapacity: true)\n",
 "        if ReviewSwitch.plant == 5 { primalBreakpoints = []; primalBreakpoints.reserveCapacity(2 * m) }\n        if ReviewSwitch.plant != 1 { primalBreakpoints.removeAll(keepingCapacity: true) }\n", "plant 1/5")
s = once(s, "                scanEligibility[j] = code\n", "                if ReviewSwitch.plant != 2 || pos[j] < 0 { scanEligibility[j] = code }\n", "plant 2")
s = once(s, "                scanCosts[j] = phase1Pricing ? 0 : cost[j]\n", "                scanCosts[j] = (phase1Pricing && ReviewSwitch.plant != 3) ? 0 : cost[j]\n", "plant 3")
s = once(s, "            if scanEligibility.count != n {\n", "            if scanEligibility.count != n || ReviewSwitch.plant == 6 {\n", "plant 6")
s = once(s, "            } else if residualCheckDue || (ReviewSwitch.oldPrimalCheck == 1 && iterationsSinceResidualCheck >= 50) {\n",
 "            } else if (residualCheckDue && ReviewSwitch.plant != 4) || (ReviewSwitch.oldPrimalCheck == 1 && iterationsSinceResidualCheck >= 50) {\n", "plant 4")
open(os.path.join(G, "mutants/M1/SimplexEngine+Primal.swift"), "w").write(s)
open(os.path.join(G, "mutants/M1/Constants.swift"), "w").write(rd("Constants.swift"))
print("M1 written")
