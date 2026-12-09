import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex

// The first stall rule of each simplex loop (`runDual`, `runPrimal`): "after 1,000 iterations
// without progress with more than 30% of basics at a bound" (`Simplex.Perturbation.onStall`).
// Found in the fix cycle of the group STB-05's closing review (2026-12-09): the rule's
// reference of progress starts at ∓∞, and its test of progress, a comparison with
// ∓∞ ± 1e-9·(1 + ∞), compared with a NaN and was false, so the reference never moved and the
// rule counted every iteration from the call, progress or not. Repaired in that finding's fix
// cycle: the first check counts as progress, as in the dual loop's second rule. The two tests
// of the finding were red in a suite of their own (`StallRuleFindingTests`) until then; they
// are here unchanged.

/// Two LPs whose simplex run is long, degenerate in the rule's sense and makes progress at
/// every check of the rule (every 100 iterations).
enum StallWitness {
    /// The rows that each take one pivot, and the rows whose logical stays basic on a bound.
    static let (pivotRows, boundRows) = (1_200, 800)

    /// Cost of the column of pivot row i: between 1 and 1.75, exact in binary.
    static func cost(_ i: Int) -> Double { 1 + Double(i % 7) / 8 }

    /// Columns x_i (i < 1,200) and z_k (k < 800), all ≥ 0; row i holds x_i alone, row
    /// 1,200 + k holds z_k alone with the bounds [0, ∞), so its logical, basic at the start,
    /// stays at 0, on its bound: 800 of the 2,000 basic variables, 0.4, sit on a bound at every
    /// vertex the run passes. `covering`: minimize Σ c_i x_i + Σ z_k with x_i ≥ 1. From the
    /// all-logical basis, dual feasible (every cost positive), the dual method makes one pivot
    /// a row, x_i in and the logical of row i out, and its objective grows by c_i ≥ 1 at
    /// every pivot. Otherwise (`packing`): minimize −Σ c_i x_i + Σ z_k with x_i ≤ 1. The
    /// all-logical basis is primal feasible, and the primal method makes one pivot a row, its
    /// objective falling by c_i at every pivot.
    static func lp(covering: Bool) -> CompiledLP {
        let n = pivotRows + boundRows
        let entries = (0..<n).map { (row: $0, col: $0, value: 1.0) }
        let c = (0..<n).map { $0 < pivotRows ? (covering ? 1 : -1) * cost($0) : 1 }
        let rl = (0..<n).map { $0 < pivotRows ? (covering ? 1 : -Double.infinity) : 0 }
        let ru = (0..<n).map { $0 < pivotRows ? (covering ? Double.infinity : 1) : Double.infinity }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: n, cols: n, entries), c: c, sense: .minimize,
            xl: [Double](repeating: 0, count: n), xu: [Double](repeating: .infinity, count: n), rl: rl, ru: ru)
    }

    /// The optimum of either LP: ±Σ c_i.
    static func optimum(covering: Bool) -> Double {
        (covering ? 1 : -1) * (0..<pivotRows).map(cost).reduce(0, +)
    }

    /// An engine on the LP without presolve or scaling, on the all-logical basis, factored,
    /// with its values and reduced costs.
    static func engine(covering: Bool, _ perturbation: Simplex.Perturbation) throws -> SimplexEngine {
        let method: Simplex.Method = covering ? .dual : .primal
        return try DualPhaseOneTests.engine(
            on: lp(covering: covering), Simplex(method, perturbation: perturbation, presolve: false, scaling: .none))
    }
}

@Suite struct StallRuleTests {
    /// The dual loop does not perturb a run that grows at every check. On the covering
    /// witness the dual method runs 1,100 pivots, through the checks at 1,000 and 1,100, with
    /// its objective growing by at least 100 at every check and 0.4 of the basic variables on a
    /// bound (`StallRuleTests.theDualWitnessGrowsAtEveryCheck`): no check is 1,000 pivots
    /// without progress, and the costs must still be the problem's.
    @Test(arguments: [Simplex.Perturbation.onStall, .automatic])
    func theDualLoopDoesNotPerturbARunThatKeepsGrowing(_ perturbation: Simplex.Perturbation) async throws {
        var engine = try StallWitness.engine(covering: true, perturbation)
        var gate = WorkGate(deadline: .none)
        let status = try await engine.runDual(iterationLimit: 1_100, cutoff: nil, gate: &gate)
        #expect(status == .iterationLimit && engine.iterations == 1_100, "\(status) after \(engine.iterations)")
        #expect(!engine.costsPerturbed && engine.cost == engine.trueCost, "the costs were perturbed by pivot \(engine.iterations)")
    }

