// Two repairs of cuts that healthy rows lost (the closing reviews of groups CUT-05 and CUT-06):
// - the free columns of a cut paid together, where they share their rows (`GomoryCuts.gomoryCut`, §6.5 step 4;
//   `verification/lean/GomoryJointPay.lean`); the step itself is tested in `CutTests+JointPayParts.swift`;
// - the terms a cut drops where the raises of §6.7 leave it more of them than the limit (`Cut.clean`).
// Every "holds" below is decided without rounding (`ExpansionSum`).

import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// A sum of products of doubles, exact: parts that do not overlap, in increasing magnitude, so that the last one has the
/// sign of the sum. (Shewchuk's growing expansion; no number of these tests is near the ends of the range.)
struct ExpansionSum {
    private var parts: [Double] = []
    init(_ x: Double = 0) { add(x) }
    mutating func add(_ x: Double) {
        var (carried, grown) = (x, [Double]())
        for part in parts {
            let sum = carried + part
            let rest = Tableau.sumRemainder(carried, part, sum: sum)
            if rest != 0 { grown.append(rest) }
            carried = sum
        }
        if carried != 0 { grown.append(carried) }
        parts = grown
    }
    static func + (a: ExpansionSum, b: ExpansionSum) -> ExpansionSum {
        var sum = a
        for part in b.parts { sum.add(part) }
        return sum
    }
    static func * (a: ExpansionSum, b: ExpansionSum) -> ExpansionSum {
        var sum = ExpansionSum()
        for x in a.parts {
            for y in b.parts {
                sum.add((-(x * y)).addingProduct(x, y))
                sum.add(x * y)
            }
        }
        return sum
    }
    static func - (a: ExpansionSum, b: ExpansionSum) -> ExpansionSum { a + b * ExpansionSum(-1) }
    /// −1, 0 or 1.
    var sign: Int { parts.last.map { $0 > 0 ? 1 : -1 } ?? 0 }
}

/// Σ a_j·x_j, exact.
func expansionDot(_ a: [Double], _ x: [Double]) -> ExpansionSum {
    zip(a, x).reduce(ExpansionSum()) { $0 + ExpansionSum($1.0) * ExpansionSum($1.1) }
}

@Suite struct CutJointPayTests {
    /// The family of the finding. x₀ is an integer and free, x₁ free, x₂ in a box, x₃ and x₄ have one bound, and two rows
    /// hold all five: no order of single pays exists, for whichever free column is paid first takes both rows. The basis is
    /// x₀ and x₁, the point its vertex. The entries of x₁ are a power of two apart, so that the multipliers of the tableau
    /// row take it out exactly: a row that holds a free column by its rounding gives no cut.
    private struct SharedRows {
        var rows: [[Double]]
        var rl, ru, xl, xu: [Double]
        var status: [BasisStatus]
        var point: [Double]

