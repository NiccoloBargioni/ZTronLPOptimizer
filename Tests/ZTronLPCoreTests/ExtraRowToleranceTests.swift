// The tolerance of an extra row (`LinearPropagator.tightenExtra`), repair of findings (i) and (ii)
// of SPECIFICATION-v0.2.md §13.17 item 79 (a), 2026-12-23.

import Foundation
import Testing
import ZTronLPTestSupport
@testable import ZTronLPCore

/// FNV-1a over the bits of the numbers put in, in their order.
private struct Fingerprint {
    private(set) var value: UInt64 = 0xcbf2_9ce4_8422_2325

    mutating func add(_ word: UInt64) {
        for shift in stride(from: UInt64(0), to: 64, by: 8) {
            value = (value ^ ((word >> shift) & 0xff)) &* 0x100_0000_01b3
        }
    }
    mutating func add(_ number: Double) { add(number.bitPattern) }
    mutating func add(_ number: Int) { add(UInt64(bitPattern: Int64(number))) }
}

@Suite("LinearPropagator: the tolerance of an extra row")
struct ExtraRowToleranceTests {
    /// The rows of the matrix are not touched by the repair of the extra ones: the allowance of
    /// every row with and without each of its entries, the bounds each entry implies, `tighten`
    /// row by row and a propagation with a bound set in between, over 600 models and five
    /// feasibility tolerances, hashed bit for bit. The number was read on the code before the
    /// repair.
    @Test func theRowsOfTheMatrixDidNotMoveByOneBit() {
        var rng = SeededGenerator(seed: 79_001)
        var print = Fingerprint()
        var (moved, conflicts) = (0, 0)
        for model in 0..<600 {
            let (n, m) = (rng.integer(in: 2...7), rng.integer(in: 1...6))
            let (point, xl, xu) = Self.box(n, &rng)
            var entries: [(row: Int, col: Int, value: Double)] = []
            var (rl, ru) = ([Double](), [Double]())
            for i in 0..<m {
                var activity = 0.0
                for j in 0..<n where rng.chance(0.6) {
                    let a = Self.coefficient(&rng)
                    entries.append((i, j, a))
                    activity += a * point[j]
                }
                let slack = abs(activity) * Double(rng.integer(in: 0...4)) / 8
                rl.append(rng.chance(0.4) ? -.infinity : activity - slack)
                ru.append(rng.chance(0.4) ? .infinity : activity + slack * 1.000_1)
            }
            var tolerances = Tolerances.default
            tolerances.primalFeasibility = [1e-7, 0, 1e-5, -1e-9, 1e-2][model % 5]
            let lp = CompiledLP(
                a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: [Double](repeating: 0, count: n), xl: xl, xu: xu,
                rl: rl, ru: ru, integerColumns: (0..<Int32(n)).filter { _ in rng.chance(0.5) })
            var propagator = LinearPropagator(lp, tolerances: tolerances)
            for row in 0..<m {
                for side in [true, false] { print.add(propagator.rowAllowance(row: row, atMinimum: side, without: nil)) }
                for entry in lp.aT.range(ofColumn: row) {
                    for side in [true, false] { print.add(propagator.rowAllowance(row: row, atMinimum: side, without: entry)) }
                    let implied = propagator.impliedBounds(row: row, entry: entry)
                    print.add(implied.lower)
                    print.add(implied.upper)
                }
            }
            func addState() {
                for value in propagator.lower + propagator.upper { print.add(value) }
                print.add(propagator.work)
                print.add(propagator.trail.count)
            }
            let start = propagator.mark()
            for row in 0..<m { propagator.tighten(row: row) }
            addState()
            moved += propagator.trail.count
            propagator.undo(to: start)
            for _ in 0..<2 {
                let result = propagator.propagate(workLimit: 400)
                if result != .consistent && result != .limit { conflicts += 1 }
                print.add(result == .consistent ? 1 : result == .limit ? 2 : 3)
                addState()
                let j = rng.integer(in: 0...(n - 1))
                propagator.setBounds(column: j, lower: point[j].rounded(.down), upper: point[j].rounded(.up))
            }
        }
        #expect(print.value == 0x23f6_9259_aa70_5283, "0x\(String(print.value, radix: 16))")
        #expect(moved >= 500 && conflicts >= 20, "\(moved) bounds moved, \(conflicts) conflicts")
    }

