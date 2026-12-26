// Review of step MPR-03.3 (`PresolveWorkspace.doubleton(row:)`, specification v0.2 §7.8),
// 2026-12-22. Findings are bare tests that fail on purpose (`ReviewMPR03Step3FindingTests`);
// confirmations pass (`ReviewMPR03Step3ConfirmationTests`). Nothing here is repaired.

import Foundation
import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

/// Models and judgements of this file.
enum ReviewMPR03Step3 {
    typealias Box = (Double, Double)

    static func workspace(_ lp: CompiledLP) -> PresolveWorkspace {
        PresolveWorkspace(lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: .milp))
    }

    /// `a0·x0 + a1·x1 = b`, with `others0` rows `x0 ≤ 1e30` and `others1` rows `x1 ≤ 1e30`.
    static func pair(
        _ a0: Double, _ a1: Double, _ b: Double, integer: [Int32] = [], others0: Int = 0, others1: Int = 0,
        box0: Box = (0, 10), box1: Box = (0, 10)
    ) -> PresolveWorkspace {
        var rows: [[Double]] = [[a0, a1]]
        rows += [[Double]](repeating: [1, 0], count: others0)
        rows += [[Double]](repeating: [0, 1], count: others1)
        let more = rows.count - 1
        return workspace(
            denseLP(
                rows: rows, rl: [b] + [Double](repeating: -inf, count: more),
                ru: [b] + [Double](repeating: 1e30, count: more), c: [1, 1], xl: [box0.0, box1.0],
                xu: [box0.1, box1.1], integer: integer))
    }

    /// D8's bound `|a_j|·(|q − q̂|·M + |p − p̂|)` with M taken over the values x_k can have:
    /// its own box, and the values `(p̂ − x_j)/q̂` over the box of x_j (the bounds that
    /// MPR-03.4 writes on x_k). `inf` where neither bounds x_k.
    static func missOverBothBoxes(
        _ test: PresolveWorkspace.DoubletonIntegrality, removedCoefficient: Double, removed: Box, kept: Box
    ) -> (units: Double, row: Double) {
        let own = max(abs(kept.0), abs(kept.1))
        let implied = (abs(test.constant) + max(abs(removed.0), abs(removed.1))) / abs(test.ratio)
        let units = test.ratioMiss * min(own, implied) + test.constantMiss
        return (units, abs(removedCoefficient) * units)
    }

    /// Whether the entries are what a whole pair leaves when each number is rounded to a
    /// double once: `|q̂·a_j − a_k|` and `|p̂·a_j − b|` within half a unit in the last place
    /// of each of the two numbers.
    static func isARoundedWholePair(
        _ test: PresolveWorkspace.DoubletonIntegrality, _ aj: Double, _ ak: Double, _ b: Double
    ) -> Bool {
        abs((-ak).addingProduct(test.ratio, aj)) <= (abs(test.ratio) * aj.ulp + ak.ulp) / 2
            && abs((-b).addingProduct(test.constant, aj)) <= (abs(test.constant) * aj.ulp + b.ulp) / 2
    }
}

/// Red on purpose: the findings of the review.
@Suite struct ReviewMPR03Step3FindingTests {
    /// Finding 3 (medium): the second integrality test takes M, the reach of x_k, from the
    /// box of x_k alone, and refuses the pair where that box is unbounded. The box of x_j
    /// bounds x_k through the equation (it is what MPR-03.4 writes on x_k): with it D8's own
    /// miss is tiny on these pairs.
    ///
    /// Fails: `0.1·x0 + 0.7·x1 = 2.5` with x0 in [0, 10] and x1 ≥ 0 (x0 = 25 − 7·x1, miss
    /// about 1e-15) and `x0 + 2.0000000004·x1 = 4` with the same boxes (miss 2.8e-9) are
    /// refused; so is every pair that the author's own count reports as refused.
    @Test func theRemovedColumnsBoxBoundsTheMiss() {
        for (a0, a1, b) in [(0.1, 0.7, 2.5), (1, 2.0000000004, 4)] {
            let ws = ReviewMPR03Step3.pair(a0, a1, b, integer: [0, 1], box1: (0, inf))
            let test = ws.doubletonIntegrality(removedCoefficient: a0, keptCoefficient: a1, rhs: b, kept: 1)
            let miss = ReviewMPR03Step3.missOverBothBoxes(
                test, removedCoefficient: a0, removed: (0, 10), kept: (0, inf))
            // Not the finding: the pair is healthy by the test's own two limits.
            #expect(test.ratiosAreWhole && miss.units < 0.5 && miss.row <= 1e-7)
            #expect(ws.doubleton(row: 0)?.removed == 0, "\(a0), \(a1), \(b): refused, its miss is \(miss.row)")
        }
    }