        /// Rows with two sides, one point for about half of them; or, with `oneSided`, each row with one of its sides.
        init(seed: UInt64, oneSided: Bool) {
            var g = SeededGenerator(seed: seed)
            func pick(_ values: [Double]) -> Double { values.randomElement(using: &g) ?? 0 }
            func entry() -> Double { pick([0.1, 0.3, 0.7, 1.1, 1.7, 2, 3, 5]) * pick([-1, 1]) }
            let infinity = Double.infinity
            var determinant = 0.0
            repeat {
                rows = (0..<2).map { _ in (0..<5).map { _ in entry() } }
                rows[1][1] = rows[0][1] * pick([-2, -1, -0.5, 0.5, 1, 4])
                determinant = rows[0][0] * rows[1][1] - rows[0][1] * rows[1][0]
            } while abs(determinant) < 0.1
            xl = [-infinity, -infinity, pick([-4.75, -1, 0]), pick([0, 1.55, -2.5]), -infinity]
            xu = [infinity, infinity, pick([1, 2.5, 7]), infinity, pick([0, 3.2, -1])]
            status = [.basic, .basic, pick([0, 1]) == 0 ? .atLower : .atUpper, .atLower, .atUpper]
            point = [0, 0, status[2] == .atLower ? xl[2] : xu[2], xl[3], xu[4]]
            // Sides around a point whose x₀ is an integer, so that the model has one.
            var inside = [0, pick([-6.3, 0, 12.9]), xl[2] + 0.5, xl[3], xu[4]]
            inside[0] = Double(Int.random(in: -30...30, using: &g))
            inside[3] += pick([0.25, 2])
            inside[4] -= pick([0.75, 3])
            (rl, ru) = ([], [])
            for i in 0..<2 {
                let activity = zip(rows[i], inside).reduce(0) { $0 + $1.0 * $1.1 }
                let (isEquality, isAtLower) = (!oneSided && pick([0, 1]) == 0, pick([0, 1]) == 0)
                rl.append(isEquality ? activity : oneSided && !isAtLower ? -infinity : activity - pick([0.35, 4]))
                ru.append(isEquality ? activity : oneSided && isAtLower ? infinity : activity + pick([0.35, 4]))
                status.append(isEquality ? .fixed : isAtLower ? .atLower : .atUpper)
            }
            let sides = (0..<2).map { status[5 + $0] == .atUpper ? ru[$0] : rl[$0] }
            let rest = (0..<2).map { i in sides[i] - (2..<5).reduce(0) { $0 + rows[i][$1] * point[$1] } }
            point[0] = (rest[0] * rows[1][1] - rest[1] * rows[0][1]) / determinant
            point[1] = (rows[0][0] * rest[1] - rows[1][0] * rest[0]) / determinant
        }

        var lp: CompiledLP {
            denseMIP(c: [0, 0, 0, 0, 0], rows: rows, rl: rl, ru: ru, xl: xl, xu: xu, integer: [0])
        }

        /// How many feasible points with x₀ an integer are tried, and how many of them the cut cuts off: x₀ and x₄ near the
        /// vertex and 2⁶⁰ away, where an error of 1e-17 in a coefficient is 10 in the cut; x₂ at its bounds; each row at each
        /// of its sides, and 2⁶⁰ off a single one. x₁ and x₃ solve the two rows, as fractions over the determinant D, and x₃
        /// has to be at or above its bound. All exact.
        func cutOff(by cut: Cut) -> (tried: Int, off: Int) {
            var c = [Double](repeating: 0, count: 5)
            for (column, a) in zip(cut.columns, cut.coefficients) { c[Int(column)] = a }
            func e(_ i: Int, _ j: Int) -> ExpansionSum { ExpansionSum(rows[i][j]) }
            let determinant = e(0, 1) * e(1, 3) - e(1, 1) * e(0, 3)
            guard determinant.sign != 0 else { return (0, 0) }
            let activities = (0..<2).map { i -> [Double] in
                if rl[i] == ru[i] { return [rl[i]] }
                return [rl[i].isFinite ? rl[i] : ru[i] - 0x1p60, ru[i].isFinite ? ru[i] : rl[i] + 0x1p60]
            }
            var (tried, off) = (0, 0)
            let near = point[0].rounded(.down)
            for x0 in [near - 0x1p60, near, near + 1, near + 0x1p60] {
                for x2 in [xl[2], xu[2]] {
                    for x4 in [xu[4], xu[4] - 0x1p60] {
                        for first in activities[0] {
                            for second in activities[1] {
                                let b = [first, second].enumerated().map { i, activity -> ExpansionSum in
                                    ExpansionSum(activity) - expansionDot([rows[i][0], rows[i][2], rows[i][4]], [x0, x2, x4])
                                }
                                // D·x₁ and D·x₃.
                                let one = b[0] * e(1, 3) - b[1] * e(0, 3)
                                let three = e(0, 1) * b[1] - e(1, 1) * b[0]
                                let above = three - ExpansionSum(xl[3]) * determinant
                                guard above.sign * determinant.sign >= 0 else { continue }
                                tried += 1
                                let known = expansionDot([c[0], c[2], c[4], cut.lower], [x0, x2, x4, -1])
                                let slack = known * determinant + ExpansionSum(c[1]) * one + ExpansionSum(c[3]) * three
                                if slack.sign * determinant.sign < 0 { off += 1 }
                            }
                        }
                    }
                }
            }
            return (tried, off)
        }
    }

