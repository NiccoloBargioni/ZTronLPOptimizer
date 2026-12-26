// Review of step SPX-01.6 (the residual check of the dual loop by need, 2026-12-22), by
// claude-opus-5-6. Two suites: what should hold and does not (failing tests, one a finding),
// and what was checked and found right.
//
// The step takes away the check of the values every 50 iterations. What is left in the dual
// loop: a check after a factorization built inside the loop, one of a conclusion, both on
// values just computed again, and one after a pivot below 1e-7, the only one that still looks
// at values the updates left. A solve that goes wrong is planted through a factorization of
// the test's own (`PlantedSolveBasis`): the dual loop has no drift hook, the primal loop has
// one (`faults.phaseTwoDrift`).

import Darwin
import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

/// The dense LU with a bad digit in chosen solves. The forward solves of an entering column
/// are recognized by their right-hand side, whose one entry is in `entries`; the k-th of them,
/// k from 1, has `spill(k)` written into the result at the basis positions it names. The update is recorded with the right column, so
/// that every other solve is right: what is wrong afterwards is the basic values alone, as
/// after `faults.phaseTwoDrift` in the primal loop.
private struct PlantedSolveBasis: BasisFactorization {
    final class Record: @unchecked Sendable {
        var solves = 0
        var clean: [Double]? = nil
        /// Written into the result of the first backward solve of a unit vector, once.
        var rowSpill: (position: Int, value: Double)? = nil
    }
    var inner: DenseLUBasis
    var entries: [Double]
    var spill: @Sendable (Int) -> (positions: Range<Int>, value: Double)?
    let record = Record()

    init(entries: [Double], refactorInterval: Int = 100, spill: @escaping @Sendable (Int) -> (positions: Range<Int>, value: Double)?) {
        inner = DenseLUBasis(refactorInterval: refactorInterval)
        self.entries = entries
        self.spill = spill
    }
    mutating func refactor(basic: [Int32], lp: CompiledLP) throws(NumericalError) { try inner.refactor(basic: basic, lp: lp) }
    func ftran(_ rhs: inout [Double]) {
        let nonzero = rhs.filter { $0 != 0 }
        let isColumn = nonzero.count == 1 && entries.contains(nonzero[0])
        inner.ftran(&rhs)
        guard isColumn else { return }
        record.solves += 1
        guard let wrong = spill(record.solves) else { return }
        record.clean = rhs
        for k in wrong.positions where rhs[k] == 0 { rhs[k] = wrong.value }
    }
    func btran(_ rhs: inout [Double]) {
        let isUnit = rhs.filter { $0 != 0 } == [1]
        inner.btran(&rhs)
        guard isUnit, let wrong = record.rowSpill else { return }
        record.rowSpill = nil
        rhs[wrong.position] += wrong.value
    }
    mutating func update(alpha: [Double], leaving r: Int) throws(NumericalError) {
        let column = record.clean ?? alpha
        record.clean = nil
        try inner.update(alpha: column, leaving: r)
    }
    var updatesSinceRefactor: Int { inner.updatesSinceRefactor }
    var needsRefactor: Bool { inner.needsRefactor }
    func conditionEstimate() -> Double? { inner.conditionEstimate() }
}

/// What both suites use.
private enum Step6 {
    /// minimize Σ x_k, x ≥ 0, `entry`·x_k ≥ 1 in row k: one pivot a row, in the order of the rows.
    static func covering(_ rows: Int, entry: Double = 2) -> CompiledLP { DualLoopTests.aColumnForEachRow(rows, entry: entry) }

    static func engine(_ lp: CompiledLP, scaling: ScalingMode = .none) -> SimplexEngine {
        DualLoopTests.strategy(.dual, scaling: scaling).makeEngine(for: lp, context: SolveContext())
    }

    /// The largest violation of a row or a bound of `lp` at `x`, summed from the columns.
    static func violation(_ lp: CompiledLP, _ x: [Double]) -> Double {
        var activity = [Double](repeating: 0, count: lp.m)
        var largest = 0.0
        for j in 0..<lp.n {
            lp.a.axpy(column: j, x[j], into: &activity)
            largest = max(largest, lp.xl[j] - x[j], x[j] - lp.xu[j])
        }
        for i in 0..<lp.m { largest = max(largest, lp.rl[i] - activity[i], activity[i] - lp.ru[i]) }
        return largest
    }