    /// Finding 3, the count: the author's three kinds of pairs with x0 in [0, 10], as in the
    /// author's test. Fails: the second test refuses 92 pairs in tenths and 785 near-whole
    /// ones, and the miss of every one of them over both boxes is within the feasibility
    /// tolerance. Why only medium: where M1 runs first (`Rules.milp`) it writes the bound the
    /// equation gives x_k, and none of them is left refused (printed); a rule set without M1
    /// pays in full.
    @Test func noPairWithinTheToleranceOverBothBoxesIsRefused() {
        var rng = SeededGenerator(seed: 0x5EED_0303)
        var refused = [0, 0, 0]
        var refusedThoughHealthy = [0, 0, 0]
        var healthyLeftAfterTightening = [0, 0, 0]
        var infeasible = 0
        for index in 0..<3000 {
            let t = Double(Int.random(in: 1...9, using: &rng)) * (Bool.random(using: &rng) ? 1 : -1)
            let q = Double(Int.random(in: 1...9, using: &rng)) * (Bool.random(using: &rng) ? 1 : -1)
            let p = Double(Int.random(in: -20...20, using: &rng))
            let bounded = Int.random(in: 0..<4, using: &rng) > 0
            let reach = bounded ? Double(Int.random(in: 1...1_000_000, using: &rng)) : inf
            let kind = index % 3
            let off = kind == 2 ? [1e-13, 1e-11, 2e-10][Int.random(in: 0..<3, using: &rng)] : 0
            let scale = kind == 1 ? 10.0 : 1
            let (a, w, b) = (t / scale, (t * q * (1 + off)) / scale, (t * p) / scale)
            var ws = ReviewMPR03Step3.pair(a, w, b, integer: [0, 1], box1: (-reach, reach))
            let test = ws.doubletonIntegrality(removedCoefficient: a, keptCoefficient: w, rhs: b, kept: 1)
            guard test.ratiosAreWhole, !test.missIsTolerated else { continue }
            refused[kind] += 1
            let miss = ReviewMPR03Step3.missOverBothBoxes(
                test, removedCoefficient: a, removed: (0, 10), kept: (-reach, reach))
            guard miss.units < 0.5, miss.row <= 1e-7 else { continue }
            refusedThoughHealthy[kind] += 1
            // What the pass would leave of them: M1 runs before the doubletons.
            if ws.boundTightening() != nil {
                infeasible += 1
            } else if !ws.doubletonIntegrality(removedCoefficient: a, keptCoefficient: w, rhs: b, kept: 1).accepted
            {
                healthyLeftAfterTightening[kind] += 1
            }
        }
        print(
            "MPR-03.3 review: whole, tenths, near-whole: refused by the miss \(refused), healthy over both boxes \(refusedThoughHealthy), still refused after M1 \(healthyLeftAfterTightening), found infeasible by M1 \(infeasible)")
        #expect(refusedThoughHealthy == [0, 0, 0])
    }

