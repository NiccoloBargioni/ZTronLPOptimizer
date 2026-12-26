import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

/// The loops of the simplex methods without allocation or sorting (specification v0.2 §5.10,
/// group SPX-01): what the group pins before it changes how the loops work, and what each of
/// its steps adds.
@Suite struct DualLoopTests {
    /// The options of the group's runs. Everything that chooses a pivot is named, so that a
    /// later default cannot move a sequence that is pinned: the pricing, the factorization, the
    /// perturbation rule, the scaling and the conclusion (`.onKeptFactors`, the default since
    /// SPX-04.7).
    static func strategy(_ method: Simplex.Method, scaling: ScalingMode = .geometricEquilibration) -> Simplex {
        Simplex(
            method, pricing: .devex, factorization: .denseLU, perturbation: .onStall, scaling: scaling,
            conclusion: .onKeptFactors)
    }

    /// One run of `method` from the all-logical basis on an engine of its own, as
    /// `makeEngine(for:context:)` builds it (no presolve; the problem scaled by `scaling`), and
    /// the engine's trace hash after it.
    static func traced(
        _ lp: CompiledLP, _ method: Simplex.Method, scaling: ScalingMode = .geometricEquilibration,
        iterationLimit: Int? = nil
    ) async throws -> (hash: UInt64, outcome: SimplexOutcome) {
        var engine = strategy(method, scaling: scaling).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let outcome = try await engine.run(
            method: method, warmStart: .none, cutoff: nil, iterationLimit: iterationLimit, gate: &gate)
        return (engine.pivotTraceHash, outcome)
    }

    // MARK: - SPX-01.1: the trace hash and the order of ties

