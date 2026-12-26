"""Step SPX-01.7, the code: run from the package root. Every replacement must match once."""
import re


def edit(path, pairs):
    s = open(path).read()
    for old, new in pairs:
        assert s.count(old) == 1, (path, old[:70], s.count(old))
        s = s.replace(old, new)
    open(path, 'w').write(s)


# --- the engine: the counter goes, the buffers' comment says what they are -----------------
edit('Sources/ZTronLPSimplex/SimplexEngine.swift', [
    ('''    /// The working storage of the primal loop (SPX-01.7): the breakpoints of the long-step
    /// ratio test of phase 1, and what a scan by a candidate kernel is handed.
    var primalBreakpoints: [PrimalBreakpoint] = []
''', '''    /// The working storage of the primal loop (SPX-01.7), which made these arrays anew in an
    /// iteration. `primalBreakpoints`: the breakpoints of the long-step ratio test of phase 1,
    /// given room for two a row at the first test, emptied at each with the capacity kept.
    /// `scanEligibility`, `scanCosts`, `scanWeights`: what a scan by a candidate kernel is
    /// handed, n entries each from the first scan on, written in place at each scan. Nothing
    /// resets them: they keep their storage across runs and hot starts.
    var primalBreakpoints: [PrimalBreakpoint] = []
'''),
    ('''    var iterationsSinceResidualCheck = 0
    /// Whether a residual check is due at the top of a loop's next iteration (SPX-01.6): a
    /// pivot smaller than `smallPivot` raises it, in either loop; a check lowers it, and so
    /// does a factorization built afresh. No run resets it: a check left due when a run ends
    /// at its iteration limit is served by the next loop that runs, as the count of iterations
    /// since the last check carried it before.
''', '''    /// Whether a residual check is due at the top of a loop's next iteration (SPX-01.6): a
    /// pivot smaller than `smallPivot` raises it, in either loop; a check lowers it, and so
    /// does a factorization built afresh. No run resets it: a check left due when a run ends
    /// at its iteration limit is served by the next loop that runs. It is all that is left of
    /// the count of iterations since the last check, which both loops read until SPX-01.6 and
    /// SPX-01.7 to check every 50 iterations.
'''),
    ('''        refactorizations += 1
        iterationsSinceResidualCheck = 0
        residualCheckDue = false
    }
''', '''        refactorizations += 1
        residualCheckDue = false
    }
'''),
    ('''        iterationsSinceResidualCheck = 0
        residualCheckDue = false
        residualChecks += 1
''', '''        residualCheckDue = false
        residualChecks += 1
'''),
])

edit('Sources/ZTronLPSimplex/SimplexEngine+Driver.swift', [
    ('''            refactorizations += 1
            iterationsSinceResidualCheck = 0
            residualCheckDue = false
''', '''            refactorizations += 1
            residualCheckDue = false
'''),
    ('''    /// the factorization with its updates and the count of iterations since its last residual
    /// check stay as they are: the basis matrix of the parent is the one that is factored, in
''', '''    /// the factorization with its updates and a residual check that is due stay as they are
    /// (`residualCheckDue`): the basis matrix of the parent is the one that is factored, in
'''),
])

edit('Sources/ZTronLPSimplex/SimplexEngine+Crossover.swift', [
    ('''            iterations += 1
            iterationsSinceResidualCheck += 1
        }
''', '''            iterations += 1
        }
'''),
])

edit('Sources/ZTronLPSimplex/SimplexEngine+Dual.swift', [
    ('''            // Read by the primal loop only, which still checks every 50 iterations.
            iterationsSinceResidualCheck += 1
''', ''),
])