    /// The rows of x₀ of 200 models: how many `gomoryRow` accepts, how many of those lose their cut to the pays of one
    /// column at a time (`.unbounded` until 2026-12-28), how many have no cut now, and what the cuts do. Measured: 107
    /// accepted, of which 74 had no cut with two sides on each row and 106 with one; none has no cut now.
    private func measure(
        oneSided: Bool
    ) throws -> (accepted: Int, withoutSinglePays: Int, lost: Int, tried: Int, off: Int, least: Double) {
        var result = (accepted: 0, withoutSinglePays: 0, lost: 0, tried: 0, off: 0, least: Double.infinity)
        for seed in 1...UInt64(200) {
            let model = SharedRows(seed: seed, oneSided: oneSided)
            let lp = model.lp
            let basis = Basis(status: model.status, basic: [0, 1])
            let bounds = GomoryCuts.bounds(of: lp)
            let row = try Tableau(lp: lp, basis: basis, x: model.point).row(ofBasicColumn: 0)
            guard case .success(let gomory) = GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: model.point, bounds: bounds)
            else { continue }
            result.accepted += 1
            var single = GomoryCuts.Substitution(structuralColumns: 5)
            single.substituteStructurals(of: gomory)
            single.substituteLogicals(of: gomory, lp: lp)
            if case .some(.unbounded) = single.payFreeColumns(of: gomory, lp: lp, bounds: bounds) { result.withoutSinglePays += 1 }
            let cutOfTheRow = GomoryCuts.gomoryCut(fromRow: row, lp: lp, basis: basis, x: model.point, minEfficacy: 0)
            guard case .success(let cut) = cutOfTheRow else {
                result.lost += 1
                continue
            }
            result.least = min(result.least, cut.violation(at: model.point))
            let points = model.cutOff(by: cut)
            result.tried += points.tried
            result.off += points.off
            #expect(points.off == 0, "seed \(seed): \(cut) cuts off \(points.off) of \(points.tried) feasible points")
        }
        print("CutJointPayTests: oneSided \(oneSided), \(result)")
        return result
    }

    /// The regression test of `freeColumnsThatOnlyTwoRowsTogetherCanPayKeepTheirCut` on the family: with two sides on each
    /// row every row has its cut, and none cuts off a feasible point with x₀ an integer, near or far.
    @Test func rowsThatShareTheirFreeColumnsKeepTheirCutsAndNoneCutsOffAPoint() throws {
        let result = try measure(oneSided: false)
        #expect(result.lost == 0 && result.off == 0, "\(result)")
        #expect(result.accepted > 50 && result.withoutSinglePays > 30 && result.tried > 500, "\(result)")
        #expect(result.least > 0.9, "\(result)")
    }

    /// The same with one side on each row, which can be added in one direction only. A pay in the wrong one would cut off
    /// the points 2⁶⁰ off the side. Every row has its cut here too: where the terms of the two rows cancel on x₁, so that
    /// its coefficient is rounding and has to end at exactly 0, the two rows push it opposite ways.
    @Test func rowsWithOneSideAreAddedInTheirDirectionOnly() throws {
        let result = try measure(oneSided: true)
        #expect(result.lost == 0 && result.off == 0, "\(result)")
        #expect(result.accepted > 50 && result.withoutSinglePays > 30 && result.tried > 500, "\(result)")
        #expect(result.least > 0.9, "\(result)")
    }
}

@Suite struct CutSupportLimitTests {
    /// n columns in the bounds given, no row that matters, and a cut of a family without a relaxation: `clean` is the
    /// settling of the small terms and nothing else.
    private func box(_ lower: [Double], _ upper: [Double]) -> CompiledLP {
        denseMIP(
            c: [Double](repeating: 0, count: lower.count), rows: [[Double](repeating: 1, count: lower.count)],
            rl: [-.infinity], ru: [.infinity], xl: lower, xu: upper, integer: [])
    }

