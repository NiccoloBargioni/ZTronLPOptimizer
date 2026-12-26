import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPInteriorPoint
@testable import ZTronLPSimplex

// The closing review of group STB-08 (`verification/implementation/handoff/review-stb08-group/report.md`),
// findings 2 and 3, without the corpus.
//
// Finding 2 (`shiftreg5-1`): the interior point's iterations converged, the crossover was stopped,
// and the interior solution came back `.optimal` with its objective as its bound, unchecked.
// "Converged" is the worker's relative test on the shifted, scaled standard form; the check that
// measures the point and its duals on the problem as given (`InteriorPoint.answerRejection`,
// `InteriorPointCheck`) ran only without crossover. (Measured in the fix cycle: `shiftreg5-1`'s
// interior solution passes that check, and the relaxation of that file has its optimum at
// 520.839888 by GLPK 5.0, above the 520.2562 the review compared with, which is MIPLIB's integer
// optimum; see `MIPLIB2017StabilityTests`. The models below are cases where the check fails.) What
// should hold (specification v0.2 §4.1: no claim leaves the solver unchecked on the problem as given;
// §4.4: a bound is computed from the duals, never read off an objective): beside a crossover that
// did not end optimal, the interior solution is `.optimal` only if it passes that check, and is
// then within the check's gap of the optimum; otherwise the answer is what the crossover ended
// as, with the checked bound of the iterate's duals (row STB-03.4), which no optimum is below
// (`verification/lean/DualBound.lean`, `weak_duality`).
//
// Finding 3 (`neos-3135526-osun`): the crossover's vertex, accepted by the engine on the interior
// point's scaled copy, came back `.optimal` without the measure on the problem before scaling that
// `Simplex.solve` makes (§4.1, §4.2), 537 times the relative rule off one row.

/// The assignment block of `stallPlusAssignment` (no Hilbert block) with its cost carried by a
/// column z in [`zLower`, `zUpper`]: min z subject to z − Σ c_ij·x_ij = 0 and the assignment rows.
/// The worker shifts z to z − zLower in its standard form, so with zLower = −1e9 its relative test
/// is measured against magnitudes near 1e9, and an iterate it calls converged can be far from the
/// optimum on the problem as given while it violates no row there.
func costColumnAssignment(size: Int, zLower: Double, zUpper: Double) -> CompiledLP {
    let base = stallPlusAssignment(hilbert: 0, assignment: size)
    var entries: [(row: Int, col: Int, value: Double)] = []
    for j in 0..<base.n {
        for p in base.a.range(ofColumn: j) { entries.append((Int(base.a.rowIndex[p]), j, base.a.values[p])) }
        if base.c[j] != 0 { entries.append((base.m, j, -base.c[j])) }
    }
    entries.append((base.m, base.n, 1))
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: base.m + 1, cols: base.n + 1, entries),
        c: [Double](repeating: 0, count: base.n) + [1],
        xl: [Double](repeating: 0, count: base.n) + [zLower], xu: [Double](repeating: .infinity, count: base.n) + [zUpper],
        rl: base.rl + [0], ru: base.ru + [0])
}

/// A solve of `lp` cancelled at the event of interior-point iteration `converged`, the iteration
/// at which a free run converges: the crossover that follows is stopped at its first check of the
/// gate, within 64 of its iterations (as in `aConvergedRunWhoseCrossoverIsStoppedGivesAValidBound`).
private func cancelledAtConvergence(_ lp: CompiledLP, converged: Int) async throws -> InteriorPointAnalysis {
    var context = SolveContext()
    context.progress = { event in
        if case .ipmIteration(let index, _, _, _) = event, index == converged { withUnsafeCurrentTask { $0?.cancel() } }
    }
    let prepared = context
    return try await Task { try await InteriorPoint().solve(lp, context: prepared) }.value
}

