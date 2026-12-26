// Review of step MPR-03.4 (the bounds of the column a doubleton equation removes become
// bounds of its partner: `doubletonBounds(_:)`, `moveBounds(_:to:)`): findings kept as bare
// failing tests (`ReviewMPR03Step4FindingTests`), and what the reviewer checked and found
// sound where the step's own tests do not pin it, with a test for each mutant of the step's
// code that those tests let pass (`ReviewMPR03Step4ConfirmationTests`).

import Foundation
import Testing
@testable import ZTronLPCore

/// The reviewer's models and checks, shared by the two suites.
enum ReviewMPR03Step4Support {
    static let feasibility = Tolerances.default.primalFeasibility

    /// One equation `a0·x0 + a1·x1 = b` over two columns with these boxes.
    static func pair(
        _ a0: Double, _ a1: Double, _ b: Double, _ box0: (Double, Double), _ box1: (Double, Double),
        integer: [Int32] = []
    ) -> PresolveWorkspace {
        workspace(
            denseLP(
                rows: [[a0, a1]], rl: [b], ru: [b], c: [1, 1], xl: [box0.0, box1.0], xu: [box0.1, box1.1],
                integer: integer))
    }

    static func workspace(_ lp: CompiledLP) -> PresolveWorkspace {
        PresolveWorkspace(lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: .milp))
    }

    /// The box the kept column of row 0 gets.
    static func box(_ ws: PresolveWorkspace) throws -> PresolveWorkspace.DoubletonBounds {
        let found = try #require(ws.doubleton(row: 0))
        return try #require(ws.doubletonBounds(found))
    }

    /// The value the substitution gives the removed column when its partner is at `x`.
    static func removedValue(_ d: PresolveWorkspace.Doubleton, at x: Double) -> Double {
        d.integral
            ? d.constant.addingProduct(-d.ratio, x)
            : d.rhs.addingProduct(-d.keptCoefficient, x) / d.removedCoefficient
    }

    /// By how much `value` lies outside `[lower, upper]`.
    static func outside(_ value: Double, _ lower: Double, _ upper: Double) -> Double {
        Swift.max(0, lower - value, value - upper)
    }

    static func source() throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let file = root.appendingPathComponent("Sources/ZTronLPCore/Model/PresolveRules+Doubleton.swift")
        // One line of prose: comment markers and line breaks taken out.
        return try String(contentsOf: file, encoding: .utf8)
            .split(separator: "\n").map { line in
                line.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
            }
            .joined(separator: " ")
    }

    struct Generator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        mutating func real(_ low: Double, _ high: Double) -> Double {
            low + (high - low) * Double(next() >> 11) * 0x1p-53
        }
        mutating func sign() -> Double { next() & 1 == 0 ? 1 : -1 }
    }
}

@Suite struct ReviewMPR03Step4FindingTests {
    typealias Support = ReviewMPR03Step4Support

    /// F1, critical. The snap of an integer end is 1e-9 (relative) in the units of the kept
    /// column; the removed column then leaves its own bound by |q| times that, and nothing
    /// checks it again: the row is gone and the postsolve does not clamp.
    ///
    /// Integer pair, whole data: `x + 2000000·y = 1999999999`, x in [0, 1999999], y in
    /// [0, 2000]. The one point is y = 999, x = 1999999. The end 999.9999995 is within
    /// the snap (1e-6) of 1000, the box of y becomes [999, 1000], and y = 1000 is x = −1.
    ///
    /// Mixed pair: `x + 1000000·z = 1000000`, x in [0.0005, 1000000], z binary. The one
    /// point is z = 0. The end 0.9999999995 is snapped to 1, and z = 1 is x = 0, below its
    /// bound by 5e-4, 5,000 times the feasibility tolerance.
    @Test func theSnapOfAnIntegerEndKeepsTheRemovedColumnInItsBounds() throws {
        let whole = Support.pair(1, 2_000_000, 1_999_999_999, (0, 1_999_999), (0, 2000), integer: [0, 1])
        let mixed = Support.pair(1, 1_000_000, 1_000_000, (0.0005, 1_000_000), (0, 1), integer: [1])
        for ws in [whole, mixed] {
            let found = try #require(ws.doubleton(row: 0))
            #expect(found.removed == 0)
            let box = try #require(ws.doubletonBounds(found))
            for end in [box.lower, box.upper] {
                let x = Support.removedValue(found, at: end)
                #expect(Support.outside(x, ws.xl[0], ws.xu[0]) <= Support.feasibility, "y = \(end) gives x = \(x)")
            }
        }
    }