    private func cut(_ coefficients: [Double], atLeast lower: Double) -> Cut {
        Cut(columns: coefficients.indices.map { Int32($0) }, coefficients: coefficients, atLeast: lower, family: .knapsackCover)
    }

    /// Whether `cleaned` holds wherever `cut` does at the point y of the box: its slack there is at least the cut's own.
    private func holds(_ cleaned: Cut, whereHolds cut: Cut, at y: [Double]) -> Bool {
        func slack(_ c: Cut) -> ExpansionSum { expansionDot(c.coefficients, c.columns.map { y[Int($0)] }) - ExpansionSum(c.lower) }
        return (slack(cleaned) - slack(cut)).sign >= 0
    }

    @Test func aCutOverTheLimitDropsAsManyTermsAsItHasTooManyAndTheCheapest() throws {
        // 1·x₀ and the 104 terms k·2⁻⁶⁰·x_k on [0, 1], every column at 0: a raise takes nothing at the point, a drop its
        // coefficient. The rule of §6.7 raises all 104, 105 terms for a limit of 100, so five are dropped: the first five,
        // the smallest, each for its coefficient off the right side, which `loweredBound` rounds down by a step of 2⁻⁵³.
        let n = 105
        let lp = box([Double](repeating: 0, count: n), [Double](repeating: 1, count: n))
        let given = cut([1] + (1..<n).map { Double($0) * 0x1p-60 }, atLeast: 1)
        let cleaned = try #require(given.clean(against: lp, minEfficacy: -.infinity, at: [Double](repeating: 0, count: n)))
        #expect(cleaned.columns == [0] + (6..<105).map { Int32($0) })
        #expect(cleaned.coefficients == [1] + [Double](repeating: Cut.floorRatio, count: 99))
        #expect(cleaned.lower == 1 - 5 * 0x1p-53, "\(cleaned.lower)")
        // The price is what the drop takes at the point beyond the raise, not the size of the term: with the point at 1/2
        // on the column of the smallest, its raise costs half the floor and the rule itself drops it; with the upper
        // bounds at 1000 on the next four, their drops cost more than those of the terms after them.
        var (upper, x) = ([Double](repeating: 1, count: n), [Double](repeating: 0, count: n))
        x[1] = 0.5
        for j in 2...5 { upper[j] = 1000 }
        let other = try #require(given.clean(against: box([Double](repeating: 0, count: n), upper), minEfficacy: -.infinity, at: x))
        #expect(other.columns == [0, 2, 3, 4, 5] + (10..<105).map { Int32($0) }, "\(other.columns)")
        // Beyond the raise: 104·2⁻⁶⁰ on x₁₀₄ costs as much as before to drop, but with the point a little above the bound
        // where it is raised the raise costs nearly as much, so it is among the five and x₅ stays.
        x = [Double](repeating: 0, count: n)
        x[104] = 104 * 0x1p-60 / Cut.floorRatio * 0.99
        let beyond = try #require(given.clean(against: lp, minEfficacy: -.infinity, at: x))
        #expect(beyond.columns == [0] + (5..<104).map { Int32($0) }, "\(beyond.columns)")
    }

    @Test func aCutWithinTheLimitIsCleanedByTheRuleAlone() throws {
        // 100 terms, the limit: all 99 small ones are raised and none is dropped, and `lower` does not move. The same with
        // 300 columns in the problem, limit 150, and 150 terms.
        for (n, terms) in [(100, 100), (300, 150)] {
            let zeros = [Double](repeating: 0, count: n)
            let lp = box(zeros, [Double](repeating: 1, count: n))
            let given = cut([1] + [Double](repeating: 1e-15, count: terms - 1), atLeast: 0.5)
            let cleaned = try #require(given.clean(against: lp, minEfficacy: -.infinity, at: zeros))
            #expect(cleaned.coefficients == [1] + [Double](repeating: Cut.floorRatio, count: terms - 1))
            #expect(cleaned.lower == 0.5 && cleaned.columns.count == terms)
        }
    }