# --- the primal loop ------------------------------------------------------------------------
path = 'Sources/ZTronLPSimplex/SimplexEngine+Primal.swift'
edit(path, [
    # the kernel scan: three arrays an iteration become three buffers of the engine
    ('''        var eligibility = [UInt8](repeating: PricingEligibility.none, count: n)
        for j in 0..<n where pos[j] < 0 && !taboo[j] {
            switch status[j] {
            case .atLower: eligibility[j] = PricingEligibility.increase
            case .atUpper: eligibility[j] = PricingEligibility.decrease
            case .free: eligibility[j] = PricingEligibility.either
            default: break
            }
        }
        // d_j = c_j − a_jᵀy holds in both phases as long as the phase's costs are passed.
        let costs = phase1Pricing ? [Double](repeating: 0, count: n) : Array(cost[0..<n])
        guard let candidates = await scanner.scan(
            costs: costs, duals: y, weights: Array(devex[0..<n]), eligibility: eligibility,
            limit: KernelThresholds.reducedCostCandidates)
        else { return nil }
''', '''        // What the kernel is handed is written into the engine's buffers, n entries each: the
        // values are those of the arrays that were made here at every scan until SPX-01.7.
        if scanEligibility.count != n {
            scanEligibility = [UInt8](repeating: PricingEligibility.none, count: n)
            scanCosts = [Double](repeating: 0, count: n)
            scanWeights = [Double](repeating: 1, count: n)
        }
        for j in 0..<n {
            var code = PricingEligibility.none
            if pos[j] < 0 && !taboo[j] {
                switch status[j] {
                case .atLower: code = PricingEligibility.increase
                case .atUpper: code = PricingEligibility.decrease
                case .free: code = PricingEligibility.either
                default: break
                }
            }
            scanEligibility[j] = code
            // d_j = c_j − a_jᵀy holds in both phases as long as the phase's costs are passed.
            scanCosts[j] = phase1Pricing ? 0 : cost[j]
            scanWeights[j] = devex[j]
        }
        guard let candidates = await scanner.scan(
            costs: scanCosts, duals: y, weights: scanWeights, eligibility: scanEligibility,
            limit: KernelThresholds.reducedCostCandidates)
        else { return nil }
'''),
    # the long-step ratio test of phase 1: the breakpoints are the engine's
    ('''    /// Long-step ratio test for the composite phase 1: the step passes through breakpoints
    /// while the slope of the infeasibility sum stays negative.
    func phase1RatioTest(q: Int, sigma: Double, pivotFactor: Double = 1) -> RatioStep {
        struct Breakpoint {
            var t: Double
            var row: Int32
            var magnitude: Double
            var atUpper: Bool
        }
        let alphaMax = Vec.maxAbs(alpha)
''', '''    /// Long-step ratio test for the composite phase 1: the step passes through breakpoints
    /// while the slope of the infeasibility sum stays negative. The breakpoints are written
    /// into the engine's `primalBreakpoints` (SPX-01.7), which is why the test mutates; what
    /// it computes and how it orders them is as before: sorted by the step alone.
    mutating func phase1RatioTest(q: Int, sigma: Double, pivotFactor: Double = 1) -> RatioStep {
        let alphaMax = Vec.maxAbs(alpha)
'''),
    ('''        var breakpoints: [Breakpoint] = []
        for i in 0..<m {
''', '''        // A row has at most two breakpoints. Room for that many from the first test on, so
        // that no later test allocates for them.
        if primalBreakpoints.capacity < 2 * m { primalBreakpoints.reserveCapacity(2 * m) }
        primalBreakpoints.removeAll(keepingCapacity: true)
        for i in 0..<m {
'''),
    # the residual rule of SPX-01.6, for the primal loop too
    ('''            } else if residualCheckDue || iterationsSinceResidualCheck >= 50 {
                if try checkResidual(), phase == 2 { await computeDualsAsync() }
''', '''            } else if residualCheckDue {
                // A check a small pivot made due (§6.3). Until SPX-01.7 this loop also checked
                // every 50 iterations, as the dual loop did until SPX-01.6.
                if try checkResidual(), phase == 2 { await computeDualsAsync() }
'''),
    ('''                if phase == 1 { phase1Iterations += 1 }
                iterationsSinceResidualCheck += 1
                if fragile { fragilePivots += 1 }
''', '''                if phase == 1 { phase1Iterations += 1 }
                if fragile { fragilePivots += 1 }
'''),
    ('''                if phase == 1 { phase1Iterations += 1 }
                iterationsSinceResidualCheck += 1
                if tabooCount > 0 { clearTaboo() }
''', '''                if phase == 1 { phase1Iterations += 1 }
                if tabooCount > 0 { clearTaboo() }
'''),
])
s = open(path).read()
start = s.index('    mutating func phase1RatioTest(')
end = s.index('    // MARK: - Updates', start)
body = s[start:end]
body, renamed = re.subn(r'\bbreakpoints(?=\.[a-zA-Z]|\[)', 'primalBreakpoints', body)
body, made = re.subn(r'(?<![A-Za-z])Breakpoint\(t:', 'PrimalBreakpoint(t:', body)
print('primal: renamed', renamed, 'constructed', made)
open(path, 'w').write(s[:start] + body + s[end:])

# --- the tests that wrote or read the counter ------------------------------------------------
edit('Tests/ZTronLPSimplexTests/DualPhaseOneTests.swift', [
    ('''                engine.iterationsSinceResidualCheck = 49
                engine.faults.failingResidualChecks = 3
''', '''                // Until step SPX-01.7 (2026-12-22) the line here was
                // `engine.iterationsSinceResidualCheck = 49`: it made the check that came every
                // 50 iterations come after the first pivot. The dual loop has not read that
                // count since SPX-01.6 and the count is gone with SPX-01.7. The three failures
                // are taken by the first check the run makes, which on this model comes after
                // its first pivot too: the expectation below is as it was.
                engine.faults.failingResidualChecks = 3
'''),
])
edit('Tests/ZTronLPSimplexTests/HotStartTests+KeptFactors.swift', [
    ('''            let waited = engine.iterationsSinceResidualCheck
            engine.faults.failingResidualChecks = planted
''', '''            // Until step SPX-01.7 (2026-12-22): `let waited = engine.iterationsSinceResidualCheck`,
            // read here to show below that the check that came every 50 iterations was not the
            // one that took the planted failure. That check and its count are gone.
            engine.faults.failingResidualChecks = planted
'''),
    ('''            #expect(child.iterations > 0 && waited + child.iterations < 50)
''', '''            // It was `child.iterations > 0 && waited + child.iterations < 50`.
            #expect(child.iterations > 0)
'''),
])