    /// F2, critical. The same snap is too tight where |q| is small: a point of the model is
    /// lost. `x + 0.01·y = 4567890.13` (an amount in cents), x ≤ 4567890.1, y integer:
    /// y = 3 with x at its bound is the point the data mean, and the substitution then puts
    /// x beyond that bound by 2.6e-10; the end is computed as 3.000000026 (the rounding of
    /// the decimals, over 0.01), beyond the snap of 3e-9, and rounded up to 4. M1, which
    /// runs before it in the pass, keeps y = 3 (its snap is at least the feasibility
    /// tolerance).
    ///
    /// Counted over amounts between 1,000.00 and 10,000,000.00. With y ≤ 3 in the model the
    /// box is [4, 3] and the run ends as infeasible.
    @Test func anIntegerPointWithinTheToleranceIsNotLost() throws {
        var lost = 0
        var lostWhereM1Keeps = 0
        var infeasible = 0
        var worstMiss = 0.0
        var random = Support.Generator(state: 34)
        for _ in 0..<4000 {
            let cents = 100_000 + Int(random.next() % 999_900_000)
            let y = 1 + Int(random.next() % 9)
            let upper = Double(cents) / 100
            let b = Double(cents + y) / 100
            var ws = Support.pair(1, 0.01, b, (0, upper), (0, Double(y)), integer: [1])
            let found = try #require(ws.doubleton(row: 0))
            let box = try #require(ws.doubletonBounds(found))
            let miss = Support.outside(Support.removedValue(found, at: Double(y)), 0, upper)
            // Every one of these models has the point (upper, y) to within 1e-8.
            #expect(miss <= 1e-8)
            worstMiss = Swift.max(worstMiss, miss)
            guard box.lower > Double(y) else { continue }
            lost += 1
            let end = (b - upper) / 0.01
            if (end - ws.boundTighteningSnap(end)).rounded(.up) <= Double(y) { lostWhereM1Keeps += 1 }
            if ws.moveBounds(found, to: box) != nil { infeasible += 1 }
        }
        #expect(lost == 0, "\(lost) of 4000 models lose their point (\(lostWhereM1Keeps) of them kept by M1), \(infeasible) are called infeasible; the point misses x's bound by at most \(worstMiss)")
    }

    /// F3, critical. Ends that cross by at most 1e-7 in the units of x_k are read as one
    /// value, the midpoint (`normalizeBounds`), and x_j leaves its bound by |q| times half
    /// the gap: `x + 1000000·y = 999999.95`, x in [0, 1], y in [1, 2]. The end 0.99999995
    /// crosses y ≥ 1 by 5e-8; y is fixed at 0.999999975 and x is −0.025. At the transferred
    /// end x would be 0 and y would miss its bound by 5e-8 (what `singletonRows()` does
    /// since 2026-12-14: "the column takes the row's value").
    @Test func aCrossingWithinTheToleranceKeepsTheRemovedColumnInItsBounds() throws {
        var ws = Support.pair(1, 1_000_000, 999_999.95, (0, 1), (1, 2))
        let found = try #require(ws.doubleton(row: 0))
        #expect(found.removed == 0)
        let box = try #require(ws.doubletonBounds(found))
        if ws.moveBounds(found, to: box) == nil {
            for end in [ws.xl[1], ws.xu[1]] {
                let x = Support.removedValue(found, at: end)
                #expect(Support.outside(x, 0, 1) <= Support.feasibility, "y = \(end) gives x = \(x)")
            }
        }
    }

