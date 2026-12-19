// The promise of `LinearPropagator` on random small models (specification v0.2 §8.2, row
// PRP-01.8): propagation keeps every point that is feasible, and every point that the incumbent
// rule of §4.1 admits. The points are listed by brute force in this file; nothing that is
// expected is read from the propagator.
//
// The models come from fixed seeds (`SeededGenerator`). A failure prints the seed and the model.
// The counts at the end of each test keep it from passing on models that ask nothing; their
// floors are about half of what the 200 models give.

import Testing
import ZTronLPTestSupport
@testable import ZTronLPCore

/// r: the incumbent rule's allowance for rounding, 1e4 units in the last place.
fileprivate let roundoff = 1e4 * Double.ulpOfOne

/// τ: `Tolerances.default.primalFeasibility`.
fileprivate let tau = 1e-7

/// The incumbent rule, `IncumbentRule.admits` of
/// `Sources/ZTronLPBranchAndBound/IncumbentRule.swift` (§4.1) as it stands since 2026-12-17,
/// written again: it lives in a module this test target does not import.
fileprivate func admits(_ point: [Double], on lp: CompiledLP, feasibility: Double) -> Bool {
    guard point.count == lp.n else { return false }
    for column in lp.integerColumns {
        let v = point[Int(column)]
        if v != v.rounded() { return false }
    }
    for j in 0..<lp.n {
        let v = point[j]
        guard v.isFinite else { return false }
        if v < lp.xl[j] - (feasibility + roundoff * Swift.abs(lp.xl[j])) { return false }
        if v > lp.xu[j] + (feasibility + roundoff * Swift.abs(lp.xu[j])) { return false }
    }
    var activity = [Double](repeating: 0, count: lp.m)
    var magnitude = [Double](repeating: 0, count: lp.m)
    var largest = [Double](repeating: 0, count: lp.m)
    let a = lp.a
    for j in 0..<lp.n {
        let v = point[j]
        for p in a.colStart[j]..<a.colStart[j + 1] {
            let i = Int(a.rowIndex[p])
            let term = a.values[p] * v
            activity[i] += term
            magnitude[i] += Swift.abs(term)
            largest[i] = Swift.max(largest[i], Swift.abs(a.values[p]))
        }
    }
    for i in 0..<lp.m {
        if lp.rl[i].isFinite || lp.ru[i].isFinite, !magnitude[i].isFinite { return false }
        let unit = largest[i] > 0 ? Swift.min(1, largest[i]) : 1
        let slack = feasibility * unit + roundoff * magnitude[i]
        if !(activity[i] >= lp.rl[i] - slack && activity[i] <= lp.ru[i] + slack) { return false }
    }
    return true
}

/// The room of a finite bound for a continuous coordinate: max(0, τ + r·abs(bound)) (§8.2, the
/// crossing test).
fileprivate func room(_ bound: Double) -> Double {
    Swift.max(0, tau + roundoff * Swift.abs(bound))
}

/// Whether the bounds [`lower`, `upper`] of one column keep the value `v`: an integer column
/// within the bounds, a continuous one within the room of each finite bound. A missing bound
/// (−∞ below, +∞ above) keeps every value, a bound infinite the wrong way keeps none.
fileprivate func keeps(_ v: Double, lower: Double, upper: Double, integer: Bool) -> Bool {
    if lower == .infinity || upper == -.infinity { return false }
    let aboveLower = lower == -.infinity || v >= (integer ? lower : lower - room(lower))
    let belowUpper = upper == .infinity || v <= (integer ? upper : upper + room(upper))
    return aboveLower && belowUpper
}

/// Calls `body` with every point of the product of `values`, the last column running fastest.
fileprivate func forEachPoint<Value>(of values: [[Value]], _ body: ([Value]) -> Void) {
    if values.contains(where: \.isEmpty) { return }
    var index = [Int](repeating: 0, count: values.count)
    var point = values.map { $0[0] }
    while true {
        body(point)
        var j = values.count - 1
        while j >= 0 && index[j] == values[j].count - 1 {
            index[j] = 0
            point[j] = values[j][0]
            j -= 1
        }
        if j < 0 { return }
        index[j] += 1
        point[j] = values[j][index[j]]
    }
}

