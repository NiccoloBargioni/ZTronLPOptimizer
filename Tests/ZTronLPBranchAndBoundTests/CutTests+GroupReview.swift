// The closing review of group CUT-09 (2026-12-17, Fable 5.2 · xhigh;
// verification/implementation/handoff/review-cut09-group/report.md): the two corner cases it
// found, repaired, and the test gaps it found, closed. A gap test is green on the code and red
// on the mutant its comment names.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

extension CutTests {
    /// `row · x ≤ side` over columns in [0, upper], binary unless `integer` says otherwise.
    private func groupReviewRow(
        _ row: [Double], atMost side: Double, upper: [Double]? = nil, integer: [Int]? = nil
    ) -> CompiledLP {
        let n = row.count
        return denseMIP(
            c: [Double](repeating: 0, count: n), rows: [row], rl: [-.infinity], ru: [side],
            xl: [Double](repeating: 0, count: n), xu: upper ?? [Double](repeating: 1, count: n),
            integer: integer ?? Array(0..<n))
    }

    // MARK: Finding 1: a row whose activity overflows

    /// Finding 1 (critical by the rubric; no run is known to reach it). Where `Σ|a·x|`
    /// overflows, the rounding allowance `roundoff·Σ|a·x|` is +∞, and the rule accepted the
    /// row whatever its bound: `5x + 5y + 2w ≤ 8` at (1, 1, 1e308), where the activity is
    /// 2e308. (At w = 5e307 the same point was refused.) The cut `x + y ≤ 1` of that row then
    /// removed a point the rule accepts, and the rule let a point become an incumbent that
    /// misses its row by 2e308.
    ///
    /// Repaired 2026-12-17 (fix cycle 1, Opus 5.5 · max; G3 of
    /// `verification/lean/KnapsackGuards.lean`). What holds: a row with a bound is accepted
    /// only where its magnitude is a finite number, as the oracle of the tests has it
    /// (`IntegerEnumeration.feasiblePoints`). What that costs:
    /// `termsThatCancelAtTheTopOfTheRangeAreAdmitted` in `CutReviewFindingTests.swift`.
    @Test func aRowWhoseActivityOverflowsIsNotAdmitted() {
        let lp = groupReviewRow([5, 5, 2], atMost: 8, upper: [1, 1, .infinity], integer: [0, 1])
        #expect(!IncumbentRule.admits([1, 1, 5e307], on: lp, feasibility: 1e-7))
        #expect(!IncumbentRule.admits([1, 1, 1e308], on: lp, feasibility: 1e-7), "an activity of 2e308 under a side of 8")
        #expect(!IncumbentRule.admits([1, 1], on: groupReviewRow([1e308, 1e308], atMost: 5), feasibility: 1e-7))
        // The lower side, and a range.
        let below = denseMIP(c: [0, 0], rows: [[-5, -2]], rl: [-8], ru: [.infinity], xl: [0, 0], integer: [0])
        #expect(!IncumbentRule.admits([1, 1e308], on: below, feasibility: 1e-7))
        let range = denseMIP(c: [0, 0], rows: [[5, 2]], rl: [0], ru: [8], xl: [0, 0], integer: [0])
        #expect(!IncumbentRule.admits([1, 1e308], on: range, feasibility: 1e-7))
    }

    /// The other side of finding 1: what the rule must go on accepting. A row without a bound
    /// is tested as before the repair, so an activity of +∞ passes there (a NaN, from
    /// infinite terms of opposite signs, did not and does not); large numbers whose sum of
    /// magnitudes is finite are measured as before.
    @Test func aRowWithoutABoundIsTestedAsBefore() {
        let free = denseMIP(
            c: [0, 0], rows: [[2, 1], [0, 1]], rl: [-.infinity, 0], ru: [.infinity, 8], xl: [0, 0], integer: [1])
        #expect(IncumbentRule.admits([1e308, 3], on: free, feasibility: 1e-7))
        let large = groupReviewRow([1, 1], atMost: 1.5e308, upper: [.infinity, .infinity], integer: [])
        #expect(IncumbentRule.admits([1e308, 5e307], on: large, feasibility: 1e-7))
        #expect(!IncumbentRule.admits([1e308, 6e307], on: large, feasibility: 1e-7))
    }

    /// The tests of the propagator in `ZTronLPCoreTests` hold four copies of the rule, which
    /// their target cannot import. They are the rule without the guard of finding 1, and
    /// nothing else (spaces apart): they admit every point the rule admits.
    @Test func theCopiesOfTheRuleInTheCoreTestsDifferByTheGuardOnly() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        func admits(in path: String) throws -> String {
            let text = try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
            let start = try #require(text.range(of: "static func admits(_ point: [Double], on lp: CompiledLP"), "\(path)")
            let end = try #require(text.range(of: "\n    }\n", range: start.lowerBound..<text.endIndex), "\(path)")
            return text[start.lowerBound..<end.lowerBound].split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        let rule = try admits(in: "Sources/ZTronLPBranchAndBound/IncumbentRule.swift")
        let guardLine = "if lp.rl[i].isFinite || lp.ru[i].isFinite, !magnitude[i].isFinite { return false } "
        #expect(rule.components(separatedBy: guardLine).count == 2, "the guard, once")
        let before = rule.replacingOccurrences(of: guardLine, with: "")
        for file in ["Defects", "FixFindings", "SecondFindings", "Mutants"] {
            #expect(try admits(in: "Tests/ZTronLPCoreTests/PropagationTests+\(file).swift") == before, "\(file)")
        }
    }