    /// F4, critical. A crossing is judged in the units of x_k alone, and the rounding the
    /// presolve itself has put into the row's bound (`rlRounding`) is not read: a model
    /// with a point in exact arithmetic is called infeasible.
    ///
    /// `0.1·f + x + 0.001·y = fl(0.1·1234567890) + 5`, f fixed at 1234567890, x in [0, 4],
    /// y in [0, 999.999995]. The point y = 999.999994, x = 3.99999999915 holds the row
    /// exactly. Taking f out rounds the bound by 6.85e-9 (`rlRounding` says so), which is
    /// 6.85e-6 of y behind 0.001: the lower end is computed as 1000 instead of
    /// 999.99999315, and crosses y's bound by 5e-6.
    @Test func theRoundingOfTheRowDoesNotMakeAModelInfeasible() throws {
        let fixed = 1_234_567_890.0
        let b = 0.1 * fixed + 5
        var ws = Support.workspace(
            denseLP(
                rows: [[0.1, 1, 0.001]], rl: [b], ru: [b], c: [0, 1, 1], xl: [fixed, 0, 0],
                xu: [fixed, 4, 999.999995]))
        // The point, in exact arithmetic: b − 0.1·f − 0.001·y with the remainder of the product.
        let product = 0.1 * fixed
        let remainder = (-product).addingProduct(0.1, fixed)
        let y = 999.999994
        let x = ((b - product) - remainder).addingProduct(-0.001, y)
        #expect(x > 3.9 && x < 4 - 5e-10 && y < 999.999995)

        #expect(ws.fixedColumns() == nil)
        #expect(ws.rlRounding[0] >= 6.8e-9)
        let found = try #require(ws.doubleton(row: 0))
        #expect(found.removed == 1 && found.kept == 2)
        let box = try #require(ws.doubletonBounds(found))
        let reason = ws.moveBounds(found, to: box)
        #expect(reason == nil, "the model has the point (\(x), \(y)); the ends are \(box.lower) and \(box.upper)")
    }

    /// F5, medium. "at a bound of 1 some 4e-16·|q|, far inside the feasibility tolerance
    /// for any ratio the rule's 1e8 limit lets through": at |q| = 1e8 and an end near 1
    /// that is 4.4e-8 against 1e-7, at an end near 10 it is beyond the tolerance (1.5e-7
    /// measured), at an end near 1,000 1.3e-5; and the 1e8 limit of §7.8 compares
    /// coefficients of the other rows, not q.
    @Test func theCostOfAnOutwardEndIsNotFarInsideTheTolerance() throws {
        let stands = try Support.source().contains(
            "far inside the feasibility tolerance for any ratio")
        #expect(!stands)
    }

    /// F6, medium. "it can lie either side of the exact end by about two units in its last
    /// place, as the bound of a singleton row does": not where the row's bound has been
    /// rounded by a substitution before. In the model of F4 the end is off by 6.85e-6 at
    /// 1000, 6e7 units; and `singletonBounds(row:coefficient:)` widens by that rounding.
    @Test func theErrorOfAnEndIsNotTwoUnitsInTheLastPlace() throws {
        let stands = try Support.source().contains(
            "by about two units in its last place, as the bound of a singleton row does")
        #expect(!stands)
    }

    /// F7, low. `moveBounds` says it "counts nothing and records nothing"; `normalizeBounds`,
    /// which it calls, counts an integer rounding where the kept column's own bound is not
    /// whole: y integer in [0.5, 5], only the upper end moves, one tightened bound counted.
    @Test func movingTheBoundsCountsNothing() throws {
        var ws = Support.pair(1, 2, 4, (0, 10), (0.5, 5), integer: [1])
        let found = try #require(ws.doubleton(row: 0))
        let box = try #require(ws.doubletonBounds(found))
        #expect(!box.lowerFromRemoved && box.upperFromRemoved)
        let before = ws.statistics.boundsTightened
        #expect(ws.moveBounds(found, to: box) == nil)
        #expect(ws.statistics.boundsTightened == before)
    }
}