/// The problem with the dense rows `rows` (a coefficient 0 is not stored).
fileprivate func problem(
    rows: [[Double]], rl: [Double], ru: [Double], xl: [Double], xu: [Double], integerColumns: [Int32]
) -> CompiledLP {
    var triplets: [(row: Int, col: Int, value: Double)] = []
    for (i, row) in rows.enumerated() {
        for (j, value) in row.enumerated() where value != 0 {
            triplets.append((row: i, col: j, value: value))
        }
    }
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: rows.count, cols: xl.count, triplets),
        c: [Double](repeating: 0, count: xl.count), xl: xl, xu: xu, rl: rl, ru: ru,
        integerColumns: integerColumns)
}

/// The model in one line, each double to its last digit, for the message of a failure.
fileprivate func described(_ lp: CompiledLP) -> String {
    let rows = (0..<lp.m).map { i in
        let terms = lp.aT.range(ofColumn: i).map { "\(lp.aT.values[$0])*x\(lp.aT.rowIndex[$0])" }
        return "\(lp.rl[i]) <= \(terms.joined(separator: " + ")) <= \(lp.ru[i])"
    }
    return "\(rows.joined(separator: "; ")); xl \(lp.xl), xu \(lp.xu), integer \(lp.integerColumns)"
}

/// Whether two arrays hold the same doubles bit for bit.
fileprivate func sameBits(_ a: [Double], _ b: [Double]) -> Bool {
    a.count == b.count && zip(a, b).allSatisfy { $0.bitPattern == $1.bitPattern }
}

/// A pure-integer model in integers; `nil` is a missing side. Every coefficient, bound, side
/// and activity is an integer far below 2⁵³, so the doubles of `lp` are exact and so is the
/// feasibility of a point, decided in `Int`.
fileprivate struct IntegerModel {
    var rows: [[Int]] = []
    var rl: [Int?] = []
    var ru: [Int?] = []
    var domains: [ClosedRange<Int>] = []

    /// `columns` columns with domains of 1 to 5 values inside [−4, 6] and `rowCount` rows with
    /// coefficients in [−3, 3]. The sides of a row lie up to `slack` from its activity at a
    /// random point of the domains, on either side of it; one row in four lacks a side.
    init(columns: Int, rowCount: Int, slack: ClosedRange<Int>, rng: inout SeededGenerator) {
        for _ in 0..<columns {
            let lower = rng.integer(in: -4...2)
            domains.append(lower...(lower + rng.integer(in: 0...4)))
        }
        let reference = domains.map { rng.integer(in: $0) }
        for _ in 0..<rowCount {
            let row = (0..<columns).map { _ in rng.integer(in: -3...3) }
            let activity = zip(row, reference).reduce(0) { $0 + $1.0 * $1.1 }
            let lower = activity - rng.integer(in: slack)
            let upper = Swift.max(lower, activity + rng.integer(in: slack))
            let missing = rng.integer(in: 0...7)
            rows.append(row)
            rl.append(missing == 0 ? nil : lower)
            ru.append(missing == 1 ? nil : upper)
        }
    }

    var lp: CompiledLP {
        problem(
            rows: rows.map { $0.map(Double.init) }, rl: rl.map { $0.map(Double.init) ?? -.infinity },
            ru: ru.map { $0.map(Double.init) ?? .infinity }, xl: domains.map { Double($0.lowerBound) },
            xu: domains.map { Double($0.upperBound) }, integerColumns: domains.indices.map { Int32($0) })
    }

    /// Whether every row holds at `point`, exactly.
    func isFeasible(_ point: [Int]) -> Bool {
        for i in rows.indices {
            var activity = 0
            for j in point.indices { activity += rows[i][j] * point[j] }
            if let lower = rl[i], activity < lower { return false }
            if let upper = ru[i], activity > upper { return false }
        }
        return true
    }

    /// The feasible points with each column in `domains`, by a loop over all of them.
    func feasiblePoints(in domains: [ClosedRange<Int>]) -> [[Int]] {
        var points: [[Int]] = []
        forEachPoint(of: domains.map(Array.init)) { if isFeasible($0) { points.append($0) } }
        return points
    }
}