    /// The plant of the first finding, on `covering(95)`. The solves of pivots 1 to 8 are off
    /// in every later row, so that each pivot is followed by a conclusion, which finds the
    /// others violated again: the 8 verifications of a call of the loop are spent at
    /// iteration 8. The solve of pivot 9 is off in rows 85 to 94, and no other is.
    static let oneBadSolveAfterEightConclusions: @Sendable (Int) -> (positions: Range<Int>, value: Double)? = { solve in
        if solve <= 8 { return (solve..<95, -2) }
        return solve == 9 ? (85..<95, -2) : nil
    }

    static func scaledModel(_ seed: UInt64) -> CompiledLP {
        var g = SeededGenerator(seed: seed)
        let m = 110, n = 140
        var entries: [(row: Int, col: Int, value: Double)] = []
        let r = (0..<m).map { _ in ScaledPower.ten(Int.random(in: -4...4, using: &g)) }
        let s = (0..<n).map { _ in ScaledPower.ten(Int.random(in: -4...4, using: &g)) }
        let point = (0..<n).map { _ in Bool.random(using: &g) ? 0 : Double.random(in: 0...5, using: &g) }
        var activity = [Double](repeating: 0, count: m)
        for i in 0..<m {
            // Every second row is the one before it, but for 1e-6 of it.
            for j in 0..<n {
                var value = Double.random(in: 0...1, using: &g) < 0.25 || j == i ? Double.random(in: 1...20, using: &g) : 0
                if i % 2 == 1, seed % 2 == 0 {
                    let above = entries.last { $0.row == i - 1 && $0.col == j }.map { $0.value / (r[i - 1] * s[j]) } ?? 0
                    value = above + 1e-6 * value
                }
                if value != 0 {
                    entries.append((i, j, value * r[i] * s[j]))
                    activity[i] += value * point[j]
                }
            }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: n, entries),
            c: (0..<n).map { Double.random(in: 0.1...10, using: &g) * s[$0] }, xl: [Double](repeating: 0, count: n),
            xu: (0..<n).map { $0 % 3 == 0 ? 6 / s[$0] : .infinity }, rl: (0..<m).map { activity[$0] * r[$0] },
            ru: (0..<m).map { $0 % 5 == 0 ? (activity[$0] + 1) * r[$0] : .infinity })
    }

    /// The two LPs of `twoOptimalAnswersDifferByNoMoreThanTheirMissedRowsAreWorth`.
    static func illPosed(_ which: Int) -> CompiledLP {
        if which == 0 {
            return CompiledLP(
                a: SparseCSC.fromTriplets(rows: 2, cols: 2, [(0, 0, 1), (0, 1, 1), (1, 0, 1), (1, 1, 1 + 1e-9)]), c: [1, 2], xl: [0, 0],
                xu: [.infinity, .infinity], rl: [1, 1 + 1e-9], ru: [1, 1 + 1e-9])
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(
                rows: 4, cols: 8,
                [
                    (1, 0, 1.6616633723356014e-08), (2, 0, 17.871413607048748), (3, 0, 17.871413607048748), (0, 1, -14.147544231128446),
                    (1, 1, -14.147544231128446), (3, 1, 1.5579291396959145e-08), (0, 2, 10.708087099056733), (1, 2, 10.708087110815597),
                    (1, 3, 4.6606260046398656e-09), (2, 3, 14.469089702407867), (3, 3, 14.469089705399886), (2, 4, 14.189366691367765),
                    (3, 4, 14.189366691367765), (3, 7, 3.074971215999499e-09),
                ]),
            c: [
                0.7713814356768512, 0.7553835600944805, 5.595716212216949, 3.126434446271147, 5.451915806726842, 9.804692215408911,
                5.140880861488335, 3.927493988308465,
            ], xl: [Double](repeating: 0, count: 8), xu: [Double](repeating: .infinity, count: 8),
            rl: [29.577366002880783, 29.577366056005687, 63.99359130424633, 63.99359132649237],
            ru: [29.577366002880783, 29.577366056005687, .infinity, .infinity])
    }

    /// The probe's LPs with every second row parallel to the one before it, to 1e-4 .. 1e-9.
    static func parallelRows(seed: UInt64, rows m: Int, columns n: Int) -> CompiledLP {
        var g = SeededGenerator(seed: seed &* 7919 &+ 2)
        var rows = [[Double]](repeating: [Double](repeating: 0, count: n), count: m)
        for i in 0..<m {
            for j in 0..<n where Double.random(in: 0...1, using: &g) < 0.25 {
                rows[i][j] = Double.random(in: 1...20, using: &g) * (Double.random(in: 0...1, using: &g) < 0.25 ? -1 : 1)
            }
            rows[i][Int.random(in: 0..<n, using: &g)] = Double.random(in: 5...20, using: &g)
        }
        let apart = pow(10, -Double(4 + seed % 6))
        for i in stride(from: 1, to: m, by: 2) {
            for j in 0..<n { rows[i][j] = rows[i - 1][j] + (rows[i][j] == 0 ? 0 : apart * rows[i][j]) }
        }
        let point = (0..<n).map { _ in Double.random(in: 0...1, using: &g) < 0.5 ? 0 : Double.random(in: 0...5, using: &g) }
        var rl = [Double](repeating: -.infinity, count: m), ru = [Double](repeating: .infinity, count: m)
        for i in 0..<m {
            var activity = 0.0
            for j in 0..<n { activity += rows[i][j] * point[j] }
            let u = Double.random(in: 0...1, using: &g)
            if u < 0.7 {
                rl[i] = activity - (u < 0.35 ? 0 : 0.1)
            } else if u < 0.85 {
                rl[i] = activity
                ru[i] = activity
            } else {
                ru[i] = activity + 0.1
                rl[i] = activity - 3
            }
        }
        let c = (0..<n).map { _ in Double.random(in: 0.1...10, using: &g) }
        let xu = (0..<n).map { _ in Double.random(in: 0...1, using: &g) < 0.4 ? 6.0 : Double.infinity }
        var entries: [(row: Int, col: Int, value: Double)] = []
        for i in 0..<m { for j in 0..<n where rows[i][j] != 0 { entries.append((i, j, rows[i][j])) } }
        return CompiledLP(a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c, xl: [Double](repeating: 0, count: n), xu: xu, rl: rl, ru: ru)
    }

    /// An answer measured on `lp` as given, in compensated sums.
    struct Measure {
        var objective = 0.0
        /// b·y and the bounds' terms, for the reduced costs c − Aᵀy.
        var dualObjective = 0.0
        /// The largest miss of a row or bound, in tolerances of 1e-7·max(1, size of its terms).
        var miss = 0.0
        /// The largest multiplier or reduced cost that leans on a missing bound, relative.
        var wrongSign = 0.0
        /// The largest |c − Aᵀy − d|, relative to the largest term.
        var station = 0.0
        /// What the misses are worth at the multipliers `at`.
        var worth = 0.0
        /// What misses of the size of the tolerance in every row and bound are worth at `y`.
        var allowed = 0.0
        var holds: Bool {
            miss <= 1 && wrongSign <= 1e-9 && station <= 1e-9 && abs(objective - dualObjective) <= 1e-6 * max(1, abs(objective))
        }
    }

    static func measure(_ lp: CompiledLP, x: [Double], y: [Double], d: [Double]?, at multipliers: [Double]) -> Measure {
        var result = Measure()
        var activity = [CompensatedSum](repeating: CompensatedSum(), count: lp.m)
        var terms = [Double](repeating: 0, count: lp.m)
        var objective = CompensatedSum(), dual = CompensatedSum()
        objective.add(lp.c0)
        dual.add(lp.c0)
        /// c_j − a_jᵀy and its largest term.
        func reduced(_ j: Int, _ y: [Double]) -> (value: Double, largest: Double) {
            var sum = CompensatedSum()
            sum.add(lp.c[j])
            var largest = abs(lp.c[j])
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                sum.addProduct(-lp.a.values[p], y[Int(lp.a.rowIndex[p])])
                largest = max(largest, abs(lp.a.values[p] * y[Int(lp.a.rowIndex[p])]))
            }
            return (sum.value, largest)
        }
        for j in 0..<lp.n {
            objective.addProduct(lp.c[j], x[j])
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                activity[Int(lp.a.rowIndex[p])].addProduct(lp.a.values[p], x[j])
                terms[Int(lp.a.rowIndex[p])] += abs(lp.a.values[p] * x[j])
            }
            let own = reduced(j, y)
            let miss = max(lp.xl[j] - x[j], x[j] - lp.xu[j], 0), size = 1e-7 * max(1, abs(x[j]))
            result.miss = max(result.miss, miss / size)
            result.allowed += abs(own.value) * size
            result.worth += abs(reduced(j, multipliers).value) * miss
            if let d { result.station = max(result.station, abs(own.value - d[j]) / own.largest) }
            let bound = own.value > 0 ? lp.xl[j] : lp.xu[j]
            if bound.isFinite { dual.addProduct(own.value, bound) } else { result.wrongSign = max(result.wrongSign, abs(own.value) / own.largest) }
        }
        let largest = y.map { abs($0) }.max() ?? 1
        for i in 0..<lp.m {
            let miss = max(lp.rl[i] - activity[i].value, activity[i].value - lp.ru[i], 0), size = 1e-7 * max(1, terms[i])
            result.miss = max(result.miss, miss / size)
            result.allowed += abs(y[i]) * size
            result.worth += abs(multipliers[i]) * miss
            let bound = y[i] > 0 ? lp.rl[i] : lp.ru[i]
            if y[i] == 0 { continue }
            if bound.isFinite { dual.addProduct(y[i], bound) } else { result.wrongSign = max(result.wrongSign, abs(y[i]) / largest) }
        }
        result.objective = objective.value
        result.dualObjective = dual.value
        return result
    }

    enum ScaledPower {
        static func ten(_ k: Int) -> Double { [1e-4, 1e-3, 1e-2, 1e-1, 1, 1e1, 1e2, 1e3, 1e4][k + 4] }
    }
}

