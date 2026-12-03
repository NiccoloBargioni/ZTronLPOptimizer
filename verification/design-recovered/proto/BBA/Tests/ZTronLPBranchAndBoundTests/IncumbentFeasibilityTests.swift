import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

private let inf = Double.infinity

/// Findings A4-02 and B4-04. A candidate incumbent is feasible when it satisfies the rows in
/// their own units: the allowance does not grow with the right-hand side, and it does not stay
/// at 1e-7 for a row whose coefficients are themselves 1e-7.
@Suite struct IncumbentFeasibilityTests {
    /// The search state `isFeasible` needs, around a given problem.
    static func search(_ lp: CompiledLP) -> TreeSearch<Simplex> {
        let tree = SearchTree<Basis>(
            columns: lp.n, selection: .bestBound, deterministic: false, gap: Gap(), nodeLimit: nil,
            memoryBudget: .max, objectiveStep: 0, started: Deadline.now)
        let state = NodeState(state: Basis(status: [], basic: []), objective: 0, reducedCosts: [], values: [])
        return TreeSearch(
            engine: Simplex(.dual), lp: lp, isInteger: lp.integerMask(), branching: .mostFractional,
            heuristics: .none, gap: Gap(), objectiveStep: 0, integrality: 1e-6, feasibility: 1e-7,
            nodeIterationLimit: 100, tree: tree, sink: EventSink(nil), deadline: .none, rootState: state,
            budget: ConcurrencyBudget(threads: 1), context: SolveContext(), evaluator: nil, seed: 0, flip: 1)
    }

    /// Integer data with a large right-hand side. Each optimum follows from dividing the row by
    /// its coefficient and rounding the right way; the rounded LP point the search used to
    /// accept misses the row by a whole unit or two.
    @Test func aRowWithALargeBoundIsNotMissedByAUnit() async throws {
        // max x1 + x2, 3·x1 + 3·x2 ≤ 29,999,999: x1 + x2 ≤ 9,999,999.67, so 9,999,999.
        let knapsack = denseMIP(
            c: [1, 1], rows: [[3, 3]], rl: [-inf], ru: [29_999_999], xu: [1e7, 1e7], integer: [0, 1], sense: .maximize)
        // min x, 2·x − z ≥ 20,000,001 with z in [0, 0.5]: x ≥ 10,000,000.5, so 10,000,001.
        let mixed = denseMIP(c: [1, 0], rows: [[2, -1]], rl: [20_000_001], ru: [inf], xu: [inf, 0.5], integer: [0])
        // min x, 3·x + y ≥ 1e9 + 1 with y fixed at 0: x ≥ 333,333,333.67, so 333,333,334.
        let covering = denseMIP(c: [1, 0], rows: [[3, 1]], rl: [1e9 + 1], ru: [inf], xu: [1e9, 0], integer: [0])
        // max x, 3·x + y ≤ 1e9 + 1 with y fixed at 0: x ≤ 333,333,333.67, so 333,333,333.
        let packing = denseMIP(
            c: [1, 0], rows: [[3, 1]], rl: [-inf], ru: [1e9 + 1], xu: [1e9, 0], integer: [0], sense: .maximize)
        let cases: [(String, CompiledLP, Double)] = [
            ("knapsack", knapsack, 9_999_999), ("mixed", mixed, 10_000_001), ("covering", covering, 333_333_334),
            ("packing", packing, 333_333_333),
        ]
        for (name, lp, optimum) in cases {
            for outcome in try await searchOutcomes(lp) {
                let label = "\(name), \(outcome.name)"
                #expect(outcome.status == .optimal, "\(label): \(outcome.status)")
                let x = try #require(outcome.primal, "\(label): no point")
                #expect(isIntegralAndFeasible(lp, x), "\(label): \(x) violates \(lp.maxViolation(at: x))")
                #expect(outcome.objective == optimum, "\(label): \(outcome.objective ?? .nan)")
            }
        }
    }

    /// A row written in small units: max x + y with 1e-7·x + 1e-7·y ≤ 1.5e-7, binaries. It is
    /// x + y ≤ 1.5, so the optimum is 1; (1, 1) passes the row by a third of its right-hand
    /// side, and by more than the LP relaxation (1.5) allows any point.
    @Test func aRowInSmallUnitsIsNotLoosened() async throws {
        let lp = denseMIP(
            c: [1, 1], rows: [[1e-7, 1e-7]], rl: [-inf], ru: [1.5e-7], xu: [1, 1], integer: [0, 1], sense: .maximize)
        for outcome in try await searchOutcomes(lp) {
            #expect(outcome.status == .optimal, "\(outcome.name): \(outcome.status)")
            #expect(outcome.objective == 1, "\(outcome.name): \(outcome.objective ?? .nan)")
            let x = try #require(outcome.primal)
            #expect(x[0] + x[1] <= 1.5, "\(outcome.name): \(x)")
        }
    }

