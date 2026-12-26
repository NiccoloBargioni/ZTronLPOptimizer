// Review of row TRE-02.5, `LinearPropagator.tightenExtra(columns:coefficients:atLeast:)`: one
// extra row `Σ a_j·x_j ≥ r` that is not in the matrix.
//
// `ReviewTRE02Step5FindingTests`: one failing test for each finding, named by what should hold.
// `ReviewTRE02Step5ConfirmationTests`: what was checked and found right. The oracle is exact:
// coefficients are integers and points are quarters of integers, summed in `Int`.

import Testing
import ZTronLPTestSupport
@testable import ZTronLPCore

private let unbounded = Double.infinity

/// A problem over columns with the bounds given and the rows given.
private func problem(
    _ rows: [[Double]], rl: [Double], ru: [Double], xl: [Double], xu: [Double], integers: [Int32] = []
) -> CompiledLP {
    var entries: [(row: Int, col: Int, value: Double)] = []
    for (i, row) in rows.enumerated() {
        for (j, value) in row.enumerated() where value != 0 { entries.append((i, j, value)) }
    }
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: rows.count, cols: xl.count, entries),
        c: [Double](repeating: 0, count: xl.count), xl: xl, xu: xu, rl: rl, ru: ru, integerColumns: integers)
}

/// Columns with the bounds given under one row that says nothing.
private func box(_ xl: [Double], _ xu: [Double], integers: [Int32] = []) -> CompiledLP {
    problem([[Double](repeating: 1, count: xl.count)], rl: [-unbounded], ru: [unbounded], xl: xl, xu: xu, integers: integers)
}

/// `IncumbentRule.admits` at the default tolerance, for a problem of `≥` rows: the rule lives in
/// a module this target does not import.
private func admits(_ x: [Double], on lp: CompiledLP) -> Bool {
    let (tau, r) = (1e-7, LinearPropagator.roundoff)
    for j in lp.integerColumns where x[Int(j)] != x[Int(j)].rounded() { return false }
    for j in 0..<lp.n {
        if x[j] < lp.xl[j] - (tau + r * abs(lp.xl[j])) || x[j] > lp.xu[j] + (tau + r * abs(lp.xu[j])) { return false }
    }
    for i in 0..<lp.m {
        var (activity, magnitude, largest) = (0.0, 0.0, 0.0)
        for p in lp.aT.range(ofColumn: i) {
            let term = lp.aT.values[p] * x[Int(lp.aT.rowIndex[p])]
            activity += term
            magnitude += abs(term)
            largest = max(largest, abs(lp.aT.values[p]))
        }
        let slack = tau * (largest > 0 ? min(1, largest) : 1) + r * magnitude
        if !(activity >= lp.rl[i] - slack && activity <= lp.ru[i] + slack) { return false }
    }
    return true
}

/// A propagator behind a reference, so that a call that changes it can stand inside `#expect`.
@dynamicMemberLookup private final class Held {
    private var propagator: LinearPropagator
    init(_ lp: CompiledLP) { propagator = LinearPropagator(lp) }
    subscript<T>(dynamicMember path: KeyPath<LinearPropagator, T>) -> T { propagator[keyPath: path] }
    func propagate(workLimit: Int) -> LinearPropagator.Result { propagator.propagate(workLimit: workLimit) }
    func setBounds(column: Int, lower: Double, upper: Double) {
        propagator.setBounds(column: column, lower: lower, upper: upper)
    }
    func mark() -> Int { propagator.mark() }
    func undo(to mark: Int) { propagator.undo(to: mark) }
    func tightenExtra(columns: [Int32], coefficients: [Double], atLeast: Double) -> Bool {
        propagator.tightenExtra(columns: columns, coefficients: coefficients, atLeast: atLeast)
    }
}

private func sameBits(_ a: [Double], _ b: [Double]) -> Bool {
    a.count == b.count && zip(a, b).allSatisfy { $0.bitPattern == $1.bitPattern }
}

// MARK: - Findings