// MARK: - Findings

@Suite struct ReviewSPX01Step6FindingTests {
    /// Finding 1. `.optimal` of the dual loop on values no check has seen. After the 8
    /// verifications of a call the exit "no infeasible row" asks nothing (`runDual`; the primal
    /// loop asks for an acceptable residual there since the review of STB-07, and specification
    /// v0.2 §13.17 item 21 (c) names the dual exit as open for want of a hook). With the check
    /// every 50 iterations a wrong value lived at most 50 pivots; now it lives to the next
    /// factorization. One bad solve at pivot 9, then 76 good pivots: the run, with an iteration
    /// limit as a node has, answers `.optimal` after 85 iterations with 10 rows violated by 1
    /// and an objective of 42.5; the optimum is 47.5. With the branch of the base put back the
    /// check at iteration 58 finds it and the run ends on 47.5 after 95.
    @Test func anOptimalAnswerOfTheDualLoopSatisfiesTheRowsAfterItsVerificationsAreSpent() async throws {
        let lp = Step6.covering(95)
        var engine = Step6.engine(lp)
        engine.factor = PlantedSolveBasis(entries: [2], spill: Step6.oneBadSolveAfterEightConclusions)
        var gate = WorkGate(deadline: .none)
        let run = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: 10_000, gate: &gate)
        let violated = Step6.violation(lp, run.x)
        let record: Comment =
            "\(run.status), objective \(run.objective) (the optimum is 47.5), a row violated by \(violated), \(run.iterations) iterations, \(engine.residualChecks) checks, \(run.refactorizations) factorizations"
        print("SPX-01.6 REVIEW F1 \(record)")
        #expect(!(run.status == .optimal && violated > 1e-6), record)
    }

    /// Finding 2. The comment of the step says that the checks that remain are "this one, the
    /// one after each factorization and the one of a conclusion", and the row that "the check
    /// after `refactorize()` stays". The factorization a run starts with has none: `runDual`
    /// factors, computes the values and enters its loop. The check at iteration 50 was the
    /// first of such a run; now there is none before the conclusion or 100 updates. 60
    /// iterations stopped by their limit: 1 factorization, 0 checks (the base makes 1).
    @Test func theFactorizationADualRunStartsWithIsFollowedByAResidualCheck() async throws {
        var engine = Step6.engine(Step6.covering(95))
        var gate = WorkGate(deadline: .none)
        let run = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: 60, gate: &gate)
        let checks = engine.residualChecks
        print("SPX-01.6 REVIEW F2 \(run.status) after \(run.iterations): \(run.refactorizations) factorizations, \(checks) checks")
        #expect(checks >= run.refactorizations, "\(run.refactorizations) factorizations, \(checks) checks in \(run.iterations) iterations")
    }

    /// Finding 3. A check left due by the last pivot is not served before the answer of an
    /// iteration limit, and that answer can claim a feasible point: the limit is tested before
    /// the check. Row 0 is 1e-8·x_0 ≥ 1, so its pivot is small and its step 1e8; an error of
    /// 1e-8 in the solve moves the other two rows by 1. Stopped after that pivot the outcome
    /// says `primalFeasible` (publicly: feasible, stopped by the iteration limit) with two rows
    /// violated by 1 and the check that would see it due. Older than the step: the counter set
    /// to 50 was read after the limit too.
    @Test func aPointIsNotCalledFeasibleWhileAResidualCheckIsDue() async throws {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 3, cols: 3, [(0, 0, 1e-8), (1, 1, 2), (2, 2, 2)]), c: [1, 1, 1], xl: [0, 0, 0],
            xu: [.infinity, .infinity, .infinity], rl: [1, 1, 1], ru: [.infinity, .infinity, .infinity])
        var engine = Step6.engine(lp)
        engine.factor = PlantedSolveBasis(entries: [1e-8]) { $0 == 1 ? (1..<3, -1e-8) : nil }
        var gate = WorkGate(deadline: .none)
        let run = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: 1, gate: &gate)
        let due = engine.residualCheckDue
        let violated = Step6.violation(lp, run.x)
        let record: Comment = "\(run.publicStatus): primalFeasible \(run.primalFeasible), check due \(due), a row violated by \(violated)"
        print("SPX-01.6 REVIEW F3 \(record)")
        #expect(!(run.primalFeasible && due), record)
    }

    /// Finding 4. §4.8 asks for the check "after any pivot below 1e-7". The push of crossover
    /// (`pushDuals`) is a third place that pivots, down to 1e-9, and raises no flag; until this
    /// step its iterations at least counted towards the check at 50 of the dual run that
    /// follows. One row x + 1e-8·z = 0, x basic at 0 with a reduced cost of 100 under y = 0: z
    /// enters on the pivot 1e-8.
    @Test func aSmallPivotOfTheCrossoverPushMakesACheckDue() async throws {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(0, 0, 1), (0, 1, 1e-8)]), c: [100, 5e-7], xl: [0, 0],
            xu: [.infinity, .infinity], rl: [0], ru: [0])
        var engine = Step6.engine(lp)
        engine.loadBasis(Basis(status: [.basic, .atLower, .fixed], basic: [0]))
        var gate = WorkGate(deadline: .none)
        try await engine.pushDuals([0], iterationLimit: 10, gate: &gate)
        let pivots = engine.iterations
        let pivot = engine.alpha[0]
        let due = engine.residualCheckDue
        print("SPX-01.6 REVIEW F4 \(pivots) pivots of the push, the last on \(pivot), check due \(due)")
        #expect(pivots == 1 && pivot == 1e-8 && due, "\(pivots) pivots, the last on \(pivot), check due \(due)")
    }

    /// F5. `Simplex()` as a caller gets it answers `.optimal` with multipliers whose reduced cost
    /// c − Aᵀy has the wrong sign by more than 1e-6 of its largest term, on a column with no
    /// upper bound. Older than the step: `.afterRefactoring` gives the same. The rows hold to
    /// rounding and the gap is about 1e-7 relative or less; the solve warns that the basis is
    /// ill-conditioned. The first LP is the smallest found, the second is of the 250.
    @Test(arguments: [(seed: UInt64(275), rows: 30, columns: 34), (seed: 23, rows: 84, columns: 114)])
    func theMultipliersOfADefaultOptimalAnswerHaveTheRightSigns(_ size: (seed: UInt64, rows: Int, columns: Int)) async throws {
        let lp = Step6.parallelRows(seed: size.seed, rows: size.rows, columns: size.columns)
        let result = try await Simplex().solve(lp, context: SolveContext())
        let x = result.primal ?? [], y = result.dual ?? []
        guard result.status == .optimal, x.count == lp.n, y.count == lp.m else { return }
        let measured = Step6.measure(lp, x: x, y: y, d: result.reducedCosts, at: y)
        #expect(measured.wrongSign <= 1e-6, "\(measured); \(result.warnings)")
    }
}