    // MARK: Finding 2: a feasibility tolerance just under 1

    /// Finding 2 (critical by the rubric; it takes a tolerance within 3e-12 of 1). The margin
    /// of `admittedKnapsackRow` rests on a binary being 0 or 1 at an admitted point, and its
    /// guard asked that the column tolerance at 1 be below 1. The search computes 1 plus that
    /// tolerance to nearest: at f = 0.9999999999977794 the tolerance is 1 − 2⁻⁵³, the sum
    /// rounds to 2, and a binary at 2 is admitted. The cut `x + y ≤ 1` of `3x + 4y ≤ 5.5` then
    /// removed (2, 0), which the rule accepts.
    ///
    /// Repaired 2026-12-17 (fix cycle 1; G1 and G2 of `verification/lean/KnapsackGuards.lean`).
    /// What holds: wherever the rule admits a binary at 2 (or at −1), the row gives no
    /// knapsack row; and at an ordinary tolerance the same row gives one.
    @Test func noKnapsackRowWhereTheRuleAdmitsABinaryAtTwo() {
        let lp = groupReviewRow([3, 4], atMost: 5.5)
        func row(_ f: Double) -> KnapsackRow? {
            KnapsackCoverCuts.admittedKnapsackRow(row: 0, upperSide: true, lp: lp, feasibility: f)
        }
        var f = 0.9999999999977794
        for _ in 0..<40 { f = f.nextDown }
        var admittedAtTwo = 0
        for _ in 0..<80 {
            let outside = IncumbentRule.admits([2, 0], on: lp, feasibility: f)
                || IncumbentRule.admits([-1, 0], on: lp, feasibility: f)
            if outside {
                admittedAtTwo += 1
                #expect(row(f) == nil, "a binary at 2 is admitted at the tolerance \(f), and the row is \(String(describing: row(f)))")
            }
            f = f.nextUp
        }
        #expect(admittedAtTwo >= 20, "the tolerances reach the edge: \(admittedAtTwo)")
        for ordinary in [0, 1e-9, 1e-7, 1e-4, 0.5] { #expect(row(ordinary) != nil, "the tolerance \(ordinary)") }
    }

    // MARK: Findings 5 to 7: test gaps

    /// Finding 5 (medium). The unit of α is the row's, `min(1, largest |a|)` over **every**
    /// entry. Mutant: the largest taken over the binaries only. Its cuts are invalid: here the
    /// rule admits (1, 1, −1e-7) because the row has the entry 1 of w, and the mutant takes a
    /// unit of 1e-4 and certifies x + y ≤ 1.
    @Test func theUnitOfTheMarginIsTheRowsNotTheBinaries() {
        let lp = groupReviewRow([1e-4, 1e-4, 1], atMost: 2e-4 - 1.5e-7, integer: [0, 1])
        #expect(IncumbentRule.admits([1, 1, -1e-7], on: lp, feasibility: 1e-7))
        let cuts = KnapsackCoverCuts.coverCuts(lp: lp, x: [1, 1, 0], feasibility: 1e-7, minEfficacy: 1e-5)
        #expect(cuts.isEmpty, "a cut of a row that admits both items: \(cuts)")
    }

    /// Finding 6 (medium). On a row of small coefficients the unit is below 1. Mutant:
    /// `unit = 1`, which covers the rules too and loses every cover of such a row (α is then
    /// 1e-7 beside weights of 3e-8).
    @Test func aRowOfSmallCoefficientsKeepsItsCovers() throws {
        let lp = groupReviewRow([3e-8, 4e-8, 5e-8], atMost: 8e-8)
        let cuts = KnapsackCoverCuts.coverCuts(lp: lp, x: [1, 1, 0.2], feasibility: 1e-7, minEfficacy: 1e-5)
        let cut = try #require(cuts.first)
        #expect(cuts.count == 1 && cut.columns == [1, 2] && cut.coefficients == [-1, -1] && cut.lower == -1)
    }

    /// Finding 7 (low). Three roundings of the margin, each seen in the last bit only.
    /// Mutants: `quotientUpward` to nearest; 1 − ρ′ to nearest; α added to the side to nearest.
    @Test func theMarginIsRoundedTheWayItsProofNeeds() throws {
        #expect(KnapsackCoverCuts.quotientUpward(1, 3) == 0x1.5555555555556p-2)
        let margin = try #require(KnapsackCoverCuts.Margin(feasibility: 1e-7, entries: 1))
        #expect(margin.oneMinusRho == 0x1.fffffff768f9ep-1)
        let row = try #require(
            KnapsackCoverCuts.admittedKnapsackRow(
                row: 0, upperSide: true, lp: groupReviewRow([3, 4, 5], atMost: 8), feasibility: 1e-7))
        #expect(row.capacity == 0x1.00000039fb688p+3)
    }
}