/// A mixed model off a grid of step 0.25, and the grid points to be tried on it.
fileprivate struct MixedModel {
    var lp: CompiledLP
    /// The same problem with its rows in the reverse order.
    var reversed: CompiledLP
    /// Per column, the grid values tried: multiples of 0.25 for a continuous column, integers
    /// for an integer one, from the grid value of its lower to that of its upper bound. Where
    /// a bound is missing they reach 2 past the other, or from −1 to 1 when both are.
    var values: [[Double]]

    /// 1 to 4 columns and 1 to 4 rows with coefficients among 0, ±0.25, ±0.5, ±1, ±2 and ±3. A
    /// bound is a multiple of 0.25, a side the multiple of 0.25 nearest to the activity at a
    /// random grid point, or up to 0.5 outside it; each is then moved by `move`.
    init(rng: inout SeededGenerator) {
        let columns = rng.integer(in: 1...4)
        let rowCount = rng.integer(in: 1...4)
        var xl: [Double] = []
        var xu: [Double] = []
        var integerColumns: [Int32] = []
        var values: [[Double]] = []
        for j in 0..<columns {
            let integer = rng.integer(in: 0...1) == 0
            if integer { integerColumns.append(Int32(j)) }
            // In quarters: the lower bound, and the upper one at most 2 above it.
            let lower = rng.integer(in: -8...4)
            let upper = lower + rng.integer(in: 0...8)
            let missing = rng.integer(in: 0...9)
            let noLower = missing == 0 || missing == 1
            let noUpper = missing == 1 || missing == 2
            xl.append(noLower ? -.infinity : Double(lower) / 4 + Self.move(&rng))
            xu.append(noUpper ? .infinity : Double(upper) / 4 + Self.move(&rng))
            let first = noLower ? (noUpper ? -4 : upper - 8) : lower
            let last = noUpper ? (noLower ? 4 : lower + 8) : upper
            values.append((first...last).filter { !integer || $0 % 4 == 0 }.map { Double($0) / 4 })
        }
        // An integer column whose grid holds no integer takes part with the value 0.
        let reference = values.map { $0.isEmpty ? 0 : $0[rng.integer(in: 0...($0.count - 1))] }
        let coefficients = [0, 0.25, -0.25, 0.5, -0.5, 1, -1, 2, -2, 3, -3]
        var rows: [[Double]] = []
        var rl: [Double] = []
        var ru: [Double] = []
        for _ in 0..<rowCount {
            let row = (0..<columns).map { _ in coefficients[rng.integer(in: 0...(coefficients.count - 1))] }
            let activity = zip(row, reference).reduce(0) { $0 + $1.0 * $1.1 }
            let side = (activity * 4).rounded() / 4
            let missing = rng.integer(in: 0...3)
            rows.append(row)
            rl.append(
                missing == 0 ? -.infinity : side - Double(Swift.max(0, rng.integer(in: -2...2))) / 4 + Self.move(&rng))
            ru.append(
                missing == 1 ? .infinity : side + Double(Swift.max(0, rng.integer(in: -2...2))) / 4 + Self.move(&rng))
        }
        self.values = values
        lp = problem(rows: rows, rl: rl, ru: ru, xl: xl, xu: xu, integerColumns: integerColumns)
        reversed = problem(
            rows: rows.reversed(), rl: rl.reversed(), ru: ru.reversed(), xl: xl, xu: xu,
            integerColumns: integerColumns)
    }

    /// How far a bound or a side is moved off the grid: not at all, by exactly τ, by up to τ,
    /// or by up to 2τ, in either direction.
    private static func move(_ rng: inout SeededGenerator) -> Double {
        let sign: Double = rng.integer(in: 0...1) == 0 ? -1 : 1
        let share = Double(rng.integer(in: 0...1000)) / 1000
        switch rng.integer(in: 0...4) {
        case 0: return 0
        case 1: return sign * tau
        case 2, 3: return sign * share * tau
        default: return sign * share * 2 * tau
        }
    }
}

@Suite("LinearPropagator: every feasible and every admitted point is kept")
struct PropagationTestsFeasiblePoints {
    /// How many random models each test takes, in a debug build too: 200 take 0.1 s there, and
    /// the first 40 miss an allowance without the room of the continuous columns (the review of
    /// the group, G4).
    private static let modelCount = 200

    /// A limit no model here comes near unless integer columns without a bound creep.
    private static let workLimit = 100_000