// MARK: - Confirmations

@Suite struct ReviewSPX01Step6ConfirmationTests {
    /// The control of finding 1: a whole solve (no iteration limit) of the same run ends on the
    /// optimum, because the refinement that ends it factors the basis afresh and pivots on.
    @Test func aWholeSolveRepairsTheAnswerOfFindingOne() async throws {
        let lp = Step6.covering(95)
        var engine = Step6.engine(lp)
        engine.factor = PlantedSolveBasis(entries: [2], spill: Step6.oneBadSolveAfterEightConclusions)
        var gate = WorkGate(deadline: .none)
        let run = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        let violated = Step6.violation(lp, run.x)
        #expect(run.status == .optimal && violated <= 1e-9 && abs(run.objective - 47.5) <= 1e-9, "\(run.status) \(run.objective), \(violated)")
    }

    /// While the verifications last, a bad solve costs pivots and no answer: with one at
    /// pivot 1 (rows 40 to 49 look satisfied) the conclusion recomputes the values and the run
    /// goes on to the optimum, limit or not.
    @Test func aConclusionFindsWhatOneBadSolveLeft() async throws {
        let lp = Step6.covering(50)
        var engine = Step6.engine(lp)
        engine.factor = PlantedSolveBasis(entries: [2]) { $0 == 1 ? (40..<50, -2) : nil }
        var gate = WorkGate(deadline: .none)
        let run = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: 10_000, gate: &gate)
        let violated = Step6.violation(lp, run.x)
        #expect(run.status == .optimal && violated <= 1e-9 && run.iterations == 50, "\(run.status), \(violated), \(run.iterations)")
        #expect(abs(run.objective - 25) <= 1e-9)
    }

    /// What a wrong value costs at worst before something looks: the 100 updates of the dense
    /// LU. 150 rows, one bad solve at pivot 1 that hides the last 10 rows, and stopped at
    /// iteration 100 no check has been made; at 101 the factorization has come, and its check.
    @Test func theNextFactorizationIsTheBackstopOfABadValue() async throws {
        let lp = Step6.covering(150)
        for (limit, checks, hidden) in [(100, 0, true), (101, 1, false)] {
            var engine = Step6.engine(lp)
            engine.factor = PlantedSolveBasis(entries: [2]) { $0 == 1 ? (140..<150, -2) : nil }
            var gate = WorkGate(deadline: .none)
            let run = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: limit, gate: &gate)
            let made = engine.residualChecks
            let acceptable = engine.residualIsAcceptable()
            #expect(run.status == .iterationLimit && run.iterations == limit)
            #expect(made == checks && acceptable == !hidden, "limit \(limit): \(made) checks, residual acceptable \(acceptable)")
        }
    }

    /// Beside the author's finding on `.cutoff`: when a bad value brings a cutoff that is not
    /// reached (optimum 47.5, cutoff 60), the bound the outcome hands to the search is made
    /// from the multipliers and stays below the optimum, and the search closes a node only on
    /// that bound (`TreeSearch`, case `.cutoff`).
    @Test func theCheckedBoundOfAWrongCutoffStaysBelowTheOptimum() async throws {
        let lp = Step6.covering(95)
        var engine = Step6.engine(lp)
        engine.factor = PlantedSolveBasis(entries: [2]) { $0 == 2 ? (0..<1, -200) : nil }
        var gate = WorkGate(deadline: .none)
        let run = try await engine.run(method: .dual, warmStart: .none, cutoff: 60, iterationLimit: 10_000, gate: &gate)
        let bound = try #require(run.dualBound)
        #expect(run.status == .cutoff && run.iterations == 2, "\(run.status) after \(run.iterations)")
        #expect(bound <= 47.5 + 1e-9, "\(bound)")
    }

    /// The threshold: a pivot below 1e-7 makes a check due, one of exactly 1e-7 does not.
    @Test func aPivotOfExactlyTheThresholdIsNotSmall() async throws {
        for (entry, expected) in [(1e-7, false), ((1e-7).nextDown, true), ((1e-7).nextUp, false)] {
            let run = try await DualLoopTests.traced(Step6.covering(1, entry: entry), .dual, scaling: .none, iterationLimit: 1)
            #expect(run.outcome.iterations == 1 && run.due == expected, "\(entry): due \(run.due)")
        }
    }

    /// The pivot is that of the scaled matrix: the row 1e-8·x ≥ 1 is scaled to an entry near 1
    /// by the geometric equilibration, and its pivot is no small one.
    @Test func thePivotIsMeasuredOnTheScaledMatrix() async throws {
        let scaled = try await DualLoopTests.traced(Step6.covering(1, entry: 1e-8), .dual, iterationLimit: 1)
        let plain = try await DualLoopTests.traced(Step6.covering(1, entry: 1e-8), .dual, scaling: .none, iterationLimit: 1)
        #expect(scaled.outcome.iterations == 1 && !scaled.due)
        #expect(plain.outcome.iterations == 1 && plain.due)
    }

    /// A check left due at an iteration limit goes with the engine into the next run, as the
    /// comment of `residualCheckDue` says: the hot start that follows makes one check more than
    /// the same hot start with the flag lowered by hand. A start from the all-logical basis
    /// builds a factorization, which lowers it.
    @Test func aCheckLeftDueIsServedByTheNextHotStart() async throws {
        func checks(lowered: Bool, hot: Bool) async throws -> Int {
            var engine = Step6.engine(Step6.covering(1, entry: 1e-8))
            var gate = WorkGate(deadline: .none)
            let first = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: 1, gate: &gate)
            let due = engine.residualCheckDue
            #expect(first.status == .iterationLimit && due)
            if lowered { engine.residualCheckDue = false }
            let before = engine.residualChecks
            let next = try await engine.run(
                method: .dual, warmStart: hot ? .incremental(parent: first.basis, changes: []) : .none, cutoff: nil,
                iterationLimit: 100, gate: &gate)
            let left = engine.residualCheckDue
            #expect(next.status == .optimal && !left)
            return engine.residualChecks - before
        }
        let served = try await checks(lowered: false, hot: true)
        let without = try await checks(lowered: true, hot: true)
        let cold = try await checks(lowered: false, hot: false)
        let coldWithout = try await checks(lowered: true, hot: false)
        #expect(served == without + 1, "\(served) checks, \(without) with the flag lowered")
        #expect(cold == coldWithout, "\(cold), \(coldWithout)")
    }

    /// The check a small pivot makes due repairs what that pivot spoilt, before the next row is
    /// chosen: the bad solve of finding 3, with no limit. The factorization is built afresh, the
    /// two rows it hid are found, and the run needs three pivots.
    @Test func theCheckAfterASmallPivotRepairsItsValues() async throws {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 3, cols: 3, [(0, 0, 1e-8), (1, 1, 2), (2, 2, 2)]), c: [1, 1, 1], xl: [0, 0, 0],
            xu: [.infinity, .infinity, .infinity], rl: [1, 1, 1], ru: [.infinity, .infinity, .infinity])
        var engine = Step6.engine(lp)
        engine.factor = PlantedSolveBasis(entries: [1e-8]) { $0 == 1 ? (1..<3, -1e-8) : nil }
        var gate = WorkGate(deadline: .none)
        let run = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: 2, gate: &gate)
        #expect(run.iterations == 2 && run.refactorizations == 2, "\(run.iterations) iterations, \(run.refactorizations) factorizations")
        let made = engine.residualChecks
        let acceptable = engine.residualIsAcceptable()
        #expect(made == 1 && acceptable && !run.primalFeasible, "\(made) checks, acceptable \(acceptable)")
    }

    /// A check a small pivot made due that fails recomputes the duals too. The pivot row of the
    /// small pivot is planted 1e-8 off in row 1, which its dual step of 1e8 makes an error of 1
    /// in y_1; the check that follows is made to fail; the cutoff ends the run in the same
    /// pass, on the recomputed multipliers (1e8, 0, 0).
    @Test func aFailedCheckAfterASmallPivotRecomputesTheDuals() async throws {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 3, cols: 3, [(0, 0, 1e-8), (1, 1, 2), (2, 2, 2)]), c: [1, 1, 1], xl: [0, 0, 0],
            xu: [.infinity, .infinity, .infinity], rl: [1, 0, 0], ru: [.infinity, .infinity, .infinity])
        for planted in [0, 1] {
            var engine = Step6.engine(lp)
            let factor = PlantedSolveBasis(entries: []) { _ in nil }
            factor.record.rowSpill = (1, 1e-8)
            engine.factor = factor
            engine.faults.failingResidualChecks = planted
            var gate = WorkGate(deadline: .none)
            let run = try await engine.run(method: .dual, warmStart: .none, cutoff: 5e7, iterationLimit: 100, gate: &gate)
            #expect(run.status == .cutoff && run.iterations == 1 && run.refactorizations == 1 + planted, "\(run.status)")
            // Without the failure the error stays in the multipliers: the control of the plant.
            #expect((abs(run.y[1]) < 1e-6) == (planted == 1), "\(planted) planted: y_1 is \(run.y[1])")
        }
    }

    /// The factorization `refineResidual` builds lowers the flag, as `refactorize` does.
    @Test func theFactorizationOfTheResidualRefinementLowersTheFlag() async throws {
        var engine = Step6.engine(Step6.covering(1, entry: 1e-8))
        var gate = WorkGate(deadline: .none)
        _ = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: 1, gate: &gate)
        let (before, updates) = (engine.residualCheckDue, engine.factor.updatesSinceRefactor)
        engine.refineResidual()
        let (after, left) = (engine.residualCheckDue, engine.factor.updatesSinceRefactor)
        #expect(before && updates == 1 && !after && left == 0)
    }

    /// Without a planted error the longer stretch between two looks changes no answer: 24
    /// LPs of 110 rows (more than 50 pivots each), rows and columns spread over 8 decades, half of them with every second
    /// row parallel to the one before it to 1e-6, scaled by the engine, with a limit (no refinement),
    /// against the same LP on a factorization built every 25 updates, whose values are checked
    /// twice as often as the base checked them, and against the primal method.
    @Test(arguments: 1...24)
    func theAnswerIsThatOfARunCheckedEvery25Pivots(_ seed: Int) async throws {
        let lp = Step6.scaledModel(UInt64(seed))
        var answers: [SimplexOutcome] = []
        for interval in [100, 25] {
            var engine = Step6.engine(lp, scaling: .geometricEquilibration)
            engine.factor = DenseLUBasis(refactorInterval: interval)
            var gate = WorkGate(deadline: .none)
            answers.append(try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: 2_000, gate: &gate))
            let acceptable = engine.residualIsAcceptable()
            #expect(acceptable, "interval \(interval)")
        }
        let primal = try await DualLoopTests.traced(lp, .primal).outcome
        let scale = max(1, abs(primal.objective))
        print("SPX-01.6 REVIEW SEED \(seed): \(answers.map { "\($0.status) \($0.objective) in \($0.iterations)" }), primal \(primal.status) \(primal.objective)")
        #expect(answers[0].status == .optimal && answers[1].status == .optimal && primal.status == .optimal)
        #expect(answers[0].iterations > 50, "\(answers[0].iterations) iterations")
        #expect(abs(answers[0].objective - answers[1].objective) <= 1e-7 * scale)
        #expect(abs(answers[0].objective - primal.objective) <= 1e-6 * scale)
    }

    /// Two `.optimal` answers of one LP that lie 38 and 50 % apart, and neither is wrong: the
    /// optimum moves that far within the feasibility tolerance. This is what stands behind the
    /// 18 optimal answers of the review's probe that differed from the primal method's by up to
    /// 23 %. The difference is not between the methods: a run with an iteration limit (as a
    /// node has) ends on a basis optimal at 1e-7, by either method, and a whole solve goes on
    /// at 1e-10 (`refine`) and says so in a warning.
    ///
    /// The LPs: minimize x + 2y with x + y = 1, x + (1 + 1e-9)·y = 1 + 1e-9, whose one point is
    /// (0, 1) and which (1, 0) misses by 1e-9; and the smallest found of the probe's family (4
    /// rows, two pairs parallel to 1e-9). Measured with compensated sums on the problem as
    /// given: every row and bound of both points holds to 1e-7·max(1, Σ|a_ij·x_j|), the
    /// multipliers have the right signs and the reported reduced costs, and each answer's gap
    /// is closed. For any x and any multipliers y with the right signs c·x ≥ D(y) − Σ|y_i|·miss_i:
    /// with the whole solve's multipliers (up to 3e8) the misses of the other point are worth
    /// the whole difference, and misses of the size of the tolerance would be worth more.
    @Test(arguments: [0, 1])
    func twoOptimalAnswersDifferByNoMoreThanTheirMissedRowsAreWorth(_ which: Int) async throws {
        let lp = Step6.illPosed(which)
        let whole = try await Simplex().solve(lp, context: SolveContext())
        let point = try #require(whole.primal), multipliers = try #require(whole.dual)
        let best = Step6.measure(lp, x: point, y: multipliers, d: whole.reducedCosts, at: multipliers)
        #expect(whole.status == .optimal && best.holds, "\(whole.status), \(best)")
        #expect(whole.warnings.contains { $0.contains("optimal only within the tolerances") }, "\(whole.warnings)")
        for method in [Simplex.Method.dual, .primal] {
            var engine = Simplex(method, presolve: false).makeEngine(for: lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            let run = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: 1_200, gate: &gate)
            let other = Step6.measure(lp, x: run.x, y: run.y, d: Array(run.d[0..<lp.n]), at: multipliers)
            let difference = best.objective - other.objective
            print("SPX-01.6 REVIEW ILL-POSED \(which) \(method): \(other.objective) and \(best.objective), worth of the misses \(other.worth), of the tolerance \(best.allowed); \(other); \(best)")
            #expect(run.status == .optimal && other.holds, "\(run.status), \(other)")
            #expect(difference > 0.3 * best.objective, "\(difference)")
            #expect(difference <= other.worth + 1e-6 * best.objective, "\(difference), worth \(other.worth)")
            #expect(difference < best.allowed, "\(difference), \(best.allowed)")
        }
    }
}