    // MARK: - Findings (i) and (ii): an extra row is read like a row of the matrix

    /// The same row, once in the matrix and once as an extra row, over 2,000 boxes with whole
    /// numbers up to 1e9, integer and continuous columns and bounds missing now and then: one
    /// `tighten` of the one and one pass of the other give the same bounds to the bit, and a
    /// row that fails in the one closes the box in the other. (Whole numbers, so that both
    /// ways of summing an activity are exact.)
    @Test func anExtraRowSaysWhatTheSameRowOfTheMatrixSays() {
        var rng = SeededGenerator(seed: 79_002)
        var (tightened, closed, others) = (0, 0, 0)
        for _ in 0..<2_000 {
            let n = rng.integer(in: 1...6)
            let (point, xl, xu) = Self.box(n, &rng)
            let a = (0..<n).map { _ in Double(rng.integer(in: 1...999) * (rng.chance(0.5) ? 1 : -1)) }
            let activity = zip(a, point).reduce(0) { $0 + $1.0 * $1.1 }
            let atLeast = activity + Double(rng.integer(in: -3...3))
            let integers = (0..<Int32(n)).filter { _ in rng.chance(0.5) }
            var matrix = LinearPropagator(
                Self.problem([a], atLeast: [atLeast], xl: xl, xu: xu, integers: integers))
            var extra = LinearPropagator(
                Self.problem([a.map { _ in 1 }], atLeast: [-.infinity], xl: xl, xu: xu, integers: integers))
            let holds = extra.tightenExtra(columns: (0..<Int32(n)).map { $0 }, coefficients: a, atLeast: atLeast)
            let conflict = matrix.propagate(workLimit: .max) == .infeasible(row: 0)
            var once = LinearPropagator(
                Self.problem([a], atLeast: [atLeast], xl: xl, xu: xu, integers: integers))
            once.tighten(row: 0)
            if !holds { closed += 1 }
            if extra.trail.count > 0 { tightened += 1 }
            if !holds && extra.trail.isEmpty {
                // Closed by the test of the activity: the row of the matrix fails too.
                if !conflict { others += 1 }
            } else if once.lower.map(\.bitPattern) != extra.lower.map(\.bitPattern)
                || once.upper.map(\.bitPattern) != extra.upper.map(\.bitPattern)
            {
                others += 1
            }
        }
        #expect(others == 0, "\(others) boxes with another answer")
        #expect(tightened >= 1_000 && closed >= 40, "\(tightened) tightened, \(closed) closed")
    }