    /// Row SPX-01.1: two different LPs give different hashes and one LP solved twice gives the
    /// same, with both methods. The LPs are relaxations of random knapsack models, feasible and
    /// bounded; a run that pivots leaves a hash that is not 0.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theTraceHashChangesWithThePivots(_ method: Simplex.Method) async throws {
        let one = InstanceGenerator.randomMILP(rows: 8, columns: 14, seed: 1, upper: 3)
        let other = InstanceGenerator.randomMILP(rows: 9, columns: 15, seed: 2, upper: 3)
        let first = try await Self.traced(one, method)
        let again = try await Self.traced(one, method)
        let second = try await Self.traced(other, method)
        #expect(first.outcome.status == .optimal && second.outcome.status == .optimal)
        #expect(first.hash == again.hash, "one LP solved twice: \(first.hash) and \(again.hash)")
        #expect(first.hash != second.hash, "two LPs: \(first.hash) and \(second.hash)")
        #expect(
            first.hash != 0 && second.hash != 0,
            "\(first.outcome.iterations) and \(second.outcome.iterations) iterations: \(first.hash), \(second.hash)")
    }

    /// The fold reads the order of the pivots and which column entered: the same two pivots in
    /// the other order, and one pivot with its two columns exchanged, give other hashes. And
    /// `exchange` folds (entering, leaving) into the engine's hash, run after run: minimize x
    /// with x ≥ 1 is one pivot of the dual method, column 0 for the logical of row 0, which is
    /// column 1. No run resets the hash; a caller's 0 does.
    @Test func theTraceHashFoldsEachExchangeInItsOrder() async throws {
        func fold(_ hash: UInt64, _ q: Int, _ p: Int) -> UInt64 { SimplexEngine.foldPivot(hash, entering: q, leaving: p) }
        #expect(fold(fold(0, 3, 7), 5, 9) != fold(fold(0, 5, 9), 3, 7))
        #expect(fold(0, 3, 7) != fold(0, 7, 3))
        #expect(fold(0, 3, 7) != 0 && fold(fold(0, 3, 7), 3, 7) != fold(0, 3, 7))

        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 1, [(0, 0, 1)]), c: [1], xl: [0], xu: [Double.infinity],
            rl: [1], ru: [Double.infinity])
        var engine = Self.strategy(.dual).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let first = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: 100, gate: &gate)
        #expect(first.status == .optimal && first.iterations == 1)
        let once = engine.pivotTraceHash
        #expect(once == fold(0, 0, 1) && once != 0, "\(once)")
        let second = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: 100, gate: &gate)
        #expect(second.iterations == 1)
        let twice = engine.pivotTraceHash
        #expect(twice == fold(once, 0, 1) && twice != once, "\(twice)")
        engine.pivotTraceHash = 0
        _ = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: 100, gate: &gate)
        let afresh = engine.pivotTraceHash
        #expect(afresh == once, "\(afresh)")
    }

    /// The order of the breakpoints of the dual ratio test (`breakpointPrecedes`): by ratio,
    /// and at equal ratios by column. It is a total order: −0 is 0, +∞ is a ratio like another,
    /// and a ratio that is not a number comes after every number, two of them by column. So a
    /// list has one sorted order, however it arrives.
    @Test func theBreakpointOrderIsRatioThenColumn() {
        let precedes = SimplexEngine.breakpointPrecedes
        #expect(precedes(1, 9, 2, 0) && !precedes(2, 0, 1, 9))
        #expect(precedes(1, 3, 1, 4) && !precedes(1, 4, 1, 3))
        #expect(!precedes(1, 3, 1, 3))
        #expect(precedes(0, 2, -0.0, 5) && !precedes(-0.0, 5, 0, 2))
        #expect(precedes(1e300, 7, .infinity, 0) && precedes(.infinity, 0, .infinity, 1))
        #expect(precedes(.infinity, 9, .nan, 0) && !precedes(.nan, 0, .infinity, 9))
        #expect(precedes(.nan, 1, .nan, 2) && !precedes(.nan, 2, .nan, 1))

        // 600 breakpoints on six ratios, each ratio on a hundred columns.
        let values: [Double] = [0, 0.25, 1, 3, .infinity, .nan]
        var items = (0..<600).map { (ratio: values[$0 % 6], column: Int32($0)) }
        let expected = (0..<6).flatMap { value in stride(from: value, to: 600, by: 6).map { Int32($0) } }
        var state: UInt64 = 7
        for shuffle in 0..<3 {
            for i in stride(from: items.count - 1, to: 0, by: -1) {
                state = SimplexEngine.mix(state)
                items.swapAt(i, Int(state % UInt64(i + 1)))
            }
            let sorted = items.sorted { precedes($0.ratio, $0.column, $1.ratio, $1.column) }
            let columns = sorted.map(\.column)
            #expect(columns == expected, "shuffle \(shuffle)")
        }
    }

    /// The tie rule of the Harris pass (`harrisPrefers`): the larger magnitude, then the
    /// smaller ratio, then the lower column. A magnitude that is not a number is preferred to
    /// nothing.
    @Test func theHarrisPassPrefersMagnitudeThenRatioThenColumn() {
        func prefers(_ a: (Double, Double, Int32), to b: (Double, Double, Int32)) -> Bool {
            SimplexEngine.harrisPrefers(
                magnitude: a.0, ratio: a.1, column: a.2, toMagnitude: b.0, heldRatio: b.1, heldColumn: b.2)
        }
        #expect(prefers((2, 5, 9), to: (1, 0, 0)) && !prefers((1, 0, 0), to: (2, 5, 9)))
        #expect(prefers((2, 1, 9), to: (2, 3, 0)) && !prefers((2, 3, 0), to: (2, 1, 9)))
        #expect(prefers((2, 1, 4), to: (2, 1, 6)) && !prefers((2, 1, 6), to: (2, 1, 4)))
        #expect(!prefers((2, 1, 4), to: (2, 1, 4)))
        #expect(!prefers((.nan, 0, 0), to: (1, 1, 1)))
    }

    /// The order in the loop itself, on a tie that the order of arrival decided before the
    /// step. 24 rows, so that a pivot row from two rows is computed row-wise and its columns
    /// arrive in the order of `rowTouched`. Columns v, x, u (0, 1, 2), each at least 0, costs
    /// 1, 1, 3; row 0: x + u ≥ 4; row 1: v/2 + x/2 ≥ 3; every other row holds a column of its
    /// own, at its bound. The first pivot brings x in for the logical of row 0. For row 1 the
    /// candidates are then that logical and v, both with the entry 1/2 and the ratio 2; the
    /// logical arrives first. The lower column, v, enters.
    @Test func aTieOfRatioAndMagnitudeEntersTheLowerColumn() async throws {
        let m = 24
        let n = m + 1
        var entries: [(row: Int, col: Int, value: Double)] = [(0, 1, 1), (0, 2, 1), (1, 0, 0.5), (1, 1, 0.5)]
        for k in 2..<m { entries.append((k, k + 1, 1)) }
        var c = [Double](repeating: 1, count: n)
        c[2] = 3
        var rl = [Double](repeating: 0, count: m)
        rl[0] = 4
        rl[1] = 3
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c, xl: [Double](repeating: 0, count: n),
            xu: [Double](repeating: .infinity, count: n), rl: rl, ru: [Double](repeating: .infinity, count: m))
        let run = try await Self.traced(lp, .dual, scaling: .none, iterationLimit: 2)
        let first = SimplexEngine.foldPivot(0, entering: 1, leaving: n)
        let lowerColumn = SimplexEngine.foldPivot(first, entering: 0, leaving: n + 1)
        let logical = SimplexEngine.foldPivot(first, entering: n, leaving: n + 1)
        #expect(run.outcome.iterations == 2 && lowerColumn != logical)
        #expect(
            run.hash == lowerColumn,
            "\(run.hash == logical ? "the logical of row 0 entered, the first to arrive" : "another sequence: \(run.hash)")")
    }
}