    /// Finding 1 (high): decimal data is refused where neither box, or only a wide one,
    /// bounds x_k, though the numbers are whole pairs rounded once to doubles. The row is
    /// then met to one rounding of its own terms at every x_k, which is what evaluating it
    /// costs. M1 cannot help here.
    ///
    /// Fails in both halves: tenths over boxes [0, ∞), and tenths up to 10,000 over [0, 1e6].
    @Test func aWholePairInDecimalsIsTakenOverAWideBox() {
        var rng = SeededGenerator(seed: 0x5EED_1303)
        for (name, top, box) in [("unbounded", 9, (0.0, inf)), ("[0, 1e6]", 99_999, (0.0, 1e6))] {
            var refused = 0
            var exactResidual = 0
            var nearTaken = 0
            for _ in 0..<1000 {
                let t = Double(Int.random(in: 1...top, using: &rng))
                let q = Double(Int.random(in: 1...9, using: &rng))
                let p = Double(Int.random(in: 0...20, using: &rng))
                let (a, w, b) = (t / 10, (t * q) / 10, (t * p) / 10)
                // x0 = p + q·x1: over [0, ∞) the equation bounds neither column.
                let signed = -w
                var ws = ReviewMPR03Step3.pair(a, signed, b, integer: [0, 1], box0: box, box1: box)
                _ = ws.boundTightening()
                let test = ws.doubletonIntegrality(removedCoefficient: a, keptCoefficient: signed, rhs: b, kept: 1)
                if test.ratiosAreWhole, !test.missIsTolerated,
                    ReviewMPR03Step3.isARoundedWholePair(test, a, signed, b)
                {
                    refused += 1
                    if test.ratioMiss == 0 && test.constantMiss == 0 { exactResidual += 1 }
                }
                // The control: a ratio off by a relative 1e-13 is no rounded whole pair.
                let off = signed * (1 + 1e-13)
                let near = ws.doubletonIntegrality(removedCoefficient: a, keptCoefficient: off, rhs: b, kept: 1)
                if ReviewMPR03Step3.isARoundedWholePair(near, a, off, b) { nearTaken += 1 }
            }
            print(
                "MPR-03.3 review: tenths up to \(top), \(name): \(refused) of 1000 healthy pairs refused, \(exactResidual) of them with a residual of exactly 0; control \(nearTaken)")
            #expect(nearTaken == 0)
            #expect(refused == 0, "\(name)")
        }
    }

    /// Finding 2 (high): of two continuous columns the count and the index alone decide,
    /// whatever the sizes of the two entries. `1e-7·x0 + x1 = 1` with one other row each
    /// removes x0 with q = 1e7, where x1 = 1 − 1e-7·x0 was as good by the counts.
    ///
    /// x0 is rebuilt as `(1 − x1)/1e-7`: what x1 is off by comes back 1e7 times. Fails: the
    /// ratio is 1e7. The numbers printed: x0 over its upper bound when x1 sits on the end
    /// that bound gives, by rounding alone, and when x1 is 1e-9 beyond it.
    @Test func ofTwoContinuousColumnsTheTinyEntryDoesNotLeave() {
        let a = 1e-7
        var byRounding = 0.0
        var byNano = 0.0
        for step in 1...1000 {
            let upper = Double(step) / 1000
            let ws = ReviewMPR03Step3.pair(a, 1, 1, others0: 1, others1: 1, box0: (0, upper), box1: (0, 1))
            guard let found = ws.doubleton(row: 0), found.removed == 0 else { continue }
            let end = found.rhs.addingProduct(-found.removedCoefficient, upper) / found.keptCoefficient
            func expand(_ x: Double) -> Double {
                found.rhs.addingProduct(-found.keptCoefficient, x) / found.removedCoefficient
            }
            byRounding = max(byRounding, (expand(end) - upper) / upper)
            byNano = max(byNano, expand(end - 1e-9) - upper)
        }
        print("MPR-03.3 review: x0 over its bound by rounding \(byRounding) (relative), with x1 off by 1e-9 \(byNano)")
        let found = ReviewMPR03Step3.pair(a, 1, 1, others0: 1, others1: 1, box0: (0, 1), box1: (0, 1)).doubleton(row: 0)
        #expect(abs(found?.ratio ?? 0) <= 1e3, "ratio \(found?.ratio ?? 0), removed x\(found?.removed ?? -1)")
    }

    /// Finding 4 (low): the comment of `DoubletonIntegrality.missIsTolerated` says that what
    /// the rounded pair misses the row by over the box of x_k is within the tolerance. Over an
    /// unbounded box the test is `q == q̂ && p == p̂` in doubles, which holds with a residual
    /// that is not 0 (`0.1·x0 + 1.1·x1`: the quotient is 11, the residual 2.8e-17): the miss
    /// then has no bound. Fails while the sentence stands without the unbounded case.
    @Test func theCommentOnTheToleratedMissNamesTheUnboundedBox() throws {
        let ws = ReviewMPR03Step3.pair(0.1, 1.1, 0.1, integer: [0, 1], box0: (-inf, inf), box1: (-inf, inf))
        let test = ws.doubletonIntegrality(removedCoefficient: 0.1, keptCoefficient: 1.1, rhs: 0.1, kept: 1)
        try #require(test.missIsTolerated && test.ratioMiss > 0)
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/ZTronLPCore/Model/PresolveRules+Doubleton.swift")
        let lines = try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n")
        let end = try #require(lines.firstIndex { $0.contains("let missIsTolerated: Bool") })
        let comment = lines[..<end].reversed().prefix { $0.contains("///") }.joined()
        #expect(comment.contains("bounded"), "the comment does not say what the test is over an unbounded box")
    }
}