    /// Pure-integer models with at most 6 columns and domains of at most 5 values: each feasible
    /// point, listed by brute force, lies inside the propagated bounds, `.infeasible` is not
    /// said while there is one, and two runs give the same bounds.
    ///
    /// Then 100 single-row models with one column fixed to a value of its domain: `.infeasible`
    /// only when no point survives the fix, and always when the fix puts the row's activity
    /// range, computed here, outside its sides. Between the two nothing is asked: `2x₁ + 2x₂ = 1`
    /// has no integer point, and no bound moves.
    @Test func propagationKeepsEveryFeasiblePoint() {
        var pointsChecked = 0
        var modelsWithAPoint = 0
        var modelsMoved = 0
        var infeasible = 0
        for seed in 0..<UInt64(Self.modelCount) {
            var rng = SeededGenerator(seed: seed &+ 0x5EED_0181)
            let columns = rng.integer(in: 2...6)
            let rowCount = rng.integer(in: 1...4)
            // A negative slack puts a side past the reference point: some models have no point.
            let model = IntegerModel(columns: columns, rowCount: rowCount, slack: -1...3, rng: &rng)
            let lp = model.lp
            var propagator = LinearPropagator(lp)
            let verdict = propagator.propagate(workLimit: Self.workLimit)
            var again = LinearPropagator(lp)
            let secondVerdict = again.propagate(workLimit: Self.workLimit)
            #expect(
                verdict == secondVerdict && sameBits(propagator.lower, again.lower)
                    && sameBits(propagator.upper, again.upper),
                "seed \(seed): two runs differ on \(described(lp))")

            let points = model.feasiblePoints(in: model.domains)
            let lost = points.first { point in
                point.indices.contains {
                    !(propagator.lower[$0] <= Double(point[$0]) && Double(point[$0]) <= propagator.upper[$0])
                }
            }
            #expect(
                lost == nil,
                "seed \(seed): \(lost ?? []) outside \(propagator.lower), \(propagator.upper) on \(described(lp))")
            var saysInfeasible = false
            if case .infeasible = verdict { saysInfeasible = true }
            #expect(
                !(saysInfeasible && !points.isEmpty),
                "seed \(seed): \(verdict) with the point \(points.first ?? []) on \(described(lp))")

            pointsChecked += points.count
            if !points.isEmpty { modelsWithAPoint += 1 }
            if saysInfeasible { infeasible += 1 }
            if !points.isEmpty && (propagator.lower != lp.xl || propagator.upper != lp.xu) { modelsMoved += 1 }
        }

        var fixedInfeasible = 0
        var rangeOutside = 0
        var survived = 0
        for seed in 0..<UInt64(100) {
            var rng = SeededGenerator(seed: seed &+ 0x5EED_0182)
            let columns = rng.integer(in: 1...4)
            let model = IntegerModel(columns: columns, rowCount: 1, slack: -1...2, rng: &rng)
            let lp = model.lp
            let column = rng.integer(in: 0...(columns - 1))
            let value = rng.integer(in: model.domains[column])
            var domains = model.domains
            domains[column] = value...value

            var propagator = LinearPropagator(lp)
            propagator.fix(column: column, value: Double(value))
            let verdict = propagator.propagate(workLimit: Self.workLimit)
            var saysInfeasible = false
            if case .infeasible = verdict { saysInfeasible = true }

            // The row's activity range over the domains after the fix, in integers.
            var minimum = 0
            var maximum = 0
            for (a, domain) in zip(model.rows[0], domains) {
                minimum += Swift.min(a * domain.lowerBound, a * domain.upperBound)
                maximum += Swift.max(a * domain.lowerBound, a * domain.upperBound)
            }
            let outside = model.ru[0].map { minimum > $0 } ?? false || model.rl[0].map { maximum < $0 } ?? false
            let points = model.feasiblePoints(in: domains)
            #expect(
                !(saysInfeasible && !points.isEmpty),
                "seed \(seed), x\(column) = \(value): \(verdict) with \(points.first ?? []) on \(described(lp))")
            #expect(
                saysInfeasible || !outside,
                "seed \(seed), x\(column) = \(value): \(verdict), range [\(minimum), \(maximum)] on \(described(lp))")
            if saysInfeasible { fixedInfeasible += 1 }
            if outside { rangeOutside += 1 }
            if !points.isEmpty { survived += 1 }
        }
        print(
            "PRP-01.8 feasible points: \(pointsChecked) points, \(modelsWithAPoint) models with one,",
            "\(modelsMoved) of them moved, \(infeasible) infeasible; single rows: \(fixedInfeasible) infeasible,",
            "\(rangeOutside) ranges outside, \(survived) with a point")
        // Measured: 5,486, 138, 109, 52, then 39, 32 and 61 of the 100 single rows.
        #expect(pointsChecked >= 2_700)
        #expect(modelsWithAPoint >= 70)
        #expect(modelsMoved >= 55)
        #expect(infeasible >= 26)
        #expect(fixedInfeasible >= 20)
        #expect(rangeOutside >= 16)
        #expect(survived >= 30)
    }

    /// Mixed models with at most 4 columns, their sides and bounds moved by up to 2τ off a grid
    /// of step 0.25: every grid point that the incumbent rule admits lies within the propagated
    /// bounds (`keeps`), and the result is not `.infeasible` when there is such a point, with
    /// the rows in the given order and in the reverse. The room of `keeps` is for the bounds as
    /// given: a bound that the propagation has set holds at every admitted point as it is (§8.2),
    /// and that is asked of every such bound of a continuous column, with no room.
    ///
    /// The coefficients, multiples of 0.25, and the grid points make every activity exact, so
    /// that the rule at τ = 0 and without its rounding is the exact problem: the last count is
    /// of the models with a point that only the tolerance admits.
    @Test func noAdmittedPointIsExcluded() {
        var pointsChecked = 0
        var modelsWithAPoint = 0
        var modelsMoved = 0
        var infeasible = 0
        var limited = 0
        var modelsByTolerance = 0
        var boundsSet = 0
        for seed in 0..<UInt64(Self.modelCount) {
            var rng = SeededGenerator(seed: seed &+ 0x5EED_0183)
            let model = MixedModel(rng: &rng)
            let integer = model.lp.integerMask()
            var admitted: [[Double]] = []
            forEachPoint(of: model.values) {
                if admits($0, on: model.lp, feasibility: tau) { admitted.append($0) }
            }
            pointsChecked += admitted.count
            if !admitted.isEmpty { modelsWithAPoint += 1 }
            if admitted.contains(where: { !Self.meetsTheRowsExactly($0, model.lp) }) { modelsByTolerance += 1 }

            var moved = false
            for (order, lp) in [("given", model.lp), ("reverse", model.reversed)] {
                var propagator = LinearPropagator(lp)
                let lower = propagator.lower
                let upper = propagator.upper
                let verdict = propagator.propagate(workLimit: Self.workLimit)
                var saysInfeasible = false
                if case .infeasible = verdict { saysInfeasible = true }
                if verdict == .limit { limited += 1 }
                #expect(
                    !(saysInfeasible && !admitted.isEmpty),
                    "seed \(seed), \(order) order: \(verdict) with \(admitted.first ?? []) on \(described(lp))")
                let lost = admitted.first { point in
                    point.indices.contains {
                        !keeps(
                            point[$0], lower: propagator.lower[$0], upper: propagator.upper[$0], integer: integer[$0])
                    }
                }
                #expect(
                    lost == nil,
                    "seed \(seed), \(order) order: \(lost ?? []) outside \(propagator.lower), \(propagator.upper) on \(described(lp))"
                )
                for j in 0..<lp.n where !integer[j] && !admitted.isEmpty {
                    let (low, high) = (propagator.lower[j], propagator.upper[j])
                    if low != lower[j] {
                        boundsSet += 1
                        #expect(
                            admitted.allSatisfy { low <= $0[j] },
                            "seed \(seed), \(order) order: x\(j) >= \(low) was set and cuts a point off \(described(lp))")
                    }
                    if high != upper[j] {
                        boundsSet += 1
                        #expect(
                            admitted.allSatisfy { $0[j] <= high },
                            "seed \(seed), \(order) order: x\(j) <= \(high) was set and cuts a point off \(described(lp))")
                    }
                }
                if saysInfeasible { infeasible += 1 }
                if !admitted.isEmpty && (propagator.lower != lower || propagator.upper != upper) { moved = true }
            }
            if moved { modelsMoved += 1 }
        }
        print(
            "PRP-01.8 admitted points: \(pointsChecked) points, \(modelsWithAPoint) models with one,",
            "\(modelsMoved) of them moved, \(infeasible) infeasible and \(limited) limit verdicts of two a model,",
            "\(modelsByTolerance) models with a point the exact rows refuse,",
            "\(boundsSet) bounds of continuous columns set")
        // Measured: 1,201, 126, 98, 116, 74 and 258.
        #expect(pointsChecked >= 600)
        #expect(modelsWithAPoint >= 60)
        #expect(modelsMoved >= 50)
        #expect(infeasible >= 58)
        #expect(modelsByTolerance >= 37)
        #expect(boundsSet >= 130)
    }

    /// Whether `point` meets the sides of every row with no tolerance (the activities are exact
    /// on the grid).
    private static func meetsTheRowsExactly(_ point: [Double], _ lp: CompiledLP) -> Bool {
        (0..<lp.m).allSatisfy { i in
            let activity = lp.aT.range(ofColumn: i).reduce(0) { $0 + lp.aT.values[$1] * point[Int(lp.aT.rowIndex[$1])] }
            return lp.rl[i] <= activity && activity <= lp.ru[i]
        }
    }
}
