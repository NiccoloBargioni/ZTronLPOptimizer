import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// The switch `BranchAndBound.boundTighteningTolerance` (specification §13.17 item 42; the
// owner, 2026-12-20: "Build the switch") as answers of branch and bound. With `.row` the root
// presolve's rule M1 takes a bound only where no point the incumbent rule admits lies outside
// it, so the search answers as the search without M1 on the two models where the default,
// `.column`, does not (`BoundTighteningSmallCoefficientFindingTests`,
// `BoundTighteningLargeMagnitudeFindingTests`, both still red for the default: the switch
// decides nothing, it lets a measurement decide).

private let inf = Double.infinity
private let withoutM1 = Presolve.Options.Rules.all.subtracting(.boundTightening)

@Suite("Branch and bound: the switch of M1's tolerance")
struct BoundTighteningToleranceSwitchAnswerTests {
    /// The default is the column's reading, and the parameter reaches the root presolve.
    @Test func theDefaultIsTheColumnsReading() async throws {
        #expect(BranchAndBound().boundTighteningTolerance == .column)
        #expect(BranchAndBound(engine: Simplex(.dual)).boundTighteningTolerance == .column)
        #expect(BranchAndBound(boundTighteningTolerance: .row).boundTighteningTolerance == .row)
    }

    /// Behind a coefficient below 1: `0.05·x + y ≤ 0.05 − 2e-8`, maximize x. Without M1 the
    /// search answers −1 (x = 1 misses the row by 2e-8). With the row's reading it answers
    /// the same; with the column's, 0.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func behindASmallCoefficientTheRowsReadingAnswersAsWithoutM1(_ method: Simplex.Method) async throws {
        let lp = denseMIP(c: [-1, 0], rows: [[0.05, 1]], rl: [-inf], ru: [0.05 - 2e-8], xu: [1, 1], integer: [0])
        let row = try await BranchAndBound(
            engine: Simplex(method), heuristics: .none, deterministic: true, boundTighteningTolerance: .row
        ).solve(lp)
        let without = try await BranchAndBound(
            engine: Simplex(method), heuristics: .none, deterministic: true, presolveRules: withoutM1
        ).solve(lp)
        #expect(without.status == .optimal && without.objectiveValue == -1)
        #expect(row.status == without.status)
        #expect(row.objectiveValue == without.objectiveValue, "row \(String(describing: row.objectiveValue)), without M1 \(String(describing: without.objectiveValue))")
    }

    /// At a large magnitude (the review's finding 2): without M1 the search is optimal at the
    /// one integer point; with the row's reading it is too, at the same objective.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func atALargeMagnitudeTheRowsReadingAnswersAsWithoutM1(_ method: Simplex.Method) async throws {
        let lp = BoundTighteningLargeMagnitudeFindingTests.model
        let row = try await BranchAndBound(engine: Simplex(method), deterministic: true, boundTighteningTolerance: .row).solve(lp)
        let without = try await BranchAndBound(engine: Simplex(method), deterministic: true, presolveRules: withoutM1).solve(lp)
        #expect(without.status == .optimal, "without M1 \(without.status)")
        #expect(row.status == without.status, "row \(row.status); without M1 \(without.status)")
        #expect(row.objectiveValue == without.objectiveValue)
    }

    /// The rounding model of item 42 (`BoundTighteningAnswerTests`): the optimum is
    /// x = 60 242 702 in either reading.
    @Test(arguments: Presolve.Options.BoundTighteningTolerance.allCases)
    func theRoundingModelHasItsOptimum(_ reading: Presolve.Options.BoundTighteningTolerance) async throws {
        let (k, a, yl, ru) = (60_242_702.0, 10.170741928084277, 0.0006026648185619293, 612712975.0930892)
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(0, 0, a), (0, 1, 1.0)]), c: [-1, 0],
            sense: .maximize, xl: [0, yl], xu: [1e9, 10], rl: [-inf], ru: [ru], integerColumns: [0])
        for engine in [Simplex(.primal), Simplex(.dual)] {
            let analysis = try await BranchAndBound(engine: engine, boundTighteningTolerance: reading).solve(lp)
            #expect(analysis.status == .optimal)
            #expect(analysis.objectiveValue == k, "\(reading): \(String(describing: analysis.objectiveValue)), the optimum is \(k)")
        }
    }

    /// The review's finding 1 (a crossing within the tolerance through a row with a fixed
    /// column): the search is optimal in either reading, as it is without M1.
    @Test(arguments: Presolve.Options.BoundTighteningTolerance.allCases)
    func theFixedNeighbourModelIsOptimal(_ reading: Presolve.Options.BoundTighteningTolerance) async throws {
        let lp = FixedNeighbourModels.model(1000, rl: 1000.000001, ru: .infinity, xl: 0, xu: 1)
        for method in [Simplex.Method.primal, .dual] {
            let with = try await BranchAndBound(engine: Simplex(method), boundTighteningTolerance: reading).solve(lp)
            let without = try await BranchAndBound(engine: Simplex(method), presolveRules: withoutM1).solve(lp)
            #expect(without.status == .optimal)
            #expect(with.status == without.status, "\(reading), \(method): \(with.status)")
        }
    }

    /// The review's probe (`BoundTighteningReviewProbeTests`: 300 mixed models at large
    /// magnitudes, every coefficient at least 1) with the row's reading: the search answers
    /// as without M1 on all but seed 191, and there neither answers: without M1 a node LP
    /// hits its iteration limit, with the row's reading the root LP does (an engine's
    /// matter, not M1's; the two are told apart here only by the text of the failure). With
    /// the column's reading two differ: seed 119 (the review's finding 2) and seed 191,
    /// which that reading solves.
    ///
    /// Measured on 2026-12-20 before the row's reading was kept to integer columns: with
    /// the propagator's bounds written on continuous columns too, the search gave up at the
    /// root on seeds 58, 118, 173 (primal nodes) and on 20, 58, 118, 126, 127, 173, 243, 277
    /// (dual nodes), by the failure of §13.17 item 48
    /// (`handoff/redgreen-pre21/switch-2026-12-20/first-form-all-columns.log`).
    @Test(arguments: [Simplex.Method.primal, .dual])
    func theRowsReadingAnswersAsWithoutM1OnMixedModels(_ method: Simplex.Method) async throws {
        var differing: [UInt64] = []
        var fired = 0
        for seed in 0..<UInt64(300) {
            let (lp, _) = PRE21ReviewModels.model(seed: seed &+ 10_000, mixed: true, minimumCoefficient: 1)
            let pre = Presolve.run(lp, mode: .boundsOnly, options: .init(boundTighteningTolerance: .row))
            if pre.statistics.fired(.boundTightening) > 0 { fired += 1 }
            let with = try await BranchAndBound(engine: Simplex(method), deterministic: true, boundTighteningTolerance: .row).solve(lp)
            let without = try await BranchAndBound(engine: Simplex(method), deterministic: true, presolveRules: withoutM1).solve(lp)
            let ow = with.primal.map { lp.objective(at: $0) }
            let oo = without.primal.map { lp.objective(at: $0) }
            var same = with.status == without.status
            // Two answers `.unbounded` agree: since group UNB-01 each carries a feasible point of
            // its own, and the objective at such a point is no answer to compare.
            if same, with.status != .unbounded, let a = ow, let b = oo, abs(a - b) > 1e-4 * Swift.max(1, abs(a), abs(b)) + 1e-6 { same = false }
            if !same {
                differing.append(seed)
                print("M1 switch mixed \(method) seed \(seed): row \(with.status) \(ow ?? .nan); without M1 \(without.status) \(oo ?? .nan)")
                // Neither answers on the one model that differs.
                #expect(with.primal == nil && without.primal == nil, "seed \(seed)")
            }
        }
        print("M1 switch mixed \(method): 300 models, M1 (row) fired on \(fired), differ \(differing)")
        // Read again on 2026-12-24, when it was [191] (on that seed neither answered: the row's
        // reading did not finish its root LP, and without M1 a node LP hit its iteration limit):
        // with the two kits of that day in the checkout (the engine's repair, specification
        // v0.2 §13.17 item 86, and group TRE-03, item 87; which of the two it was is not told
        // apart) both end and agree. The old line: #expect(differing == [191], "\(differing)")
        #expect(differing == [], "\(differing)")
    }
}