/// Green: what the review checked and the group's tests do not pin.
@Suite struct ReviewMPR03Step3ConfirmationTests {
    /// The four kinds in both orders, for 0 to 6 other entries of each column, over bounded
    /// and unbounded boxes: the integer column of a mixed pair never leaves (D6 (e)), and
    /// the column that leaves is the one §7.8 names. Whole data, so the integrality of an
    /// integer pair (ratio ±1) is not in question.
    @Test func theIntegerColumnOfAMixedPairNeverLeaves() {
        let kinds: [[Int32]] = [[], [0], [1], [0, 1]]
        var mixed = 0
        for integer in kinds {
            for n0 in 0...6 {
                for n1 in 0...6 {
                    for box in [(0.0, 10.0), (-inf, inf)] {
                        for a1 in [1.0, -1.0] {
                            let ws = ReviewMPR03Step3.pair(
                                1, a1, 4, integer: integer, others0: n0, others1: n1, box0: box, box1: box)
                            // The oracle, written from the row: the candidates, then the order.
                            var candidates = [(n0, 0), (n1, 1)].filter { count, _ in count <= 4 }
                            if integer.count == 1 { candidates.removeAll { _, column in integer.contains(Int32(column)) } }
                            let expected = candidates.min { $0 < $1 }?.1
                            let found = ws.doubleton(row: 0)
                            #expect(found?.removed == expected, "\(integer), \(n0), \(n1)")
                            if integer.count == 1, let found {
                                mixed += 1
                                #expect(!ws.isInteger[found.removed] && ws.isInteger[found.kept])
                                #expect(!found.integral)
                            }
                        }
                    }
                }
            }
        }
        #expect(mixed == 2 * 5 * 7 * 2 * 2)
    }

    /// A mixed pair whose ratios are whole only the other way round: still the continuous
    /// column, though `x1 = 3 − 2·x0` keeps nothing whole for it.
    @Test func aWholeRatioDoesNotMakeTheIntegerColumnLeave() {
        #expect(ReviewMPR03Step3.pair(1, 2, 3, integer: [0]).doubleton(row: 0)?.removed == 1)
        #expect(ReviewMPR03Step3.pair(2, 1, 3, integer: [1]).doubleton(row: 0)?.removed == 0)
        // And with the continuous column at 5 other entries: none.
        #expect(ReviewMPR03Step3.pair(1, 2, 3, integer: [0], others1: 5).doubleton(row: 0) == nil)
        #expect(ReviewMPR03Step3.pair(2, 1, 3, integer: [1], others0: 5).doubleton(row: 0) == nil)
    }

    /// Equality is exact: a row a unit in the last place wide, or 1e-9 wide, is a range and
    /// no equation (D9 (f)), for all kinds; and an equation at an infinite bound is none.
    @Test func aRowOfAnyWidthIsNoEquation() {
        for integer in [[], [0], [1], [0, 1]] as [[Int32]] {
            func answers(_ lower: Double, _ upper: Double) -> Bool {
                ReviewMPR03Step3.workspace(
                    denseLP(
                        rows: [[1, 1]], rl: [lower], ru: [upper], c: [1, 1], xl: [0, 0], xu: [10, 10],
                        integer: integer)
                ).doubleton(row: 0) != nil
            }
            #expect(answers(1, 1))
            for upper in [Double(1).nextUp, 1 + 1e-9, 1 + 1e-7, inf] {
                #expect(!answers(1, upper), "[1, \(upper)]")
            }
            #expect(!answers(inf, inf))
            #expect(!answers(-inf, -inf))
        }
    }

    /// The other entries are counted in the working matrix: fill of an earlier substitution
    /// counts against the 4, an entry it dropped does not.
    @Test func theColumnLimitCountsTheOverlay() {
        // x0 (integer) stays; x1 is in 4 other rows, rows 1 to 4; row 5 holds x0 alone.
        var ws = ReviewMPR03Step3.workspace(
            denseLP(
                rows: [[1, 2], [0, 1], [0, 1], [0, 1], [0, 1], [1, 0]], rl: [4] + [Double](repeating: -inf, count: 5),
                ru: [4, 90, 90, 90, 90, 90], c: [1, 1], xl: [0, 0], xu: [10, 10], integer: [0]))
        #expect(ws.doubleton(row: 0)?.removed == 1)
        ws.setEntry(row: 5, column: 1, to: 3)
        #expect(ws.doubleton(row: 0) == nil)
        ws.setEntry(row: 2, column: 1, to: nil)
        #expect(ws.doubleton(row: 0)?.removed == 1)
    }