@Suite struct ReviewTRE02Step5FindingTests {
    /// F1. The slack of an extra row does not grow with the size of its terms, while the
    /// propagator gives a row of the matrix 3r·Σ|a_j·b_j| for them. The model row is
    /// 1552x − 9312z ≥ 0 over integers, and x = 7,491,060, z = 1,248,510 satisfies it exactly. Its
    /// row of the multiplier 1/3, as `fromRay` makes it (each product rounded once) and
    /// `cleaned` relaxes it (by 1e-9, the constant being 0), is missed there by 4.8e-7 through
    /// the rounding of the two coefficients alone, against a slack of 1e-7. The box has that
    /// one point of the row, and it is closed.
    @Test func anExtraRowKeepsAnExactlyFeasiblePointWithLargeValues() {
        let (x, z) = (7_491_060, 1_248_510)
        let lp = problem(
            [[1552, -9312]], rl: [0], ru: [unbounded], xl: [0, Double(z)], xu: [Double(x), 1e7], integers: [0, 1])
        #expect(1552 * x - 9312 * z == 0 && admits([Double(x), Double(z)], on: lp), "the premise")
        let propagator = Held(lp)
        #expect(propagator.propagate(workLimit: .max) == .consistent, "the premise: the row of the matrix keeps it")
        let y = 1.0 / 3
        let holds = propagator.tightenExtra(columns: [0, 1], coefficients: [y * 1552, y * -9312], atLeast: -1e-9)
        #expect(holds, "the box of an exactly feasible point is closed")
    }

    /// F2. A row of the matrix given once more as an extra row, with the multiplier 1, closes a
    /// box in which the incumbent rule admits a point: the allowance the propagator gives the
    /// matrix row for its continuous columns (τ·Σ|a_j|: each may lie τ outside its bound) is
    /// missing. This is not Σ|y_i|·τ·u_i, which is 1e-7 here and is granted: a repair of the
    /// author's finding 1 by that sum alone leaves this one.
    @Test func anExtraRowKeepsThePointsTheSameRowOfTheMatrixKeeps() {
        let lp = problem([[1, 1]], rl: [2.0000002], ru: [unbounded], xl: [0, 0], xu: [1, 1])
        #expect(admits([1.00000009, 1.00000009], on: lp), "the premise")
        let propagator = Held(lp)
        #expect(propagator.propagate(workLimit: .max) == .consistent, "the premise: the row of the matrix keeps it")
        let holds = propagator.tightenExtra(columns: [0, 1], coefficients: [1, 1], atLeast: 2.0000002)
        #expect(holds, "the row of the matrix keeps the box, the same row as an extra one closes it")
    }

    /// F3. The comment in the sum says that an upward sum that overflowed downward "is below
    /// the threshold, as its exact value is". Not a partial sum: −2e308 first and then twenty
    /// terms of 1e308 have the exact sum 1.8e309, and the answer is false.
    @Test func aPartialSumThatOverflowsDownwardProvesNothing() {
        var xl = [Double](repeating: 0, count: 21)
        var xu = [Double](repeating: 1e200, count: 21)
        xl[0] = 2e200
        xu[0] = 3e200
        let propagator = Held(box(xl, xu))
        let holds = propagator.tightenExtra(
            columns: (0..<21).map { Int32($0) }, coefficients: [-1e108] + [Double](repeating: 1e108, count: 20), atLeast: 1)
        #expect(holds, "x0 = 2e200 and the others 1e200 satisfy the row")
    }

    /// F4. A column whose bound is a very large number gets less than a column without one:
    /// x + y ≥ 3 with y ≤ 2 gives x ≥ 1 when x has no upper bound, and nothing when it is
    /// 1e18 (below the 1e20 the readers take as none): U′ is U less the term, and the
    /// roundings at 1e18 cost more than a hundred. A row of the matrix sums in two doubles.
    @Test func aVeryLargeBoundCostsItsColumnNoTightening() {
        let (xl, xu) = ([0.0, 0], [1e18, 2])
        let open = Held(box(xl, [unbounded, 2], integers: [0, 1]))
        #expect(open.tightenExtra(columns: [0, 1], coefficients: [1, 1], atLeast: 3) && open.lower == [1, 0], "a premise")
        let matrix = Held(problem([[1, 1]], rl: [3], ru: [unbounded], xl: xl, xu: xu, integers: [0, 1]))
        #expect(matrix.propagate(workLimit: .max) == .consistent && matrix.lower == [1, 0], "a premise")
        let large = Held(box(xl, xu, integers: [0, 1]))
        let holds = large.tightenExtra(columns: [0, 1], coefficients: [1, 1], atLeast: 3)
        #expect(holds && large.lower == [1, 0], "\(large.lower)")
    }
}

// MARK: - Confirmations