    /// The boundary of the old test, 1e-7·(1 + |bound|) = 1, lay at a bound of 1e7. The answer
    /// is now the same on both sides of it.
    @Test(arguments: [3_333_332, 3_333_333, 3_333_334, 3_333_335, 40_000_000])
    func theAnswerDoesNotChangeWhereTheOldAllowanceReachedOne(_ k: Int) async throws {
        // max x1 + x2 with 3·x1 + 3·x2 ≤ 3k − 1: the optimum is k − 1.
        let lp = denseMIP(
            c: [1, 1], rows: [[3, 3]], rl: [-inf], ru: [Double(3 * k - 1)], xu: [Double(k), Double(k)], integer: [0, 1],
            sense: .maximize)
        for outcome in try await searchOutcomes(lp) {
            #expect(outcome.status == .optimal, "\(outcome.name): \(outcome.status)")
            #expect(outcome.objective == Double(k - 1), "k = \(k), \(outcome.name): \(outcome.objective ?? .nan)")
        }
    }

    /// Control: where the rounded LP point is feasible, a large bound changes nothing.
    @Test func aLargeBoundThatIsMetIsUnchanged() async throws {
        // max x1 + x2 with 3·x1 + 3·x2 ≤ 30,000,000: the optimum is 10,000,000 exactly.
        let lp = denseMIP(
            c: [1, 1], rows: [[3, 3]], rl: [-inf], ru: [30_000_000], xu: [1e7, 1e7], integer: [0, 1], sense: .maximize)
        for outcome in try await searchOutcomes(lp) {
            #expect(outcome.status == .optimal && outcome.objective == 10_000_000, "\(outcome.name): \(outcome.objective ?? .nan)")
            #expect(isIntegralAndFeasible(lp, try #require(outcome.primal)))
        }
    }

    /// The test itself, point by point.
    @Test func whatCountsAsFeasible() {
        let big = Self.search(denseMIP(c: [1, 1], rows: [[3, 3]], rl: [-inf], ru: [29_999_999], xu: [1e7, 1e7], integer: [0, 1]))
        #expect(big.isFeasible([9_999_999, 0]))
        #expect(!big.isFeasible([10_000_000, 0]))           // one unit over a bound of 3e7
        #expect(!big.isFeasible([9_999_999, 1e-6]))         // 3e-6 over
        #expect(big.isFeasible([9_999_999, 2e-8]))          // 6e-8 over: within 1e-7

        let small = Self.search(denseMIP(c: [1, 1], rows: [[1e-7, 1e-7]], rl: [-inf], ru: [1.5e-7], xu: [1, 1], integer: [0, 1]))
        #expect(small.isFeasible([1, 0]) && small.isFeasible([1, 0.5]))
        #expect(!small.isFeasible([1, 1]))                  // 5e-8 over, a third of the bound
        #expect(!small.isFeasible([1, 0.5 + 1e-6]))         // 1e-13 over, 1e-6 of the coefficient
        #expect(small.isFeasible([1, 0.5 + 1e-8]))          // 1e-15 over, 1e-8 of the coefficient

        // Roundoff is not a violation: one unit in the last place of an activity of 1e9
        // (1.2e-7) passes, on a row and on a column bound; a whole unit does not.
        let huge = Self.search(denseMIP(c: [1, 1], rows: [[1, 1]], rl: [-inf], ru: [1e9], xu: [1e9, 1e9], integer: []))
        #expect(huge.isFeasible([(1e9).nextUp, 0]))
        #expect(!huge.isFeasible([1e9 + 1, 0]))
        #expect(!huge.isFeasible([5e8 + 1, 5e8]))

        // Column bounds are held to the same 1e-7, whatever their size.
        let columns = Self.search(denseMIP(c: [1], rows: [[1]], rl: [-inf], ru: [inf], xl: [-5], xu: [3e7], integer: []))
        #expect(columns.isFeasible([3e7]) && columns.isFeasible([-5 - 5e-8]))
        #expect(!columns.isFeasible([3e7 + 1]) && !columns.isFeasible([-5 - 1e-6]))

        // A point that is not a number is not feasible.
        #expect(!columns.isFeasible([.nan]))
        #expect(!big.isFeasible([.nan, 0]))
    }
}