    /// Finding (i), the defect: a point the incumbent rule admits when the row is one of the
    /// problem's stays, at every size. The point lies outside each continuous bound by the
    /// whole room the rule gives (τ + r·|bound|) or on a whole value, the row is missed at it
    /// by the whole tolerance the rule gives a row (τ·u + r·Σ|a·x|), and the box is as narrow
    /// as that allows. 4,000 rows, values from 1 to 1e10, coefficients over seven decades.
    /// Without the allowance for the size of the terms some two thousand of these boxes close.
    @Test func aPointTheRuleAdmitsStaysAtEverySize() {
        var rng = SeededGenerator(seed: 79_003)
        let (tau, r) = (Tolerances.default.primalFeasibility, LinearPropagator.roundoff)
        var (closed, lost, large, byTheUnitAlone) = (0, 0, 0, 0)
        for _ in 0..<4_000 {
            let n = rng.integer(in: 1...5)
            let size = pow(10, Double(rng.integer(in: 0...10)))
            var (x, xl, xu, a) = ([Double](), [Double](), [Double](), [Double]())
            var integers: [Int32] = []
            for j in 0..<n {
                let coefficient = Self.coefficient(&rng)
                let bound = (size * rng.uniform(in: -1...1)).rounded()
                let room = rng.chance(0.5) ? 0 : (tau + r * abs(bound)) * (1 - 1e-9)
                if room == 0 { integers.append(Int32(j)) }
                // The bound the largest activity reads is `bound`, the point lies beyond it.
                a.append(coefficient)
                x.append(coefficient > 0 ? bound + room : bound - room)
                xl.append(coefficient > 0 ? bound - Double(rng.integer(in: 0...3)) : bound)
                xu.append(coefficient > 0 ? bound : bound + Double(rng.integer(in: 0...3)))
            }
            var (activity, magnitude) = (0.0, 0.0)
            for (coefficient, value) in zip(a, x) {
                activity += coefficient * value
                magnitude += abs(coefficient * value)
            }
            let unit = min(1, a.reduce(0) { max($0, abs($1)) })
            let atLeast = activity + (tau * unit + r * magnitude) * (1 - 1e-9)
            if magnitude >= 1e5 { large += 1 }
            let reached = zip(a, zip(xl, xu)).reduce(0.0) { $0 + $1.0 * ($1.0 > 0 ? $1.1.1 : $1.1.0) }
            if reached < atLeast - tau * unit { byTheUnitAlone += 1 }
            var propagator = LinearPropagator(
                Self.problem([a.map { _ in 1 }], atLeast: [-.infinity], xl: xl, xu: xu, integers: integers))
            if !propagator.tightenExtra(columns: (0..<Int32(n)).map { $0 }, coefficients: a, atLeast: atLeast) { closed += 1 }
            for j in 0..<n {
                // The rule's own test of a column, at the bounds after the pass.
                let (lower, upper) = (propagator.lower[j], propagator.upper[j])
                let whole = integers.contains(Int32(j))
                if x[j] < (whole ? lower : lower - (tau + r * abs(lower))) { lost += 1 }
                if x[j] > (whole ? upper : upper + (tau + r * abs(upper))) { lost += 1 }
            }
        }
        #expect(closed == 0 && lost == 0, "\(closed) boxes closed, \(lost) columns that lost the point")
        #expect(large >= 2_000 && byTheUnitAlone >= 2_000, "\(large) with large terms, \(byTheUnitAlone) the old slack closes")
    }

    /// Findings (i) and (ii), healthy input is not refused: a row that misses its box by a
    /// hundredth more than its allowance closes it, at every size. The allowance is
    /// τ·(u + Σ|a| over the continuous columns) + 3r·Σ|a·bound|, written out here.
    @Test func aRowBeyondItsAllowanceStillClosesItsBox() {
        var rng = SeededGenerator(seed: 79_004)
        let (tau, r) = (Tolerances.default.primalFeasibility, LinearPropagator.roundoff)
        var (open, small) = (0, 0)
        for _ in 0..<4_000 {
            let n = rng.integer(in: 1...5)
            let size = pow(10, Double(rng.integer(in: 0...10)))
            let a = (0..<n).map { _ in
                Double(rng.integer(in: 1...9) * (rng.chance(0.5) ? 1 : -1)) * [0.125, 1, 1024][rng.integer(in: 0...2)]
            }
            let xl = (0..<n).map { _ in (size * rng.uniform(in: -1...1)).rounded() }
            let xu = xl.map { $0 + Double(rng.integer(in: 0...4)) }
            let integers = (0..<Int32(n)).filter { _ in rng.chance(0.5) }
            let read = (0..<n).map { a[$0] * (a[$0] > 0 ? xu[$0] : xl[$0]) }
            let continuous = (0..<n).filter { !integers.contains(Int32($0)) }.reduce(0.0) { $0 + abs(a[$1]) }
            let allowance =
                tau * (min(1, a.map(abs).max() ?? 1) + continuous) + 3 * r * read.reduce(0) { $0 + abs($1) }
            if allowance <= 1e-5 { small += 1 }
            var propagator = LinearPropagator(
                Self.problem([a.map { _ in 1 }], atLeast: [-.infinity], xl: xl, xu: xu, integers: integers))
            let holds = propagator.tightenExtra(
                columns: (0..<Int32(n)).map { $0 }, coefficients: a, atLeast: read.reduce(0, +) + 1.01 * allowance)
            if holds { open += 1 }
        }
        #expect(open == 0, "\(open) boxes stay open beyond the allowance")
        #expect(small >= 1_000, "\(small) with an allowance of a hundred tolerances or less")
    }