@Suite struct ReviewTRE02Step5ConfirmationTests {
    /// 2,000 random rows over boxes of two to four columns, integer and continuous: integer
    /// coefficients over eight decades, bounds up to 1e9, zeros, fixed columns, a column twice,
    /// one or two missing bounds. Exact oracle.
    /// - Validity: every point of the box that satisfies the row is in the box afterwards, and
    ///   the answer is false only when there is none.
    /// - Strength, where the terms are small enough for doubles to be near exact: the answer is
    ///   false when there is none, and each integer column has the bound the row implies.
    @Test func everyPointOfTheRowStaysAndNothingElseIsClaimed() {
        var rng = SeededGenerator(seed: 2055)
        var (closed, tightened, lost, wrongFalse, wrongTrue, weak) = (0, 0, 0, 0, 0, 0)
        var (missingOne, missingTwo, bounded, compared) = (0, 0, 0, 0)
        for trial in 0..<2_000 {
            let n = rng.integer(in: 2...4)
            let small = trial % 2 == 0
            var (lo, hi) = ([Int](), [Int]())  // in quarters
            var integers: [Int32] = []
            for j in 0..<n {
                let size = [0, 10, 1_000, 1_000_000, 999_999_990][small ? rng.integer(in: 0...2) : rng.integer(in: 0...4)]
                let base = size * (rng.chance(0.5) ? 1 : -1) + rng.integer(in: -3...3)
                let width = rng.chance(0.2) ? 0 : rng.integer(in: 1...3)
                lo.append(4 * base)
                hi.append(4 * (base + width))
                if rng.chance(0.6) { integers.append(Int32(j)) }
            }
            // The terms: each column once, sometimes one of them a second time.
            var columns = (0..<n).map { Int32($0) }
            if rng.chance(0.15) { columns.append(Int32(rng.integer(in: 0...(n - 1)))) }
            let a = columns.map { _ -> Int in
                if rng.chance(0.08) { return 0 }
                var value = rng.integer(in: 1...9)
                let decades = small ? rng.integer(in: 0...4) : rng.integer(in: 0...7)
                for _ in 0..<decades { value *= 10 }
                return rng.chance(0.5) ? value : -value
            }
            // The points of the box, by steps of a quarter in a continuous column.
            var points: [[Int]] = [[]]
            for j in 0..<n {
                let step = integers.contains(Int32(j)) ? 4 : 1
                points = points.flatMap { p in stride(from: lo[j], through: hi[j], by: step).map { p + [$0] } }
            }
            func activity(_ p: [Int]) -> Int { columns.indices.reduce(0) { $0 + a[$1] * p[Int(columns[$1])] } }
            // The constant: near the activity of a point of the box, a number that is a double.
            let near = activity(points[rng.integer(in: 0...(points.count - 1))]) / 4
            let shift = [0, 0, 1, -1, rng.integer(in: -50...50), a.map(abs).max() ?? 0][rng.integer(in: 0...5)]
            let constant = Double(near + shift)
            let r = 4 * Int(constant)

            // Missing bounds, at the ends the row reads.
            var xl = lo.map { Double($0) / 4 }
            var xu = hi.map { Double($0) / 4 }
            var missing: Set<Int> = []
            if rng.chance(0.3) {
                for _ in 0..<rng.integer(in: 1...2) {
                    let t = rng.integer(in: 0...(n - 1))
                    if a[t] == 0 { continue }
                    if a[t] > 0 { xu[t] = unbounded } else { xl[t] = -unbounded }
                    missing.insert(t)
                }
            }
            let twice = columns.count > n
            let propagator = Held(box(xl, xu, integers: integers))
            let answer = propagator.tightenExtra(columns: columns, coefficients: a.map(Double.init), atLeast: constant)
            let kept = points.filter { activity($0) >= r }
            if !kept.isEmpty && !answer { wrongFalse += 1 }
            for p in kept where (0..<n).contains(where: {
                Double(p[$0]) / 4 < propagator.lower[$0] || Double(p[$0]) / 4 > propagator.upper[$0]
            }) { lost += 1 }
            let moved = !sameBits(propagator.lower, xl) || !sameBits(propagator.upper, xu)
            if answer && moved { tightened += 1 }
            if !answer { closed += 1 }
            if twice { continue }
            if missing.count == 1 { missingOne += 1 }
            if missing.count == 2 {
                missingTwo += 1
                if moved || !answer { weak += 1 }
                continue
            }

            // Strength. U′ of each column over the box, exactly.
            guard small else { continue }
            let largest = (0..<n).map { a[$0] * (a[$0] > 0 ? hi[$0] : lo[$0]) }
            let total = largest.reduce(0, +)
            if missing.isEmpty && total < r {
                if answer { wrongTrue += 1 }
                continue
            }
            for j in 0..<n where a[j] != 0 && integers.contains(Int32(j)) {
                let unchanged = a[j] > 0 ? xl[j] : xu[j]
                let got = a[j] > 0 ? propagator.lower[j] : propagator.upper[j]
                if let only = missing.first, only != j {
                    if got.bitPattern != unchanged.bitPattern { weak += 1 }
                    continue
                }
                // |a|·y ≥ need, with y = ±x: the least integer y.
                let need = (r - (missing.isEmpty ? total - largest[j] : total - largest[j]))
                let size = 4 * abs(a[j])
                let floor = need >= 0 ? need / size : -((-need + size - 1) / size)
                let least = need == floor * size ? floor : floor + 1
                // Within the tolerances of the integer below: either is right.
                if Double(need - (least - 1) * size) <= 1e-5 * Double(size) + 0.1 { continue }
                let expected = Double(a[j] > 0 ? least : -least)
                let gain = a[j] > 0 ? expected - unchanged : unchanged - expected
                let wanted = gain > 0 ? expected : unchanged
                compared += 1
                if missing.contains(j) { bounded += 1 }
                if got != wanted { weak += 1 }
            }
        }
        #expect(lost == 0 && wrongFalse == 0, "lost \(lost), false with a point \(wrongFalse)")
        #expect(wrongTrue == 0 && weak == 0, "true without a point \(wrongTrue), another bound than the row's \(weak)")
        #expect(closed >= 120 && tightened >= 800, "closed \(closed), tightened \(tightened)")
        #expect(missingOne >= 100 && missingTwo >= 50 && bounded >= 50 && compared >= 1_000,
                "\(missingOne) \(missingTwo) \(bounded) \(compared)")
    }

    /// The largest activity is summed upward. Fifty terms of about 1e8·1e9, the constant the
    /// largest double that is not above the exact sum: the box holds a point of the row. A sum
    /// to nearest falls below it in some of the trials (the premise).
    @Test func fiftyLargeTermsAreSummedUpward() {
        var rng = SeededGenerator(seed: 50)
        var (refused, belowToNearest) = (0, 0)
        for _ in 0..<200 {
            let a = (0..<50).map { _ in rng.integer(in: 90_000_000...99_999_999) }
            let u = (0..<50).map { _ in rng.integer(in: 900_000_000...999_999_999) }
            let exact = zip(a, u).reduce(0) { $0 + $1.0 * $1.1 }
            var constant = Double(exact)
            if Int(constant) > exact { constant = constant.nextDown }
            let toNearest = zip(a, u).reduce(0.0) { $0 + Double($1.0) * Double($1.1) }
            if toNearest < constant { belowToNearest += 1 }
            let propagator = Held(
                box([Double](repeating: 0, count: 50), u.map(Double.init), integers: (0..<50).map { Int32($0) }))
            let holds = propagator.tightenExtra(
                columns: (0..<50).map { Int32($0) }, coefficients: a.map(Double.init), atLeast: constant)
            if !holds || propagator.upper != u.map(Double.init) { refused += 1 }
            if zip(propagator.lower, u).contains(where: { $0 > Double($1) }) { refused += 1 }
        }
        #expect(refused == 0 && belowToNearest >= 20, "\(refused), \(belowToNearest)")
    }

    /// The tolerances. x ≥ 2.9999999 on an integer column is 3, 3.0000005 is 3 (within the
    /// integrality tolerance 1e-6) and 3.00001 is 4; the mirrored row alike. The slack is the
    /// feasibility tolerance in the unit of the row: 1 for a largest coefficient of 1 or
    /// more, the coefficient below that.
    @Test func theTolerancesAreThoseOfTheDocumentation() {
        for (bound, whole) in [(2.9999999, 3.0), (3, 3), (3.0000005, 3), (3.00001, 4), (2.00001, 3)] {
            let up = Held(box([0], [9], integers: [0]))
            #expect(up.tightenExtra(columns: [0], coefficients: [1], atLeast: bound) && up.lower == [whole], "\(up.lower)")
            let down = Held(box([-9], [0], integers: [0]))
            #expect(down.tightenExtra(columns: [0], coefficients: [-1], atLeast: bound) && down.upper == [-whole], "\(down.upper)")
        }
        for (a, unit) in [(1.0, 1.0), (1000, 1), (1e-3, 1e-3)] {
            let within = Held(box([0], [1]))
            #expect(within.tightenExtra(columns: [0], coefficients: [a], atLeast: a + 0.9e-7 * unit))
            #expect(within.lower[0] <= 1 && within.lower[0] >= 1 - 1.1e-7, "\(within.lower)")
            let beyond = Held(box([0], [1]))
            #expect(beyond.tightenExtra(columns: [0], coefficients: [a], atLeast: a + 1.1e-7 * unit) == false)
        }
    }

    /// 500 random sequences of extra rows, given bounds, fixings and propagations, with marks up
    /// to three deep, against a copy of the propagator taken at each mark: after the undo the
    /// bounds, the activities and the height of the trail are the copy's to the bit, and a
    /// propagation from there ends where the copy's ends.
    @Test func undoTakesBackExtraRowsInAnyOrder() {
        var rng = SeededGenerator(seed: 500)
        var (undone, byExtra, different, later) = (0, 0, 0, 0)
        for _ in 0..<500 {
            let n = 5
            let rows = (0..<4).map { _ in (0..<n).map { _ in rng.chance(0.6) ? Double(rng.integer(in: -5...5)) / 3 : 0 } }
            let lp = problem(
                rows, rl: rows.map { _ in rng.chance(0.5) ? -unbounded : -7.1 }, ru: rows.map { _ in rng.chance(0.3) ? unbounded : 9.3 },
                xl: (0..<n).map { _ in rng.chance(0.15) ? -unbounded : -4.3 }, xu: (0..<n).map { _ in rng.chance(0.15) ? unbounded : 5.7 },
                integers: [0, 2, 3])
            var propagator = LinearPropagator(lp)
            var marks: [(mark: Int, copy: LinearPropagator)] = []
            func back(_ propagator: inout LinearPropagator) {
                guard let last = marks.last else { return }
                propagator.undo(to: last.mark)
                undone += 1
                if !sameBits(propagator.lower, last.copy.lower) || !sameBits(propagator.upper, last.copy.upper)
                    || propagator.activity != last.copy.activity || propagator.trail.count != last.copy.trail.count
                { different += 1 }
                var (one, other) = (propagator, last.copy)
                let results = (one.propagate(workLimit: 500), other.propagate(workLimit: 500))
                if results.0 != .limit && results.1 != .limit,
                    results.0 != results.1 || !sameBits(one.lower, other.lower) || !sameBits(one.upper, other.upper)
                { later += 1 }
                if rng.chance(0.6) { marks.removeLast() }
            }
            for _ in 0..<25 {
                switch rng.integer(in: 0...7) {
                case 0 where marks.count < 3:
                    let mark = propagator.mark()
                    marks.append((mark, propagator))
                case 1:
                    _ = propagator.propagate(workLimit: rng.chance(0.5) ? 200 : 3)
                case 2:
                    propagator.setBounds(column: rng.integer(in: 0...4), lower: Double(rng.integer(in: -5...0)) / 2, upper: unbounded)
                case 3 where rng.chance(0.3):
                    propagator.fix(column: rng.integer(in: 0...4), value: Double(rng.integer(in: -2...2)))
                case 4:
                    back(&propagator)
                default:
                    let height = propagator.trail.count
                    let columns = (0..<rng.integer(in: 1...4)).map { _ in Int32(rng.integer(in: 0...4)) }
                    _ = propagator.tightenExtra(
                        columns: columns, coefficients: columns.map { _ in Double(rng.integer(in: -6...6)) / 7 },
                        atLeast: Double(rng.integer(in: -30...20)) / 9)
                    byExtra += propagator.trail.count - height
                }
            }
            while !marks.isEmpty { back(&propagator) }
        }
        #expect(different == 0 && later == 0, "\(different) other states, \(later) other ends after \(undone) undos")
        #expect(undone >= 1_000 && byExtra >= 1_000, "\(undone) undos, \(byExtra) bounds set by extra rows")
    }

    /// What is no row changes nothing and is no contradiction, also when only a stored zero
    /// is malformed; an empty row is judged by its constant; a column that is crossed before
    /// the call gives false; a column given twice is two terms.
    @Test func theCornersAreThoseOfTheDocumentation() {
        let plain = Held(box([0, 0], [2, 2]))
        let work = plain.work
        for (columns, coefficients, constant) in [
            ([Int32(0)], [1.0, 1], 5.0), ([0, 2], [1, 0], 5), ([Int32.max], [1], 5), ([Int32.min], [1], 5), ([0], [-unbounded], 5),
            ([0], [1], unbounded), ([0], [1], .nan), ([], [], unbounded),
        ] {
            #expect(plain.tightenExtra(columns: columns, coefficients: coefficients, atLeast: constant))
        }
        #expect(plain.work == work && plain.trail.isEmpty)
        for (constant, answer) in [(-1.0, true), (0, true), (1e-8, true), (1e-6, false), (1, false)] {
            #expect(plain.tightenExtra(columns: [], coefficients: [], atLeast: constant) == answer)
            #expect(plain.tightenExtra(columns: [1], coefficients: [-0.0], atLeast: constant) == answer)
        }
        // x + x ≥ 3 on [0, 2]: x ≥ 1 from each term, not 1.5. −x + x ≥ 1 has no point, but its two terms
        // read apart reach 2: true. The first puts x ≤ 1; the second is then measured against
        // U = 2 less its own term at the new bound, 1, and gives x ≥ 0: weaker, never wrong.
        let twice = Held(box([0, 0], [2, 2], integers: [0]))
        #expect(twice.tightenExtra(columns: [0, 0], coefficients: [1, 1], atLeast: 3) && twice.lower[0] == 1)
        let opposed = Held(box([0, 0], [2, 2], integers: [0]))
        #expect(opposed.tightenExtra(columns: [0, 0], coefficients: [-1, 1], atLeast: 1))
        #expect(opposed.lower[0] == 0 && opposed.upper[0] == 1, "\(opposed.lower) \(opposed.upper)")

        let crossed = Held(box([0, 0], [2, 2]))
        crossed.setBounds(column: 1, lower: 3, upper: unbounded)
        #expect(crossed.tightenExtra(columns: [0], coefficients: [1], atLeast: 0) == false)
        // Also by a row that says nothing itself: two terms without their bounds.
        let silent = Held(box([-unbounded, -unbounded, 0], [unbounded, unbounded, 2]))
        #expect(silent.tightenExtra(columns: [0, 1], coefficients: [1, 1], atLeast: 0))
        silent.setBounds(column: 2, lower: 3, upper: unbounded)
        #expect(silent.tightenExtra(columns: [0, 1], coefficients: [1, 1], atLeast: 0) == false)
        // 2x ≥ 1 puts x at 1, and −2x ≥ −1 then has no point.
        let between = Held(box([0], [1], integers: [0]))
        #expect(between.tightenExtra(columns: [0], coefficients: [2], atLeast: 1) && between.lower == [1])
        #expect(between.tightenExtra(columns: [0], coefficients: [-2], atLeast: -1) == false)
    }

    /// `work` grows by the terms and by the stored entries of each column whose bound moved,
    /// the rows of those columns are queued, and a propagation stopped by its limit is no
    /// contradiction for an extra row: it works on, and answers true for a row with a point.
    @Test func workAndQueueAreCountedAlsoAfterTheLimit() {
        let lp = problem(
            [[1, 1, 0], [1, 0, 1], [0, 0, 1]], rl: [-unbounded, -unbounded, -unbounded], ru: [4, 4, 4], xl: [0, 0, 0], xu: [2, 2, 2],
            integers: [0, 1, 2])
        let propagator = Held(lp)
        #expect(propagator.propagate(workLimit: -1) == .limit)
        let work = propagator.work
        // x0 moves (two stored entries), x1 moves (one), x2 has a zero coefficient.
        let holds = propagator.tightenExtra(columns: [0, 1, 2], coefficients: [1, 1, 0], atLeast: 3)
        #expect(holds && propagator.lower == [1, 1, 0])
        #expect(propagator.work - work == 3 + 2 + 1, "\(propagator.work - work)")
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        let quiet = propagator.work
        #expect(propagator.tightenExtra(columns: [0, 1], coefficients: [1, 1], atLeast: 3))
        #expect(propagator.work - quiet == 2 && propagator.queue.isEmpty)
        // A row that closes counts its terms too, and undo brings the queue of the mark back.
        let mark = propagator.mark()
        #expect(propagator.tightenExtra(columns: [2], coefficients: [1], atLeast: 1))
        #expect(propagator.queue.rows == [1, 2])
        #expect(propagator.tightenExtra(columns: [2], coefficients: [1], atLeast: 3) == false)
        propagator.undo(to: mark)
        #expect(propagator.queue.isEmpty && propagator.lower == [1, 1, 0])
    }
}