@Suite struct StoppedCrossoverAnswerTests {
    /// Finding 2, red before the repair. Three models whose iterations converge, whose crossover is
    /// stopped, and whose interior point violates no row of the problem as given; on the first the
    /// interior solution came back `.optimal` at 5.58 where the optimum is 2. Each answer of
    /// `.optimal` is within 1e-6·(1 + |optimum|) of the optimum, with its objective as its bound;
    /// each other answer is the stopped crossover's `.noSolution(stoppedBy: .cancelled)`, with no
    /// objective and a bound at most the optimum (+ 1e-7·(1 + |optimum|), the slack of row
    /// STB-03.4's tests).
    @Test func anInteriorSolutionBesideAStoppedCrossoverIsOptimalOnlyWithinItsGap() async throws {
        let models: [(name: String, lp: CompiledLP)] = [
            ("30, z ≥ −1e9", costColumnAssignment(size: 30, zLower: -1e9, zUpper: .infinity)),
            ("60, |z| ≤ 1e9", costColumnAssignment(size: 60, zLower: -1e9, zUpper: 1e9)),
            ("60, |z| ≤ 1e6", costColumnAssignment(size: 60, zLower: -1e6, zUpper: 1e6)),
        ]
        var stopped = 0
        var refused = 0
        for (name, lp) in models {
            let optimum = try #require(try await Simplex(.dual).solve(lp).objectiveValue, "\(name)")
            let free = try await InteriorPoint().solve(lp)
            try #require(free.status == .optimal && free.crossover != nil, "\(name): free run \(free.status)")
            try #require(!free.warnings.contains { $0.contains("stalled") || $0.contains("did not converge") }, "\(name)")
            let run = try await cancelledAtConvergence(lp, converged: free.iterations)
            let crossover = try #require(run.crossover, "\(name): \(run.status)")
            // The branch of the finding: the crossover did not end optimal.
            guard crossover.status.stopReason == .cancelled, !crossover.status.isOptimal else { continue }
            stopped += 1
            switch run.status {
            case .optimal:
                let objective = try #require(run.objectiveValue, "\(name)")
                #expect(objective <= optimum + 1e-6 * (1 + abs(optimum)), "\(name): objective \(objective), optimum \(optimum)")
                #expect(run.bound == run.objectiveValue, "\(name)")
            case .noSolution(stoppedBy: .cancelled):
                refused += 1
                // No objective is claimed. The point, where there is one, is the stopped
                // simplex's iterate, as in any answer the crossover's record gives.
                #expect(run.objectiveValue == nil && !run.status.hasSolution, "\(name)")
                if let bound = run.bound {
                    #expect(bound <= optimum + 1e-7 * (1 + abs(optimum)), "\(name): bound \(bound), optimum \(optimum)")
                }
                #expect(run.warnings.contains { $0.hasPrefix("crossover-lite ended with") && $0.hasSuffix("it is not returned") }, "\(name): \(run.warnings)")
            default:
                Issue.record("\(name): \(run.status)")
            }
        }
        print("anInteriorSolutionBesideAStoppedCrossoverIsOptimalOnlyWithinItsGap: \(stopped) of \(models.count) runs stopped the crossover, \(refused) answered .noSolution")
        #expect(stopped > 0)
    }

    /// Finding 2, the other way (a repair must not refuse a healthy case): the assignment block
    /// alone, whose interior point passes the check on the problem as given. Beside a stopped
    /// crossover the interior solution is `.optimal`, its objective is its bound (row STB-03.4),
    /// and it is within 1e-6·(1 + |optimum|) of the optimum. Green before the repair and after.
    @Test func anInteriorSolutionThatPassesTheCheckStaysOptimalBesideAStoppedCrossover() async throws {
        var stopped = 0
        for size in [30, 45, 60] {
            let lp = stallPlusAssignment(hilbert: 0, assignment: size)
            let optimum = try #require(try await Simplex(.dual).solve(lp).objectiveValue, "\(size)")
            let free = try await InteriorPoint().solve(lp)
            try #require(free.status == .optimal && free.crossover != nil, "\(size): free run \(free.status)")
            let run = try await cancelledAtConvergence(lp, converged: free.iterations)
            guard let crossover = run.crossover, crossover.status.stopReason == .cancelled, !crossover.status.isOptimal
            else { continue }
            stopped += 1
            #expect(run.status == .optimal, "\(size): \(run.status), \(run.warnings)")
            #expect(run.bound != nil && run.bound == run.objectiveValue, "\(size)")
            let objective = try #require(run.objectiveValue, "\(size)")
            #expect(abs(objective - optimum) <= 1e-6 * (1 + abs(optimum)), "\(size): objective \(objective), optimum \(optimum)")
            #expect(run.warnings.contains { $0.hasSuffix("returning the interior solution") }, "\(size): \(run.warnings)")
        }
        print("anInteriorSolutionThatPassesTheCheckStaysOptimalBesideAStoppedCrossover: \(stopped) of 3 runs stopped the crossover")
        #expect(stopped > 0)
    }