@Suite struct ReviewMPR03Step4ConfirmationTests {
    typealias Support = ReviewMPR03Step4Support

    /// The four signs of (a_j, a_k) with x_j's box finite, open below, open above and free:
    /// sixteen cases, with exact data. An infinite bound of x_j gives no end, no end is NaN,
    /// and the flags say which column supplied each end.
    @Test func theEndsForEverySignAndEveryInfiniteBound() throws {
        let inf = Double.infinity
        for aj in [1.0, -1.0] {
            for ak in [2.0, -2.0] {
                for (l, u) in [(2.0, 6.0), (-inf, 6.0), (2.0, inf), (-inf, inf)] {
                    // y in [−50, 50] is wider than every end: x at 2 and 6 with b = 4.
                    let ws = Support.pair(aj, ak, 4, (l, u), (-50, 50))
                    let found = try #require(ws.doubleton(row: 0))
                    #expect(found.removed == 0)
                    let box = try #require(ws.doubletonBounds(found))
                    let atLower = (4 - aj * 2) / ak
                    let atUpper = (4 - aj * 6) / ak
                    let lowerComesFromUpper = aj * ak > 0
                    let hasLower = lowerComesFromUpper ? u.isFinite : l.isFinite
                    let hasUpper = lowerComesFromUpper ? l.isFinite : u.isFinite
                    #expect(box.lower == (hasLower ? (lowerComesFromUpper ? atUpper : atLower) : -50))
                    #expect(box.upper == (hasUpper ? (lowerComesFromUpper ? atLower : atUpper) : 50))
                    #expect(box.lowerFromRemoved == hasLower && box.upperFromRemoved == hasUpper)
                }
            }
        }
        // A partner without bounds keeps the infinity where x gives no end.
        let open = Support.pair(1, 2, 4, (0, inf), (-inf, inf))
        let box = try Support.box(open)
        #expect(box.lower == -inf && box.upper == 2 && !box.lowerFromRemoved && box.upperFromRemoved)
    }

    /// 10,000 random continuous rows with entries from 1e-4 to 1e4: at each end written the
    /// removed column is at its bound to within the rounding of the end times |q| and of the
    /// row, and never off by more than 1e-9.
    @Test func aContinuousEndPutsTheRemovedColumnOnItsBound() throws {
        var random = Support.Generator(state: 3)
        var worst = 0.0
        var beyond = 0
        var crossed = 0
        for _ in 0..<10_000 {
            let aj = random.sign() * random.real(0.1, 10)
            let ak = random.sign() * random.real(0.1, 10) * pow(10, random.real(-3, 3))
            let l = random.real(-10, 10)
            let u = l + random.real(0.01, 10)
            let ws = Support.pair(aj, ak, random.real(-100, 100), (l, u), (-.infinity, .infinity))
            guard let found = ws.doubleton(row: 0), let box = ws.doubletonBounds(found) else {
                Issue.record("a healthy row was refused")
                continue
            }
            // Two columns with no other entry: x0 leaves (the lower index).
            if box.lower > box.upper { crossed += 1 }
            for (end, bound) in [
                (box.lower, found.ratio > 0 ? u : l), (box.upper, found.ratio > 0 ? l : u),
            ] {
                let miss = Swift.abs(Support.removedValue(found, at: end) - bound)
                worst = Swift.max(worst, miss)
                if miss > 2 * Swift.abs(found.ratio) * end.ulp + 2 * bound.ulp + 2 * found.constant.ulp { beyond += 1 }
            }
        }
        #expect(beyond == 0 && crossed == 0)
        #expect(worst < 1e-9, "worst \(worst)")
    }