    /// A quotient that overflows or underflows to 0 is none to substitute with, in either
    /// role; entries that are merely large or small are taken.
    @Test func aQuotientThatIsNotANumberToDivideByIsRefused() {
        #expect(ReviewMPR03Step3.pair(1e300, 1e-300, 1).doubleton(row: 0) == nil)
        #expect(ReviewMPR03Step3.pair(1e-300, 1e300, 1).doubleton(row: 0) == nil)
        #expect(ReviewMPR03Step3.pair(1e-300, 1e-300, 1e300, box0: (-inf, inf)).doubleton(row: 0) == nil)
        #expect(ReviewMPR03Step3.pair(1e12, 1e12, 1e12).doubleton(row: 0)?.ratio == 1)
    }

    /// The miss counts the end of the box that is larger in magnitude, whichever it is; the
    /// miss of the constant; and half a unit of x_j, where a small entry lets the row's
    /// tolerance pass more. Both boxes are as wide, so a test that also reads the box of x_j
    /// (finding 3) must refuse these too. The pair of the brief, a ratio of 1 + 1e-10, is
    /// taken over [0, 100] and refused over [0, 1e4].
    @Test func theMissCountsBothEndsTheConstantAndTheUnit() {
        func found(_ a0: Double, _ a1: Double, _ b: Double, _ box: ReviewMPR03Step3.Box) -> Int? {
            ReviewMPR03Step3.pair(a0, a1, b, integer: [0, 1], box0: box, box1: box).doubleton(row: 0)?.removed
        }
        let near = 1 + 1e-10
        #expect(found(1, near, 4, (0, 100)) != nil)
        #expect(found(1, near, 4, (0, 1e4)) == nil)
        #expect(found(1, near, 4, (-1e4, 1)) == nil)
        // p = 4 + 5e-10: within 1e-9 of 4, and the row is missed by 1000·5e-10 = 5e-7.
        #expect(found(1000, 1000, 4000, (0, 10)) == 0)
        #expect(found(1000, 1000, 4000.0000005, (0, 10)) == nil)
        // |a_j|·d = 1e-8·0.9 is within the tolerance, d = 0.9 of a unit is not.
        #expect(found(1e-8, 1e-8 * (1 + 9e-10), 4e-8, (-1e9, 1e9)) == nil)
    }

    /// Two integer columns, by enumeration: 4,000 small rows, some with ratios off a whole
    /// number by up to 1e-9. Where the function answers, every integer point of the box that
    /// satisfies the row exactly is `(p̂ − q̂·x_k, x_k)`, and every such pair misses the row by
    /// at most the feasibility tolerance (D6 (b), D8). Where it answers `nil` nothing is claimed.
    @Test func anIntegralPairKeepsEveryIntegerPointOfTheRow() {
        var rng = SeededGenerator(seed: 0x5EED_2303)
        var answered = 0
        var points = 0
        for index in 0..<4000 {
            let a0 = Double(Int.random(in: 1...6, using: &rng)) * (Bool.random(using: &rng) ? 1 : -1)
            var a1 = Double(Int.random(in: 1...6, using: &rng)) * (Bool.random(using: &rng) ? 1 : -1)
            if index % 4 == 0 { a1 *= 1 + Double.random(in: -1e-9...1e-9, using: &rng) }
            let b = Double(Int.random(in: -20...20, using: &rng))
            let ws = ReviewMPR03Step3.pair(a0, a1, b, integer: [0, 1], box0: (-9, 9), box1: (-9, 9))
            guard let found = ws.doubleton(row: 0) else { continue }
            answered += 1
            #expect(found.integral && found.constant == found.constant.rounded() && found.ratio == found.ratio.rounded())
            for value in -9...9 {
                let k = Double(value)
                let j = found.constant - found.ratio * k
                let miss = found.removedCoefficient * j + found.keptCoefficient * k - found.rhs
                #expect(abs(miss) <= 1e-7 + 1e-12)
                for other in -9...9 where found.removedCoefficient * Double(other) + found.keptCoefficient * k == found.rhs {
                    points += 1
                    #expect(Double(other) == j, "a point of the row is lost")
                }
            }
        }
        #expect(answered > 500 && points > 1000, "\(answered), \(points)")
    }
}