    /// A row that can do nothing is left before its allowance is summed, and that is no other
    /// rule: the answer, the bounds, the trail and the count of work after each of 20,000
    /// passes, hashed bit for bit. Columns given twice, coefficients of zero, bounds missing now
    /// and then, five feasibility tolerances, constants from below the smallest activity to
    /// above the largest and a third of them close to the largest. The number was read on the
    /// code that summed the allowance and looked at every term of every row.
    @Test func aRowThatCanDoNothingIsLeftEarlyAndNothingElseMoves() {
        var rng = SeededGenerator(seed: 79_005)
        var print = Fingerprint()
        var (nothing, moved, closed) = (0, 0, 0)
        for box in 0..<800 {
            let n = rng.integer(in: 2...7)
            let (point, xl, xu) = Self.box(n, &rng)
            var tolerances = Tolerances.default
            tolerances.primalFeasibility = [1e-7, 0, 1e-5, -1e-9, 1e-2][box % 5]
            var propagator = LinearPropagator(
                Self.problem(
                    [point.map { _ in 1 }], atLeast: [-.infinity], xl: xl, xu: xu,
                    integers: (0..<Int32(n)).filter { _ in rng.chance(0.5) }),
                tolerances: tolerances)
            for _ in 0..<25 {
                let mark = propagator.mark()
                let columns = (0..<rng.integer(in: 1...(n + 1))).map { _ in Int32(rng.integer(in: 0...(n - 1))) }
                let a = columns.map { _ in rng.chance(0.05) ? 0 : Self.coefficient(&rng) }
                var (least, most, there, size) = (0.0, 0.0, 0.0, 0.0)
                for (j, value) in zip(columns.map { Int($0) }, a) where value != 0 {
                    let (lower, upper) = (propagator.lower[j], propagator.upper[j])
                    least += value * (value > 0 ? lower : upper)
                    most += value * (value > 0 ? upper : lower)
                    there += value * point[j]
                    size += abs(value * point[j]) + 1
                }
                let share = rng.uniform(in: -0.1...1.1)
                let near = size * [0, 1e-12, 1e-9, 1e-7, 1e-4][rng.integer(in: 0...4)] * (rng.chance(0.5) ? 1 : -1)
                let atLeast =
                    rng.chance(0.33) && most.isFinite
                    ? most + near : least.isFinite && most.isFinite ? least + share * (most - least) : there + near
                let holds = propagator.tightenExtra(columns: columns, coefficients: a, atLeast: atLeast)
                let changed = propagator.trail.count > mark
                print.add(holds ? 1 : 2)
                for value in propagator.lower + propagator.upper { print.add(value) }
                print.add(propagator.work)
                print.add(propagator.trail.count)
                if !holds { closed += 1 } else if changed { moved += 1 } else { nothing += 1 }
                if !holds || rng.chance(0.5) { propagator.undo(to: mark) }
            }
        }
        #expect(print.value == 0x01f6_d092_a6fa_cf83, "0x\(String(print.value, radix: 16))")
        #expect(nothing >= 5_000 && moved >= 2_000 && closed >= 1_000, "\(nothing) \(moved) \(closed)")
    }