    /// The numerator is one fused operation: with a·bound = 0.1·1234567890 the plain product
    /// loses 6.85e-9, which is 6.85e-6 of an end behind 0.001. (Mutant: `rhs − a_j·bound`.)
    @Test func theNumeratorOfAnEndIsFused() throws {
        let bound = 1_234_567_890.0
        let b = 0.1 * bound + 1
        let ws = Support.pair(0.1, 0.001, b, (0, bound), (-1e12, 1e12))
        let found = try #require(ws.doubleton(row: 0))
        let box = try #require(ws.doubletonBounds(found))
        let remainder = (-(0.1 * bound)).addingProduct(0.1, bound)
        #expect(Swift.abs(box.lower - (1 - remainder) / 0.001) < 1e-9)
        #expect(Swift.abs(box.lower - 1000) > 1e-6)
    }

    /// An upper end that overflows is refused as a lower one is. (Mutant: the second
    /// finiteness test taken out; the step's test overflows the lower end only.)
    @Test func anUpperEndThatOverflowsIsRefused() throws {
        let ws = Support.pair(-1e200, 1, 4, (0, 1e200), (0, 5))
        let found = try #require(ws.doubleton(row: 0))
        #expect(found.removed == 0 && found.ratio < 0)
        #expect(ws.doubletonBounds(found) == nil)
    }

    /// A box where only the lower end moves is written. (Mutant: `moveBounds` writes only
    /// where the upper end moved; in the step's tests the upper end always moves.)
    @Test func aLowerEndAloneIsWritten() throws {
        var ws = Support.pair(1, 2, 4, (0, 2), (0, 1.5))
        let found = try #require(ws.doubleton(row: 0))
        let box = try #require(ws.doubletonBounds(found))
        #expect(box.lowerFromRemoved && !box.upperFromRemoved)
        #expect(ws.moveBounds(found, to: box) == nil)
        #expect(ws.xl[1] == 1 && ws.xu[1] == 1.5)
    }

    /// An end that is off a whole number by a thousandth is rounded inward, not snapped:
    /// x = 4 − 2·y in [1.998, 2.002] has y = 1, and x in [0.002, 1.998] no whole y.
    /// (Mutant: a snap of 0.2; the step's tests have ends off by 0.25 or more, or by an ulp.)
    @Test func anEndAThousandthOffIsRoundedInward() throws {
        let one = Support.pair(1, 2, 4, (1.998, 2.002), (0, 5), integer: [1])
        let kept = try Support.box(one)
        #expect(kept.lower == 1 && kept.upper == 1)
        var none = Support.pair(1, 2, 4, (0.002, 1.998), (0, 5), integer: [1])
        let found = try #require(none.doubleton(row: 0))
        let box = try #require(none.doubletonBounds(found))
        #expect(box.lower == 2 && box.upper == 1)
        #expect(none.moveBounds(found, to: box) != nil)
    }

    /// Ends that cross by the rounding of ordinary data (1e-12) are one value and not an
    /// infeasible model, and the removed column stays at its bound to 1e-11.
    @Test func aCrossingByRoundingIsAFixedColumn() throws {
        var ws = Support.pair(1, 2, 4, (2, 5), (1 + 1e-12, 5))
        let found = try #require(ws.doubleton(row: 0))
        let box = try #require(ws.doubletonBounds(found))
        #expect(box.lower > box.upper)
        #expect(ws.moveBounds(found, to: box) == nil)
        #expect(ws.xl[1] == ws.xu[1] && Swift.abs(ws.xl[1] - 1) <= 1e-12)
        #expect(Support.outside(Support.removedValue(found, at: ws.xl[1]), 2, 5) <= 1e-11)
    }

    /// The flags are read from the values written: an integer end that is rounded onto the
    /// partner's own bound is the partner's.
    @Test func aRoundedEndEqualToTheOwnBoundIsThePartners() throws {
        // x in [0.5, 3]: y in [0.5, 1.75], rounded [1, 1]; y's own box is [1, 2].
        let ws = Support.pair(1, 2, 4, (0.5, 3), (1, 2), integer: [1])
        let box = try Support.box(ws)
        #expect(box.lower == 1 && !box.lowerFromRemoved)
        #expect(box.upper == 1 && box.upperFromRemoved)
    }
}
