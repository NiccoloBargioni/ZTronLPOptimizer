// Repair of §13.17 item 76 (a), (b), (c) and 78 (b): what the doubleton equations may cost the
// columns they remove. Every guard has two tests: one that healthy input passes it, one that the
// defect it is there for is gone. The reviews' own tests of the defects are in
// `ReviewMPR03Step4Tests.swift` to `ReviewMPR03Step6Tests.swift` and
// `ReviewMPR04Step4SolveTests.swift` (the Simplex target).
//
// The error analysis is `verification/lean/DoubletonErrors.lean` (E1 to E9).

import Foundation
import Testing
@testable import ZTronLPCore          // `PresolveWorkspace` is internal
import ZTronLPTestSupport

@Suite struct DoubletonRepairTests {
    typealias Rules = Presolve.Options.Rules

    static func workspace(_ lp: CompiledLP) -> PresolveWorkspace { PresolveMILPTests.doubletonWorkspace(lp) }

    /// `x_i − ratio·x_{i+1} = 1 − ratio` for i in 0..<length, every x in [0, 100], minimize
    /// `sign·x_0`: every x at 1 is a point, and an error of the last column is |ratio|^length
    /// of the first.
    static func chain(_ ratio: Double, _ length: Int, sign: Double = 1) -> CompiledLP {
        let shift = 1 - ratio
        var entries: [(row: Int, col: Int, value: Double)] = []
        for i in 0..<length {
            entries.append((i, i, 1))
            entries.append((i, i + 1, -ratio))
        }
        var c = [Double](repeating: 0, count: length + 1)
        c[0] = sign
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: length, cols: length + 1, entries), c: c, c0: 0, sense: .minimize,
            xl: [Double](repeating: 0, count: length + 1), xu: [Double](repeating: 100, count: length + 1),
            rl: [Double](repeating: shift, count: length), ru: [Double](repeating: shift, count: length),
            integerColumns: [], names: nil)
    }

    /// By how much the columns the rule removed are outside the bounds of `lp` when every
    /// column that is left stands at `place` of its box (0 the lower end, 1 the upper).
    static func removedMiss(_ lp: CompiledLP, _ ws: PresolveWorkspace, at place: Double) -> Double {
        let pre = ws.assemble()
        let point = (0..<pre.reduced.n).map { k in
            let (lower, upper) = (pre.reduced.xl[k], pre.reduced.xu[k])
            return place == 0 ? lower : place == 1 ? upper : lower + place * (upper - lower)
        }
        let full = pre.expandPrimal(point)
        var worst = 0.0
        for j in 0..<lp.n where !ws.columnActive[j] {
            worst = Swift.max(worst, lp.xl[j] - full[j], full[j] - lp.xu[j])
        }
        return worst
    }

    // MARK: (a) The factor of a chain

    /// Healthy: chains are still reduced. What ends a stretch is the 1e8 limit on a row's
    /// entries (after 8 decimal digits of ratios: 8 equations of ratio 10, 4 of ratio 100);
    /// its equation stays, and a new stretch begins at the next row.
    @Test(arguments: [1.0, -1, 1.5, 2, 3, 5, 10, -10, 100, 0.5, 0.1, -0.1, 0.01])
    func aChainIsStillReduced(ratio: Double) {
        for length in [1, 2, 5, 10, 20] {
            var ws = Self.workspace(Self.chain(ratio, length))
            #expect(ws.doubletonEquations() == nil)
            let taken = ws.statistics.fired(.doubletonEquations)
            let decades = abs(log10(abs(ratio)))
            let stretches = decades == 0 ? 0 : (Double(length) * decades / 8).rounded(.down)
            #expect(Double(taken) >= Double(length) - stretches, "ratio \(ratio), \(length) equations: \(taken) taken")
            // The numbers the header of the rule gives.
            if ratio == 10 && length == 20 { #expect(taken == 18, "\(taken)") }
        }
    }

    /// The defect: the factor of a chain is the product of its ratios (`E3_product`), and
    /// 1e-16 of the twentieth column was 690 of the first. No column that is left in a row
    /// carries more than the order of the roles allows (one that is in no row any more is
    /// put exactly on a bound, whatever it carries), and what is removed is inside its bounds
    /// wherever the columns left stand in their boxes.
    @Test(arguments: [2.0, 3, 5, 10, -10, 100, 0.5, 0.1, -0.1, 0.01])
    func theFactorOfAChainStaysWithinTheLimit(ratio: Double) {
        for length in [5, 10, 20, 30] {
            for sign in [1.0, -1] {
                let lp = Self.chain(ratio, length, sign: sign)
                var ws = Self.workspace(lp)
                #expect(ws.doubletonEquations() == nil)
                let growth = ws.doubletonLoads.filter { ws.columnCount[$0.key] > 0 }.values.map(\.growth).max() ?? 1
                #expect(growth <= CoreConstants.doubletonOrderGrowth, "ratio \(ratio), \(length) equations: \(growth)")
                for place in [0.0, 1] {
                    let miss = Self.removedMiss(lp, ws, at: place)
                    #expect(miss <= 1e-7, "ratio \(ratio), \(length) equations, end \(place): \(miss)")
                }
            }
        }
    }

    // MARK: The ends of a continuous column

    /// Healthy: where every step is exact in doubles the ends are the exact ones, to the bit,
    /// however long the chain: nothing is widened for a rounding that did not happen.
    /// `x_i = 2^i·s`: x_0 ≤ 1 and x_5 ≤ 1024 give the ends of s.
    @Test func anExactChainKeepsItsExactEnds() {
        let length = 6
        var entries: [(row: Int, col: Int, value: Double)] = []
        for i in 0..<length {
            entries.append((i, i, 1))
            entries.append((i, i + 1, -0.5))
        }
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: length, cols: length + 1, entries), c: [1, 0, 0, 0, 0, 0, 0], c0: 0,
            sense: .minimize, xl: [0.25, 0, 0, 0, 0, 0, 0], xu: [1, 1e3, 1e3, 1e3, 1e3, 1e3, 1e3],
            rl: [Double](repeating: 0, count: length), ru: [Double](repeating: 0, count: length),
            integerColumns: [], names: nil)
        var ws = Self.workspace(lp)
        #expect(ws.doubletonEquations() == nil)
        #expect(ws.statistics.fired(.doubletonEquations) == length)
        // x_6 = 64·x_0 in [16, 64].
        #expect(ws.xl[length] == 16 && ws.xu[length] == 64)
        #expect(ws.doubletonLoads[length]?.lowerRounding == 0 && ws.doubletonLoads[length]?.upperRounding == 0)
    }

    /// The defect: the end of x_1 that a rounded row gives lay inside the one the data mean,
    /// and cut off points. `0.1·f + x + 0.001·y = b` with f fixed: taking f out rounds the
    /// row's bound by 6.85e-9 (`rlRounding`), which is 6.85e-6 of y. Both ends of y now lie
    /// outside the exact ones, by no more than that twice.
    @Test func anEndOfARoundedRowGoesOutward() throws {
        let fixed = 1_234_567_890.0
        let b = 0.1 * fixed + 5
        let lp = denseLP(
            rows: [[0.1, 1, 0.001]], rl: [b], ru: [b], c: [0, 1, 1], xl: [fixed, 1, 0], xu: [fixed, 4, 1e5])
        var ws = Self.workspace(lp)
        #expect(ws.fixedColumns() == nil)
        let rounding = ws.rlRounding[0]
        #expect(rounding >= 6.8e-9)
        let role = PresolveWorkspace.Doubleton(
            row: 0, removed: 1, kept: 2, removedCoefficient: 1, keptCoefficient: 0.001, rhs: ws.rl[0],
            constant: ws.rl[0], ratio: 0.001, integral: false)
        let box = try #require(ws.doubletonBounds(role))
        // b − 0.1·f exactly: the working bound less what the product rounded away.
        let product = 0.1 * fixed
        let remainder = (-product).addingProduct(0.1, fixed)
        #expect(ws.rl[0] == b - product)
        let exactLower = (1 - remainder) / 0.001 + (ws.rl[0] - 5) / 0.001
        let exactUpper = (4 - remainder) / 0.001 + (ws.rl[0] - 5) / 0.001
        #expect(box.lowerFromRemoved && box.upperFromRemoved)
        #expect(box.lower <= exactLower && box.lower >= exactLower - 2.1 * rounding / 0.001, "\(box.lower), \(exactLower)")
        #expect(box.upper >= exactUpper && box.upper <= exactUpper + 2.1 * rounding / 0.001, "\(box.upper), \(exactUpper)")
    }

    /// The defect: with a large right-hand side the end of x_1, rounded to a double, puts x_0
    /// 7.6e-7 above its bound, and nothing looks at x_0 again. Such a row is not taken in
    /// that role (`x0 + x1 = 1e10`, x0 in [0.2, 0.7]; the ratio is 1, so nothing else of the
    /// rule has a reason to refuse it).
    @Test func anEndThatThrowsTheRemovedColumnOutOfItsBoxIsNotTaken() {
        let ws = Self.workspace(PresolveMILPTests.pairModel(1, 1, 1e10, others1: 1, box0: (0.2, 0.7), box1: (0, 2e10)))
        let role = PresolveWorkspace.Doubleton(
            row: 0, removed: 0, kept: 1, removedCoefficient: 1, keptCoefficient: 1, rhs: 1e10, constant: 1e10, ratio: 1,
            integral: false)
        #expect(role.removedValue(at: 1e10 - 0.7) - 0.7 > 7e-7, "the model has the defect")
        var copy = ws
        var work = 0
        #expect(copy.substitute(doubleton: role, work: &work) == .refused(.precision))
        #expect(PresolveMILPTests.state(copy) == PresolveMILPTests.state(ws), "a refusal changes nothing")
    }

    /// Healthy: the same with a right-hand side of 1e9: x_0 misses by 4.8e-8, within the
    /// tolerance, and the row is taken; what it misses is remembered.
    @Test func aMissWithinTheToleranceIsNoReasonToRefuse() throws {
        var ws = Self.workspace(PresolveMILPTests.pairModel(1, 1, 1e9, others1: 1, box0: (0.2, 0.7), box1: (0, 2e10)))
        let role = PresolveWorkspace.Doubleton(
            row: 0, removed: 0, kept: 1, removedCoefficient: 1, keptCoefficient: 1, rhs: 1e9, constant: 1e9, ratio: 1,
            integral: false)
        var work = 0
        #expect(ws.substitute(doubleton: role, work: &work) == .substituted)
        let load = try #require(ws.doubletonLoads[1])
        #expect(load.growth == 1 && load.miss > 4e-8 && load.miss < 5e-8, "\(load)")
        // From here on that column may take the columns behind it out by what is left.
        #expect(ws.allowedMiss(column: 1, at: 1e9) == 1e-7 - load.miss)
    }

    // MARK: The factor of a column that stays in a row

    /// One pair `x0 + ratio·x1 = rhs`, x0 to leave, with `others` further rows of x1.
    static func pair(
        _ ratio: Double, rhs: Double = 0, others: Int = 1, integer: Bool = false, box0: (Double, Double),
        box1: (Double, Double)
    ) -> (PresolveWorkspace, PresolveWorkspace.Doubleton) {
        (
            workspace(
                PresolveMILPTests.pairModel(
                    1, ratio, rhs, integer: integer ? [1] : [], others1: others, box0: box0, box1: box1)),
            PresolveWorkspace.Doubleton(
                row: 0, removed: 0, kept: 1, removedCoefficient: 1, keptCoefficient: ratio, rhs: rhs, constant: rhs,
                ratio: ratio, integral: false)
        )
    }

    /// The defect: the bound of a column that stands for others is worth its factor. Behind a
    /// factor of 1e6 an engine's 1e-7 is 0.1 of the column that left, and no row and no bound
    /// says so any more. Where the column that stays is in a row, and its box is so narrow
    /// that the tolerance is a good part of it (x0 in [0, 1] is 1e-6 of x1) or has one end
    /// only, the pair is not taken in that role.
    @Test func aColumnInARowDoesNotCarryMoreThanTheLimit() {
        let limit = CoreConstants.doubletonGrowthLimit
        for (ratio, box0, box1) in [
            (1e6, (0.0, 1.0), (-5.0, 5.0)), (-1e6, (0, 1), (-5, 5)), (2 * limit, (0, 1), (-5, 5)),
            (1e6, (-inf, 0), (-inf, inf)), (-2 * limit, (0, inf), (0, inf)),
        ] {
            let (ws, role) = Self.pair(ratio, box0: box0, box1: box1)
            var copy = ws
            var work = 0
            #expect(copy.substitute(doubleton: role, work: &work) == .refused(.precision), "ratio \(ratio), \(box0)")
            #expect(PresolveMILPTests.state(copy) == PresolveMILPTests.state(ws), "a refusal changes nothing")
        }
    }

    /// Healthy: up to the limit it is taken; and behind any factor where the box of x1 stays
    /// wide (x0 has a range of its size then), is one value or has no end, where x1 is in
    /// no row any more (it is put on a bound, exactly), and where it is an integer column
    /// (it is whole in every point that is expanded).
    @Test func aFactorThatIsWorthNothingIsNoReasonToRefuse() {
        let limit = CoreConstants.doubletonGrowthLimit
        for (ratio, others, integer, box0, box1) in [
            (limit, 1, false, (0.0, 1.0), (-5.0, 5.0)), (-limit, 1, false, (0, inf), (0, inf)),
            (1e6, 1, false, (-5e6, 0), (0, 5)), (-1e7, 1, false, (0, 1e7 / limit), (0, 5)), (1e6, 1, false, (-inf, inf), (-inf, inf)),
            (1e6, 1, false, (-1e6, 2e6), (1, 1)), (1e6, 0, false, (0, 1), (-5, 5)), (-1e7, 0, false, (0, inf), (0, inf)),
            (1e6, 1, true, (-1e7, 1), (-5, 5)),
        ] {
            var (ws, role) = Self.pair(ratio, others: others, integer: integer, box0: box0, box1: box1)
            var work = 0
            #expect(ws.substitute(doubleton: role, work: &work) == .substituted, "ratio \(ratio), \(box0), \(box1), \(others)")
            #expect(ws.doubletonLoads[1]?.growth == (integer ? 1 : abs(ratio)))
        }
    }

    // MARK: The other column, with more entries

    /// `x0 + ratio·x1 = 10`, x0 in two other rows and x1 in `others`, each with a third column.
    static func longColumn(_ ratio: Double, others: Int) -> CompiledLP {
        var rows: [[Double]] = [[1, ratio, 0]]
        for r in 0..<Swift.max(2, others) { rows.append([r < 2 ? 1 : 0, r < others ? 1 : 0, 1]) }
        let m = rows.count
        return denseLP(
            rows: rows, rl: [10] + [Double](repeating: -inf, count: m - 1), ru: [10] + [Double](repeating: 30, count: m - 1),
            c: [1, 1, -1], xl: [0, 0, 0], xu: [10, 10, 10])
    }

    /// Healthy: a pair is not lost because the column that makes no error grow has more than
    /// `doubletonMaxColumn` entries. It leaves with up to `doubletonLongestColumn` where the
    /// row's order would let an error grow, and the matrix gets no entry more: each of its
    /// entries is replaced by one of the other column. Where nothing grows the row's order
    /// and its limit stand as they were.
    @Test func aLongerColumnLeavesWhereTheShortOneWouldLetAnErrorGrow() throws {
        let long = CoreConstants.doubletonLongestColumn
        for others in [5, long] {
            let lp = Self.longColumn(10, others: others)
            var ws = Self.workspace(lp)
            #expect(try #require(ws.doubleton(row: 0)).removed == 1, "\(others) other entries")
            #expect(ws.doubletonEquations() == nil && ws.columnActive == [true, false, true])
            #expect(ws.assemble().reduced.a.nnz <= lp.a.nnz - 2, "\(others): \(ws.assemble().reduced.a.nnz) of \(lp.a.nnz)")
            #expect(ws.doubletonLoads[0]?.growth == 1)
        }
        // A ratio the order allows: x0 leaves, and x1 is no role with five entries.
        let ws = Self.workspace(Self.longColumn(CoreConstants.doubletonOrderGrowth, others: 5))
        let roles = ws.doubletonRoles(row: 0)
        #expect(roles.first?.removed == 0 && roles.second == nil)
    }

    /// The defect that the limit is there for: reading a row that a substitution edited walks
    /// the overlay of its columns, so a column of many thousand entries costs the square of
    /// that. One entry above the limit it stays: behind a ratio of 10 the short column
    /// leaves for it, behind one above `doubletonGrowthLimit` neither does.
    @Test func aColumnAboveTheLimitDoesNotLeave() {
        let long = CoreConstants.doubletonLongestColumn
        var ws = Self.workspace(Self.longColumn(10, others: long + 1))
        #expect(ws.doubletonRoles(row: 0).second == nil && ws.doubleton(row: 0)?.removed == 0)
        #expect(ws.doubletonEquations() == nil && ws.columnActive == [false, true, true])
        // (x1 is in [0, 0.25] behind 40: too narrow for the exemption of a wide box.)
        var stays = Self.workspace(Self.longColumn(20 * CoreConstants.doubletonGrowthLimit, others: long + 1))
        #expect(stays.doubletonEquations() == nil && stays.columnActive == [true, true, true] && stays.steps.isEmpty)
    }

    // MARK: A column that no double can place

    /// The defect: of `x + 8e7·y = 1.818e11 + 9` with x in [0, 9] the doubles y are 3.6e-5
    /// of x apart. The bounds of x are met at both ends, and between them x cannot be put
    /// where another row or the cost wants it: optima were off by up to 4e-4.
    @Test func aColumnTooCoarseToPlaceStays() {
        let b = 181_800_000_009.0
        let ws = Self.workspace(PresolveMILPTests.pairModel(1, 8e7, b, others1: 1, box0: (0, 9), box1: (0, 4550)))
        let role = PresolveWorkspace.Doubleton(
            row: 0, removed: 0, kept: 1, removedCoefficient: 1, keptCoefficient: 8e7, rhs: b, constant: b, ratio: 8e7,
            integral: false)
        #expect(8e7 * (b / 8e7).ulp > 3e-5)
        var copy = ws
        var work = 0
        #expect(copy.substitute(doubleton: role, work: &work) == .refused(.precision))
        #expect(PresolveMILPTests.state(copy) == PresolveMILPTests.state(ws), "a refusal changes nothing")
    }

    /// Healthy: the same places are nothing to a column of its size (x in [0, 1e9], whose
    /// own last place is 1.2e-7), and to one without a bound.
    @Test func aLargeOrFreeColumnLeavesThoughItsPlacesAreCoarse() {
        for box in [(0.0, 1e9), (-inf, inf)] {
            var ws = Self.workspace(PresolveMILPTests.pairModel(1, 1e9, 5e9, others1: 1, box0: box, box1: (0, 5)))
            let role = PresolveWorkspace.Doubleton(
                row: 0, removed: 0, kept: 1, removedCoefficient: 1, keptCoefficient: 1e9, rhs: 5e9, constant: 5e9,
                ratio: 1e9, integral: false)
            var work = 0
            #expect(ws.substitute(doubleton: role, work: &work) == .substituted, "\(box)")
        }
    }

    // MARK: (b) The whole ends of an integer column

    /// The defect, both ways round: a snap in the units of the integer column let x out of
    /// its bounds at a large ratio (`E5_snap_too_loose`) and cut off a point the data mean
    /// at a small one (`E5_snap_too_tight`).
    @Test func aWholeEndIsJudgedByWhatTheRemovedColumnMisses() throws {
        // x + 1e6·z = 1e6, x in [5e-4, 1e6], z binary: the end 0.9999999995 is not 1.
        let loose = Self.workspace(
            PresolveMILPTests.pairModel(1, 1e6, 1e6, integer: [1], box0: (5e-4, 1e6), box1: (0, 1)))
        let mixed = try #require(loose.doubleton(row: 0))
        let box = try #require(loose.doubletonBounds(mixed))
        #expect(box.lower == 0 && box.upper == 0, "\(box)")
        // x + 0.01·y = 1,000,000.03 with x ≤ 1,000,000.00: y = 3 is meant, the end as computed
        // is 3.0000000…, and x misses its bound by 1e-10 there.
        let upper = 1_000_000.0
        let b = 1_000_000.03
        let tight = Self.workspace(PresolveMILPTests.pairModel(1, 0.01, b, integer: [1], box0: (0, upper), box1: (0, 9)))
        let cents = try #require(tight.doubleton(row: 0))
        #expect((b - upper) / 0.01 > 3 + 1e-9, "the model has the defect: \((b - upper) / 0.01)")
        #expect(try #require(tight.doubletonBounds(cents)).lower == 3)
    }

    /// Healthy: an end that is a whole number, exactly or to a rounding, is that number, and
    /// one that is clearly none is rounded inward.
    @Test func aWholeEndWithinRoundingIsTaken() throws {
        for (b, lower, upper) in [(0.7, 0.0, 7.0), (0.75, 0, 7), (6, 10, 60)] {
            // x + 0.1·y = b, x in [0, 5].
            let ws = Self.workspace(PresolveMILPTests.pairModel(1, 0.1, b, integer: [1], box0: (0, 5), box1: (0, 100)))
            let found = try #require(ws.doubleton(row: 0))
            let box = try #require(ws.doubletonBounds(found))
            #expect(box.lower == lower && box.upper == upper, "b \(b): \(box)")
        }
    }

    // MARK: (b) Ends that cross

    /// The defect: `x + 1e6·y = 999999.95`, x in [0, 1], y in [1, 2]: the end 0.99999995
    /// crosses y ≥ 1 by 5e-8, within the tolerance of y, and the midpoint put x at −0.025.
    /// On the end y misses 5e-8 and x nothing: the end is taken.
    @Test func crossedEndsAreSettledWhereTheMissIsLeast() throws {
        var ws = Self.workspace(PresolveMILPTests.pairModel(1, 1e6, 999_999.95, box0: (0, 1), box1: (1, 2)))
        let role = PresolveWorkspace.Doubleton(
            row: 0, removed: 0, kept: 1, removedCoefficient: 1, keptCoefficient: 1e6, rhs: 999_999.95,
            constant: 999_999.95, ratio: 1e6, integral: false)
        let bounds = try #require(ws.doubletonBounds(role))
        #expect(bounds.lower > bounds.upper)
        #expect(ws.moveBounds(role, to: bounds) == nil)
        #expect(ws.xl[1] == ws.xu[1] && ws.xl[1] == bounds.upper)
        #expect(abs(role.removedValue(at: ws.xl[1])) <= 1e-9)
    }

    /// Healthy: ends that cross within what the two columns may miss are still no
    /// contradiction, whichever of the two is the more sensitive; and beside a ratio of ±1
    /// the point is still in the middle.
    @Test func crossedEndsWithinTheToleranceAreNoContradiction() throws {
        for (a1, b, box1) in [(1.0, 1 - 5e-8, (1.0, 2.0)), (1e-3, 1e-3 - 5e-8, (1.0, 2.0)), (-1, -1 + 5e-8, (1.0, 2.0))] {
            let box0 = a1 > 0 ? (0.0, 1.0) : (-1.0, 0.0)
            var ws = Self.workspace(PresolveMILPTests.pairModel(1, a1, b, box0: box0, box1: box1))
            let role = PresolveWorkspace.Doubleton(
                row: 0, removed: 0, kept: 1, removedCoefficient: 1, keptCoefficient: a1, rhs: b, constant: b, ratio: a1,
                integral: false)
            let bounds = try #require(ws.doubletonBounds(role))
            #expect(bounds.lower > bounds.upper, "a1 \(a1): \(bounds)")
            #expect(ws.moveBounds(role, to: bounds) == nil, "a1 \(a1)")
            let x = role.removedValue(at: ws.xl[1])
            #expect(ws.xl[1] == ws.xu[1] && abs(ws.xl[1] - 1) <= 1e-7, "a1 \(a1): \(ws.xl[1])")
            #expect(x >= box0.0 - 1e-7 && x <= box0.1 + 1e-7, "a1 \(a1): x = \(x)")
            if abs(a1) == 1 { #expect(ws.xl[1] == 0.5 * (bounds.lower + bounds.upper)) }
        }
    }

    /// Healthy: a crossing beyond the tolerances and the rounding is still said to be one.
    @Test func aContradictionOfTheTwoBoxesIsStillFound() throws {
        // x + 2·y = 1 with y ≥ 1 and x ≥ 0: by 1. And by 1e-6, ten times what may be missed.
        for (b, box1) in [(1.0, (1.0, 2.0)), (2 - 4e-6, (1.0, 2.0))] {
            var ws = Self.workspace(PresolveMILPTests.pairModel(1, 2, b, box0: (0, 1), box1: box1))
            #expect(ws.doubletonEquations() != nil, "b \(b)")
        }
    }

    // MARK: (b) The digits of another row

    /// The defect: `x0 + x2 ≤ 10.3` with x0 = 1e10 − x1 becomes `−x1 + x2 ≤ −9999999989.7`,
    /// whose last place is worth 1.9e-6 (`E8_shift`). The row says 10.3, not that.
    @Test func aShiftThatWouldLoseTheRowsDigitsIsRefused() {
        let ws = Self.workspace(
            denseLP(
                rows: [[1, 1, 0], [1, 0, 1], [0, 1, 1], [0, 1, -1]], rl: [1e10, -inf, 1, 0], ru: [1e10, 10.3, inf, inf],
                c: [0, 0, -1], xl: [0, 0, 0], xu: [20, 1e10, 5]))
        let role = PresolveWorkspace.Doubleton(
            row: 0, removed: 0, kept: 1, removedCoefficient: 1, keptCoefficient: 1, rhs: 1e10, constant: 1e10, ratio: 1,
            integral: false)
        var copy = ws
        var work = 0
        #expect(copy.substitute(doubleton: role, work: &work) == .refused(.precision))
        #expect(PresolveMILPTests.state(copy) == PresolveMILPTests.state(ws), "a refusal changes nothing")
    }

    /// Healthy: the same shift where the row has no more digits to lose: its own bound is of
    /// that size, or the shift is exact, or it is a smaller one.
    @Test func aShiftThatKeepsTheRowsDigitsIsMade() {
        for (b, side) in [(1e10, 1e10 + 0.3), (1e10, 10.5), (1e6, 10.3)] {
            var ws = Self.workspace(
                denseLP(
                    rows: [[1, 1, 0], [1, 0, 1], [0, 1, 1], [0, 1, -1]], rl: [b, -inf, 1, 0], ru: [b, side, inf, inf],
                    c: [0, 0, -1], xl: [0, 0, 0], xu: [20, b, 5]))
            let role = PresolveWorkspace.Doubleton(
                row: 0, removed: 0, kept: 1, removedCoefficient: 1, keptCoefficient: 1, rhs: b, constant: b, ratio: 1,
                integral: false)
            var work = 0
            #expect(ws.substitute(doubleton: role, work: &work) == .substituted, "b \(b), side \(side)")
        }
    }

    // MARK: (c) The 1e8 limit

    /// Healthy: a row that the model gives with a big M of 1e9 is written back with the same
    /// spread, and the substitution is made.
    @Test(arguments: [1.0, -1, 0.5, 2])
    func aRowThatSpansNoMoreThanBeforeIsRewritten(ratio: Double) {
        var ws = Self.workspace(
            denseLP(
                rows: [[1, ratio, 0, 0], [1, 0, 1, -1e9], [0, 1, 1, 0], [0, 1, -1, 0]], rl: [3, -inf, 1, -inf],
                ru: [3, 0, inf, 9], c: [1, 1, 1, 1], xl: [0, -10, 0, 0], xu: [10, 10, 10, 1], integer: [3]))
        let role = PresolveWorkspace.Doubleton(
            row: 0, removed: 0, kept: 1, removedCoefficient: 1, keptCoefficient: ratio, rhs: 3, constant: 3, ratio: ratio,
            integral: false)
        var work = 0
        // (With q = 0.5 the row spans 2e9: more than the 1e9 before, and above 1e8.)
        #expect(
            ws.substitute(doubleton: role, work: &work)
                == (abs(ratio) < 1 ? .refused(.coefficientRatio(row: 1)) : .substituted), "ratio \(ratio)")
    }

    /// The defect the limit is there for is still refused: a row of 1 and 1 that would span
    /// 1e9.
    @Test func aRowThatWouldSpanMoreIsRefused() {
        var ws = Self.workspace(PresolveMILPTests.substitutionModel(1e9, 1.5e9))
        let role = PresolveWorkspace.Doubleton(
            row: 0, removed: 0, kept: 1, removedCoefficient: 1, keptCoefficient: 1e9, rhs: 1.5e9, constant: 1.5e9,
            ratio: 1e9, integral: false)
        var work = 0
        #expect(ws.substitute(doubleton: role, work: &work) == .refused(.coefficientRatio(row: 1)))
    }

    // MARK: (c) Whole pairs in decimals

    /// Healthy: `0.3·x − 0.6·y = 0.9` is x = 3 + 2·y, whole, whatever the boxes.
    @Test func aPairInTenthsIsWholeOverAWideBox() throws {
        for box in [(0.0, 10.0), (0, 1e6), (0, inf)] {
            let ws = Self.workspace(PresolveMILPTests.pairModel(0.3, -0.6, 0.9, integer: [0, 1], box0: box, box1: box))
            let found = try #require(ws.doubleton(row: 0), "\(box)")
            #expect(found.integral && found.ratio.rounded() == found.ratio)
        }
    }

    /// The defect the test is there for: a ratio that is off a whole number by more than its
    /// data can explain misses the row as x_k grows (`D8_distance`), and is refused over a
    /// wide box.
    @Test func aPairOffTheWholeNumbersIsRefusedOverAWideBox() {
        let ws = Self.workspace(
            PresolveMILPTests.pairModel(0.3, -0.6 * (1 + 1e-10), 0.9, integer: [0, 1], box0: (0, inf), box1: (0, inf)))
        #expect(ws.doubleton(row: 0) == nil)
    }

    // MARK: The rules that may take a column out of its bounds

    /// A chain of two, and then a singleton row that puts the column left up to 1e-7 beyond
    /// its bound. For a column that stands for no other the row's value is taken, as before
    /// (healthy); where it stands for one with a ratio of 100, 9e-8 of it would be 9e-6 of
    /// that one, and the value is moved back into the box (the defect).
    @Test func aSingletonRowDoesNotTakeALoadedColumnOutOfItsBox() {
        func value(ratio: Double, loaded: Bool) -> (PresolveWorkspace, String?) {
            // x0 + ratio·x1 = 50·ratio, x0 in [0, 1e3·ratio], x1 in [0, 100]; row 1: x1 = 50 + 9e-8.
            let lp = denseLP(
                rows: [[1, ratio, 0], [0, 1, 0], [0, 1, 1], [0, 1, -1]], rl: [50 * ratio, 50 + 9e-8, -inf, -inf],
                ru: [50 * ratio, 50 + 9e-8, 1e3, 1e3], c: [1, 1, 1], xl: [0, 0, 0], xu: [1e3 * ratio, 100, 10])
            var ws = Self.workspace(lp)
            if loaded {
                let role = PresolveWorkspace.Doubleton(
                    row: 0, removed: 0, kept: 1, removedCoefficient: 1, keptCoefficient: ratio, rhs: 50 * ratio,
                    constant: 50 * ratio, ratio: ratio, integral: false)
                var work = 0
                #expect(ws.substitute(doubleton: role, work: &work) == .substituted)
                #expect(ws.xu[1] == 50)
            } else {
                ws.setBounds(column: 1, lower: 0, upper: 50)
            }
            let reason = ws.singletonRows()
            return (ws, reason)
        }
        var (alone, reason) = value(ratio: 100, loaded: false)
        #expect(reason == nil && alone.xl[1] == 50 + 9e-8 && alone.xu[1] == 50 + 9e-8)
        (alone, reason) = value(ratio: 100, loaded: true)
        #expect(reason == nil)
        #expect(alone.xl[1] == alone.xu[1] && (alone.xl[1] - 50) * 100 <= 1e-7 * (1 + 1e-9), "\(alone.xl[1] - 50)")
        // The row still holds there: that is what the value may be moved by.
        #expect(abs(alone.xl[1] - (50 + 9e-8)) <= 1e-7)
    }

    /// The midpoint of bounds that another rule crossed within the tolerance: in the middle
    /// for a column that stands for no other (healthy), not outside the box of one that does.
    @Test func theMidpointOfCrossedBoundsStaysInTheBoxOfALoadedColumn() {
        var ws = Self.workspace(PresolveMILPTests.pairModel(1, 100, 5000, others1: 2, box0: (0, 1e5), box1: (0, 100)))
        var alone = ws
        alone.setBounds(column: 1, lower: 50 + 9e-8, upper: 50)
        #expect(alone.normalizeBounds(1) == nil)
        #expect(alone.xl[1] == 0.5 * (50 + 9e-8 + 50) && alone.xu[1] == alone.xl[1])

        let role = PresolveWorkspace.Doubleton(
            row: 0, removed: 0, kept: 1, removedCoefficient: 1, keptCoefficient: 100, rhs: 5000, constant: 5000,
            ratio: 100, integral: false)
        var work = 0
        #expect(ws.substitute(doubleton: role, work: &work) == .substituted)
        #expect(ws.xu[1] == 50 && ws.doubletonLoads[1]?.growth == 100)
        ws.setBounds(column: 1, lower: 50 + 9e-8, upper: 50)
        #expect(ws.normalizeBounds(1) == nil)
        #expect(ws.xl[1] == ws.xu[1] && (ws.xl[1] - 50) * 100 <= 1e-7 * (1 + 1e-9), "\(ws.xl[1] - 50)")
    }

    /// Rule P8 merges columns 1 and 2 (equal but for their boxes) after column 1 took over a
    /// chain: what it carries is the merged column's, with the merged box, and a value inside
    /// that box is left alone (the defect: the old box, [0, 50], would have pulled 55 back
    /// to it). Two columns that carry nothing leave nothing (healthy).
    @Test func aMergeHandsTheLoadOn() {
        for loaded in [true, false] {
            // (Without the first row where nothing is to be carried, and x1 ≤ 50 from the start.)
            let rows: [[Double]] = [[1, 100, 0, 0], [0, 1, 1, 1], [0, 2, 2, -1]]
            let lp = denseLP(
                rows: loaded ? rows : [rows[1], rows[2]], rl: loaded ? [5000, 1, -inf] : [1, -inf],
                ru: loaded ? [5000, 200, 150] : [200, 150], c: [0, 1, 1, 1], xl: [0, 0, 0, 0],
                xu: [1e5, loaded ? 100 : 50, 7, 10])
            var ws = Self.workspace(lp)
            if loaded {
                let role = PresolveWorkspace.Doubleton(
                    row: 0, removed: 0, kept: 1, removedCoefficient: 1, keptCoefficient: 100, rhs: 5000, constant: 5000,
                    ratio: 100, integral: false)
                var work = 0
                #expect(ws.substitute(doubleton: role, work: &work) == .substituted)
            }
            #expect(ws.duplicateColumns() == nil)
            let merges = ws.steps.compactMap { step -> (Int, Int, Double)? in
                if case .mergedColumn(let kept, let removed, let ratio, _, _, _, _) = step { return (kept, removed, ratio) }
                return nil
            }
            #expect(merges.count == 1, "\(ws.steps)")
            guard let (kept, removed, _) = merges.first else { continue }
            #expect(ws.xl[kept] == 0 && ws.xu[kept] == 57 && ws.doubletonLoads[removed] == nil)
            let load = ws.doubletonLoads[kept]
            #expect((load != nil) == loaded)
            if let load { #expect(load.growth == 100 && load.lower == 0 && load.upper == 57) }
            #expect(ws.withinLoad(column: kept, 55) == 55)
        }
    }

    // MARK: The duals and the basis (item 78 (b))

    /// Healthy: a reduced cost above the dual tolerance is the removed column's, however
    /// small the ratio: `x0 + 0.001·x1 = 1`, x1 on the upper end 1000 that x0 ≥ 0 gives it.
    /// At −2e-7 it goes to x0 as 2e-4, which is the dual of that vertex. At −5e-8, which an
    /// engine may leave of a 0, it stays with x1 and is no larger than it was.
    @Test func aReducedCostAboveTheToleranceGoesToTheRemovedColumn() {
        for (cost, y0) in [(-2e-7, -2e-4), (-5e-8, 0.0)] {
            let lp = denseLP(
                rows: [[1, 0.001, 0], [1, 1, 1], [0, 1, -1]], rl: [1, -inf, -3], ru: [1, 1e6, inf], c: [0, cost, 1e4],
                xl: [0, 0, 0], xu: [2, 1e6, inf])
            let (pre, steps) = PresolveTests.doubletonAlone(lp)
            let record = PresolveTests.doubletonSteps(steps).first?.record
            #expect(record?.upperFromRemoved == true && record?.ratio == 0.001)
            #expect(abs(pre.expandPrimal([1000, 0])[0]) <= 1e-12)
            let y = pre.expandDual([0, 0])
            #expect(abs(y[0] - y0) <= 1e-16 && y[1] == 0 && y[2] == 0, "cost \(cost): \(y)")
            let d = lp.reducedCosts(forDuals: y)
            #expect(d[0] >= 0 && abs(d[1]) <= (y0 == 0 ? 5e-8 : 1e-20), "cost \(cost): \(d)")
        }
    }

    /// `x0 + x1 = 4`, x0 in [0, 2], x1 in [0, 3]: x0 ≤ 2 gives x1 the lower end 2, and x0 ≥ 0
    /// gives it none (3 is its own). A basis with x0 on 2 and x1 basic is the one with x1 on
    /// its lower end in the reduced problem. A basis with x0 on 0 has no counterpart there
    /// (x1 would be 4): x1 stays basic, a hint, as before.
    @Test func aBasisOnABoundThatGaveNoEndStaysAHint() {
        let (_, pre) = PresolveTests.fixedCase(cost: 1, box1: (0, 3))
        for (place, expected) in [(BasisStatus.atUpper, BasisStatus.atLower), (.atLower, .basic)] {
            let given = Basis(status: [place, .basic, .atLower, .fixed, .basic], basic: [1, 4])
            #expect(pre.reduceBasis(given).status == [expected, .atLower, .basic], "x0 \(place)")
        }
    }

    // MARK: The other role, and the rule that is not named

    /// A row whose first role is refused is taken in the other one: x0 has the fewer other
    /// entries and would come back 7.6e-7 outside its bound; x1 leaves.
    @Test func theOtherRoleIsTakenWhereTheFirstIsRefused() {
        var ws = Self.workspace(PresolveMILPTests.pairModel(1, 1, 1e10, others1: 1, box0: (0.2, 0.7), box1: (0, 2e10)))
        #expect(ws.doubletonEquations() == nil)
        let steps = PresolveTests.doubletonSteps(ws.steps)
        #expect(steps.count == 1 && steps.first?.removed == 1 && steps.first?.kept == 0)
    }

    /// Without the rule no column carries anything, in the three modes, and the two places
    /// that ask (`singletonRows()`, `normalizeBounds(_:)`) read a value as it is.
    @Test func withoutTheRuleNoColumnCarriesALoad() {
        for mode in [Presolve.Mode.full, .reduceMILP, .boundsOnly] {
            var ws = PresolveMILPTests.overlayWorkspace(
                Self.chain(10, 20), mode: mode, rules: Rules.milp.subtracting(.doubletonEquations))
            _ = ws.runPasses(stop: { false })
            #expect(ws.doubletonLoads.isEmpty && ws.withinLoad(column: 3, 1e300) == 1e300)
        }
    }
}