    /// The corrected twin of the last lines of `ReviewTRE02Step5ConfirmationTests
    /// .theTolerancesAreThoseOfTheDocumentation`, which ask for `false` on x in [0, 1],
    /// continuous, with a·x ≥ a + 1.1e-7·u. That box holds a point the incumbent rule admits:
    /// x = 1 + 1e-7 is within the tolerance of its bound, and with a = 1000 it satisfies the
    /// row without any tolerance, 1000.0001 ≥ 1000.00000011; with a = u = 1 or 0.001 it misses
    /// the row by a tenth of its tolerance. (`RowTolerance.lean`, `T2_the_room_is_needed`.) What
    /// is right is `false` beyond τ·(u + a), and the row of the matrix says so too.
    @Test func theToleranceOfAContinuousColumnIsTheRowsAndTheColumns() {
        let tau = Tolerances.default.primalFeasibility
        for (a, unit) in [(1.0, 1.0), (1000, 1), (1e-3, 1e-3)] {
            for (excess, answer) in [
                (0.9 * unit, true), (1.1 * unit, true), (unit + 0.99 * a, true), (unit + 1.01 * a, false),
            ] {
                var extra = LinearPropagator(Self.problem([[1]], atLeast: [-.infinity], xl: [0], xu: [1], integers: []))
                let holds = extra.tightenExtra(columns: [0], coefficients: [a], atLeast: a + excess * tau)
                #expect(holds == answer, "\(a)·x ≥ \(a) + \(excess)·τ")
                var matrix = LinearPropagator(Self.problem([[a]], atLeast: [a + excess * tau], xl: [0], xu: [1], integers: []))
                #expect((matrix.propagate(workLimit: .max) == .consistent) == answer, "the row of the matrix")
            }
            // The premise: the point is admitted, by the rule written out; for a = 1000 the row
            // needs no tolerance.
            let (x, atLeast) = (1 + tau * (1 - 1e-6), a + 1.1 * unit * tau)
            #expect(x <= 1 + tau && a * x >= atLeast - tau * unit)
            #expect(a < 1000 || a * x >= atLeast)
        }
    }

    // MARK: - Models

    /// Rows `Σ a·x ≥ atLeast` over columns with the bounds given.
    private static func problem(
        _ rows: [[Double]], atLeast: [Double], xl: [Double], xu: [Double], integers: [Int32]
    ) -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() { for (j, value) in row.enumerated() { entries.append((i, j, value)) } }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: xl.count, entries),
            c: [Double](repeating: 0, count: xl.count), xl: xl, xu: xu, rl: atLeast,
            ru: rows.map { _ in .infinity }, integerColumns: integers)
    }

    /// A coefficient of either sign, a digit over five decades, sometimes a third or a seventh.
    private static func coefficient(_ rng: inout SeededGenerator) -> Double {
        var a = Double(rng.integer(in: 1...9)) * [1e-3, 0.1, 1, 10, 1e4][rng.integer(in: 0...4)]
        a /= [1, 1, 3, 7][rng.integer(in: 0...3)]
        return rng.chance(0.5) ? a : -a
    }

    /// A point with whole values of sizes up to 1e9 and a box around it, a bound missing now
    /// and then.
    private static func box(_ n: Int, _ rng: inout SeededGenerator) -> (point: [Double], xl: [Double], xu: [Double]) {
        var (point, xl, xu) = ([Double](), [Double](), [Double]())
        for _ in 0..<n {
            let size = [1.0, 10, 1e3, 1e6, 1e9][rng.integer(in: 0...4)]
            let value = (size * Double(rng.integer(in: -8...8)) / 8).rounded()
            let width = [0, 1, 0.5, size][rng.integer(in: 0...3)]
            point.append(value)
            xl.append(rng.chance(0.15) ? -.infinity : value - width)
            xu.append(rng.chance(0.15) ? .infinity : value + width)
        }
        return (point, xl, xu)
    }
}