    /// Its mirror in the primal loop: on the packing witness the primal method runs 1,100
    /// pivots with its objective falling by at least 100 at every check and 0.4 of the basic
    /// variables on a bound (`StallRuleTests.thePrimalWitnessFallsAtEveryCheck`), and the
    /// bounds must still be the problem's.
    @Test(arguments: [Simplex.Perturbation.onStall, .automatic])
    func thePrimalLoopDoesNotPerturbARunThatKeepsFalling(_ perturbation: Simplex.Perturbation) async throws {
        var engine = try StallWitness.engine(covering: false, perturbation)
        var gate = WorkGate(deadline: .none)
        let status = try await engine.runPrimal(iterationLimit: 1_100, gate: &gate)
        #expect(status == .iterationLimit && engine.iterations == 1_100, "\(status) after \(engine.iterations)")
        #expect(
            !engine.boundsPerturbed && engine.lower == engine.trueLower && engine.upper == engine.trueUpper,
            "the bounds were perturbed by pivot \(engine.iterations)")
    }

    /// The covering witness, under `.off`: the dual method's objective grows at every check
    /// of the stall rule, by at least 100 (one pivot is worth at least 1), and at every check
    /// more than 0.3 of the basic variables sit on a bound; the run ends optimal after 1,200
    /// pivots at Σ c_i. Stepped by calls of `runDual` 100 pivots at a time on one engine:
    /// with one row to each column, every pivot adds the cost of its row whatever the order.
    @Test func theDualWitnessGrowsAtEveryCheck() async throws {
        var engine = try StallWitness.engine(covering: true, .off)
        var gate = WorkGate(deadline: .none)
        var last = engine.objectiveValue()
        for check in stride(from: 100, through: 1_100, by: 100) {
            let status = try await engine.runDual(iterationLimit: check, cutoff: nil, gate: &gate)
            let (objective, share) = (engine.objectiveValue(), engine.degeneracyFraction())
            #expect(status == .iterationLimit && engine.iterations == check, "\(check): \(status)")
            #expect(objective - last >= 100 && share > 0.3, "\(check): \(objective) after \(last), share \(share)")
            last = objective
        }
        let status = try await engine.runDual(iterationLimit: 10_000, cutoff: nil, gate: &gate)
        let optimum = StallWitness.optimum(covering: true)
        #expect(status == .optimal && engine.iterations == 1_200, "\(status) after \(engine.iterations)")
        #expect(abs(engine.objectiveValue() - optimum) <= 1e-9 * abs(optimum), "\(engine.objectiveValue()), \(optimum)")
    }

    /// The packing witness, under `.off`: the primal method's objective falls at every check
    /// by at least 100, more than 0.3 of the basic variables sit on a bound at every check, and
    /// the run ends optimal after 1,200 pivots at −Σ c_i.
    @Test func thePrimalWitnessFallsAtEveryCheck() async throws {
        var engine = try StallWitness.engine(covering: false, .off)
        var gate = WorkGate(deadline: .none)
        var last = engine.objectiveValue()
        for check in stride(from: 100, through: 1_100, by: 100) {
            let status = try await engine.runPrimal(iterationLimit: check, gate: &gate)
            let (objective, share) = (engine.objectiveValue(), engine.degeneracyFraction())
            #expect(status == .iterationLimit && engine.iterations == check, "\(check): \(status)")
            #expect(last - objective >= 100 && share > 0.3, "\(check): \(objective) after \(last), share \(share)")
            last = objective
        }
        let status = try await engine.runPrimal(iterationLimit: 10_000, gate: &gate)
        let optimum = StallWitness.optimum(covering: false)
        #expect(status == .optimal && engine.iterations == 1_200, "\(status) after \(engine.iterations)")
        #expect(abs(engine.objectiveValue() - optimum) <= 1e-9 * abs(optimum), "\(engine.objectiveValue()), \(optimum)")
    }

    /// The arithmetic of the finding, a fact of IEEE doubles: from a reference of ∓∞ the
    /// threshold ∓∞ ± 1e-9·(1 + |∓∞|) is ∓∞ ± ∞, NaN, and every comparison with a NaN is
    /// false. A test written `progress > threshold` (the dual loop's first rule) or
    /// `progress < threshold` (the primal loop's) is therefore never met from that reference;
    /// written `!(progress <= threshold)` or `!(progress >= threshold)` (the dual loop's
    /// second rule) it is always met, so the first check counts as progress.
    @Test func demonstration_aReferenceAtInfinityGivesANaNThreshold() {
        let dual = -Double.infinity + 1e-9 * (1 + Swift.abs(-Double.infinity))
        let primal = Double.infinity - 1e-9 * (1 + Swift.abs(Double.infinity))
        #expect(dual.isNaN && primal.isNaN)
        for progress in [-Double.greatestFiniteMagnitude, -1, 0, 1, Double.greatestFiniteMagnitude] {
            #expect(!(progress > dual) && !(progress < primal), "\(progress)")
            #expect(!(progress <= dual) && !(progress >= primal), "\(progress)")
        }
    }
}