    /// The planted row of finding 3: min x1 subject to R: x0 + 1e5·x1 ≥ 0 and S: x0 = −5e-5, with
    /// x0 in (−∞, 0] and x1 in [0, 1]; the optimum is x1 = 5e-10, objective 5e-10. The crossover is
    /// handed a scaled copy whose factor of row R is 2^`rowExponent` and an interior point at the
    /// optimum. Its crash makes x0 basic in S and leaves x1 at its bound 0, so R is missed by 5e-5:
    /// in the copy that is 5e-5·2^-20 ≈ 4.8e-11, below what the engine repairs, as at
    /// `neos-3135526-osun`'s row R1288 (one nonzero term at the vertex, missed by 5.4e-5).
    static func plantedRowCrossover(rowExponent: Int) async throws -> (lp: CompiledLP, analysis: SimplexAnalysis) {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(
                rows: 2, cols: 2, [(row: 0, col: 0, value: 1), (row: 0, col: 1, value: 1e5), (row: 1, col: 0, value: 1)]),
            c: [0, 1], xl: [-.infinity, 0], xu: [0, 1], rl: [0, -5e-5], ru: [.infinity, -5e-5],
            names: LPNames(columns: ["x0", "x1"], rows: ["R", "S"]))
        let strategy = InteriorPoint()
        let pre = Presolve.run(lp, tolerances: strategy.tolerances, mode: .off)
        let factor = Double(sign: .plus, exponent: rowExponent, significand: 1)
        let scaled = Scaler.apply(Scaling(rows: [factor, 1], columns: [1, 1]), to: pre.reduced)
        let ipm = IPMOutcome(
            status: .converged, x: [-5e-5, 5e-10], y: [0, 0], objective: 5e-10, iterations: 10, mu: 0,
            primalResidual: 0, dualResidual: 0, gap: 0, warnings: [])
        var gate = WorkGate(deadline: Deadline.after(seconds: nil))
        let analysis = try await strategy.runCrossover(
            on: scaled, outcome: ipm, presolve: pre, original: lp, context: SolveContext(), sink: nil, gate: &gate)
        return (lp, analysis)
    }

    /// Finding 3, red before the repair: a vertex the crossover returns as `.optimal` holds every row
    /// and bound of the problem before scaling within the relative rule, tolerance × max(1, t)
    /// (`Simplex.unscaledViolation`'s), or the status is not `.optimal`.
    @Test func aCrossoverVertexHoldsOnTheProblemBeforeScaling() async throws {
        let (lp, analysis) = try await Self.plantedRowCrossover(rowExponent: -20)
        guard analysis.status == .optimal else { return }
        let x = try #require(analysis.primal)
        let tolerance = Tolerances.default.primalFeasibility
        let activity = lp.compensatedRowActivity(at: x)
        let terms = lp.rowTermMagnitudes(at: x)
        for i in 0..<lp.m {
            let excess = max(0, lp.rl[i] - activity[i], activity[i] - lp.ru[i])
            #expect(excess <= tolerance * max(1, terms[i]), "row \(lp.names.row(i)): excess \(excess), terms \(terms[i]), x \(x)")
        }
        for j in 0..<lp.n {
            let excess = max(0, lp.xl[j] - x[j], x[j] - lp.xu[j])
            #expect(excess <= tolerance * max(1, abs(x[j])), "column \(lp.names.column(j)): excess \(excess)")
        }
        print("aCrossoverVertexHoldsOnTheProblemBeforeScaling: \(analysis.status) at \(x), \(analysis.iterations) iterations, warnings \(analysis.warnings)")
    }

    /// Finding 3, what a healthy vertex pays: with the factor of row R at 1 the engine repairs the
    /// miss in its own run, the vertex holds, and no second run is made (no warning of §4.2).
    @Test func aCrossoverVertexThatHoldsIsReturnedWithoutASecondRun() async throws {
        let (lp, analysis) = try await Self.plantedRowCrossover(rowExponent: 0)
        #expect(analysis.status == .optimal, "\(analysis.status)")
        let x = try #require(analysis.primal)
        #expect(lp.maxViolation(at: x).rows == 0, "\(x)")
        #expect(!analysis.warnings.contains { $0.contains("solved again without scaling") }, "\(analysis.warnings)")
    }
}
