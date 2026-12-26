import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// The repair of findings (iii) and (iv) of §13.17 item 79 (a): what the constant of a pooled
/// row pays for. For each repair a test that the defect is gone and one that healthy input is
/// not refused; the reviews' own tests are `ReviewTRE02Step3Tests`, `ReviewTRE02Step7Tests` and
/// `DualProofFindingTests`. The claims are in `verification/lean/RowTolerance.lean`.
@Suite("Dual proofs: the tolerance of a row that is a sum of rows")
struct DualProofRepairTests {
    static let inf = Double.infinity
    static let tau = Tolerances.default.primalFeasibility
    static let roundoff = IncumbentRule.roundoff

    /// The relaxation of row TRE-02.3, before the repair and where nothing else is due.
    static func relaxed(_ constant: Double) -> Double { constant - 1e-9 * (1 + abs(constant)) }

    /// One row over columns with the bounds [0, `upper`], the first `whole` of them integer.
    static func one(
        _ a: [Double], atLeast lower: Double = -inf, atMost upper: Double = inf, bound: Double = 10, whole: Int? = nil
    ) -> CompiledLP {
        NodePropagationTests.problem(
            c: a.map { _ in 0 }, xl: a.map { _ in 0 }, xu: a.map { _ in bound }, integers: (0..<Int32(whole ?? a.count)).map { $0 },
            rows: [(a.enumerated().map { ($0.offset, $0.element) }, lower, upper)])
    }

    // MARK: - Finding (iv): the allowance