    @Test func aCutThatHasNoCleaningWithinTheLimitIsStillRejected() {
        // 101 terms and one too many. No upper bound: a term with a coefficient above 0 has no drop. With one column in
        // the box there is one drop, and the cut is back. 101 ordinary terms have no cleaning at all.
        let n = 101
        let zeros = [Double](repeating: 0, count: n)
        var upper = [Double](repeating: .infinity, count: n)
        let given = cut([1] + [Double](repeating: 1e-15, count: n - 1), atLeast: 0.5)
        #expect(given.clean(against: box(zeros, upper), minEfficacy: -.infinity, at: zeros) == nil)
        upper[40] = 1
        let cleaned = given.clean(against: box(zeros, upper), minEfficacy: -.infinity, at: zeros)
        #expect(cleaned?.columns == (0..<101).filter { $0 != 40 }.map { Int32($0) })
        let dense = cut([Double](repeating: 1, count: n), atLeast: 0.5)
        #expect(dense.clean(against: box(zeros, [Double](repeating: 1, count: n)), minEfficacy: -.infinity, at: zeros) == nil)
    }

    @Test func aDropThatTakesTheViolationIsRejectedByTheEfficacy() throws {
        // The one drop costs 1e-15·1e14 = 0.1 of a violation of 0.5: the cut is kept with 0.4. At 1e15 it costs 1, the
        // cut is not violated any more, and the efficacy test rejects it.
        let n = 101
        let zeros = [Double](repeating: 0, count: n)
        let given = cut([1] + [Double](repeating: 1e-15, count: n - 1), atLeast: 0.5)
        for (bound, isKept) in [(1e14, true), (1e15, false)] {
            let lp = box(zeros, [Double](repeating: bound, count: n))
            let cleaned = given.clean(against: lp, minEfficacy: 1e-5, at: zeros)
            #expect((cleaned != nil) == isKept, "\(bound)")
            if let cleaned { #expect(abs(cleaned.violation(at: zeros) - 0.4) < 1e-12 && cleaned.columns.count == 100) }
        }
    }

    @Test func cutsOverTheLimitAreCleanedAndHoldWhereTheyHeld() throws {
        // The regression test of `coefficientsRaisedForNothingDoNotCostTheCutItsSupport`: 200 seeded cuts over 240 columns
        // in boxes, 20 to 110 ordinary terms and small ones on all others, the point at the end of each column where a
        // raise takes nothing. By the rule alone each has 240 terms for a limit of 120 and was rejected. Each comes
        // back with 120, and at 3 corners of the box its slack is at least that of the cut it was, without rounding.
        var g = SeededGenerator(seed: 67)
        var lost = 0
        for _ in 0..<200 {
            let n = 240
            let ordinary = Int.random(in: 20...110, using: &g)
            let coefficients = (0..<n).map { j -> Double in
                let sign = Bool.random(using: &g) ? 1.0 : -1
                return sign * (j < ordinary ? Double.random(in: 0.1...1, using: &g) : Double.random(in: 1e-14...1e-10, using: &g))
            }.shuffled(using: &g)
            let lower = (0..<n).map { _ in Double(Int.random(in: -6...6, using: &g)) / 3 }
            let upper = lower.map { $0 + Double.random(in: 0.5...9, using: &g) }
            let x = (0..<n).map { coefficients[$0] > 0 ? lower[$0] : upper[$0] }
            let given = cut(coefficients, atLeast: zip(coefficients, x).reduce(1) { $0 + $1.0 * $1.1 })
            guard let cleaned = given.clean(against: box(lower, upper), minEfficacy: 1e-5, at: x) else {
                lost += 1
                continue
            }
            #expect(cleaned.columns.count == 120, "\(cleaned.columns.count)")
            #expect(cleaned.violation(at: x) > 0.999, "\(cleaned.violation(at: x))")
            for _ in 0..<3 {
                let corner = (0..<n).map { Bool.random(using: &g) ? lower[$0] : upper[$0] }
                #expect(holds(cleaned, whereHolds: given, at: corner))
            }
        }
        #expect(lost == 0, "\(lost) of 200 cuts have a cleaning within the limit and were rejected")
    }
}
