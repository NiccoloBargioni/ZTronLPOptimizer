import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// Bound tightening by activity (rule M1, specification v0.2 §7.3) as answers of branch and
// bound, whose root presolve runs it since PRE-21.6 (2026-12-20): the repairs of §13.17 item 42
// seen from the search, and the parameter `presolveRules`.

private let inf = Double.infinity
private let withoutM1 = Presolve.Options.Rules.all.subtracting(.boundTightening)

@Suite struct BoundTighteningAnswerTests {
    /// The finding of `ZTronLPCoreTests/BoundTighteningRoundingFindingTests` as an answer of the
    /// solver (session, PRE-21, 2026-12-14): maximize x subject to `a·x + y ≤ ru`, x integer in
    /// [0, 1e9], y in [yl, 10]. The optimum is x = 60 242 702 (exact arithmetic; HiGHS 1.16.1
    /// answers it with and without its presolve). With the absolute snap of 1e-9 that row
    /// PRE-21.2 had, the root presolve left x ≤ 60 242 701 and branch and bound answered one
    /// less (seen in the rehearsal of 2026-12-15). Repaired on 2026-12-20, before the rule
    /// joined the default rules.
    @Test func branchAndBoundFindsTheOptimumOfTheRoundingModel() async throws {
        let (k, a, yl, ru) = (60_242_702.0, 10.170741928084277, 0.0006026648185619293, 612712975.0930892)
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(0, 0, a), (0, 1, 1.0)]), c: [-1, 0],
            sense: .maximize, xl: [0, yl], xu: [1e9, 10], rl: [-inf], ru: [ru], integerColumns: [0])
        #expect(Presolve.run(lp, mode: .boundsOnly).statistics.fired(.boundTightening) > 0, "M1 does not fire: the test tests nothing")
        for engine in [Simplex(.primal), Simplex(.dual)] {
            let analysis = try await BranchAndBound(engine: engine).solve(lp)
            #expect(analysis.status == .optimal)
            #expect(analysis.objectiveValue == k, "branch and bound answers \(String(describing: analysis.objectiveValue)), the optimum is \(k)")
        }
    }

    /// The parameter `presolveRules`: by default the root presolve runs M1, which rounds
    /// x ≤ ½ to x ≤ 0 on `2x + y ≤ 1` with x binary, so the root LP is integral and one node
    /// is processed; without M1 the root LP has x = ½ and the search branches. The answer is
    /// the same, −0.1.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func theParameterGivesTheSearchItsPresolveRules(_ method: Simplex.Method) async throws {
        let lp = denseMIP(c: [-1, -0.1], rows: [[2, 1]], rl: [-inf], ru: [1], xu: [1, 1], integer: [0])
        let byDefault = try await BranchAndBound(engine: Simplex(method), deterministic: true).solve(lp)
        let without = try await BranchAndBound(
            engine: Simplex(method), deterministic: true, presolveRules: withoutM1
        ).solve(lp)
        #expect(BranchAndBound(engine: Simplex(method)).presolveRules == .all)
        #expect(BranchAndBound(presolveRules: withoutM1).presolveRules == withoutM1)
        #expect(byDefault.status == .optimal && without.status == .optimal)
        #expect(abs((byDefault.objectiveValue ?? .nan) + 0.1) < 1e-9 && abs((without.objectiveValue ?? .nan) + 0.1) < 1e-9)
        #expect(byDefault.nodesProcessed == 1, "\(byDefault.nodesProcessed)")
        #expect(without.nodesProcessed > 1, "\(without.nodesProcessed)")
    }
}

/// A limit of the repair of 2026-12-20, kept red on purpose (specification §13.17 item 42):
/// the snap of M1's rounding is the feasibility tolerance in the column's units, as in HiGHS,
/// and the search admits a point by the tolerance in the row's units. Behind a coefficient
/// below 1 the two differ.
///
/// min −x, x binary, y in [0, 1], `0.05·x + y ≤ 0.05 − 2e-8`. The point x = 1, y = 0 misses
/// the row by 2e-8, less than the tolerance (1e-7). The implied bound on x is 1 − 4e-7, and
/// `floor(1 − 4e-7 + 1e-7)` is 0. HiGHS 1.16.1 on the same model at its own tolerance (a miss
/// of 5e-7 against 1e-6) answers 0 with its presolve and −1 without it
/// (`handoff/redgreen-pre21/repair-2026-12-20/small-coefficient-model-highs-scale.lp`).
@Suite struct BoundTighteningSmallCoefficientFindingTests {
    @Test(arguments: [Simplex.Method.primal, .dual])
    func theAnswerDoesNotDependOnM1BehindASmallCoefficient(_ method: Simplex.Method) async throws {
        let lp = denseMIP(c: [-1, 0], rows: [[0.05, 1]], rl: [-inf], ru: [0.05 - 2e-8], xu: [1, 1], integer: [0])
        let violation = lp.maxViolation(at: [1, 0])
        #expect(violation.rows <= Tolerances.default.primalFeasibility && violation.bounds == 0)
        let byDefault = try await BranchAndBound(engine: Simplex(method), heuristics: .none, deterministic: true).solve(lp)
        let without = try await BranchAndBound(
            engine: Simplex(method), heuristics: .none, deterministic: true, presolveRules: withoutM1
        ).solve(lp)
        print("PRE-21 small coefficient (\(method)): with M1 \(byDefault.status) \(String(describing: byDefault.objectiveValue)), without \(without.status) \(String(describing: without.objectiveValue))")
        #expect(byDefault.status == without.status)
        #expect(byDefault.objectiveValue == without.objectiveValue, "with M1 \(String(describing: byDefault.objectiveValue)), without \(String(describing: without.objectiveValue))")
    }
}