    /// By hand. 0.5x + 0.5z ≥ 1 with the multiplier 2 and 3x ≥ 2 with 0.5, x continuous: the
    /// units are 0.5 and 1, the allowance 2·0.5·τ + 0.5·τ = 1.5τ. It scales with the tolerance
    /// it is asked for, it is no part of what the row is (`==`), and `cleaned` takes it from
    /// the constant and leaves none.
    @Test func theAllowanceIsTheSumOfWhatTheRowsAreGiven() {
        let lp = NodePropagationTests.problem(
            c: [0, 0], xl: [0, 0], xu: [10, 10], integers: [1],
            rows: [([(0, 0.5), (1, 0.5)], 1, Self.inf), ([(0, 3)], 2, Self.inf)])
        guard let row = DualProofRow.fromRay([2, 0.5], lp: lp) else {
            Issue.record("no row")
            return
        }
        #expect(row == DualProofRow(columns: [0, 1], coefficients: [2.5, 1], constant: 3, usesCutoff: false, lastActive: 0))
        #expect(abs(row.allowance - 1.5e-7) <= 1e-15, "\(row.allowance)")
        for (tolerance, expected) in [(1e-5, 1.5e-5), (1e-9, 1.5e-9), (0, 0), (-1, 0)] {
            let other = DualProofRow.fromRay([2, 0.5], lp: lp, feasibility: tolerance)
            #expect(other == row && abs((other?.allowance ?? .nan) - expected) <= 1e-15, "\(tolerance): \(other?.allowance ?? .nan)")
        }
        let cleaned = row.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: 2)
        #expect(cleaned?.allowance == 0)
        #expect(abs((cleaned?.constant ?? .nan) - Self.relaxed(3 - 1.5e-7)) <= 1e-15, "\(cleaned?.constant ?? .nan)")
        // The mirrored rows, with negative multipliers: the same.
        let mirrored = NodePropagationTests.problem(
            c: [0, 0], xl: [0, 0], xu: [10, 10], integers: [1],
            rows: [([(0, -0.5), (1, -0.5)], -Self.inf, -1), ([(0, -3)], -Self.inf, -2)])
        let same = DualProofRow.fromRay([-2, -0.5], lp: mirrored)
        #expect(same == row && same?.allowance == row.allowance)
    }

    /// A row of whole numbers over integer columns takes multiples of one number at the points
    /// the rule admits, and what it can be missed by is what the next multiple outside the
    /// bound misses, when the tolerance reaches it: mostly nothing.
    @Test func aRowOfWholeNumbersIsMissedByTheNextMultipleOrNotAtAll() {
        let cases: [(name: String, lp: CompiledLP, y: Double, feasibility: Double, expected: Double)] = [
            ("whole numbers", Self.one([1, 2], atLeast: 3), 1, Self.tau, 0),
            ("a bound a little above a whole number", Self.one([1, 2], atLeast: 3.00000005), 1, Self.tau, 5e-8),
            ("… times its multiplier", Self.one([1, 2], atLeast: 3.00000005), 7, Self.tau, 3.5e-7),
            ("… above it by more than the tolerance", Self.one([1, 2], atLeast: 3.0000002), 1, Self.tau, 0),
            ("… at a larger tolerance", Self.one([1, 2], atLeast: 3.0000002), 1, 1e-6, 2e-7),
            ("a bound a little below", Self.one([1, 2], atLeast: 2.99999995), 1, Self.tau, 0),
            ("the other side", Self.one([1, 2], atMost: 3), -1, Self.tau, 0),
            ("the other side, a little below", Self.one([1, 2], atMost: 2.99999995), -1, Self.tau, 5e-8),
            ("multiples of 2.5", Self.one([2.5, 7.5], atLeast: 5.00000005), 1, Self.tau, 5e-8),
            ("multiples of a thousandth", Self.one([1e-3, -2e-3], atLeast: 2.99999), 1, Self.tau, 0),
            ("multiples of 6 miss a bound of 3", Self.one([12, 18], atLeast: 3), 1, Self.tau, 0),
            // No common step, a continuous column, a column without a bound: the row's tolerance.
            ("a tenth and three tenths", Self.one([0.1, 0.3], atLeast: 0.4), 1, Self.tau, 0.3 * Self.tau),
            ("a continuous column", Self.one([1, 2], atLeast: 3, whole: 1), 1, Self.tau, Self.tau),
            ("a column without a bound", Self.one([1, 2], atLeast: 3, bound: Self.inf), 1, Self.tau, Self.tau),
            ("a row without a term", Self.one([0, 0], atLeast: -1), 1, Self.tau, Self.tau),
        ]
        for (name, lp, y, feasibility, expected) in cases {
            let allowance = DualProofRow.fromRay([y], lp: lp, feasibility: feasibility)?.allowance ?? .nan
            #expect(expected == 0 ? allowance == 0 : abs(allowance - expected) <= 1e-14, "\(name): \(allowance), expected \(expected)")
        }
    }

    /// Finding (iv), healthy input is not refused: on 400 models of whole numbers (random
    /// multipliers over 12 decades) the cleaned row is, to the bit, the one it was before the
    /// repair: 1e-9·(1 + |constant|) off the constant and nothing else.
    @Test func theRowsOfAPureIntegerModelLoseNothing() {
        var rng = SeededGenerator(seed: 79_010)
        var (rows, refused) = (0, 0)
        for seed in 1...400 {
            let lp = seed % 2 == 0 ? DualProofTests.model(seed) : DualProofTests.packing(seed)
            let y = (0..<lp.m).map { i -> Double in
                let size = pow10(rng.uniform(in: -6...6))
                if lp.rl[i].isFinite && lp.ru[i].isFinite { return rng.chance(0.5) ? size : -size }
                return lp.rl[i].isFinite ? size : -size
            }
            guard let row = DualProofRow.fromRay(y, lp: lp) else { continue }
            #expect(row.allowance == 0)
            guard let cleaned = row.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: lp.n) else {
                refused += 1
                continue
            }
            rows += 1
            var before = row.constant
            for (j, a) in zip(row.columns, row.coefficients) where !cleaned.columns.contains(j) {
                before = Cut.loweredBound(before, dropping: a, at: a > 0 ? lp.xu[Int(j)] : lp.xl[Int(j)])
            }
            #expect(cleaned.constant == Self.relaxed(before), "model \(seed)")
        }
        #expect(rows >= 100, "\(rows) rows, \(refused) refused for their span")
    }

    private func pow10(_ exponent: Double) -> Double { exponent < 0 ? 1 / pow10(-exponent) : (0..<Int(exponent)).reduce(1) { p, _ in p * 10 } * (1 + 9 * (exponent - exponent.rounded(.down))) }

    /// A problem, multipliers and a point at the edge of what `IncumbentRule.admits`: every
    /// row is missed by all but a millionth of the rule's own number, τ·u + roundoff·Σ|a·x|, on
    /// the side its multiplier leans on, and every continuous column lies outside the bound
    /// that the largest activity of the summed row reads by all but a millionth of its room.
    struct Edge {
        var lp: CompiledLP
        var y: [Double]
        var x: [Double]
    }

    /// `cancels`: whether the rows may take a column with opposite signs.
    static func edge(_ rng: inout SeededGenerator, size: Double, cancels: Bool) -> Edge {
        let (n, m) = (rng.integer(in: 2...6), rng.integer(in: 1...5))
        let share = 1 - 1e-6
        let integer = (0..<n).map { _ in rng.chance(0.5) }
        var y = (0..<m).map { _ in
            rng.chance(0.5) ? [0.5, 1, 1, 2][rng.integer(in: 0...3)] : rng.uniform(in: 0.1...3)
        }
        var rows = (0..<m).map { _ -> [Double] in
            let unit = [1, 1, 0.1, 1.0 / 3, 1e-3, 100][rng.integer(in: 0...5)]
            return (0..<n).map { _ in
                rng.chance(0.7) ? Double(rng.integer(in: 1...9)) * unit * (rng.chance(0.5) ? 1 : -1) : 0
            }
        }
        if !cancels {
            // Each column with one sign in all rows.
            for j in 0..<n { let sign = rng.chance(0.5) ? 1.0 : -1; for i in 0..<m { rows[i][j] = sign * abs(rows[i][j]) } }
        }
        for i in 0..<m where rng.chance(0.5) {
            y[i] = -y[i]
            rows[i] = rows[i].map { -$0 }
        }
        let p = (0..<n).map { j in (0..<m).reduce(0.0) { $0 + rows[$1][j] * y[$1] } }
        var (x, xl, xu) = ([Double](), [Double](), [Double]())
        for j in 0..<n {
            let bound = (size * rng.uniform(in: -1...1)).rounded()
            let room = integer[j] ? 0 : (tau + roundoff * abs(bound)) * share
            let width = Double(rng.integer(in: 0...3))
            x.append(p[j] >= 0 ? bound + room : bound - room)
            xl.append(p[j] >= 0 ? bound - width : bound)
            xu.append(p[j] >= 0 ? bound : bound + width)
        }
        let model = (0..<m).map { i -> (entries: [(Int, Double)], lower: Double, upper: Double) in
            var (activity, magnitude, largest) = (0.0, 0.0, 0.0)
            for j in 0..<n {
                activity += rows[i][j] * x[j]
                magnitude += abs(rows[i][j] * x[j])
                largest = max(largest, abs(rows[i][j]))
            }
            let miss = (tau * (largest > 0 ? min(1, largest) : 1) + roundoff * magnitude) * share
            let entries = (0..<n).filter { rows[i][$0] != 0 }.map { ($0, rows[i][$0]) }
            return y[i] > 0 ? (entries, activity + miss, inf) : (entries, -inf, activity - miss)
        }
        let lp = NodePropagationTests.problem(
            c: x.map { _ in 0 }, xl: xl, xu: xu, integers: (0..<Int32(n)).filter { integer[Int($0)] }, rows: model)
        return Edge(lp: lp, y: y, x: x)
    }

    /// Whether the propagation of `row` alone over the box of `lp` keeps `x`: the box stays
    /// open and the rule still finds `x` within the bounds.
    static func keeps(_ row: DualProofRow, _ constant: Double, _ x: [Double], on lp: CompiledLP) -> Bool {
        let alone = NodePropagationTests.problem(
            c: lp.c, xl: lp.xl, xu: lp.xu, integers: lp.integerColumns, rows: [([(0, 1)], -inf, inf)])
        var propagator = LinearPropagator(alone)
        guard propagator.tightenExtra(columns: row.columns, coefficients: row.coefficients, atLeast: constant) else { return false }
        let after = NodePropagationTests.problem(
            c: lp.c, xl: propagator.lower, xu: propagator.upper, integers: lp.integerColumns, rows: [([(0, 1)], -inf, inf)])
        return IncumbentRule.admits(x, on: after, feasibility: tau)
    }

    /// Finding (iv), the defect: a point the rule admits is kept by the propagation of the
    /// pooled row, whatever the rows and the multipliers. 6,000 problems with a point at the
    /// edge, values from 1 to 1e6 where columns cancel in the sum and to 1e10 where none does.
    /// Read with the constant it had before, the row loses several hundred of them.
    @Test func theRowKeepsEveryPointTheRuleAdmits() {
        var rng = SeededGenerator(seed: 79_011)
        var (seen, lost, lostBefore) = (0, 0, 0)
        for index in 0..<6_000 {
            let cancels = index % 2 == 0
            let edge = Self.edge(&rng, size: pow10(Double(rng.integer(in: 0...(cancels ? 6 : 10)))), cancels: cancels)
            guard IncumbentRule.admits(edge.x, on: edge.lp, feasibility: Self.tau) else { continue }
            guard let raw = DualProofRow.fromRay(edge.y, lp: edge.lp),
                let row = raw.cleaned(globalLower: edge.lp.xl, globalUpper: edge.lp.xu, n: edge.lp.n)
            else { continue }
            seen += 1
            if !Self.keeps(row, row.constant, edge.x, on: edge.lp) { lost += 1 }
            if !Self.keeps(row, Self.relaxed(raw.constant), edge.x, on: edge.lp) { lostBefore += 1 }
        }
        #expect(seen >= 5_000, "the premise: \(seen) of 6,000 points at the edge are admitted and have a row")
        #expect(lost == 0, "\(lost) of \(seen) points lost")
        #expect(lostBefore >= 300, "\(lostBefore) lost without the allowance")
    }

    /// Finding (iv), the defect in the part of a column that cancels: z1 − z2 − 0.002x ≥ −0.001
    /// and z2 − z1 − 0.002x ≥ −0.001 at z1 = z2 = 1e6 and x = 0.502. Each row is missed by 4e-6,
    /// the rule allows 4.5e-6 for terms of that size, and the sum −0.004x ≥ −0.002 shows none
    /// of them. Two tolerances alone put x ≤ 0.5001. (Beyond `dualProofCancelledReach`:
    /// `DualProofRepairFindingTests.aColumnThatCancelsIsPaidForWhateverItsValues`.)
    @Test func aColumnThatCancelsIsPaidForUpToItsReach() {
        let (s, large) = (1e-3, 1e6)
        let lp = NodePropagationTests.problem(
            c: [-1, 0, 0], xl: [0, 0, 0], xu: [1, large, large], integers: [1, 2],
            rows: [
                ([(1, 1), (2, -1), (0, -2 * s)], -s, Self.inf), ([(2, 1), (1, -1), (0, -2 * s)], -s, Self.inf),
            ])
        let point = [0.502, large, large]
        #expect(IncumbentRule.admits(point, on: lp, feasibility: Self.tau), "the premise: the rule admits the point")
        guard let raw = DualProofRow.fromRay([1, 1], lp: lp),
            let row = raw.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: 3)
        else {
            Issue.record("no row")
            return
        }
        #expect(Self.keeps(row, row.constant, point, on: lp), "\(row), allowance \(raw.allowance)")
        #expect(!Self.keeps(row, Self.relaxed(raw.constant - 2 * Self.tau), point, on: lp), "the premise: two tolerances are not enough")
    }

    /// Finding (iv), healthy input is not refused: a node that the rows of the problem leave no
    /// point by a hundredth closes, although a continuous column makes the allowance count,
    /// and x ≤ 0.5 is still derived to 1e-6 (0.5 + 3τ/0.006 = 0.50005 in thousandths, the
    /// point of the finding).
    @Test func aRowWithAnAllowanceStillClosesItsNode() {
        for (s, least) in [(1.0, 0.5 + 1e-6), (1e-3, 0.50006)] {
            let lp = NodePropagationTests.problem(
                c: [-1, 0, 0, 0], xl: [0, 0, 0, 0], xu: [1, 1000, 1000, 1000], integers: [1, 2, 3],
                rows: [
                    ([(1, 1), (2, -1), (0, -2 * s)], -s, Self.inf), ([(2, 1), (3, -1), (0, -2 * s)], -s, Self.inf),
                    ([(3, 1), (1, -1), (0, -2 * s)], -s, Self.inf),
                ])
            guard let row = DualProofRow.fromRay([1, 1, 1], lp: lp)?.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: 4)
            else {
                Issue.record("no row")
                return
            }
            var propagator = LinearPropagator(lp)
            let open = propagator.tightenExtra(columns: row.columns, coefficients: row.coefficients, atLeast: row.constant)
            #expect(open && propagator.upper[0] <= least && propagator.upper[0] >= 0.5, "x ≤ \(propagator.upper[0])")
            var node = LinearPropagator(lp.applying([BoundChange(column: 0, lower: 0.51, upper: 1)]))
            let holds = node.tightenExtra(columns: row.columns, coefficients: row.coefficients, atLeast: row.constant)
            #expect(!holds, "x ≥ 0.51 is left open at s = \(s)")
        }
    }

    // MARK: - Finding (iii): the rounding of the coefficients

    /// Finding (iii), the defect: a point that satisfies every row exactly satisfies the
    /// cleaned row itself, with no tolerance, whatever its size. 3,000 problems of whole
    /// numbers up to 2e11, multipliers in thirds, sevenths, ninths and elevenths. Row i reads
    /// a·x − t_i ≥ 0 with a column t_i of its own that has the value a·x: every row is at its
    /// bound and the constant of the sum is 0 whatever the size of its terms. The miss is
    /// measured in twice the working precision. With 1e-9·(1 + |constant|) alone a third of the
    /// rows are missed.
    @Test func theCleanedRowHoldsWhereverTheRowsDo() {
        var rng = SeededGenerator(seed: 79_012)
        var (rows, missed, missedBefore, worst, worstBefore) = (0, 0, 0, -Self.inf, -Self.inf)
        for _ in 0..<3_000 {
            let (n, m) = (rng.integer(in: 2...6), rng.integer(in: 2...4))
            let size = pow10(Double(rng.integer(in: 3...9)))
            var x = (0..<n).map { _ in (4 * size * rng.uniform(in: -1...1)).rounded() }
            let y = (0..<m).map { _ in Double(rng.integer(in: 1...9)) / [3, 7, 9, 11][rng.integer(in: 0...3)] }
            var model: [(entries: [(Int, Double)], lower: Double, upper: Double)] = []
            for i in 0..<m {
                let a = (0..<n).map { _ in Double(rng.integer(in: -9...9)) }
                let entries = (0..<n).filter { a[$0] != 0 }.map { ($0, a[$0]) }
                x.append(entries.reduce(0.0) { $0 + $1.1 * x[$1.0] })
                model.append((entries + [(n + i, -1)], 0, Self.inf))
            }
            let lp = NodePropagationTests.problem(
                c: x.map { _ in 0 }, xl: x.map { $0 - 3 }, xu: x.map { $0 + 3 }, integers: (0..<Int32(n + m)).map { $0 },
                rows: model)
            guard IncumbentRule.admits(x, on: lp, feasibility: 0), let raw = DualProofRow.fromRay(y, lp: lp),
                let row = raw.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: lp.n)
            else { continue }
            rows += 1
            let miss = ReviewTRE02Step3.miss(row, at: x)
            worst = max(worst, miss)
            if miss > 0 { missed += 1 }
            var before = row
            before.constant = Self.relaxed(raw.constant)
            let missBefore = ReviewTRE02Step3.miss(before, at: x)
            worstBefore = max(worstBefore, missBefore)
            if missBefore > 0 { missedBefore += 1 }
        }
        #expect(rows >= 2_500, "\(rows) rows")
        #expect(missed == 0, "\(missed) of \(rows) rows missed, by \(worst) at most")
        #expect(missedBefore >= 500 && worstBefore > 1e-6, "\(missedBefore) of \(rows) missed with the old relaxation, by \(worstBefore)")
    }

    /// The defect of (iii) in a term that is dropped: 1e6·x − 0.02w + 5e-7·v ≥ 1e9, x ≤ 0 whole,
    /// v ≤ 2e15. The term of v leaves at its bound, 1e9, and the constant that is left is about
    /// 0: it says nothing of the size of what left. The point x = 0, w = 0.2, v = 2e15 + 4400 has
    /// v within the rule's room for that bound (4441) and misses the row by 1.8e-3 where the
    /// rule allows 2.2e-3. Without the share of the dropped term the row puts w ≤ 1e-5.
    @Test func aDroppedTermIsPaidForAtItsBound() {
        let large = 2e15
        let lp = NodePropagationTests.problem(
            c: [0, 0, 0], xl: [-10, 0, 0], xu: [0, 1, large], integers: [0],
            rows: [([(0, 1e6), (1, -0.02), (2, 5e-7)], 1e9, Self.inf)])
        let point = [0, 0.2, large + 4400]
        #expect(IncumbentRule.admits(point, on: lp, feasibility: Self.tau), "the premise: the rule admits the point")
        guard let raw = DualProofRow.fromRay([1], lp: lp),
            let row = raw.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: 3)
        else {
            Issue.record("no row")
            return
        }
        #expect(row.columns == [0, 1], "the premise: the term of v is dropped")
        #expect(Self.keeps(row, row.constant, point, on: lp), "\(row)")
        let before = Self.relaxed(Cut.loweredBound(raw.constant - raw.allowance, dropping: 5e-7, at: large))
        #expect(!Self.keeps(row, before, point, on: lp), "the premise: the relaxation alone is not enough")
    }

    /// Finding (iii), healthy input is not refused: a column with a very large bound costs the
    /// row at most 2⁻⁵²/roundoff = 1e-4 of its coefficient, whether it stands in the row (x) or
    /// cancels in it (v), and an integer row of terms of 1e9 that a node misses by one unit
    /// closes it.
    @Test func aVeryLargeBoundDoesNotCostTheRowItsStrength() {
        for large in [1e6, 1e12, 1e18] {
            let lp = NodePropagationTests.problem(
                c: [0, 0, 0], xl: [0, 0, 0], xu: [large, large, large], integers: [0, 1],
                rows: [([(0, 1), (2, 1)], 1, Self.inf), ([(1, 1), (2, -1)], 1, Self.inf)])
            let row = DualProofRow.fromRay([1.0 / 3, 1.0 / 3], lp: lp)?.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: 3)
            #expect(row?.columns == [0, 1] && (row?.constant ?? 0) >= 2.0 / 3 - 1e-3, "\(String(describing: row))")
            var node = LinearPropagator(
                lp.applying([BoundChange(column: 0, lower: 0, upper: 1), BoundChange(column: 1, lower: 0, upper: 0)]))
            let holds = node.tightenExtra(
                columns: row?.columns ?? [], coefficients: row?.coefficients ?? [], atLeast: row?.constant ?? 0)
            #expect(!holds, "x + y ≥ 2 leaves x ≤ 1, y ≤ 0 open at \(large)")
        }
        let q = 1e9
        let lp = NodePropagationTests.problem(
            c: [0, 0, 0], xl: [0, 0, 0], xu: [9 * q, 9 * q, 9 * q], integers: [0, 1, 2],
            rows: [([(0, 1), (1, -8)], 0, Self.inf), ([(1, 9), (2, -5)], 0, Self.inf)])
        let row = DualProofRow.fromRay([1.0 / 4, 2.0 / 9], lp: lp)?.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: 3)
        for (upper, open) in [(40 * q / 9, true), (40 * q / 9 - 1, false)] {
            var node = LinearPropagator(
                lp.applying([BoundChange(column: 0, lower: 0, upper: upper.rounded(.up)), BoundChange(column: 2, lower: q, upper: 9 * q)]))
            let holds = node.tightenExtra(
                columns: row?.columns ?? [], coefficients: row?.coefficients ?? [], atLeast: row?.constant ?? 0)
            #expect(holds == open, "A ≤ \(upper.rounded(.up)) with 9A ≥ 40B, B ≥ \(q)")
        }
    }
}
