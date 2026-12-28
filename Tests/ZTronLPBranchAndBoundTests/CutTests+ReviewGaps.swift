// Test gaps found by the reviews of group CUT-05, closed: each test here is green on the code
// and red on the mutant its comment names (the runs are under
// verification/implementation/handoff/review-cut05-*/).

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

extension CutTests {
    /// `Tableau.measuredDot` of ρ with one column, every entry of which is stored.
    private func measured(_ rho: [Double], _ column: [Double]) -> (value: Double, low: Double, error: Double) {
        let a = SparseCSC(
            rows: Int32(column.count), cols: 1, colStart: [0, column.count],
            rowIndex: column.indices.map { Int32($0) }, values: column)
        return Tableau.measuredDot(rho, column: 0, of: a)
    }

    /// Review of CUT-05.7, finding 2: every loss in the step's own tests was positive, so a
    /// charge taken without its magnitude went unseen. Mutants: `abs` removed from the first
    /// or from the second loss charge of `Tableau.addProduct` (the error comes out negative).
    @Test func aLossBelowZeroIsChargedInMagnitude() {
        let ulp = Double.ulpOfOne
        // The second addition into the low part, 2⁻⁶⁰ − 2⁻¹²⁰, rounds up: the loss is −2⁻¹²⁰.
        #expect(measured([1, 0x1p-60, -0x1p-120], [1, 1, 1]) == (1, 0x1p-60, 0x1p-120))
        // The first, e + r for the product −(1 + ulp)², loses −2⁻¹⁰⁴.
        #expect(measured([0x1p60, 1 + ulp], [1, -(1 + ulp)]) == (0x1p60, -(1 + 2 * ulp), 0x1p-104))
    }

    /// Review of CUT-05.7, finding 3: no test added a product larger than the high part while
    /// the high part's own digits were the ones rounded away. Mutant: the remainder of the high
    /// sum taken as `(high − sum) + product`, which is exact only when `high` is the larger.
    @Test func theSmallerHighPartIsNotLostUnderALargerProduct() {
        #expect(measured([0x1p-60, 1], [1, 1]) == (1, 0x1p-60, 0))
    }

    /// Review of CUT-05.7, finding 4: no test had a product below 2⁻⁹⁶⁸ whose remainder is
    /// large. Mutant: the remainder of such a product taken as 0 (its charge of 2⁻¹⁰⁷⁴ covers
    /// what the remainder itself may be off by, not the remainder).
    @Test func aProductBelowTheCertifiedRangeKeepsItsRemainder() {
        let x = 1 + 0x1p-27
        let y = x * 0x1p-969
        // x·y = (1 + 2⁻²⁶ + 2⁻⁵⁴)·2⁻⁹⁶⁹: the double is (1 + 2⁻²⁶)·2⁻⁹⁶⁹ and the remainder 2⁻¹⁰²³.
        #expect(measured([x], [y]) == (x * y, 0x1p-1023, Double.leastNonzeroMagnitude))
    }

    /// Review of CUT-05.8, finding 1: no test had a structural entry whose value and low part
    /// are 0 beside an error that is not, a sum that cancelled or underflowed with something
    /// lost. Mutant: `wholeRow` leaves a column out when its `entry` is 0, whatever its error
    /// (the exact coefficient is then not 0, and nothing in the row covers it).
    @Test func anEntryOfZeroWithAnErrorStaysInTheWholeRow() throws {
        // B is the identity, factored as diag(2⁶⁰⁰, 2⁶⁰⁰) (equal pivots: the dense LU's relative
        // test accepts it): ρ of x₀'s row is (2⁻⁶⁰⁰, 0), and ρ·a₂ = 2⁻⁶⁰⁰ × 2⁻⁵⁰⁰ underflows to 0.
        // The exact coefficient is 2⁻¹¹⁰⁰.
        let lp = denseMIP(c: [1, 1, 1], rows: [[1, 0, 0x1p-500], [0, 1, 0]], rl: [0, 0], ru: [9, 9], integer: [])
        let other = denseMIP(c: [1, 1], rows: [[0x1p600, 0], [0, 0x1p600]], rl: [0, 0], ru: [1, 1], integer: [])
        var factorization = Simplex().makeFactorization(rows: 2)
        try factorization.refactor(basic: [0, 1], lp: other)
        let tableau = try Tableau(
            lp: lp, basis: Basis(status: [.basic, .basic, .atLower, .atLower, .atLower], basic: [0, 1]), x: [0, 0, 0],
            scaled: Scaler.scale(lp, mode: .none), factorization: factorization)
        try #require(tableau.rho(position: 0) == [0x1p-600, 0])
        let row = tableau.row(ofBasicColumn: 0)
        #expect(row.structural.map(\.column) == [0, 2])
        #expect(row.structural.contains {
            $0.column == 2 && $0.entry == 0 && $0.low == 0 && $0.error == Double.leastNonzeroMagnitude
        })
    }

    /// Review of CUT-05.9, finding 1: every call of `GomoryCuts.bounds(of:lower:upper:)` in the
    /// step's tests gave both arrays or neither. Mutants: a pair given on one side ignored
    /// unless the other is given too; and, with `lower` alone given, the problem's LOWER bounds
    /// taken as the upper ones (a bound tighter than the truth).
    @Test func boundsGivenOnOneSideAreUsedWithTheProblemsOwnOnTheOther() {
        // x + y ≤ 4 over x, y in [0, 1].
        let lp = denseMIP(c: [0, 0], rows: [[1, 1]], rl: [-.infinity], ru: [4], xl: [0, 0], xu: [1, 1], integer: [])
        let below = GomoryCuts.bounds(of: lp, lower: [-1, 0])
        #expect(below.lower == [-1, 0, -1] && below.upper == [1, 1, 2])
        let above = GomoryCuts.bounds(of: lp, upper: [1, 3])
        #expect(above.lower == [0, 0, 0] && above.upper == [1, 3, 4])
    }

    // MARK: Review of CUT-05.10 (`GomoryCuts.eliminate`)

    /// The three numbers of structural column `k` in a row: entry, low, error; empty when the
    /// column has no entry.
    private func triple(onColumn k: Int32, of row: Tableau.Row) -> [Double] {
        row.structural.first { $0.column == k }.map { [$0.entry, $0.low, $0.error] } ?? []
    }

    /// The three numbers of the logical of row `i` in a row; empty when it has no entry.
    private func triple(onLogical i: Int32, of row: Tableau.Row) -> [Double] {
        row.logical.first { $0.row == i }.map { [$0.entry, $0.low, $0.error] } ?? []
    }

    /// A row built by hand with x₁ eliminated from it through the one row
    /// x₀ + c·x₁ + 0.5·x₂ ≤ 8 (x₀ in [0, 5], x₁ free, x₂ ≥ 0); `nil` when that is refused.
    private func eliminated(
        coefficient c: Double, _ structural: [(column: Int32, entry: Double, low: Double, error: Double)],
        logical: [(row: Int32, entry: Double, low: Double, error: Double)] = []
    ) -> Tableau.Row? {
        let inf = Double.infinity
        let lp = denseMIP(c: [1, 1, 1], rows: [[1, c, 0.5]], rl: [-inf], ru: [8], xl: [0, -inf, 0], xu: [5, inf, inf], integer: [])
        var row = Tableau.Row(structural: structural, logical: logical, basicColumn: 0, value: 0)
        return GomoryCuts.eliminate(column: 1, in: &row, lp: lp, bounds: GomoryCuts.bounds(of: lp)) ? row : nil
    }

    /// Review of CUT-05.10, finding 1: in the step's own tests the coefficient eliminated
    /// through was positive wherever ε is not 0, the remainder of the division was never
    /// negative and the low part of the eliminated entry never either. Mutants: ε divided by
    /// the coefficient and not by its magnitude; the remainder, or the low part, added to
    /// what the quotient may be off by without its magnitude. Each gives an error below 0.
    @Test func whatAQuotientMayBeOffByIsTakenInMagnitude() throws {
        let third = 1.0 / 3
        // A coefficient below 0: 1 over −3 is −fl(1/3), the remainder 2⁻⁵⁴, ε = 2⁻⁵⁴ / 3 upward.
        var row = try #require(eliminated(coefficient: -3, [(1, 1, 0, 0)]))
        #expect(triple(onColumn: 0, of: row) == [third, 0, 0x1.5555555555556p-56])
        #expect(triple(onLogical: 0, of: row) == [-third, 0, 0x1.5555555555556p-56])
        #expect(row.structural.allSatisfy { $0.error >= 0 })
        // A remainder below 0: fl(1/10) is above 1/10, and 1 − 10·fl(1/10) = −2⁻⁵⁴.
        #expect((1.0).addingProduct(-0.1, 10) == -0x1p-54)
        row = try #require(eliminated(coefficient: 10, [(1, 1, 0, 0)]))
        #expect(triple(onColumn: 0, of: row) == [-0.1, 0, 0x1.999999999999ap-58])
        #expect(triple(onLogical: 0, of: row) == [0.1, 0, 0x1.999999999999ap-58])
        // A low part below 0 on the eliminated entry: (6, −2⁻⁶⁰, 0) over 3.
        row = try #require(eliminated(coefficient: 3, [(1, 6, -0x1p-60, 0)]))
        #expect(triple(onColumn: 0, of: row) == [-2, 0, 0x1.5555555555556p-62])
        #expect(triple(onLogical: 0, of: row) == [2, 0, 0x1.5555555555556p-62])
    }

    /// Review of CUT-05.10, finding 2: no test had a move in which the high parts cancel and
    /// a low part stays. Mutant: the pair written as `Tableau.addProduct` leaves it, without
    /// `Tableau.renormalized` (the entry 0 beside the low part 2⁻⁶⁰: no longer the double
    /// nearest to the pair, which `Tableau.Row` promises).
    @Test func aMoveThatCancelsTheHighPartsLeavesThePairInOrder() throws {
        let row = try #require(
            eliminated(coefficient: 3, [(0, 2, 0x1p-60, 0), (1, 6, 0, 0)], logical: [(0, -2, 0x1p-60, 0)]))
        #expect(triple(onColumn: 0, of: row) == [0x1p-60, 0, 0])
        #expect(triple(onLogical: 0, of: row) == [0x1p-60, 0, 0])
    }

    /// Review of CUT-05.10, finding 3: the only test that looked at the order of the logicals
    /// eliminated through the last row. Mutant: the logical of the eliminating row appended
    /// at the end and not put at its place (the next elimination then misses it).
    @Test func theLogicalOfTheEliminatingRowGoesToItsPlace() {
        let inf = Double.infinity
        // x₀ + 3·x₁ ≤ 8 and x₀ + x₂ ≤ 8: x₁ is in row 0 alone, and the row has the logical of row 1.
        let lp = denseMIP(
            c: [1, 1, 1], rows: [[1, 3, 0], [1, 0, 1]], rl: [-inf, -inf], ru: [8, 8], xl: [0, -inf, 0], xu: [5, inf, 5],
            integer: [])
        var row = Tableau.Row(structural: [(1, 6, 0, 0)], logical: [(1, 5, 0, 0)], basicColumn: 0, value: 0)
        #expect(GomoryCuts.eliminate(column: 1, in: &row, lp: lp, bounds: GomoryCuts.bounds(of: lp)))
        #expect(row.logical.map(\.row) == [0, 1])
        #expect(triple(onLogical: 0, of: row) == [2, 0, 0] && triple(onLogical: 1, of: row) == [5, 0, 0])
    }

    /// Review of CUT-05.10, finding 4: every test that needs the 2⁻¹⁰⁷⁴ of a remainder that is
    /// not certified had a quotient that is 0 or subnormal. Here the quotient is normal and
    /// its product with the coefficient is below 2⁻⁹⁶⁸: 2⁻¹⁰²¹ over 0x1.5555555555555p-302 is
    /// 1.5·2⁻⁷²⁰ to nearest, the remainder is 2⁻¹⁰⁷⁵ and comes out as 0. Mutant: the
    /// remainder taken as exact whenever the quotient is a normal number (ε = 0 then, for a
    /// quotient that is off by 1.5e-233).
    @Test func aNormalQuotientWhoseProductIsBelowTheCertifiedRangeIsPaidFor() throws {
        let (entry, coefficient) = (0x1p-1021, 0x1.5555555555555p-302)
        let q = entry / coefficient
        #expect(q == 0x1.8p-720 && q.isNormal && entry.addingProduct(-q, coefficient) == 0)
        let row = try #require(eliminated(coefficient: coefficient, [(1, entry, 0, 0)]))
        let epsilon = Tableau.quotientUpward(Double.leastNonzeroMagnitude, coefficient)
        #expect(epsilon == 0x1.8000000000001p-773)
        #expect(triple(onColumn: 0, of: row) == [-q, 0, epsilon] && triple(onLogical: 0, of: row) == [q, 0, epsilon])
    }

    /// Review of CUT-05.10, finding 8, its third sentence (that `Tableau.quotientUpward` is
    /// +∞ where the computed quotient is the largest double and rounded down): not so. A
    /// quotient of two doubles cannot lie between the largest double and the half step above
    /// it: with x = k·2ᵃ and y = m·2ᵇ, k and m below 2⁵³, that asks for 0 < (m − k)/m < 2⁻⁵³.
    /// So the step upward is never taken from the largest double, and the function is
    /// infinite exactly where the quotient is, as its doc says. A sample at the top of the
    /// range: y = 1 − j·2⁻⁵³, with the two doubles x on either side of greatest·y.
    @Test func aQuotientRoundedUpwardIsInfiniteOnlyWhereTheQuotientIs() {
        let greatest = Double.greatestFiniteMagnitude
        #expect(Tableau.quotientUpward(greatest, 1) == greatest)
        var (atTheTop, over) = (0, 0)
        for j in 1...1000 {
            let y = 1 - Double(j) * 0x1p-53
            let below = (y * 0x1p53 - 1) * 0x1p971
            for x in [below, below.nextUp] {
                let (q, up) = (x / y, Tableau.quotientUpward(x, y))
                #expect(up.isFinite == q.isFinite && up >= q, "\(x) / \(y)")
                if q == greatest { atTheTop += 1 }
                if q == .infinity { over += 1 }
            }
        }
        #expect(atTheTop > 0 && over > 0, "\(atTheTop) at the largest double, \(over) above it")
    }

    // MARK: Review of CUT-05.11 (`GomoryCuts.shifted`)

    /// The shift of a row built by hand, on a problem made for it: the columns with the bounds
    /// and the statuses given, one row over all of them (`rows` to say otherwise) whose
    /// logical is basic and not in the row. A column fixed at a bound b with the entry
    /// (e, l, error) puts −(e + l)·b into the right-hand side.
    private func shiftOf(
        _ structural: [(column: Int32, entry: Double, low: Double, error: Double)], xl: [Double], xu: [Double],
        status: [BasisStatus], x: [Double], integer: [Int] = [], rows: [[Double]]? = nil
    ) -> Result<GomoryCuts.Shifted, GomoryCuts.Refusal> {
        let n = xl.count
        let lp = denseMIP(
            c: [Double](repeating: 1, count: n), rows: rows ?? [[Double](repeating: 1, count: n)], rl: [-.infinity], ru: [7],
            xl: xl, xu: xu, integer: integer)
        let row = Tableau.Row(structural: structural, logical: [], basicColumn: Int32(n), value: 0)
        return GomoryCuts.shifted(row, lp: lp, basis: Basis(status: status + [.basic], basic: [Int32(n)]), x: x)
    }

    /// Review of CUT-05.11, finding 1: the one test in which the third operation of the
    /// fraction rounds (2⁵³ − 0.3) has a remainder above 0. Mutant: that remainder added to the
    /// error of the right-hand side without its magnitude. Here it is −2⁻⁵⁴: the right-hand side
    /// 2⁵³ − 0.2 is the pair (2⁵³, −0.2), and 1 − 0.2 rounds up to the double 0.8.
    @Test func aLastOperationOfTheFractionThatRoundsUpIsChargedInMagnitude() throws {
        let shifted = try shiftOf([(0, -0x1p53, 0.2, 0)], xl: [1], xu: [1], status: [.fixed], x: [1]).get()
        #expect(shifted.fraction == 0.8 && shifted.valueError == 0x1p-54)
    }

    /// Review of CUT-05.11, finding 2: wherever a test asserts the error of the right-hand
    /// side exactly, the sum of the right-hand side has lost nothing. Mutant: what that sum
    /// lost left out of the error. Two fixed columns, 0.2 at the bound 0.7 and −0.7 at 2.5: the
    /// exact right-hand side of these doubles is 1.4432899320127036e-17 from an integer plus
    /// the fraction handed out, and the error covers it by its last digit: without what the
    /// sum lost it is 0x1.0a3d70a3d70a0p-56, which is below that distance.
    @Test func whatTheSumOfTheRightHandSideLostIsInItsError() throws {
        let shifted = try shiftOf(
            [(0, 0.2, 0, 0), (1, -0.7, 0, 0)], xl: [0.7, 2.5], xu: [0.7, 2.5], status: [.fixed, .fixed], x: [0.7, 2.5]).get()
        #expect(shifted.fraction == 0x1.3851eb851eb84p-1 && shifted.valueError == 0x1.0a3d70a3d70a4p-56)
        // The first sum of the error, what the right-hand side lost and what the entries may
        // be off by, goes upward too: with an error of 1 on the first column (0.7 at its
        // bound) what the sum lost is below the last digit of 0.7, and is not dropped.
        let wide = try shiftOf(
            [(0, 0.2, 0, 1), (1, -0.7, 0, 0)], xl: [0.7, 2.5], xu: [0.7, 2.5], status: [.fixed, .fixed], x: [0.7, 2.5]).get()
        #expect(wide.valueError == (0.7).nextUp.nextUp)
    }

    /// Review of CUT-05.11, finding 3: every error in the step's tests sits at a bound where
    /// its product is exact (1, 2.5, 3, 0), and none at a bound below 0. Mutants: the product
    /// of an error with its bound rounded to nearest; and taken with the bound, not its
    /// magnitude.
    @Test func theErrorOfAnEntryTimesItsBoundGoesUpwardAndInMagnitude() throws {
        // 0.7·2⁻⁶⁰ at the bound 3: the product rounds down, and the error is the next double.
        let error = 0.7 * 0x1p-60
        #expect(error * 3 == 0x1.0ccccccccccccp-59 && (-(error * 3)).addingProduct(error, 3) > 0)
        var shifted = try shiftOf([(0, 0.125, 0, error)], xl: [3], xu: [3], status: [.fixed], x: [3]).get()
        #expect(shifted.fraction == 0.625 && shifted.valueError == (0x1.0ccccccccccccp-59).nextUp)
        // 2⁻⁷⁰ at the bound −4.
        shifted = try shiftOf([(0, 0.125, 0, 0x1p-70)], xl: [-4], xu: [-4], status: [.fixed], x: [-4]).get()
        #expect(shifted.fraction == 0.5 && shifted.valueError == 0x1p-68)
    }

    /// Review of CUT-05.11, finding 4: every error of a right-hand side in the step's tests
    /// adds up exactly. Mutant: the roundings of the fraction added to it to nearest. The
    /// entry (0.375, 2⁻⁶⁰, 2⁻¹²⁰) at the bound 1: 2⁻¹²⁰ from the entry and 2⁻⁶⁰ from the fraction,
    /// which is 2⁻⁶⁰ to nearest.
    @Test func theErrorOfTheRightHandSideIsSummedUpward() throws {
        let shifted = try shiftOf([(0, 0.375, 0x1p-60, 0x1p-120)], xl: [1], xu: [1], status: [.fixed], x: [1]).get()
        #expect(shifted.fraction == 0.625 && shifted.valueError == (0x1p-60).nextUp)
    }

    /// Review of CUT-05.11, finding 5: every term with a low part in the step's tests has one
    /// above 0. Mutant: the error of a term taken as low + error, without the magnitude of the
    /// low part (an error below 0, by which the next step would lower the coefficient).
    @Test func theLowPartOfAnEntryIsInItsTermsErrorInMagnitude() throws {
        // x₀ in [1, 6] at lower with the entry (0.5, −2⁻⁶⁰, 0); x₁ fixed at 1 gives the fraction.
        let shifted = try shiftOf(
            [(0, 0.5, -0x1p-60, 0), (1, 0.125, 0, 0)], xl: [1, 1], xu: [6, 1], status: [.atLower, .fixed], x: [1, 1]).get()
        #expect(shifted.terms.count == 1 && shifted.terms.first?.error == 0x1p-60)
        #expect(shifted.fraction == 0.375 && shifted.valueError == 0x1p-60)
    }

    /// Review of CUT-05.11, finding 10: the entries that are not finite in the step's tests
    /// sit on columns with a bound, where the sum of the right-hand side refuses the row
    /// later anyway. Mutants: the test of the entry, of the low part or of the error left out
    /// of the first check. On a free integer column that no row eliminates: an infinite entry
    /// is "an integer" and would take no part (the row would be shifted), and the others
    /// would end as `.unbounded`.
    @Test func whatIsNotFiniteOnAColumnWithoutABoundIsSeenBeforeAnythingElse() {
        let (inf, nan) = (Double.infinity, Double.nan)
        // x₀ fixed at 1; x₁ integer and free, x₂ free: the row of x₁ holds x₂, so none qualifies.
        func refusal(_ entry: Double, _ low: Double, _ error: Double) -> GomoryCuts.Refusal? {
            let result = shiftOf(
                [(0, 0.375, 0, 0), (1, entry, low, error)], xl: [1, -inf, -inf], xu: [1, inf, inf],
                status: [.fixed, .free, .free], x: [1, 0, 0], integer: [1], rows: [[0, 1, 1]])
            if case .failure(let reason) = result { return reason }
            return nil
        }
        // The exact integer 2 takes no part; 0.5 cannot be taken out.
        #expect(refusal(2, 0, 0) == nil && refusal(0.5, 0, 0) == .unbounded(column: 1))
        for broken in [(inf, 0.0, 0.0), (-inf, 0, 0), (nan, 0, 0), (0.5, inf, 0), (0.5, nan, 0), (0.5, 0, inf), (0.5, 0, nan)] {
            #expect(refusal(broken.0, broken.1, broken.2) == .notFinite, "\(broken)")
        }
    }

    /// Review of CUT-05.11, finding 11: the doc of a term promises a coefficient that is
    /// never −0, and `==` cannot tell −0 from 0. Mutant: the entry negated at upper whatever
    /// it is. An entry (0, 0, 2⁻⁷⁰) on a column at its upper bound.
    @Test func theCoefficientOfATermAtUpperIsNeverMinusZero() throws {
        let shifted = try shiftOf(
            [(0, 0, 0, 0x1p-70), (1, 0.375, 0, 0)], xl: [0, 1], xu: [5, 1], status: [.atUpper, .fixed], x: [5, 1]).get()
        #expect(shifted.terms.count == 1 && shifted.terms.first?.atUpper == true)
        #expect(shifted.terms.first?.coefficient == 0 && shifted.terms.first?.coefficient.sign == .plus)
    }

    // MARK: CUT-05.12: the finding before the build, closed by the build (red: handoff/redgreen-cut05/cut05.12-finding-red-checkout.log)

    /// CUT-05.12, the finding on the row's one step (the session; graded high; decided:
    /// every operation of the formula toward the weaker cut). The row computed each
    /// coefficient as γ by `gamma(integer:f0:)` or `gamma(continuous:f0:)`, raised and
    /// "stepped `.nextUp`"; the two formulas round to nearest in up to three operations, and
    /// the result lies up to three doubles below the exact γ of its entry
    /// (`CutTests.theRoundingOfGammaIsMeasured`; `G7_cont`, `G7_int`, `G7_int_near_half` of
    /// `verification/lean/GomoryUpward.lean`), so one step left it below. The cut is proved
    /// for a coefficient that is **at least** the exact γ of the computed entry plus the
    /// exact raise (`G4_coefficient`, `G4_upward_cut`).
    ///
    /// The three coefficients below are the terms of `gomoryRow` for a whole row, each for an
    /// entry without an error in a row whose fraction is given: the same three cases, the
    /// same comparisons. Each comparison is multiplied through by `1 − f₀` and summed exactly
    /// (`Tableau.addProduct`, `Tableau.renormalized`: nothing is lost in these sums, which is
    /// asked too).
    @Test func aCoefficientSteppedOnceIsAtLeastTheGammaOfItsEntry() throws {
        /// Whether `Σ x·y ≥ 0`, with the sum measured.
        func isNotNegative(_ products: [(Double, Double)]) -> Bool {
            var (high, low, lost) = (0.0, 0.0, 0.0)
            for (x, y) in products { Tableau.addProduct(x, y, high: &high, low: &low, error: &lost) }
            let sum = Tableau.renormalized(high: high, low: low, error: lost)
            #expect(abs(sum.value) / 2 > sum.error, "the sum is not known to this precision")
            return sum.value >= 0
        }
        /// The coefficient `gomoryRow` gives the entry `a` in a row whose fraction is `f0`, on
        /// a continuous t or on an integer one. The row is built by hand over two columns:
        /// x₀ fixed at 1 with the entry `−f0`, which makes the right-hand side `f0` with
        /// nothing rounded, and x₁ in [0, 10] at its lower bound with the entry `a`. No entry
        /// has an error, so the coefficient is the formula's, with nothing added.
        func coefficient(of a: Double, f0: Double, integer: Bool) throws -> Double {
            let lp = denseMIP(
                c: [1, 1], rows: [[1, 1]], rl: [-.infinity], ru: [.infinity], xl: [1, 0], xu: [1, 10],
                integer: integer ? [1] : [])
            let basis = Basis(status: [.fixed, .atLower, .basic], basic: [2])
            let row = Tableau.Row(structural: [(0, -f0, 0, 0), (1, a, 0, 0)], logical: [], basicColumn: 2, value: 0)
            let cut = try GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: [1, 0]).get()
            #expect(cut.fraction == f0 && cut.valueError == 0 && cut.terms.count == 1)
            return try #require(cut.terms.first).gamma
        }
        // A continuous t with a = −1 at f₀ = 0.46: γ = 1 / (1 − f₀), so g·(1 − f₀) ≥ 1 is
        // asked. To nearest `1 − 0.46` rounds up and the quotient down: 1.27 doubles below,
        // 0.27 after one step. Here the difference is taken downward and the quotient upward.
        var g = try coefficient(of: -1, f0: 0.46, integer: false)
        #expect(isNotNegative([(-1, 1), (g, 1), (-g, 0.46)]))
        // An integer t with a = 0.3 at f₀ = 0.2: the fraction is above f₀, γ = (1 − a) / (1 − f₀),
        // so g·(1 − f₀) ≥ 1 − a is asked. To nearest 1.23 doubles below, 0.23 after one step.
        g = try coefficient(of: 0.3, f0: 0.2, integer: true)
        #expect(isNotNegative([(-1, 1), (0.3, 1), (g, 1), (-g, 0.2)]))
        // The same with two entries near 0.5, where both differences and the quotient round
        // the same way: to nearest 2.41 doubles below, 1.41 after one step.
        let (a, f0) = (0x1.f68a626c0fd67p-2, 0x1.ee6af41a144b1p-2)
        g = try coefficient(of: a, f0: f0, integer: true)
        #expect(isNotNegative([(-1, 1), (a, 1), (g, 1), (-g, f0)]))
    }

    // MARK: CUT-05.12, review (Opus 5.5 · high): findings 2, 3 and 4

    /// The cut of a row built by hand over structural columns alone, with the logical of the
    /// one row basic: what `shiftOf` is for the shift.
    private func cutOf(
        _ structural: [(column: Int32, entry: Double, low: Double, error: Double)], xl: [Double], xu: [Double],
        status: [BasisStatus], x: [Double], integer: [Int] = []
    ) -> Result<GomoryCuts.GomoryRow, GomoryCuts.Refusal> {
        let n = xl.count
        let lp = denseMIP(
            c: [Double](repeating: 1, count: n), rows: [[Double](repeating: 1, count: n)], rl: [-.infinity], ru: [7], xl: xl,
            xu: xu, integer: integer)
        let row = Tableau.Row(structural: structural, logical: [], basicColumn: Int32(n), value: 0)
        return GomoryCuts.gomoryRow(row, lp: lp, basis: Basis(status: status + [.basic], basic: [Int32(n)]), x: x)
    }

    /// Whether `Σ x·y` is at least 0 (`true`) or below it (`false`), summed with its
    /// remainders; `nil` where the sum is not known to that.
    private func isNotNegative(_ products: [(Double, Double)]) -> Bool? {
        var (high, low, lost) = (0.0, 0.0, 0.0)
        for (x, y) in products { Tableau.addProduct(x, y, high: &high, low: &low, error: &lost) }
        let sum = Tableau.renormalized(high: high, low: low, error: lost)
        if sum.value == 0 && sum.low == 0 && sum.error == 0 { return true }
        guard abs(sum.value) / 2 > sum.error else { return nil }
        return sum.value >= 0
    }

    /// Review of CUT-05.12, finding 2 (low, test gap): three roundings of the coefficient were
    /// shown by the sweep of 60,000 pairs alone, and by no hand case: the quotient of the high
    /// branch of an integer t, the difference `⌈a⌉ − a` before it, and the raise. Each has its
    /// hand case here, where the value to nearest is one double below and below the exact
    /// one (checked by the session in exact fractions).
    @Test func theHighBranchAndTheRaiseAreRoundedUpwardOnHandCases() throws {
        /// g·(1 − f₀) ≥ ⌈a⌉ − a, the high branch of an integer t, without a quotient.
        func isEnough(_ g: Double, _ a: Double, _ f0: Double) -> Bool? {
            isNotNegative([(-a.rounded(.up), 1), (a, 1), (g, 1), (-g, f0)])
        }
        // U / D: to nearest the quotient is …c5p-1.
        var g = try #require(GomoryCuts.gammaUpward(integer: 0.079, f0: 0.01))
        #expect(g == 0x1.dc50adc50adc6p-1)
        #expect(isEnough(g, 0.079, 0.01) == true && isEnough(g.nextDown, 0.079, 0.01) == false)
        // U = ⌈a⌉ − a: to nearest it rounds down, and the quotient is …a1ep-1.
        g = try #require(GomoryCuts.gammaUpward(integer: 0.027, f0: 0.01))
        #expect(g == 0x1.f73544c8a9a1fp-1)
        #expect(isEnough(g, 0.027, 0.01) == true && isEnough(g.nextDown, 0.027, 0.01) == false)
        // The raise: 3·2⁻⁶⁰ over M = fl(0.03), which is below 0.03, so the quotient is above
        // 100·2⁻⁶⁰ = 0x1.9p-54, the value to nearest. x₀, fixed at 1, gives the fraction 0.03;
        // x₁, at its lower bound 0, has an entry of 0 with the error.
        let cut = try cutOf(
            [(0, -0.03, 0, 0), (1, 0, 0, 0x1.8p-59)], xl: [1, 0], xu: [1, 10], status: [.fixed, .atLower], x: [1, 0]
        ).get()
        #expect(cut.fraction == 0.03 && cut.valueError == 0 && cut.terms.count == 1)
        let raise = try #require(cut.terms.first).gamma
        #expect(raise == 0x1.9000000000001p-54)
        // raise·M ≥ error, and one double less is not enough.
        let room = GomoryCuts.divisors(of: 0.03).room
        #expect(isNotNegative([(raise, room), (-0x1.8p-59, 1)]) == true)
        #expect(isNotNegative([(raise.nextDown, room), (-0x1.8p-59, 1)]) == false)
    }

    /// Review of CUT-05.12, finding 3 (low, test gap): the sweep of the step does not reach
    /// the entries of an integer t whose fraction rounds on the low branch (a in (−1, 0) off
    /// the grid of 2⁻⁵³), a fraction that rounds to 1, a fraction one double from f₀, an entry
    /// one double from an integer, or one near 2⁵¹ that is not an integer. One of each: the
    /// coefficient is the value worked out by the session in exact fractions, it is at least
    /// the exact γ (compared without a quotient), and four doubles below it is not.
    @Test func theIntegerFormulaHoldsWhereTheSweepDoesNotReach() throws {
        /// `low`: the branch the exact fraction of `a` is on.
        func check(_ a: Double, _ f0: Double, low: Bool, _ expected: Double) throws {
            let g = try #require(GomoryCuts.gammaUpward(integer: a, f0: f0))
            #expect(g == expected, "a = \(a), f0 = \(f0): \(g)")
            func isEnough(_ g: Double) -> Bool? {
                low ? isNotNegative([(a.rounded(.down), 1), (-a, 1), (g, f0)])
                    : isNotNegative([(-a.rounded(.up), 1), (a, 1), (g, 1), (-g, f0)])
            }
            #expect(isEnough(g) == true, "a = \(a), f0 = \(f0)")
            let fourBelow = g.nextDown.nextDown.nextDown.nextDown
            #expect(isEnough(fourBelow) == false, "a = \(a), f0 = \(f0)")
        }
        // 1 − 0.3 rounds: the fraction is taken upward, on the low branch.
        try check(-0.3, 0.75, low: true, 0x1.ddddddddddddfp-1)
        // 1 − 2⁻⁶⁰ rounds to 1: the high branch, with U = 2⁻⁶⁰ exactly.
        try check(-0x1p-60, 0.5, low: false, 0x1p-59)
        // A fraction one double below f₀ and one above.
        try check((0.3 as Double).nextDown, 0.3, low: true, 0x1.fffffffffffffp-1)
        try check((0.3 as Double).nextUp, 0.3, low: false, 1)
        // An entry one double above an integer and one below.
        try check((3 as Double).nextUp, 0.3, low: true, 0x1.aaaaaaaaaaaabp-50)
        try check((3 as Double).nextDown, 0.3, low: false, 0x1.6db6db6db6db8p-51)
        // Near 2⁵¹, where doubles are 2⁻¹ apart.
        try check(0x1p51 + 0.5, 0.3, low: false, 0x1.6db6db6db6db8p-1)
    }

    /// Review of CUT-05.12, finding 4 (confirmed; the author's claim): M, the smaller of f₀ and
    /// D, is `min(f₀, 1 − f₀)` to nearest as well, for every f₀: from 0.5 on the subtraction
    /// is exact, and below 0.5 both roundings of `1 − f₀` stay at 0.5 or above. So taking M
    /// from the nearest difference is an equivalent mutant, and D is what differs: it is
    /// never above the difference to nearest and at most one double below it.
    @Test func theSmallerDivisorIsTheMinimumToNearestAsWell() {
        var (seen, offRoom, offComplement) = (0, 0, 0)
        for center in [0.01, 0.25, 0.3, 0.46, 0.5, 0.75, 0.99] {
            var (above, below) = (center, center)
            for _ in 0..<200 {
                for f0 in [above, below] {
                    let pair = GomoryCuts.divisors(of: f0)
                    if pair.room != min(f0, 1 - f0) { offRoom += 1 }
                    if !(pair.complement <= 1 - f0 && pair.complement >= (1 - f0).nextDown && pair.complement > 0) {
                        offComplement += 1
                    }
                    seen += 1
                }
                (above, below) = (above.nextUp, below.nextDown)
            }
        }
        #expect(seen == 2800 && offRoom == 0 && offComplement == 0, "\(offRoom) and \(offComplement) of \(seen)")
        // Where the difference to nearest rounded up, D is the double below it.
        #expect(GomoryCuts.divisors(of: 0.46).complement == (1 - 0.46).nextDown)
    }

    // MARK: CUT-05.13, review (Opus 5.5 · high): findings 2 and 3

    /// A term of a shifted row as `settleSmallTerms` reads it: its range and its distance.
    private func smallTerm(_ column: Int32, range: Double, distance: Double = 0) -> GomoryCuts.Shifted.Term {
        GomoryCuts.Shifted.Term(
            column: column, coefficient: 0, error: 0, bound: 0, atUpper: false, isInteger: false, isBasic: distance != 0,
            range: range, distance: distance)
    }

    /// Review of CUT-05.13, finding 2 (medium, test gap): `GomoryRow.relaxation` was tested at
    /// f₀ = 0.5 alone, where both divisors are 0.5 and every quotient is exact. Four mutants
    /// passed: the divisor taken as `1 − f₀`, or as f₀, whatever the side (a relaxation that
    /// is too small, so a right-hand side that is too high: an invalid cut); the quotient to
    /// nearest; the sum to nearest.
    @Test func theRelaxationDividesByTheSmallerSideAndRoundsUpward() {
        func relaxation(_ valueError: Double, fraction: Double, dropped: Double = 0) -> Double {
            GomoryCuts.GomoryRow(
                terms: [(0, 1, false, 0)], fraction: fraction, valueError: valueError, dropped: dropped, basicColumn: 0
            ).relaxation
        }
        // The divisor is the smaller side on either side of 0.5: 0.1 / 0.25 is 4 × 0.1,
        // exactly. By the other side it would be 0.1 / 0.75.
        #expect(relaxation(0.1, fraction: 0.25) == 0.4)
        #expect(relaxation(0.1, fraction: 0.75) == 0.4)
        // The quotient upward: to nearest 0.01 / 0.3 is …111p-5, below the exact quotient.
        #expect(0.01 / 0.3 == 0x1.1111111111111p-5, "this holds today")
        #expect(relaxation(0.01, fraction: 0.3) == 0x1.1111111111112p-5)
        // The sum upward: 2⁻⁵⁵ beside 0.5 is a quarter of a step, which the sum to nearest loses.
        #expect(0.5 + 0x1p-55 == 0.5, "this holds today")
        #expect(relaxation(0x1p-56, fraction: 0.5, dropped: 0.5) == (0.5).nextUp)
    }

    /// Review of CUT-05.13, finding 3 (medium, test gap): `dropped` summed to nearest passed
    /// the step's tests (their two products add exactly), and it can end below the exact sum
    /// of what the dropped terms take off. Here 6·2⁻³⁰ and 2⁻⁸⁴: the second is a sixteenth of
    /// a step of the first.
    @Test func whatTheDroppedTermsTakeOffIsSummedUpward() {
        let settled = GomoryCuts.settleSmallTerms([
            (smallTerm(0, range: 10), 8), (smallTerm(1, range: 6, distance: 6), 0x1p-30),
            (smallTerm(2, range: 1, distance: 1), 0x1p-84),
        ], structuralColumns: 3)
        #expect(settled.terms.map(\.column) == [0] && settled.terms.first?.gamma == 8)
        #expect(0x1.8p-28 + 0x1p-84 == 0x1.8p-28, "this holds today")
        #expect(settled.dropped == 0x1.8000000000001p-28)
    }

    // MARK: CUT-05.13, fix cycle 1: the findings repaired, moved from `CutReviewFindingTests`

    /// CUT-05.13, an open choice of the owner's measured (the session: not repaired then, the
    /// row's reading was built; the choice was "how the raise scales with a basic column's
    /// distance"). A small term on a column without a range could not be dropped and was
    /// raised to the floor, 2e-6 of the largest γ. The raise cost `(floor − γ)·distance` of the
    /// cut's violation at the LP point, with nothing to hold it: on the model of the step (x₁
    /// in [0, +∞) with the rounding 2⁻⁵⁴ in the row of x₀, the largest γ is 2) it was 1.2e-4
    /// with x₁ basic at 30, and the whole right-hand side with x₁ basic at 2.5e5 or more. At
    /// 1e6 the left side at the LP point was 4.0 against a right-hand side of 1: the row is
    /// healthy, x₀ is at 2.5, the cut was valid, and it cut nothing off. With every term as
    /// the formula gives it, the left side there is 2⁻⁵³ × 1e6 = 1.1e-10.
    ///
    /// What holds: the cut of a healthy row is violated at the point of the LP it was derived
    /// from. (Two ways that would have done it, neither built: the column eliminated through
    /// the row that defines it, as a column without any bound is, here x₁ = K·x₃ / 3, after
    /// which the row has no small term; or the raise bounded by what it may cost.)
    @Test func aNoiseTermOnABasicColumnFarFromItsBoundDoesNotCostTheCut() throws {
        // The model of CUT-05.13 with x₁ basic at 1e6: the rows x₀ + x₁ + 0.25·x₂ + c·x₃ and
        // 3·x₁ − K·x₃, K = 2³², c = 1 − fl(1/3)·K, with the sides 1000002.5 and 3e6.
        let (third, K) = (1.0 / 3, 0x1p32)
        let lp = denseMIP(
            c: [1, 1, 1, 1], rows: [[1, 1, 0.25, 1 - third * K], [0, 3, 0, -K]], rl: [1_000_002.5, 3e6],
            ru: [1_000_002.5, 3e6], xl: [0, 0, 0, 0], xu: [10, .infinity, 10, 10], integer: [0, 2])
        let basis = Basis(status: [.basic, .basic, .atLower, .atLower, .fixed, .fixed], basic: [0, 1])
        let point: [Double] = [2.5, 1e6, 0, 0]
        let tableau = try Tableau(lp: lp, basis: basis, x: point)
        let row = tableau.row(ofBasicColumn: 0)
        let cut = try GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: point).get()
        // At the LP point only x₁ is away from its bound: the left side is its term.
        let onX1 = try #require(cut.terms.first { $0.column == 1 })
        let left = onX1.gamma * (point[1] - onX1.bound)
        #expect(left < 1 - cut.relaxation, "the left side at the LP point is \(left), the right-hand side \(1 - cut.relaxation)")
        // The same row with every term as the formula gives it is violated there by all but
        // 1.1e-10: this part holds today.
        let every = try GomoryCuts.coefficients(of: GomoryCuts.shifted(row, lp: lp, basis: basis, x: point).get()).get()
        let before = try #require(every.first { $0.term.column == 1 })
        #expect(before.gamma * before.term.distance <= 1.2e-10 && before.term.distance == 1e6 && before.term.range == .infinity)
    }

    /// CUT-05.13, finding 1 of the review at the magnitudes of real problems (the session's
    /// test of the author's measurement, `theCostOfRaisingSmallTermsOnTheNetlibProblemsIsMeasured`).
    /// Every row of a basic structural column of the 13 bundled netlib LPs that `gomoryRow`
    /// accepts has a cut that the point of its LP violates by 1.0 with every term as the
    /// formula gives it: 620 rows. After the small terms 63 of them were no longer violated,
    /// and 385 had lost more than 1% of their violation: every costly raise was on a basic
    /// column with one infinite bound, a logical in 87% of the loss (the largest single
    /// raise, 368.8 on a logical 896,646 from its side, was in israel).
    ///
    /// What holds: a cut that a healthy row gives is violated at the point of the LP it was
    /// derived from, and the small terms, which are rounding, take less than 1% of it.
    @Test func theCutsOfTheNetlibProblemsKeepTheirViolationThroughTheSmallTerms() async throws {
        var (cuts, lost, weakened) = (0, 0, 0)
        for instance in ReferenceValues.netlib {
            let lp = try NetlibFixtures.load(instance.name)
            let analysis = try await Simplex(presolve: false).solve(lp)
            try #require(analysis.status == .optimal, "\(instance.name)")
            let (basis, x) = (analysis.basis, try #require(analysis.primal))
            let tableau = try Tableau(lp: lp, basis: basis, x: x)
            let bounds = GomoryCuts.bounds(of: lp)
            var flags = GomoryCuts.integerFlags(of: lp)
            for j in 0..<lp.n { flags[j] = true }
            let point = x + lp.rowActivity(x)
            for column in tableau.basic where Int(column) < lp.n {
                let row = tableau.row(ofBasicColumn: Int(column))
                guard
                    case .success(let cut) = GomoryCuts.gomoryRow(
                        row, lp: lp, basis: basis, x: x, bounds: bounds, integer: flags)
                else { continue }
                cuts += 1
                let left = cut.terms.reduce(0.0) { sum, term in
                    let coordinate = point[Int(term.column)]
                    return sum + term.gamma * (term.atUpper ? term.bound - coordinate : coordinate - term.bound)
                }
                let violation = (1 - cut.relaxation) - left
                if violation <= 0 { lost += 1 }
                if violation <= 0.99 { weakened += 1 }
            }
        }
        #expect(cuts >= 600, "this holds today: \(cuts) rows give a cut")
        #expect(lost == 0, "\(lost) of \(cuts) cuts are no longer violated at the point of their LP")
        #expect(weakened == 0, "\(weakened) of \(cuts) cuts have lost more than 1% of their violation to the small terms")
    }

    /// Review of CUT-05.13, finding 4 (low, wording): the docs of `GomoryCuts.termFloor` and of
    /// `BranchAndBoundConstants.termFloor` said that after the small terms "the largest is at
    /// most 5e5 times the smallest". The floor is fl(2 / 1e6) of the largest, rounded to
    /// nearest, and fl(2 / 1e6) is below 2e-6: a term raised beside a largest γ of 1 is
    /// 1 / fl(2e-6) of it, 500000.00000000002, and where the product rounds down the spread
    /// reaches (1 + 2⁻⁵³) / fl(2e-6), 500000.00000000008. (`A3e_spread_2e6` is about the exact
    /// 2 / 10⁶.) What the docs say now: every term is at the floor or above but those of
    /// structural columns without a range, and over those the largest is below
    /// 500000.0000000001 times the smallest wherever the floor is a normal double. Asserted on
    /// lists with a range and on a logical without one, compared without a product that
    /// rounds.
    @Test func afterTheSmallTermsTheLargestIsALittleMoreThanHalfAMillionTimesTheSmallest() {
        func term(_ column: Int32, range: Double, distance: Double = 0) -> GomoryCuts.Shifted.Term {
            GomoryCuts.Shifted.Term(
                column: column, coefficient: 0, error: 0, bound: 0, atUpper: false, isInteger: false, isBasic: distance != 0,
                range: range, distance: distance)
        }
        /// `factor × smallest − largest`, as a pair summed by `Tableau.addProduct`.
        func room(_ factor: Double, _ smallest: Double, _ largest: Double) -> (value: Double, low: Double, error: Double) {
            var (high, low, lost) = (0.0, 0.0, 0.0)
            Tableau.addProduct(factor, smallest, high: &high, low: &low, error: &lost)
            Tableau.addProduct(-1, largest, high: &high, low: &low, error: &lost)
            return Tableau.renormalized(high: high, low: low, error: lost)
        }
        // 500000.0000000001: 5e5 + 2⁻³³, two doubles above 5e5.
        let bound = 500_000 + 0x1p-33
        // A largest γ of 1, where the floor is fl(2e-6) itself, and one where the product rounds
        // down by 1.1e-16 of itself. Beside each: a list with ranges (a term raised at its
        // bound, one dropped at the other, one whose range is 0) and a logical without a range
        // (column 3 of a problem with 3 structural columns), raised.
        for largest in [1, 0x1.e8bd6668c271cp+0] {
            let floor = GomoryCuts.termFloor * largest
            let lists: [[(term: GomoryCuts.Shifted.Term, gamma: Double)]] = [
                [
                    (term(0, range: 10), largest), (term(1, range: 8), 0x1p-60), (term(2, range: 8, distance: 8), 0x1p-60),
                    (term(4, range: 0), 0x1p-60),
                ],
                [(term(0, range: .infinity), largest), (term(3, range: .infinity, distance: 5), 0x1p-60)],
            ]
            for list in lists {
                let settled = GomoryCuts.settleSmallTerms(list, structuralColumns: 3)
                let gammas = settled.terms.map(\.gamma)
                #expect(gammas == [largest, floor], "\(largest): \(gammas)")
                let smallest = gammas.min() ?? 0
                let within = room(bound, smallest, largest)
                #expect(within.error == 0 && within.value >= 0, "\(largest): \(within)")
                // Not 5e5: 5e5 × the smallest is below the largest.
                let half = room(5e5, smallest, largest)
                #expect(half.error == 0 && half.value < 0, "\(largest): \(half)")
            }
        }
        // Where the floor rounds down, not one double above 5e5 either: the second is needed.
        let rounded = 0x1.e8bd6668c271cp+0
        #expect(room(500_000 + 0x1p-34, GomoryCuts.termFloor * rounded, rounded).value < 0)
        // The terms the claim leaves out: a structural column without a range keeps its γ
        // below the floor.
        let kept = GomoryCuts.settleSmallTerms(
            [(term(0, range: 10), 1), (term(1, range: .infinity, distance: 5), 0x1p-60)], structuralColumns: 3)
        #expect(kept.terms.map(\.gamma) == [1, 0x1p-60] && kept.dropped == 0)
    }

    /// Review of CUT-05.11, finding 6 (low, wording), settled by CUT-05.15: the doc of
    /// `Tableau.Row` said of the shift, the consumer of a row, "it is not built yet
    /// (CUT-05.11)". The sentence left with the first design. The test reads the source file;
    /// it was red in `CutReviewFindingTests` until that step.
    @Test func theDocOfARowNoLongerSaysThatTheShiftIsNotBuilt() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let text = try String(
            contentsOf: root.appendingPathComponent("Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift"), encoding: .utf8)
        #expect(text.contains("struct Row: Sendable"), "the file is the one meant")
        #expect(!text.contains("it is not built yet (CUT-05.11)"))
    }

    // MARK: Review of CUT-05.14 (`Cut.clean`)

    /// A problem that is its column bounds: one free row over all columns (the `box` of the
    /// step's own tests, which this file cannot see).
    private func columnBounds(xl: [Double], xu: [Double]) -> CompiledLP {
        denseMIP(
            c: [Double](repeating: 0, count: xl.count), rows: [[Double](repeating: 1, count: xl.count)],
            rl: [-.infinity], ru: [.infinity], xl: xl, xu: xu, integer: [])
    }

    /// Review of CUT-05.14, finding 1: every raise in the step's tests had its coefficient at
    /// half the floor, where floor − a is a double, or a tolerance of a few doubles. Mutant:
    /// the right-hand side of a raise moved in one step by the rounded a − raised, in place of
    /// the old term out and the raised term in. Here a − raised is not a double, and the
    /// mutant's right-hand side is +1.08e-19, above the exact one: a cut that is not valid.
    @Test func aRaiseWhoseGrowthIsNotADoubleStaysAtOrBelowTheExactRightHandSide() throws {
        let lp = columnBounds(xl: [0, 1000], xu: [10, .infinity])
        let cut = Cut(columns: [0, 1], coefficients: [1, 5e-10], atLeast: -0.0019995, family: .knapsackCover)
        let cleaned = try #require(cut.clean(against: lp, minEfficacy: -.infinity, at: [0, 1000]))
        #expect(cleaned.coefficients == [1, Cut.floorRatio])
        // With the doubles as they are, −0.0019995 + (floor − 5e-10)·1000 is, in exact
        // fractions, a number that rounds to −6.580469927043101e-20, and that double is not
        // above it. The code gives −5.658180087658727e-19: below, by the rounding of two
        // products of size 0.002.
        let exact = -6.580469927043101e-20
        #expect(cleaned.lower <= exact)
        #expect(cleaned.lower >= exact - 4 * (0.002).ulp)
    }

    /// Review of CUT-05.14, finding 2: no test had a point outside its bounds, where what a way
    /// takes of the violation is below 0. Mutant: the two costs taken in magnitude (the drop
    /// is then the cheaper, 1.1e-8 against 2.0e-6).
    @Test func whatAWayTakesIsSignedForAPointOutsideItsBounds() throws {
        let lp = columnBounds(xl: [0, 0], xu: [10, 10])
        let cut = Cut(columns: [0, 1], coefficients: [1, 1e-9], atLeast: 1, family: .knapsackCover)
        // x₁ = −1, below its lower bound 0: the raise about 0 lowers the left side at the
        // point by (floor − 1e-9)·1, so it gives the cut violation; the drop at 10 takes
        // 1e-9·11. The raise is taken, and about a bound of 0 it moves nothing.
        let cleaned = try #require(cut.clean(against: lp, minEfficacy: -.infinity, at: [0, -1]))
        #expect(cleaned.coefficients == [1, Cut.floorRatio] && cleaned.lower == 1)
    }

    /// Review of CUT-05.14, finding 3: in every test of the choice the coefficient was far
    /// below the floor, where floor − |a| and the floor decide alike. Mutant: the cost of a
    /// raise taken as floor × distance (8e-6 here, above the drop's 6e-6).
    @Test func aRaiseCostsWhatTheCoefficientGrowsBy() throws {
        let lp = columnBounds(xl: [0, 0], xu: [10, 10])
        // 1e-6 is half the floor exactly. At x₁ = 4 the drop takes 1e-6·6 and the raise 1e-6·4.
        #expect(Cut.floorRatio / 2 == 1e-6)
        let cut = Cut(columns: [0, 1], coefficients: [1, 1e-6], atLeast: 1, family: .knapsackCover)
        let cleaned = try #require(cut.clean(against: lp, minEfficacy: -.infinity, at: [0, 4]))
        #expect(cleaned.coefficients == [1, Cut.floorRatio] && cleaned.lower == 1)
    }

    /// Review of CUT-05.14, finding 4: the doc's "a cost that is not a number drops the term"
    /// had no test. Mutant: the comparison turned round, `dropCost <= raiseCost`, which is
    /// false for a cost that is not a number: the term is raised, the efficacy at the point is
    /// not a number and the cut is refused.
    @Test func aCostThatIsNotANumberDropsTheTerm() throws {
        let lp = columnBounds(xl: [0, 0], xu: [10, 10])
        let cut = Cut(columns: [0, 1], coefficients: [1, 1e-9], atLeast: 1, family: .knapsackCover)
        let cleaned = try #require(cut.clean(against: lp, minEfficacy: -.infinity, at: [0, .nan]))
        #expect(cleaned.columns == [0] && cleaned.lower == Cut.loweredBound(1, dropping: 1e-9, at: 10))
    }

    // MARK: - The closing review of group CUT-05 (Fable 5.2 · xhigh, 2026-12-12)

    /// Closing review, finding 10 (low, an observation for CUT-07.2): a row refused as
    /// `.noTerm` with its fraction in range says that an integer equals a number that is not
    /// one. To the relaxation, the problem then has no integer point: it is more than a row
    /// without a cut. Confirmed on the smallest case, 2·x0 = 5.
    /// Proved since: `N3_row_by_min` and, for this case, `N4_as_a_row` of
    /// `verification/lean/GomoryNoTerm.lean`.
    @Test func aRowWithItsFractionInRangeAndNoTermHasNoIntegerPoint() throws {
        let lp = denseMIP(c: [1], rows: [[2]], rl: [5], ru: [5], xl: [0], xu: [10], integer: [0])
        let basis = Basis(status: [.basic, .fixed], basic: [0])
        let tableau = try Tableau(lp: lp, basis: basis, x: [2.5])
        let result = GomoryCuts.gomoryRow(tableau.row(ofBasicColumn: 0), lp: lp, basis: basis, x: [2.5])
        guard case .failure(let refusal) = result else {
            Issue.record("a cut came of the row: \(result)")
            return
        }
        #expect(refusal == .noTerm)
        #expect((0...10).allSatisfy { 2 * Double($0) != 5 }, "no integer point")
    }

    // MARK: The closing review of CUT-05, fix cycle 1: finding 1 repaired, moved from `CutReviewFindingTests`

    /// What the LP point leaves of the cut of a row: 1 − relaxation − Σ γ·t*.
    private func violation(of cut: GomoryCuts.GomoryRow, lp: CompiledLP, at x: [Double]) -> Double {
        let activity = lp.rowActivity(x)
        var left = 0.0
        for term in cut.terms {
            let c = Int(term.column)
            let value = c < lp.n ? x[c] : activity[c - lp.n]
            left += term.gamma * (term.atUpper ? term.bound - value : value - term.bound)
        }
        return (1 - cut.relaxation) - left
    }

    /// The cut of the row of `column`, with the product's own factorization of `basis`.
    private func cutOfTheRow(
        of column: Int, lp: CompiledLP, basis: Basis, at x: [Double]
    ) throws -> (row: Tableau.Row, result: Result<GomoryCuts.GomoryRow, GomoryCuts.Refusal>) {
        let tableau = try Tableau(lp: lp, basis: basis, x: x)
        let row = tableau.row(ofBasicColumn: column)
        return (row, GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: x))
    }

    /// Closing review, finding 1 (high; the code, between `row(ofBasicColumn:)`, the shift
    /// and the elimination). The row of a basic integer column has, on its own column, 1 with
    /// the rounding of the solve: 3·fl(1/3) is 1 − 2⁻⁵⁴. A column without a bound takes no
    /// part only where its entry is exactly an integer, so the row's own column was sent to
    /// the elimination and the row was eliminated against itself: the fraction was lost or the
    /// cut spoke of other columns. With x0 in [0, 10] the same row gave f₀ = 0.5 and the
    /// term (2/3)·x1, violated by 1. On 12,000 generated problems the reviewer counted 643
    /// such rows on a correctly factored basis: 228 gave a cut violated by 0.99 or more, 225
    /// a cut that was not violated, 168 were refused.
    @Test func theRowOfAnIntegerColumnWithoutABoundGivesItsCut() throws {
        // 3·x0 + x1 = 7.5: x0 a free integer, basic at 2.5; x1 in [0, 10] at 0.
        let lp = denseMIP(
            c: [1, 1], rows: [[3, 1]], rl: [7.5], ru: [7.5], xl: [-.infinity, 0], xu: [.infinity, 10], integer: [0])
        let x: [Double] = [2.5, 0]
        let (row, result) = try cutOfTheRow(of: 0, lp: lp, basis: Basis(status: [.basic, .atLower, .fixed], basic: [0]), at: x)
        try #require(row.structural.first?.entry == 1 && row.structural.first?.low == -0x1p-54, "this holds today")
        // Before the repair: `.fraction`.
        if case .success(let cut) = result {
            #expect(abs(cut.fraction - 0.5) <= 1e-12)
            #expect(cut.terms.count == 1 && cut.terms.first?.column == 1 && cut.terms.first?.atUpper == false)
            #expect(abs((cut.terms.first?.gamma ?? 0) - 2.0 / 3) <= 1e-9 && cut.relaxation <= 1e-9)
            #expect(violation(of: cut, lp: lp, at: x) >= 0.99)
        } else {
            Issue.record("the row of x0 = 2.5 is refused: \(result); its own entry \(row.structural[0])")
        }

        // The same with a second basic column: 3·x0 + x1 + x2 = 7.5 and x2 − x3 = 0.
        let two = denseMIP(
            c: [1, 1, 1, 1], rows: [[3, 1, 1, 0], [0, 0, 1, -1]], rl: [7.5, 0], ru: [7.5, 0],
            xl: [-.infinity, 0, 0, 0], xu: [.infinity, 10, 10, 10], integer: [0])
        let point: [Double] = [2.5, 0, 0, 0]
        let second = try cutOfTheRow(
            of: 0, lp: two, basis: Basis(status: [.basic, .atLower, .basic, .atLower, .fixed, .fixed], basic: [0, 2]),
            at: point)
        // Before the repair: `.fraction`.
        if case .success(let cut) = second.result {
            #expect(abs(cut.fraction - 0.5) <= 1e-12 && violation(of: cut, lp: two, at: point) >= 0.99)
        } else {
            Issue.record("with a second row the row of x0 = 2.5 is refused: \(second.result)")
        }
    }

    /// Closing review, finding 6 (medium), the part that is finding 1 on a column with a
    /// bound: the rounding of the row's own entry was a term on the row's own column, and that
    /// term cost its γ times the distance of the column from its bound. Here 2⁻⁵⁴ over
    /// the fraction, times 4e15. The reviewer's instance (seed 20261212, problem 218, column
    /// 4: a lower bound of −999999999999995 at x = −30000000001.83) lost 0.499 this way; of
    /// 173 weakened cuts on generated problems with large numbers, 59 lost most this way.
    @Test func theRoundingOfARowsOwnEntryCostsNothingHoweverFarItsBound() throws {
        // 3·x0 + x1 = 7.5: x0 an integer in [−4e15, +∞), basic at 2.5; x1 in [0, 10] at 0.
        let lp = denseMIP(
            c: [1, 1], rows: [[3, 1]], rl: [7.5], ru: [7.5], xl: [-4e15, 0], xu: [.infinity, 10], integer: [0])
        let x: [Double] = [2.5, 0]
        let (row, result) = try cutOfTheRow(of: 0, lp: lp, basis: Basis(status: [.basic, .atLower, .fixed], basic: [0]), at: x)
        try #require(row.structural.first?.entry == 1 && row.structural.first?.low == -0x1p-54, "this holds today")
        guard case .success(let cut) = result else {
            Issue.record("the row is refused: \(result)")
            return
        }
        // Before the repair: a term on x0 that took about a third of the violation.
        #expect(violation(of: cut, lp: lp, at: x) >= 0.99, "the terms \(cut.terms), the fraction \(cut.fraction)")
    }

    // MARK: Fix cycle 2 of the closing review: the finding of fix cycle 1, moved from `CutReviewFindingTests`

    /// Found while building fix cycle 1 of the closing review (the rule of the cycle: the
    /// repair might not refuse a row that was accepted for a reason other than its fraction).
    /// `gomoryRow` scaled the row so that its own entry was exactly 1: every other entry was
    /// divided by the exact own entry. An integer column without a bound whose entry was
    /// exactly an integer took no part; divided by an own entry of 1 − 2⁻⁵⁴ it was no longer
    /// one (2 became 2 + 2⁻⁵³ + …, whatever pair stored it), so it was sent to `eliminate`, and
    /// where every row that held it held another column without a bound the row was refused
    /// as `.unbounded`. Any valid stored entry of that column had a low part or an error: the
    /// refusal followed from the scaling of every entry, not from its rounding.
    ///
    /// The model, with the product's own factorization: x₀ an integer in [0, 10] and x₂ in
    /// [0, 10] basic, x₁ in [0, 10] at lower, x₃ and x₄ free integers, nonbasic at 0; row 0,
    /// 3·x₀ + x₁ − 3·x₂ = 7.5, and row 1, x₂ + 2·x₃ + 2·x₄ = 4, both fixed. ρ = (fl(1/3), 1) for
    /// x₀: its own entry is (1, −2⁻⁵⁴, 0) and x₃ and x₄ have exactly 2. Before the scaling both
    /// took no part and the row had the cut (2/3)·x₁ ≥ 1 − 2.3e-15, f₀ = 0.5, violated by 1 at
    /// the point. Scaled, x₃ was to be eliminated, and its only row holds x₄.
    ///
    /// What holds: the row of x₀ still has its cut.
    @Test func anIntegerEntryOnAnotherFreeIntegerColumnKeepsTheRowItsCut() throws {
        let lp = denseMIP(
            c: [1, 1, 1, 1, 1], rows: [[3, 1, -3, 0, 0], [0, 0, 1, 2, 2]], rl: [7.5, 4], ru: [7.5, 4],
            xl: [0, 0, 0, -.infinity, -.infinity], xu: [10, 10, 10, .infinity, .infinity], integer: [0, 3, 4])
        let basis = Basis(status: [.basic, .atLower, .basic, .free, .free, .fixed, .fixed], basic: [0, 2])
        let x: [Double] = [6.5, 0, 4, 0, 0]
        let (row, result) = try cutOfTheRow(of: 0, lp: lp, basis: basis, at: x)
        try #require(
            row.structural.contains { $0.column == 0 && $0.entry == 1 && $0.low == -0x1p-54 && $0.error == 0 },
            "this holds today: the own entry is 1 − 2⁻⁵⁴, \(row.structural)")
        let onX3AndX4 = row.structural.filter { $0.column == 3 || $0.column == 4 }
        try #require(
            onX3AndX4.count == 2 && onX3AndX4.allSatisfy { $0.entry == 2 && $0.low == 0 && $0.error == 0 },
            "this holds today: x₃ and x₄ have exactly 2, \(row.structural)")
        guard case .success(let cut) = result else {
            Issue.record("the row of x0 = 6.5 is refused: \(result)")
            return
        }
        #expect(abs(cut.fraction - 0.5) <= 1e-12 && violation(of: cut, lp: lp, at: x) >= 0.99, "\(cut)")
    }

    /// The numbers of a run of generated problems (`cutsOfGeneratedProblems`).
    private struct GeneratedRun {
        /// Problems with an optimal relaxation; rows asked for a cut; cuts; feasible integer
        /// points; evaluations of a cut at a point; evaluations within 1e-9 of equality.
        var (problems, rows, cuts, points, checks, tight) = (0, 0, 0, 0, 0, 0)
        /// A cut and an integer point of its problem at which it does not hold.
        var broken: [String] = []
        /// Cuts of the product's own factorization on problems whose columns all have a
        /// bound, and those of them that the LP point violates by less than 0.99.
        var (plain, weak) = (0, 0)
        var weakest = 1.0
        /// Rows of the own factorization refused for another reason than the fraction or a
        /// row without a term, on those problems.
        var refused: [String] = []
    }

    /// Small pure-integer problems from a fixed seed (SplitMix64), the relaxation of each
    /// solved by the product, and the cut of the row of every basic structural column:
    /// with the product's own factorization when `relativeMiss` is 0, else with the
    /// factorization of the same basis in a matrix whose every coefficient is moved by up
    /// to that much, relatively. Every coefficient, bound and side is a small integer or a
    /// half, so a point with integer coordinates has exact activities and "feasible" is
    /// exact. A cut is evaluated at every feasible point of the box (a column without a
    /// bound on a side: 3 beyond the generating point) and must hold to 1e-9.
    private func cutsOfGeneratedProblems(seed: UInt64, count: Int, relativeMiss: Double) async throws -> GeneratedRun {
        var state = seed
        func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        func int(_ low: Int, _ high: Int) -> Int { low + Int(next() % UInt64(high - low + 1)) }
        func unit() -> Double { Double(next() >> 11) * 0x1p-53 }
        var run = GeneratedRun()
        for _ in 0..<count {
            let (n, m) = (int(2, 4), int(1, 3))
            // The generating point, and the bounds around it.
            let z = (0..<n).map { _ in Double(int(-2, 5)) }
            var (xl, xu) = (z, z)
            var everyColumnHasABound = true
            for j in 0..<n {
                (xl[j], xu[j]) = (z[j] - Double(int(0, 2)), z[j] + Double(int(0, 2)))
                switch int(0, 19) {
                case 0...2: xu[j] = .infinity
                case 3, 4: xl[j] = -.infinity
                case 5, 6:
                    (xl[j], xu[j]) = (-.infinity, .infinity)
                    everyColumnHasABound = false
                default: break
                }
            }
            var rows: [[Double]] = []
            var (rl, ru): ([Double], [Double]) = ([], [])
            for _ in 0..<m {
                var row = (0..<n).map { _ in int(0, 9) < 7 ? Double([-4, -3, -2, -1, 1, 2, 3, 5, 7][int(0, 8)]) : 0 }
                if row.allSatisfy({ $0 == 0 }) { row[int(0, n - 1)] = 3 }
                let activity = zip(row, z).reduce(0) { $0 + $1.0 * $1.1 }
                let slack = [0, 0.5, 1, 1.5, 2.5][int(0, 4)]
                switch int(0, 4) {
                case 0:
                    rl.append(activity - slack)
                    ru.append(activity + [0.5, 1.5, 2][int(0, 2)])
                case 1, 2:
                    rl.append(-.infinity)
                    ru.append(activity + slack)
                default:
                    rl.append(activity - slack)
                    ru.append(.infinity)
                }
                rows.append(row)
            }
            let lp = denseMIP(
                c: (0..<n).map { _ in Double(int(-5, 5)) }, rows: rows, rl: rl, ru: ru, xl: xl, xu: xu,
                integer: Array(0..<n))
            guard let analysis = try? await Simplex(presolve: false).solve(lp), analysis.status == .optimal,
                let x = analysis.primal
            else { continue }
            let basis = analysis.basis
            let tableau: Tableau
            if relativeMiss == 0 {
                tableau = try Tableau(lp: lp, basis: basis, x: x)
            } else {
                let moved = rows.map { $0.map { $0 * (1 + relativeMiss * (2 * unit() - 1)) } }
                let other = denseMIP(c: lp.c, rows: moved, rl: rl, ru: ru, xl: xl, xu: xu, integer: Array(0..<n))
                var factorization = Simplex().makeFactorization(rows: m)
                guard (try? factorization.refactor(basic: basis.basic, lp: other)) != nil,
                    let off = try? Tableau(
                        lp: lp, basis: basis, x: x, scaled: Scaler.scale(lp, mode: .none), factorization: factorization)
                else { continue }
                tableau = off
            }
            run.problems += 1

            // The feasible points of the box, each with its activities.
            let low = (0..<n).map { xl[$0].isFinite ? xl[$0] : z[$0] - 3 }
            let high = (0..<n).map { xu[$0].isFinite ? xu[$0] : z[$0] + 3 }
            var feasible: [(x: [Double], activity: [Double])] = []
            var point = low
            while true {
                let activity = rows.map { zip($0, point).reduce(0) { $0 + $1.0 * $1.1 } }
                if (0..<m).allSatisfy({ activity[$0] >= rl[$0] && activity[$0] <= ru[$0] }) {
                    feasible.append((point, activity))
                }
                var j = 0
                while j < n, point[j] == high[j] {
                    point[j] = low[j]
                    j += 1
                }
                guard j < n else { break }
                point[j] += 1
            }
            run.points += feasible.count

            let activityAtX = lp.rowActivity(x)
            func left(_ cut: GomoryCuts.GomoryRow, x: [Double], activity: [Double]) -> Double {
                cut.terms.reduce(0) { sum, term in
                    let c = Int(term.column)
                    let value = c < n ? x[c] : activity[c - n]
                    return sum + term.gamma * (term.atUpper ? term.bound - value : value - term.bound)
                }
            }
            for column in basis.basic where Int(column) < n {
                run.rows += 1
                let result = GomoryCuts.gomoryRow(tableau.row(ofBasicColumn: Int(column)), lp: lp, basis: basis, x: x)
                guard case .success(let cut) = result else {
                    if relativeMiss == 0, everyColumnHasABound, case .failure(let refusal) = result,
                        refusal != .fraction, refusal != .noTerm
                    {
                        run.refused.append("\(refusal) for column \(column) of \(rows) in [\(rl), \(ru)], bounds [\(xl), \(xu)]")
                    }
                    continue
                }
                run.cuts += 1
                let right = 1 - cut.relaxation
                for candidate in feasible {
                    let value = left(cut, x: candidate.x, activity: candidate.activity)
                    run.checks += 1
                    if abs(value - right) <= 1e-9 { run.tight += 1 }
                    if !(value >= right - 1e-9) {
                        run.broken.append(
                            "column \(column) of \(rows) in [\(rl), \(ru)], bounds [\(xl), \(xu)], miss \(relativeMiss): "
                                + "\(value) < \(right) at \(candidate.x); terms \(cut.terms)")
                    }
                }
                if relativeMiss == 0, everyColumnHasABound {
                    let violation = right - left(cut, x: x, activity: activityAtX)
                    run.plain += 1
                    run.weakest = min(run.weakest, violation)
                    if !(violation >= 0.99) { run.weak += 1 }
                }
            }
        }
        return run
    }

    /// Closing review, finding 7 (medium, a test gap; M-4 of the first closing review): no
    /// test ran the chain from a row to its cut on generated problems and checked the cut
    /// at enumerated points; the validity of the whole was shown on three hand models. Here
    /// 600 generated pure-integer problems (2 to 4 columns, 1 to 3 rows; boxes, one-sided
    /// and free columns; ranges and one-sided rows with sides at halves), the relaxation of
    /// each solved by the product, and the cut of the row of every basic column: with the
    /// product's own factorization, and with the factorization of a matrix that is off by
    /// up to 1e-8, 1e-3 and 0.3 of each coefficient. Every cut holds at every feasible
    /// integer point of its box. With the own factorization, on the problems whose columns
    /// all have a bound, every cut is violated at the LP point by 0.99 or more and no row
    /// is refused but for its fraction or for having no term.
    @Test func theCutsOfGeneratedProblemsHoldAtEveryIntegerPointOfTheirBoxes() async throws {
        let own = try await cutsOfGeneratedProblems(seed: 20_261_212, count: 600, relativeMiss: 0)
        #expect(own.broken.isEmpty, "\(own.broken.prefix(3))")
        #expect(own.weak == 0 && own.refused.isEmpty, "weak \(own.weak) of \(own.plain), weakest \(own.weakest); \(own.refused.prefix(3))")
        // Not an empty claim: the counts of this seed, with room.
        #expect(own.problems >= 400 && own.cuts >= 300 && own.checks >= 5000 && own.tight >= 100 && own.plain >= 150,
            "\(own.problems) problems, \(own.rows) rows, \(own.cuts) cuts, \(own.points) points, \(own.checks) checks, \(own.tight) tight, \(own.plain) plain")
        for miss in [1e-8, 1e-3, 0.3] {
            let off = try await cutsOfGeneratedProblems(seed: 20_261_212, count: 600, relativeMiss: miss)
            #expect(off.broken.isEmpty, "off by \(miss): \(off.broken.prefix(3))")
            #expect(off.cuts >= 200 && off.checks >= 3000,
                "off by \(miss): \(off.problems) problems, \(off.cuts) cuts, \(off.checks) checks, \(off.tight) tight")
        }
    }

    // MARK: Review of CUT-06.1 (Opus 5.5 · high): the gaps of its test

    /// The structural terms of `terms`, each (column, γ, at upper, bound), substituted into a
    /// cut over `n` structural columns.
    private func substitutedStructurals(
        _ terms: [(column: Int32, gamma: Double, atUpper: Bool, bound: Double)], structuralColumns n: Int
    ) -> GomoryCuts.Substitution {
        var cut = GomoryCuts.Substitution(structuralColumns: n)
        cut.substituteStructurals(
            of: GomoryCuts.GomoryRow(terms: terms, fraction: 0.5, valueError: 0, dropped: 0, basicColumn: 0))
        return cut
    }

    /// Review of CUT-06.1, findings 1, 2, 3 and 7 (test gaps) and 8 (confirmed).
    /// `structuralShiftsAreSubstituted` held "in magnitude" for the remainder of a product
    /// only and "summed upward" nowhere: every remainder of an addition in it is 0 or above,
    /// and no sum of two errors rounds. With the magnitude of an addition's remainder left
    /// out, or a sum of errors taken to nearest, the recorded error is below what the number
    /// is off by (the reviewer: in 135 to 4,391 of 20,022 generated cases, by the place), and
    /// CUT-06.4 moves a coefficient by that error. Each case below fails under one of those
    /// changes and passed none of them before.
    @Test func whatASubstitutionRoundsAwayIsRecordedInMagnitudeAndUpward() {
        // Finding 1. A remainder below 0 counts by its magnitude. At an upper bound the sums
        // are −1 − 2⁻⁵³, a tie that goes to −1 and leaves −2⁻⁵³, in the coefficient and in the
        // constant.
        let negative = substitutedStructurals([(0, 1, true, 1), (0, 0x1p-53, true, 1)], structuralColumns: 1)
        #expect(negative.coefficient == [-1] && negative.coefficientError == [0x1p-53])
        #expect(negative.constant == -1 && negative.constantError == 0x1p-53)

        // Finding 2, the errors of a coefficient: 2⁻⁵³ and 2⁻¹¹⁰ are not a double together,
        // and the sum goes to the next one above. Finding 3 with it: the bounds are 0, the
        // products are exactly 0, and nothing is charged for them.
        let three = substitutedStructurals(
            [(0, 1, false, 0), (0, 0x1p-53, false, 0), (0, 0x1p-110, false, 0)], structuralColumns: 1)
        #expect(three.coefficient == [1] && three.coefficientError == [(0x1p-53).nextUp])
        #expect(three.constant == 0 && three.constantError == 0)
        // Finding 2, inside one term of the constant: the product 0.1·3 leaves 2⁻⁵⁵ and its
        // addition to 2⁻¹¹⁰ leaves 2⁻¹¹⁰.
        let within = substitutedStructurals([(0, 0x1p-110, false, 1), (1, 0.1, false, 3)], structuralColumns: 2)
        #expect(within.constant == 0x1.3333333333334p-2 && within.constantError == (0x1p-55).nextUp)
        // Finding 2, across the terms of the constant: 2⁻⁵⁵ from the first and 2⁻¹¹⁰ from the
        // addition of the second.
        let across = substitutedStructurals([(0, 0.1, false, 3), (1, 0x1p-110, false, 1)], structuralColumns: 2)
        #expect(across.constant == 0x1.3333333333334p-2 && across.constantError == (0x1p-55).nextUp)

        // Finding 7. A product of exactly 2⁻⁹⁶⁸ is certified: its remainder is exact and
        // the smallest double is not charged.
        let atTheThreshold = substitutedStructurals([(0, 0x1p-484, false, 0x1p-484)], structuralColumns: 1)
        #expect(atTheThreshold.constant == 0x1p-968 && atTheThreshold.constantError == 0)

        // Finding 8, confirmed and as the doc says: the value adds up what is substituted
        // into it, so the same row twice counts twice. Nothing guards against it.
        var twice = GomoryCuts.Substitution(structuralColumns: 1)
        let row = GomoryCuts.GomoryRow(terms: [(0, 0.1, false, 3)], fraction: 0.5, valueError: 0, dropped: 0, basicColumn: 0)
        twice.substituteStructurals(of: row)
        twice.substituteStructurals(of: row)
        #expect(twice.coefficient == [0.2] && twice.coefficientError == [0])
        #expect(twice.constant == 0x1.3333333333334p-1 && twice.constantError == 0x1p-54)
    }

    // MARK: After CUT-06.2: a gap its test left (the session's mutant run)

    /// Found by the session's mutants of CUT-06.2 (medium, test gap): with the row of the
    /// next logical read in place of a term's own, every test passed. The models of
    /// `logicalShiftsAreSubstituted` have one row, or two that are the same, so nothing in
    /// it said which row a term on a logical is expanded through; a wrong row is a cut for
    /// another inequality. Here the two rows differ, and each logical has its term in turn.
    @Test func aTermOnALogicalIsExpandedThroughItsOwnRow() {
        let lp = denseMIP(
            c: [1, 1, 1], rows: [[2, 1, 0], [0, 3, 5]], rl: [-.infinity, -.infinity], ru: [.infinity, .infinity],
            integer: [])
        func substituted(_ terms: [(column: Int32, gamma: Double, atUpper: Bool, bound: Double)]) -> GomoryCuts.Substitution {
            let row = GomoryCuts.GomoryRow(terms: terms, fraction: 0.5, valueError: 0, dropped: 0, basicColumn: 0)
            var cut = GomoryCuts.Substitution(structuralColumns: lp.n)
            cut.substituteStructurals(of: row)
            cut.substituteLogicals(of: row, lp: lp)
            return cut
        }
        // 2·(4 − s₀) with s₀ = 2x + y, and 2·(4 − s₁) with s₁ = 3y + 5z.
        let first = substituted([(3, 2, true, 4)])
        #expect(first.coefficient == [-4, -2, 0] && first.coefficientError == [0, 0, 0] && first.constant == -8)
        let second = substituted([(4, 2, true, 4)])
        #expect(second.coefficient == [0, -6, -10] && second.coefficientError == [0, 0, 0] && second.constant == -8)
        // Both, with a structural term on the column they share: 1·(y − 1) + 2·(4 − s₀) +
        // 0.5·(s₁ − 2) = −4x + 0.5·y + 2.5·z − C with C = 1 − 8 + 1.
        let both = substituted([(1, 1, false, 1), (3, 2, true, 4), (4, 0.5, false, 2)])
        #expect(both.coefficient == [-4, 0.5, 2.5] && both.coefficientError == [0, 0, 0])
        #expect(both.constant == -6 && both.constantError == 0)
    }

    // MARK: Review of CUT-06.2 (Opus 5.5 · high): the gaps of its test

    /// The two steps on the terms, each (column, γ, at upper, bound), over the rows of a
    /// problem whose rows have no sides (only the matrix is read).
    private func substitutedBothSteps(
        _ terms: [(column: Int32, gamma: Double, atUpper: Bool, bound: Double)], rows: [[Double]]
    ) -> GomoryCuts.Substitution {
        let none = [Double](repeating: .infinity, count: rows.count)
        let lp = denseMIP(
            c: [Double](repeating: 1, count: rows[0].count), rows: rows, rl: none.map { -$0 }, ru: none, integer: [])
        let row = GomoryCuts.GomoryRow(terms: terms, fraction: 0.5, valueError: 0, dropped: 0, basicColumn: 0)
        var cut = GomoryCuts.Substitution(structuralColumns: lp.n)
        cut.substituteStructurals(of: row)
        cut.substituteLogicals(of: row, lp: lp)
        return cut
    }

    /// Review of CUT-06.2, finding 1 (medium, test gap; the session's mutant run found one
    /// of the four first, `aTermOnALogicalIsExpandedThroughItsOwnRow`). Every row of
    /// `logicalShiftsAreSubstituted` is dense and every logical read is that of row 0 (or of
    /// a row equal to it), so four changes to the walk of a row passed every test: the row
    /// after a term's own, row 0 always, the position in the row taken for the column, the
    /// value read at the column's number. Here the rows differ and have a gap each (a zero
    /// is not stored), so that position and column differ.
    @Test func theWalkOfARowReadsItsOwnColumnsAndValues() {
        // 2·(s₁ − 1) with s₁ = 3y + 5z, and 0.5·(0 − s₀) with s₀ = x + z.
        let cut = substitutedBothSteps([(4, 2, false, 1), (3, 0.5, true, 0)], rows: [[1, 0, 1], [0, 3, 5]])
        #expect(cut.coefficient == [-0.5, 6, 9.5] && cut.coefficientError == [0, 0, 0])
        #expect(cut.constant == 2 && cut.constantError == 0)
    }

    /// Review of CUT-06.2, findings 2 and 3 (medium, test gaps), for a coefficient what
    /// `whatASubstitutionRoundsAwayIsRecordedInMagnitudeAndUpward` holds for the constant:
    /// the remainder of an addition counts by its magnitude, and the errors of a column are
    /// summed upward. (The adder is one for both since CUT-06.2; these cases go through the
    /// walk of a row.)
    @Test func theErrorsOfACoefficientAreRecordedInMagnitudeAndUpward() {
        // Finding 2. 1 on x, then 1.5·2⁻⁵² from a logical: the sum lies between two doubles,
        // goes to the even one, 1 + 2⁻⁵¹, and leaves −2⁻⁵³.
        let negative = substitutedBothSteps([(0, 1, false, 0), (1, 1, false, 0)], rows: [[0x1.8p-52]])
        #expect(negative.coefficient == [0x1.0000000000002p+0] && negative.coefficientError == [0x1p-53])

        // Finding 3. 0.1 × 0.1 from one logical and 0.3 × 3 from the next: three remainders
        // (two products and the addition) whose magnitudes are not a double together; the
        // sum to nearest is below them, the sum upward is the next double (worked out in
        // fractions: 0x1.23d70a3d70a3dp-54 to nearest, the true sum above it).
        let upward = substitutedBothSteps([(1, 0.1, false, 0), (2, 0.3, false, 0)], rows: [[0.1], [3]])
        #expect(upward.coefficient == [0x1.d1eb851eb851ep-1])
        #expect(upward.coefficientError == [0x1.23d70a3d70a3ep-54])
    }

    // MARK: After CUT-06.3: two gaps its test left (the session's mutant run)

    /// Found by the session's mutants of CUT-06.3 (medium, test gaps): with the bounds
    /// handed to `gomoryCut` not passed on to `gomoryRow`, or the flags handed in not passed
    /// on, every test passed. `theTextbookCutInStructuralSpace` hands in no bounds, and flags
    /// only where the call is refused before the row is read. A separator hands in the
    /// bounds of a node (CUT-07.2): a cut against the root's bounds there is a cut for
    /// another problem.
    @Test func theBoundsAndTheFlagsHandedInAreThoseOfTheCut() throws {
        // x₀ and x₁ integer in [0, 10], the row 2x₀ + 3x₁ ≤ 6 at its upper bound, x₀ basic.
        // At a node with x₁ ≥ 1, x₁ at that bound: x₀ = 1.5. The row reads
        // x₀ + 1.5·x₁ − 0.5·s = 0, shifted with t₁ = x₁ − 1 and t_s = 6 − s:
        // x₀ + 1.5·t₁ + 0.5·t_s = 1.5, f₀ = 0.5, both terms integer with the fraction 0.5:
        // t₁ + t_s ≥ 1, which is −2x₀ − 2x₁ ≥ −4. Nothing rounds.
        let lp = denseMIP(c: [1, 1], rows: [[2, 3]], rl: [-.infinity], ru: [6], xu: [10, 10], integer: [0, 1], sense: .maximize)
        let basis = Basis(status: [.basic, .atLower, .atUpper], basic: [0])
        let point: [Double] = [1.5, 1]
        let row = try Tableau(lp: lp, basis: basis, x: point).row(ofBasicColumn: 0)
        let node = GomoryCuts.bounds(of: lp, lower: [0, 1], upper: [10, 10])
        let atTheNode = try GomoryCuts.gomoryCut(fromRow: row, lp: lp, basis: basis, x: point, bounds: node, minEfficacy: 0).get()
        // (To 1e-8: the cleaning of CUT-06.4 takes `Cut.gomoryRelaxation·(1 + |lower|)` off.)
        #expect(atTheNode.columns == [0, 1] && atTheNode.coefficients == [-2, -2] && abs(atTheNode.lower + 4) <= 1e-8)
        #expect(abs(atTheNode.violation(at: point) - 1) <= 1e-8)
        // Against the problem's own bounds the same row and point give something else: the
        // bounds are read.
        let atTheRoot = GomoryCuts.gomoryCut(fromRow: row, lp: lp, basis: basis, x: point, minEfficacy: 0)
        #expect((try? atTheRoot.get()).map { abs($0.lower + 4) > 1e-3 } ?? true, "\(atTheRoot)")

        // The flags handed in are those of the cut as well. The same row with its bound at 5
        // and x₁ at 0: with both columns integer the cut is −2x₀ − 2x₁ ≥ −4
        // (`theTextbookCutInStructuralSpace`); with x₁ flagged continuous, and the logical
        // of its row with it, the two terms on x₁ cancel and the cut is −2x₀ ≥ −4.
        let five = denseMIP(c: [1, 1], rows: [[2, 3]], rl: [-.infinity], ru: [5], xu: [10, 10], integer: [0, 1], sense: .maximize)
        let corner: [Double] = [2.5, 0]
        let fiveRow = try Tableau(lp: five, basis: basis, x: corner).row(ofBasicColumn: 0)
        let own = try GomoryCuts.gomoryCut(fromRow: fiveRow, lp: five, basis: basis, x: corner, minEfficacy: 0).get()
        #expect(own.columns == [0, 1] && own.coefficients == [-2, -2] && abs(own.lower + 4) <= 1e-8)
        let flagged = try GomoryCuts.gomoryCut(
            fromRow: fiveRow, lp: five, basis: basis, x: corner, integer: [true, false, false], minEfficacy: 0
        ).get()
        #expect(flagged.columns == [0] && flagged.coefficients == [-2] && abs(flagged.lower + 4) <= 1e-8)
    }

    // MARK: Review of CUT-06.3 (Opus 5.5 · high): the gaps of its test

    private func refusalOfACut(_ result: Result<Cut, GomoryCuts.Refusal>) -> GomoryCuts.Refusal? {
        if case .failure(let reason) = result { return reason }
        return nil
    }

    /// Review of CUT-06.3, findings 1 and 2 (medium, test gaps) and 3 (low, test gap).
    /// `theTextbookCutInStructuralSpace` has no row of a basic logical, so the flag could be
    /// looked up at the row's number in place of n + the row's number, or not at all for a
    /// logical; every row it has refused as continuous is one `gomoryRow` accepts, so the
    /// two checks could change places; and `.fraction` is the one refusal it sees passed on.
    @Test func theFlagOfABasicLogicalIsLookedUpFirstAndARefusalIsPassedOnAsItIs() throws {
        // Finding 1. x₀ integer and x₁ continuous in [0, 10], s₀ = x₀ + x₁ ≤ 10 and
        // s₁ = 2x₀ ≤ 3; x₀ and s₀ basic, x₁ at 0, s₁ at 3: x₀ = s₀ = 1.5. Row 0 holds the
        // continuous x₁: its logical is not integer, and the row of s₀ gives no cut. (The flag
        // of column 0, x₀, is true: a lookup at the row's number would pass.)
        let basis = Basis(status: [.basic, .atLower, .basic, .atUpper], basic: [0, 2])
        let point: [Double] = [1.5, 0]
        let mixed = denseMIP(
            c: [1, 0], rows: [[1, 1], [2, 0]], rl: [-.infinity, -.infinity], ru: [10, 3], xu: [10, 10], integer: [0],
            sense: .maximize)
        #expect(GomoryCuts.integerFlags(of: mixed) == [true, false, false, true])
        let mixedRow = try Tableau(lp: mixed, basis: basis, x: point).row(ofBasicColumn: 2)
        #expect(refusalOfACut(GomoryCuts.gomoryCut(fromRow: mixedRow, lp: mixed, basis: basis, x: point, minEfficacy: 0))
            == .continuousBasicColumn)
        // With x₁ integer the logical is integer, and its row has its cut: s₀ − x₁ − 0.5·s₁ = 0,
        // shifted with t₁ = x₁ and t_s = 3 − s₁: s₀ − t₁ + 0.5·t_s = 1.5, f₀ = 0.5, the term on
        // x₁ has no fraction and the one on s₁ has 0.5: t_s ≥ 1, which is −2x₀ ≥ −2.
        let whole = denseMIP(
            c: [1, 0], rows: [[1, 1], [2, 0]], rl: [-.infinity, -.infinity], ru: [10, 3], xu: [10, 10], integer: [0, 1],
            sense: .maximize)
        let wholeRow = try Tableau(lp: whole, basis: basis, x: point).row(ofBasicColumn: 2)
        let cut = try GomoryCuts.gomoryCut(fromRow: wholeRow, lp: whole, basis: basis, x: point, minEfficacy: 0).get()
        #expect(cut.columns == [0] && cut.coefficients == [-2] && abs(cut.lower + 2) <= 1e-8, "\(cut)")

        // Finding 2. The flag comes first: the integral corner of the textbook example
        // (−x₀ + x₁ ≤ 2 and 8x₀ + 2x₁ ≤ 24 at (2, 4)), whose rows `gomoryRow` refuses for
        // having no fraction, with x₀ flagged continuous.
        let corner = denseMIP(
            c: [5.5, 2.1], rows: [[-1, 1], [8, 2]], rl: [-.infinity, -.infinity], ru: [2, 24], xu: [10, 10],
            integer: [0, 1], sense: .maximize)
        let cornerBasis = Basis(status: [.basic, .basic, .atUpper, .atUpper], basic: [0, 1])
        let cornerRow = try Tableau(lp: corner, basis: cornerBasis, x: [2, 4]).row(ofBasicColumn: 0)
        let asItIs = GomoryCuts.gomoryCut(fromRow: cornerRow, lp: corner, basis: cornerBasis, x: [2, 4], minEfficacy: 0)
        #expect(refusalOfACut(asItIs) == .fraction)
        var flags = GomoryCuts.integerFlags(of: corner)
        flags[0] = false
        let flagged = GomoryCuts.gomoryCut(
            fromRow: cornerRow, lp: corner, basis: cornerBasis, x: [2, 4], integer: flags, minEfficacy: 0)
        #expect(refusalOfACut(flagged) == .continuousBasicColumn)

        // Finding 3. Another refusal of the row comes back as it is: bounds that are crossed
        // on x₁ (the row 2x₀ + 3x₁ ≤ 5 of `theBoundsAndTheFlagsHandedInAreThoseOfTheCut`).
        let five = denseMIP(c: [1, 1], rows: [[2, 3]], rl: [-.infinity], ru: [5], xu: [10, 10], integer: [0, 1], sense: .maximize)
        let fiveBasis = Basis(status: [.basic, .atLower, .atUpper], basic: [0])
        let fiveRow = try Tableau(lp: five, basis: fiveBasis, x: [2.5, 0]).row(ofBasicColumn: 0)
        let crossed = GomoryCuts.bounds(of: five, lower: [0, 5], upper: [10, 3])
        let refused = GomoryCuts.gomoryCut(fromRow: fiveRow, lp: five, basis: fiveBasis, x: [2.5, 0], bounds: crossed, minEfficacy: 0)
        #expect(refusalOfACut(refused) == .crossedBounds(column: 1), "\(refused)")
    }

    // MARK: Review of CUT-06.4 (Opus 5.5 · high) and the session's mutants: the gaps of its tests

    /// The cut of a substitution over one column, c·x ≥ 1 + constant, as
    /// `weakenedCut` hands it out: the error given on c, the column in [lower, upper], from
    /// a row that dropped `dropped` and measured nothing else.
    private func weakenedOne(
        _ c: Double, error: Double, in range: (lower: Double, upper: Double), constant: Double = 0,
        constantError: Double = 0, dropped: Double = 0
    ) -> Result<Cut, GomoryCuts.Refusal> {
        var substitution = GomoryCuts.Substitution(structuralColumns: 1)
        (substitution.coefficient[0], substitution.coefficientError[0]) = (c, error)
        (substitution.constant, substitution.constantError) = (constant, constantError)
        let row = GomoryCuts.GomoryRow(terms: [], fraction: 0.5, valueError: 0, dropped: dropped, basicColumn: 0)
        return GomoryCuts.weakenedCut(
            of: substitution, row: row, bounds: GomoryCuts.Bounds(lower: [range.lower], upper: [range.upper]))
    }

    /// Review of CUT-06.4, finding 3 (medium, test gap), and the session's mutants V3, V4,
    /// V6, V17, V18 and V22 (`handoff/redgreen-cut06/cut06.4-mutants.txt`): every case of
    /// `theSubstitutionsRoundingWeakensTheCut` but one is exact, and that one is on the
    /// branch of the lower bound, so that the move downward, its cost, the products and the
    /// sums could all be rounded to nearest, and a lower bound above 0 could pay, without a
    /// test failing. Each of these weakens the proof by one step of a double or more
    /// (`F4a_lower_rounded`, `F4b_upper_rounded`, `F4c_all_columns_rounded`).
    ///
    /// With the constant −1 the right-hand side is 0 − (what comes off), exactly, so that
    /// the last bit of what comes off is seen.
    @Test func theMovesTheCostsAndTheSumsOfAWeakenedCutGoTheWeakWay() throws {
        let none = Double.infinity
        // A lower bound above 0 pays nothing and gives nothing: the cost is
        // (c′ − c + E)·max(0, −lower), 0 here, where (c′ − c + E)·(−lower) would raise the
        // right-hand side by 2⁻²⁸ and (c′ − c + E)·|lower| would take as much off.
        let above = try weakenedOne(0.5, error: 0x1p-30, in: (2, none)).get()
        #expect(above.coefficients == [0.5 + 0x1p-30] && above.lower == 1)
        // The mirror, which the step's own test has: an upper bound below 0.
        let below = try weakenedOne(0.5, error: 0x1p-30, in: (-none, -2)).get()
        #expect(below.coefficients == [0.5 - 0x1p-30] && below.lower == 1)

        // The move downward where c − E rounds: 1 − 2⁻⁶⁰ is 1 to nearest, and the stored
        // coefficient must be the double below 1, 1 − 2⁻⁵³. Its own step is paid for:
        // (2⁻⁵³ + 2⁻⁶⁰)·5 = 645·2⁻⁶⁰ comes off, and 1 − 645·2⁻⁶⁰ lies between 1 − 6·2⁻⁵³
        // (768·2⁻⁶⁰ off) and 1 − 5·2⁻⁵³ (640·2⁻⁶⁰ off): downward, 1 − 6·2⁻⁵³. Twice the
        // error, 10·2⁻⁶⁰, would have left 1 − 2⁻⁵³.
        let down = try weakenedOne(1, error: 0x1p-60, in: (-none, 5)).get()
        #expect(down.coefficients == [(1.0).nextDown] && down.lower == 1 - 6 * 0x1p-53)

        // A product that rounds. E = 5·2⁻⁴² on c = 0.5: the coefficient moves exactly, the
        // step is 5·2⁻⁴¹, and the bound is the double of 0.1, which is above 0.1: the exact
        // cost 5·2⁻⁴¹·fl(0.1) is a little above 2⁻⁴², which is what it is to nearest. Upward
        // it is the next double, 2⁻⁴²·(1 + 2⁻⁵²).
        let cost = (0x1p-42).nextUp
        let lowerProduct = try weakenedOne(0.5, error: 5 * 0x1p-42, in: (-0.1, none), constant: -1).get()
        #expect(lowerProduct.coefficients == [0.5 + 5 * 0x1p-42] && lowerProduct.lower == -cost)
        let upperProduct = try weakenedOne(0.5, error: 5 * 0x1p-42, in: (-none, 0.1), constant: -1).get()
        #expect(upperProduct.coefficients == [0.5 - 5 * 0x1p-42] && upperProduct.lower == -cost)

        // The three sums of what comes off. The constant's error is 1, and 2⁻⁵⁹ is added:
        // 1 to nearest, the double above 1 upward. Once as the row's relaxation, once as the
        // cost of a move upward (2⁻³⁹·2⁻²⁰), once as that of a move downward.
        let sum = -(1.0).nextUp
        #expect(try weakenedOne(0.5, error: 0, in: (0, 1), constant: -1, constantError: 1, dropped: 0x1p-59).get().lower == sum)
        #expect(try weakenedOne(0.5, error: 0x1p-40, in: (-0x1p-20, none), constant: -1, constantError: 1).get().lower == sum)
        #expect(try weakenedOne(0.5, error: 0x1p-40, in: (-none, 0x1p-20), constant: -1, constantError: 1).get().lower == sum)

        // A constant that is not finite is refused as that before any column is looked at:
        // beside a column without a bound and with an error it is still `.notFinite`.
        for bad in [Double.nan, .infinity, -.infinity] {
            let refused = weakenedOne(0.5, error: 0x1p-30, in: (-none, none), constant: bad)
            #expect(refusalOfACut(refused) == .notFinite, "\(bad): \(refused)")
        }
    }

    /// Review of CUT-06.4, finding 4 (medium, test gap), and the session's mutants V14 and
    /// V16: every call of `gomoryCut` in the step's tests has `minEfficacy` 0, and none
    /// hands in bounds under which the cleaning does something else than under the
    /// problem's own, so that the cleaning could be given the problem's bounds and a
    /// threshold of 0 without a test failing.
    @Test func theCleaningIsGivenTheBoundsHandedInAndTheCallersThreshold() throws {
        // x₀ and x₁ integer, the row 2x₀ + (1 + 2⁻²¹)·x₁ ≤ 6 + 2⁻²¹ at its upper bound, x₀
        // basic, x₁ in [0, ∞). At a node with x₁ ≥ 1 and x₁ at that bound: x₀ = 2.5.
        // With t₁ = x₁ − 1 and t_s = 6 + 2⁻²¹ − (the row): x₀ + (0.5 + 2⁻²²)·t₁ + 0.5·t_s = 2.5.
        // f₀ = 0.5; the fraction of t₁'s entry is above it: γ₁ = (0.5 − 2⁻²²)/0.5 = 1 − 2⁻²¹;
        // γ_s = 1. The cut t_s + (1 − 2⁻²¹)·t₁ ≥ 1 is −2x₀ − 2⁻²⁰·x₁ ≥ −4 − 2⁻²⁰. Nothing
        // rounds. 2⁻²⁰ is below `Cut.floorRatio`·2 = 4e-6: the cleaning drops the term at
        // the lower bound of x₁, which is 1 at the node (−4 − 2⁻²⁰ + 2⁻²⁰ = −4) and 0 in
        // the problem (−4 − 2⁻²⁰, 9.5e-7 lower).
        let a = 1 + 0x1p-21
        let lp = denseMIP(
            c: [1, 0], rows: [[2, a]], rl: [-.infinity], ru: [6 + 0x1p-21], xu: [10, .infinity], integer: [0, 1],
            sense: .maximize)
        let basis = Basis(status: [.basic, .atLower, .atUpper], basic: [0])
        let point: [Double] = [2.5, 1]
        let row = try Tableau(lp: lp, basis: basis, x: point).row(ofBasicColumn: 0)
        let node = GomoryCuts.bounds(of: lp, lower: [0, 1], upper: [10, .infinity])
        let cut = try GomoryCuts.gomoryCut(fromRow: row, lp: lp, basis: basis, x: point, bounds: node, minEfficacy: 0).get()
        #expect(cut.columns == [0] && cut.coefficients == [-2])
        // (To 1e-8: the cleaning takes `Cut.gomoryRelaxation`·(1 + 4), 5e-9, off.)
        #expect(abs(cut.lower + 4) <= 1e-8 && abs(cut.violation(at: point) - 1) <= 1e-8, "\(cut)")

        // The threshold. The cut −2x₀ − 2x₁ ≥ −4 of the row 2x₀ + 3x₁ ≤ 5 at (2.5, 0) is
        // violated by 1 less 5e-9 and has the norm √8: its efficacy is 0.35355.
        let five = denseMIP(c: [1, 1], rows: [[2, 3]], rl: [-.infinity], ru: [5], xu: [10, 10], integer: [0, 1], sense: .maximize)
        let corner: [Double] = [2.5, 0]
        let fiveRow = try Tableau(lp: five, basis: basis, x: corner).row(ofBasicColumn: 0)
        let kept = try GomoryCuts.gomoryCut(fromRow: fiveRow, lp: five, basis: basis, x: corner, minEfficacy: 0.35).get()
        #expect(kept.coefficients == [-2, -2] && abs(kept.efficacy - 1 / (8.0).squareRoot()) <= 1e-8)
        let refused = GomoryCuts.gomoryCut(fromRow: fiveRow, lp: five, basis: basis, x: corner, minEfficacy: 0.36)
        #expect(refusalOfACut(refused) == .cleaned, "\(refused)")
    }

    // MARK: CUT-06.2, review, finding 4 (high): repaired by fix cycle 1

    /// Review of CUT-06.2, finding 4, as CUT-06.4 built it and the session measured it
    /// (high: a healthy row loses its cut), repaired by fix cycle 1 (`payFreeColumns`). The
    /// term of a logical puts γ·a_ik on every column of its row, the basic ones too, and a
    /// product that rounds leaves an error there. On a column without a bound `weakenedCut`
    /// has no side to move the coefficient to, and the whole cut was refused as `.unbounded`
    /// for a rounding of 2⁻⁵⁵ or so: on 3,000 generated problems, at the product's own
    /// optimum, 213 of the 1,554 rows that `gomoryRow` accepts lost their cut this way. With
    /// the repair 204 of the 213 have a cut, 2 are refused by the cleaning and 7 are still
    /// refused (two free columns that share their rows: a failing test in
    /// `CutReviewFindingTests`); the exact check of the finished cuts finds no cut violated.
    ///
    /// Here: x₀ integer in [0, 10], x₁ continuous and free, 3x₀ + 0.1·x₁ ≤ 7 and
    /// −0.7·x₁ ≤ 0 (x₁ ≥ 0, as a row), both rows at their upper sides: x₀ = 7/3, x₁ = 0.
    /// The row of x₀ gives, in exact numbers, t₀ + (1/7)·t₁ ≥ 1 with t₀ = 7 − 3x₀ − 0.1·x₁
    /// and t₁ = 0.7·x₁: −3x₀ ≥ −6, x₀ ≤ 2, the coefficient of x₁ cancelling. In doubles it
    /// cancels to a rounding, with an error beside it, and x₁ has no bound.
    ///
    /// What holds: the row has its cut (the rounding on the free column is paid by the
    /// multiplier of a row that holds it: `R10_free_column_paid_by_a_row` of
    /// `verification/lean/GomoryFreeColumn.lean`), violated at the LP point by more than
    /// 0.99 and holding at every feasible point with x₀ integer. The test is the one that
    /// was red in `CutReviewFindingTests` (`.unbounded(column: 1)`), unchanged.
    @Test func aRowThatTouchesAFreeColumnKeepsItsCut() throws {
        let lp = denseMIP(
            c: [1, 0], rows: [[3, 0.1], [0, -0.7]], rl: [-.infinity, -.infinity], ru: [7, 0], xl: [0, -.infinity],
            xu: [10, .infinity], integer: [0], sense: .maximize)
        let basis = Basis(status: [.basic, .basic, .atUpper, .atUpper], basic: [0, 1])
        let point: [Double] = [7.0 / 3, 0]
        let row = try Tableau(lp: lp, basis: basis, x: point).row(ofBasicColumn: 0)
        let shifted = GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: point)
        try #require((try? shifted.get()) != nil, "this holds today: the row is accepted, \(shifted)")
        let result = GomoryCuts.gomoryCut(fromRow: row, lp: lp, basis: basis, x: point, minEfficacy: 0)
        let cut = try #require(try? result.get(), "the row of x₀ has no cut: \(result)")
        #expect(cut.violation(at: point) > 0.99, "\(cut)")
        // Feasible points with x₀ integer: x₁ from 0 to (7 − 3x₀) / 0.1.
        for (x0, x1) in [(0.0, 0.0), (1, 0), (2, 0), (2, 5), (2, 10), (1, 40), (1, 17.25), (0, 70), (0, 35.5)] {
            #expect(cut.violation(at: [x0, x1]) <= 1e-9, "(\(x0), \(x1)): \(cut)")
        }
    }

    /// Review of CUT-06.4, finding 5 (low, wording), its part on `Refusal.unbounded`, settled
    /// by fix cycle 1 of the free columns: the doc of the case described the row's source
    /// only, while since CUT-06.4 a column without a bound that carries a rounding error of
    /// the substitution is refused under the same name. The doc now names both sources. The
    /// test reads the source file; the expectation was red in `CutReviewFindingTests` until
    /// that fix.
    @Test func theDocOfUnboundedNamesTheSubstitutionsSourceToo() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let text = try String(
            contentsOf: root.appendingPathComponent("Sources/ZTronLPBranchAndBound/Cuts/GomoryCuts.swift"),
            encoding: .utf8
        ).replacingOccurrences(of: "\n        /// ", with: " ").replacingOccurrences(of: "\n    /// ", with: " ")
        let unbounded = try #require(text.range(of: "case unbounded(column: Int32)"))
        let before = text[..<unbounded.lowerBound]
        let doc = before[(try #require(before.range(of: "case fraction", options: .backwards))).upperBound...]
        #expect(
            ["substitution", "rounding", "weakenedCut", "CUT-06.4"].contains { doc.contains($0) },
            "the doc of `.unbounded` names the row's case only: \(doc.suffix(200))")
    }

    // MARK: - The closing review of group CUT-06 (Fable 5.2 · xhigh, 2026-12-12): the gaps of the tests
    // Findings 4, 5 and 6 of verification/implementation/handoff/review-cut06-closing/report.md:
    // eleven of its mutants changed what the code does and no test failed. Each test below
    // names its mutant; the runs against the mutants are in
    // verification/implementation/handoff/redgreen-cut06/closing-gaps-mutants.txt.

    /// `payFreeColumns` on a substitution with these numbers and a cut without terms, within
    /// the problem's own bounds.
    private func closingPaid(
        _ coefficient: [Double], errors: [Double], lp: CompiledLP
    ) -> (refusal: GomoryCuts.Refusal?, after: GomoryCuts.Substitution) {
        var after = GomoryCuts.Substitution(structuralColumns: coefficient.count)
        (after.coefficient, after.coefficientError) = (coefficient, errors)
        let none = GomoryCuts.GomoryRow(terms: [], fraction: 0.5, valueError: 0, dropped: 0, basicColumn: 0)
        let refusal = after.payFreeColumns(of: none, lp: lp, bounds: GomoryCuts.bounds(of: lp))
        return (refusal, after)
    }

    /// One row over a first column in [0, 10], any columns between in [0, 10] too, and a last
    /// column without bounds.
    private func closingRow(_ row: [Double], rl: Double, ru: Double) -> CompiledLP {
        let n = row.count
        return denseMIP(
            c: [Double](repeating: 0, count: n), rows: [row], rl: [rl], ru: [ru],
            xl: [Double](repeating: 0, count: n - 1) + [-.infinity], xu: [Double](repeating: 10, count: n - 1) + [.infinity],
            integer: [0])
    }

    /// Finding 4 (the mutant M41: a small coefficient of known sign paid by the preferred
    /// side in place of the side that lowers it; with a preferred side that raises this is a
    /// multiplier below 0, a pay that proves nothing). x₀ + x₁ = 4, x₁ free with 2⁻³⁰ ± 2⁻⁶⁰:
    /// both sides of the equality hold x₁, the lower side comes first and raises, the
    /// coefficient is above 0 and below the floor (2e-6), so it goes down to 0 by the upper
    /// side: Δ = (2⁻³⁰ + 2⁻⁶⁰) / 1, charged to x₀ as Δ·1 and to the constant as Δ·4, all
    /// exact in doubles (`R11_known_sign_reaches_zero`).
    @Test func aSmallCoefficientOfKnownSignGoesToZeroByTheSideThatLowersIt() {
        let (refusal, after) = closingPaid([1, 0x1p-30], errors: [0, 0x1p-60], lp: closingRow([1, 1], rl: 4, ru: 4))
        #expect(refusal == nil)
        #expect(after.coefficient == [1, 0])
        #expect(after.coefficientError == [0x1p-30 + 0x1p-60, 0])
        #expect(after.constantError == 0x1p-28 + 0x1p-58)
    }

    /// Finding 6 (the mutants M03, M21 and M43: the floor of the pay doubled, its test
    /// without the error, and the largest coefficient taken from the first one only). The
    /// floor is `Cut.floorRatio` (2e-6) times the largest coefficient of all, and a
    /// coefficient is small when |ĉ| + E is below it. The free column's row is x = 3, both
    /// sides, the lower one first: it raises.
    @Test func theFloorOfThePayIsTheCleaningsOverAllCoefficientsWithTheErrorCounted() {
        // 3e-6 against the floor 2e-6: not small, so the preferred side moves it to ĉ + E,
        // 3e-6 + 2⁻⁷⁰ (two steps of 3e-6, exact). Twice the floor would call it small: 0.
        let above = closingPaid([1, 3e-6], errors: [0, 0x1p-70], lp: closingRow([0, 1], rl: 3, ru: 3))
        #expect(above.refusal == nil && above.after.coefficient == [1, 3e-6 + 0x1p-70])
        #expect(above.after.constantError == 0x1.8p-68, "Δ = (2⁻⁷⁰ + 2⁻⁷⁰) / 1, times the side's 3")
        // 1e-6 ± 1.5e-6: the coefficient alone is below the floor, with its error it is not.
        // It is moved to ĉ + E upward; without the error in the test it would go to 0.
        let withError = closingPaid([1, 1e-6], errors: [0, 1.5e-6], lp: closingRow([0, 1], rl: 3, ru: 3))
        #expect(withError.refusal == nil && withError.after.coefficient[1] == Tableau.sumUpward(1e-6, 1.5e-6))
        #expect(withError.after.coefficient[1] >= 2.5e-6)
        // The largest coefficient is the second, 1e6: the floor is 2 and 1 ± 2⁻⁵² is small
        // and of known sign, so it goes to 0. From the first coefficient alone the floor
        // would be 1e-6 and the column would stay at 1 + 2⁻⁵².
        let largest = closingPaid([0.5, 1e6, 1], errors: [0, 0, 0x1p-52], lp: closingRow([0, 0, 1], rl: 3, ru: 3))
        #expect(largest.refusal == nil && largest.after.coefficient == [0.5, 1e6, 0])
    }

    /// Finding 6 (the mutants M19 and M20: ĉ + E and ĉ − E rounded to nearest). The targets
    /// of a pay are rounded outward, so that the stored coefficient is at least E away
    /// (`R10_free_column_paid_by_a_row`): 1 + 2⁻⁵³ is a tie between 1 and 1 + 2⁻⁵² and goes
    /// up; 1 − 2⁻⁵⁴ is a tie between 1 − 2⁻⁵³ and 1 and goes down. To nearest, both are 1.
    @Test func theTargetsOfAPayAreRoundedOutward() {
        // x₁ ≥ 0 raises: the target is above.
        let up = closingPaid([4, 1], errors: [0, 0x1p-53], lp: closingRow([0, 1], rl: 0, ru: .infinity))
        #expect(up.refusal == nil && up.after.coefficient == [4, 1 + 0x1p-52])
        // x₁ ≤ 0 lowers: the target is below.
        let down = closingPaid([4, 1], errors: [0, 0x1p-54], lp: closingRow([0, 1], rl: -.infinity, ru: 0))
        #expect(down.refusal == nil && down.after.coefficient == [4, 1 - 0x1p-53])
    }

    /// Finding 6 (the mutants M22 and M23: `low > 0` and `high < 0` in place of `≥` and
    /// `≤`). A coefficient whose error reaches exactly to 0 has a known sign (it is not
    /// below 0, or not above it) and goes to 0 by one pay: 2⁻⁶⁰ ± 2⁻⁶⁰ down, −2⁻⁶⁰ ± 2⁻⁶⁰ up,
    /// with Δ = 2⁻⁵⁹ and the constant charged Δ·3. With the strict tests neither branch is
    /// taken and the column is moved away from 0, to ±2⁻⁵⁹.
    @Test func aCoefficientWhoseErrorReachesExactlyToZeroHasAKnownSign() {
        let above = closingPaid([1, 0x1p-60], errors: [0, 0x1p-60], lp: closingRow([0, 1], rl: 3, ru: 3))
        #expect(above.refusal == nil && above.after.coefficient == [1, 0] && above.after.constantError == 0x1.8p-58)
        let below = closingPaid([1, -0x1p-60], errors: [0, 0x1p-60], lp: closingRow([0, -1], rl: 3, ru: 3))
        #expect(below.refusal == nil && below.after.coefficient == [1, 0] && below.after.constantError == 0x1.8p-58)
    }

    /// Whether two results are the same cut, bit for bit, or the same refusal.
    private func closingSame(_ a: Result<Cut, GomoryCuts.Refusal>, _ b: Result<Cut, GomoryCuts.Refusal>) -> Bool {
        switch (a, b) {
        case let (.success(s), .success(t)):
            return s.columns == t.columns && s.coefficients.map(\.bitPattern) == t.coefficients.map(\.bitPattern)
                && s.lower.bitPattern == t.lower.bitPattern
        case let (.failure(s), .failure(t)): return s == t
        default: return false
        }
    }

    /// Finding 5 (the mutants M34, M35 and M44: the pay, the weakening, or the cleaning's
    /// upper bounds given the problem's bounds in place of the ones handed in). The cut of a
    /// row within bounds handed in is, bit for bit, the cut of the same problem declared
    /// with those bounds; the test of CUT-06.4 used a node whose upper bounds equal the
    /// problem's. Two problems whose own bounds are wider where it matters:
    /// - generated problem 860 (the row of x₁; x₃ free in the problem, in [−50, 50] at the
    ///   node): within the problem's bounds x₁ and x₃, which share the second row, are paid
    ///   together, and the row has another cut (it was refused there, `.unbounded(column: 1)`,
    ///   until the repair of `freeColumnsThatOnlyTwoRowsTogetherCanPayKeepTheirCut`,
    ///   2026-12-28); with x₃ bounded there is nothing to pay;
    /// - a row x₀ + 5e-8·x₁ ≤ 2.5 with x₁ at its upper bound 5, which only the node has:
    ///   the cut's coefficient on x₁ is below the floor and is raised at the upper bound,
    ///   where it costs nothing; with the problem's +∞ it would be dropped at the lower one.
    @Test func theBoundsHandedInAreTheOnesOfThePayOfTheWeakeningAndOfTheCleaning() throws {
        // Problem 860.
        let rows: [[Double]] = [[1, 0, 1, 4], [0, -2, -0.1, 0.7000000000000001]]
        func problem860(_ lower3: Double, _ upper3: Double) -> CompiledLP {
            denseMIP(
                c: [0, 1, 0, 0], rows: rows, rl: [7.75, -9.05], ru: [7.75, -6.216666666666667],
                xl: [-3.5, -.infinity, -3.5, lower3], xu: [.infinity, .infinity, 2.25, upper3], integer: [1, 3])
        }
        let basis = Basis(status: [.atLower, .basic, .atUpper, .basic, .fixed, .atLower], basic: [1, 3])
        let point: [Double] = [-3.5, 5.2, 2.25, 2.25]
        func cut(_ lp: CompiledLP, _ bounds: GomoryCuts.Bounds?) throws -> Result<Cut, GomoryCuts.Refusal> {
            GomoryCuts.gomoryCut(
                fromRow: try Tableau(lp: lp, basis: basis, x: point).row(ofBasicColumn: 1), lp: lp, basis: basis, x: point,
                bounds: bounds, minEfficacy: 0)
        }
        let (wide, declared) = (problem860(-.infinity, .infinity), problem860(-50, 50))
        let node = GomoryCuts.bounds(of: wide, lower: declared.xl, upper: declared.xu)
        let handed = try cut(wide, node)
        #expect((try? handed.get()) != nil, "\(handed)")
        #expect(closingSame(handed, try cut(declared, nil)), "\(handed)")
        // Until 2026-12-28: `refusalOfACut(try cut(wide, nil)) == .unbounded(column: 1)`, the finding then open.
        let within = try cut(wide, nil)
        let own = try #require(try? within.get(), "within the problem's own bounds: \(within)")
        #expect(own.violation(at: point) > 0.99 && !closingSame(within, handed), "\(within)")

        // The small coefficient at an upper bound that only the node has: the problem of
        // finding 1 of the closing review (the cut is (1e-9, −2, −2e-9) before the cleaning,
        // exact), with y₂ in [−100, −3.5] at the node and free in the problem.
        func small(_ lower2: Double, _ upper2: Double) -> CompiledLP {
            denseMIP(
                c: [0, 1, 0], rows: [[-5.000000000000004e-10, 1, 1e-09], [-0.5, 0, 1]], rl: [-.infinity, 0], ru: [1.5, 0],
                xl: [-.infinity, -3, lower2], xu: [-7, 2, upper2], integer: [1], sense: .maximize)
        }
        let basis2 = Basis(status: [.atUpper, .basic, .basic, .atUpper, .fixed], basic: [1, 2])
        let point2: [Double] = [-7, 1.5, -3.5]
        func cut2(_ lp: CompiledLP, _ bounds: GomoryCuts.Bounds?) throws -> Result<Cut, GomoryCuts.Refusal> {
            GomoryCuts.gomoryCut(
                fromRow: try Tableau(lp: lp, basis: basis2, x: point2).row(ofBasicColumn: 1), lp: lp, basis: basis2,
                x: point2, bounds: bounds, minEfficacy: 0)
        }
        let (wide2, declared2) = (small(-.infinity, .infinity), small(-100, -3.5))
        let handed2 = try cut2(wide2, GomoryCuts.bounds(of: wide2, lower: declared2.xl, upper: declared2.xu))
        let raised = try #require(try? handed2.get(), "\(handed2)")
        #expect(closingSame(handed2, try cut2(declared2, nil)), "\(handed2)")
        // −2e-9 on y₂ is below the floor (4e-6) and y₂ is at its upper bound: raised there
        // to the floor, for nothing. At the problem's +∞ it could only be dropped at −100.
        #expect(raised.columns == [1, 2] && raised.coefficients == [-2, -Cut.floorRatio * 2], "\(raised)")
    }

    // MARK: - The closing review of group CUT-06: findings settled after the review (2026-12-12)

    private func closingSource(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let text = try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
        return text.replacingOccurrences(of: "\n    ///   ", with: " ").replacingOccurrences(of: "\n    /// ", with: " ")
    }

    /// Closing review of CUT-06, finding 1 (high, the code against §6.5 step 4 as amended): repaired by
    /// its fix cycle 1 (2026-12-12), and this test, unchanged, is green. As the finding was written: `payFreeColumns` looks only
    /// at the free columns whose coefficient carries an error. A free column whose
    /// coefficient is exact and below the floor of the cleaning is left alone although a row
    /// could bring it to 0, and `Cut.clean` then rejects the whole cut. The specification,
    /// step 3 of the function's doc and the doc of `gomoryCut` say: "a coefficient below the
    /// floor of §6.7 is brought to exactly 0 where the rows allow it".
    ///
    /// The reviewer's instance, reduced from its generated problem 2874 to three columns:
    /// y₀ ≤ −7 continuous, y₁ integer in [−3, 2], y₂ free;
    /// −5.000000000000004e-10·y₀ + y₁ + 1e-9·y₂ ≤ 1.5 and −0.5·y₀ + y₂ = 0; y₁ and y₂ basic,
    /// at (−7, 1.5, −3.5). Before the pays the cut is (1e-9, −2, −2e-9) with no error at all:
    /// y₂ carries −2e-9, exact, the floor is 4e-6, and the equality row's lower side raises
    /// it to 0 (`R11_known_sign_reaches_zero` of `verification/lean/GomoryFreeColumn.lean`,
    /// with E = 0). Measured by the reviewer on 4,000 generated problems: 303 of the 754 rows
    /// refused as `.cleaned` get their cut this way (39 of 87 at the product's optimum), the
    /// 332 new or changed cuts hold exactly; done for every row unconditionally it turns 44
    /// refusals into others and loses 11 cuts, so a repair must keep what it has.
    ///
    /// What should hold: the row of y₁ has its cut, violated at the LP point by more than
    /// 0.99 (the reviewer's experiment gives −2·y₁ ≥ −2.000000003: y₁ ≤ 1), and holding at
    /// every feasible point with y₁ integer.
    @Test func anExactSmallCoefficientOnAFreeColumnIsBroughtToZeroByARowThatCan() throws {
        let rows: [[Double]] = [[-5.000000000000004e-10, 1, 1e-09], [-0.5, 0, 1]]
        let lp = denseMIP(
            c: [0, 1, 0], rows: rows, rl: [-.infinity, 0], ru: [1.5, 0], xl: [-.infinity, -3, -.infinity],
            xu: [-7, 2, .infinity], integer: [1], sense: .maximize)
        let basis = Basis(status: [.atUpper, .basic, .basic, .atUpper, .fixed], basic: [1, 2])
        let point: [Double] = [-7, 1.5, -3.5]
        let row = try Tableau(lp: lp, basis: basis, x: point).row(ofBasicColumn: 1)
        let shifted = GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: point)
        try #require((try? shifted.get()) != nil, "this holds today: the row is accepted, \(shifted)")
        let result = GomoryCuts.gomoryCut(fromRow: row, lp: lp, basis: basis, x: point, minEfficacy: 0)
        let cut = try #require(try? result.get(), "the row of y₁ has no cut: \(result)")
        #expect(cut.violation(at: point) > 0.99, "\(cut)")
        // Feasible points with y₁ integer (checked in exact fractions by the session): y₂ is
        // y₀ / 2, exact in doubles, and the first row leaves y₁ ≤ 1 for every y₀ ≥ −1e24.
        let feasible: [[Double]] = [
            [-7, 1, -3.5], [-7, 0, -3.5], [-7, -3, -3.5], [-8, 1, -4], [-1024, -2, -512], [-1e6, 1, -5e5],
            [-1e12, 0, -5e11], [-1e20, 1, -5e19],
        ]
        for x in feasible {
            #expect(x[2] == x[0] / 2 && x[0] <= -7 && x[1] >= -3 && x[1] <= 1, "\(x)")
            #expect(cut.violation(at: x) <= 1e-9 * max(1, abs(x[0])), "\(x): \(cut)")
        }
    }

    /// Closing review of CUT-06, finding 9 (medium, proof gaps: claims that are true and had no
    /// theorem): proved in `verification/lean/GomoryChain.lean` and cited by the doc of
    /// `gomoryCut` (2026-12-12). As the finding was written:
    /// - Several pays in turn on different columns ("each pay is R10 applied to the exact cut
    ///   after the pays before it", doc of `payFreeColumns`): R10 is one pay and R7 one
    ///   entry; the induction, with a free column charged before its own pay, is prose.
    /// - Δ rounded upward still bounds what the pay does to the other columns.
    /// - The chain as a whole: no theorem takes G4, F3a, R10 to R12, F4c and A4d to "the cut
    ///   returned holds"; each link feeds the next in prose only (doc of `gomoryCut`).
    /// (`1 + C` and `base − off` rounded down by the remainder's sign in `weakenedCut` are
    /// floating point: held by tests, outside what exact arithmetic proves.)
    ///
    /// What should hold: `verification/lean/GomoryChain.lean` proves the three, and the doc
    /// of `gomoryCut` cites it.
    @Test func theSequenceOfPaysTheMultiplierAndTheChainHaveTheirProof() throws {
        let lean = (try? closingSource("verification/lean/GomoryChain.lean")) ?? ""
        #expect(lean.contains("theorem H1_larger_multiplier_still_bounds"), "Δ rounded upward: no theorem")
        #expect(lean.contains("theorem H2_pays_in_sequence"), "several pays in turn: no theorem")
        #expect(lean.contains("theorem H3_the_cut_returned_holds"), "the chain from the row to the cut returned: no theorem")
        #expect(!lean.contains("sorry"))
        let text = try closingSource("Sources/ZTronLPBranchAndBound/Cuts/GomoryCuts.swift")
        #expect(text.contains("GomoryChain.lean"), "the docs of the cuts do not cite the proof")
    }

    /// Closing review of CUT-06, finding 11 (low, wording): both sentences corrected
    /// (2026-12-12). As the finding was written, sentences that were false of the code:
    /// - the doc of `Substitution`: "`payFreeColumns` makes the coefficient of every column
    ///   without a finite bound exact" (only of those that carry an error, and it may
    ///   refuse);
    /// - §6.5 step 4 of the specification, written by the session with fix cycle 1: "The
    ///   cut is rejected only where no row is left to pay with" (finding 2: in 226 of 235
    ///   rows without a single pay the rows have full rank on the free columns).
    /// (Step 3 of the doc of `payFreeColumns` and "The free columns are paid first" in the
    /// doc of `gomoryCut` say "brought to exactly 0 where the rows allow it": false by
    /// findings 1 and 3, which have their tests above. Two of the reviewer's mutants, a row
    /// with a paid column used and `paid` not set, are caught by the tests only as a run
    /// that never ends, not by an expectation; two more are equivalent.)
    @Test func theSentencesOnWhatThePaysReach() throws {
        let text = try closingSource("Sources/ZTronLPBranchAndBound/Cuts/GomoryCuts.swift")
        #expect(
            !text.contains("makes the coefficient of every column without a finite bound exact"),
            "the doc of `Substitution`: only the columns that carry an error, and the step may refuse")
        let specification = try closingSource("SPECIFICATION-v0.2.md").replacingOccurrences(of: "\n   ", with: " ")
        #expect(
            !specification.contains("cut is rejected only where no row is left to pay with"),
            "§6.5 step 4: rows are left in most of the refused cases; no single pay is")
    }

    // MARK: - The review of group CUT-07 (Opus 5.5 · high, 2026-12-12): the gaps of the tests
    // Findings 4, 5 and 6 of verification/implementation/handoff/review-cut07/report.md: two
    // of its 24 mutants changed what the round does and no test failed, and the generated
    // tests of CUT-07.3 to 07.5 check neither the count of the rows tried nor which row a cut
    // is of. The runs against the two mutants are in
    // verification/implementation/handoff/redgreen-cut07/review-gaps-mutants.txt.

    /// Finding 4 (the mutant M02: the value of a basic logical read from another row's
    /// activity). Three rows over two integer columns at (3.25, 0): 2x₀ + x₁ = 6.5, 4x₀ = 13
    /// (fixed), x₀ + x₁ = 3.25. The first logical is the most fractional (0.5), then x₀ and
    /// the third logical (0.25 each, the lower column first). Read backwards, the first
    /// logical would have 3.25 and the third 6.5: [4, 0, 2].
    @Test func theValueOfABasicLogicalIsTheActivityOfItsOwnRow() {
        let lp = denseMIP(
            c: [0, 0], rows: [[2, 1], [4, 0], [1, 1]], rl: [-.infinity, 13, -.infinity], ru: [.infinity, 13, .infinity],
            integer: [0, 1])
        let basis = Basis(status: [.basic, .atLower, .basic, .fixed, .basic], basic: [0, 2, 4])
        #expect(GomoryCuts.gomoryCandidates(lp: lp, basis: basis, x: [3.25, 0]) == [2, 0, 4])
    }

    /// Finding 5 (the mutant M24: the first candidate tried twice when there are more than
    /// three). Four rows x_i = 2.5, 3.5, 4.5, 5.5 over integer columns in [0, 10], every
    /// logical fixed: four candidates at 0.5, each row without a term, so four refusals and
    /// not five.
    @Test func everyCandidateIsTriedOnce() {
        let identity: [[Double]] = [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]]
        let values: [Double] = [2.5, 3.5, 4.5, 5.5]
        let lp = denseMIP(
            c: [0, 0, 0, 0], rows: identity, rl: values, ru: values, xu: [10, 10, 10, 10], integer: [0, 1, 2, 3])
        let basis = Basis(status: [.basic, .basic, .basic, .basic, .fixed, .fixed, .fixed, .fixed], basic: [0, 1, 2, 3])
        #expect(GomoryCuts.gomoryCandidates(lp: lp, basis: basis, x: values) == [0, 1, 2, 3])
        let round = GomoryCuts.gomoryCuts(lp: lp, basis: basis, x: values, limit: 10, minEfficacy: 0)
        #expect(round.cuts.isEmpty && round.refused == [.noTerm, .noTerm, .noTerm, .noTerm])
    }

    /// Finding 6 (what the generated tests of CUT-07.3 to 07.5 do not look at). On two
    /// families the steps' tests do not have, data that is not integral (logicals that are
    /// not integer columns, optima within a hundredth of an integer) and larger upper
    /// bounds, for every instance:
    /// - the round tries every candidate once: `cuts.count + refused.count` is the number
    ///   of candidates (the limit is above it);
    /// - walked in the candidates' order, each cut is bit for bit the cut `gomoryCut` gives
    ///   for that row alone, and each refusal the refusal of its row;
    /// - every cut holds at every feasible integer point with no tolerance at all (the
    ///   relaxation of 1e-9 of §6.7 is the margin; the steps' test allows 1e-7).
    /// The reviewer measured no refusal in any of its four families (720 instances): the
    /// refusals of a round are exercised by the constructed tests only, and two calls in
    /// one process cannot show an order that changes from process to process.
    @Test func theRoundOnGeneratedProblemsTriesEveryCandidateOnceAndGivesEachRowItsCut() async throws {
        var (instances, cuts, refusals, points, outOfRange) = (0, 0, 0, 0, 0)
        for k in 0..<40 {
            let notIntegral = k % 2 == 0
            let (rows, columns) = (2 + k % 4, notIntegral ? 4 + k % 9 : 4 + k % 3)
            let upper = notIntegral ? (columns <= 6 ? 3 : columns <= 9 ? 2 : 1) : [8, 6, 4][columns - 4]
            let name = "rows \(rows), columns \(columns), upper \(upper), seed \(7300 + k), integral data \(!notIntegral)"
            let lp = InstanceGenerator.randomMILP(
                rows: rows, columns: columns, seed: UInt64(7300 + k), integerFraction: 1, upper: upper,
                integralData: !notIntegral)
            let analysis = try await Simplex(.dual, presolve: false).solve(lp)
            try #require(analysis.status == .optimal, "\(name)")
            let x = try #require(analysis.primal, "\(name)")
            let feasible = try #require(IntegerEnumeration.feasiblePoints(of: lp), "no list: \(name)")
            let basis = analysis.basis
            let candidates = GomoryCuts.gomoryCandidates(lp: lp, basis: basis, x: x)
            let round = GomoryCuts.gomoryCuts(lp: lp, basis: basis, x: x, limit: lp.n + lp.m, minEfficacy: 0)
            #expect(round.cuts.count + round.refused.count == candidates.count, "\(name)")
            let tableau = try Tableau(lp: lp, basis: basis, x: x)
            var (nextCut, nextRefusal) = (0, 0)
            for column in candidates {
                let alone = GomoryCuts.gomoryCut(
                    fromRow: tableau.row(ofBasicColumn: Int(column)), lp: lp, basis: basis, x: x, minEfficacy: 0)
                switch alone {
                case .success:
                    let same = nextCut < round.cuts.count && closingSame(alone, .success(round.cuts[nextCut]))
                    #expect(same, "\(name): the cut of the row of column \(column)")
                    nextCut += 1
                case let .failure(refusal):
                    #expect(nextRefusal < round.refused.count && round.refused[nextRefusal] == refusal, "\(name): column \(column)")
                    nextRefusal += 1
                }
            }
            for cut in round.cuts {
                let worst = feasible.map { cut.violation(at: $0) }.max() ?? -.infinity
                #expect(worst <= 0, "\(name): \(cut) is violated by \(worst)")
            }
            instances += 1
            cuts += round.cuts.count
            refusals += round.refused.count
            points += feasible.count * round.cuts.count
            outOfRange += x.contains { ($0 - $0.rounded()).magnitude > 1e-6 && GomoryCuts.gomoryFraction($0) == nil } ? 1 : 0
        }
        #expect(instances == 40 && cuts > 0 && points > 0, "\(instances) instances, \(cuts) cuts, \(points) points")
        print("MEASURED review of CUT-07: instances \(instances), cuts \(cuts), refusals \(refusals), points checked \(points), optima fractional outside the range \(outOfRange)")
    }

    // MARK: - The review of group CUT-08 (Opus 5.5 · high, 2026-12-12): the gaps of the tests
    // Report: verification/implementation/handoff/review-cut08/report.md. No knapsack row was
    // found invalid (4,678 rows of the reviewer's own generator, each against the exact
    // maximum over the box and at 58,289 points). Of its 24 mutants three that change
    // behaviour survived the step's tests: M14, M17, M21. The tests below kill them.

    /// Finding 1 (medium, a test gap that touches validity; mutant M14). `productUpward`
    /// steps a product below `Tableau.smallestCertifiedProduct` up without asking, because
    /// its remainder cannot be trusted there. With that clause removed no test failed, and
    /// the reviewer's checker found 14 rows whose capacity was below the exact one.
    ///
    /// `3x + 1.5·2⁻⁶⁰⁰·w ≤ 0`, x binary, w continuous in [−2⁻⁵⁰⁰, 0]. The coefficient of w is
    /// above 0, so w goes at its lower bound, and the capacity is 0 + 1.5·2⁻⁶⁰⁰·2⁻⁵⁰⁰ =
    /// 1.5·2⁻¹¹⁰⁰ exactly: above 0 and below half the smallest double (2⁻¹⁰⁷⁵), so the product
    /// computes to 0 and so does its remainder. The smallest capacity that is not below the
    /// exact one is the smallest double above 0.
    @Test func aProductThatUnderflowsIsSteppedUp() {
        let (a, l) = (1.5 * 0x1p-600, -0x1p-500)
        #expect(a * -l == 0 && (-(a * -l)).addingProduct(a, -l) == 0, "the product and its remainder compute to 0")
        #expect(KnapsackCoverCuts.productUpward(-a, l) == .leastNonzeroMagnitude)
        let lp = denseMIP(
            c: [0, 0], rows: [[3, a]], rl: [-.infinity], ru: [0], xl: [0, l], xu: [1, 0], integer: [0])
        let row = KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: lp)
        #expect(
            row?.items.map(\.weight) == [3] && row?.capacity == .leastNonzeroMagnitude, "\(String(describing: row))")
    }

    /// Finding 4 (medium, test gap; mutant M17). A bound that is a NaN on a column of the
    /// row gives `nil` even where it is not the bound the substitution reads (the author's
    /// choice, in the doc of `knapsackRow`). The step's own case has the NaN on the bound
    /// that is read, which is refused for not being finite whether the NaN is tested or not.
    ///
    /// `3x + 4y + w ≤ 5` with w in [1, NaN]: the coefficient of w is above 0 and the lower
    /// bound 1 is read. Without the test of the NaN the answer is weights 3, 4 and capacity
    /// 5 − 1 = 4, which is what the same row gives with w in [1, 5].
    @Test func aNaNBoundThatIsNotReadGivesNoRow() {
        let lp = denseMIP(
            c: [0, 0, 0], rows: [[3, 4, 1]], rl: [-.infinity], ru: [5], xl: [0, 0, 1], xu: [1, 1, 5], integer: [0, 1])
        let whole = GomoryCuts.Bounds(lower: [0, 0, 1], upper: [1, 1, 5])
        #expect(KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: lp, bounds: whole)?.capacity == 4)
        let broken = GomoryCuts.Bounds(lower: [0, 0, 1], upper: [1, 1, .nan])
        #expect(KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: lp, bounds: broken) == nil)
    }

    /// Finding 5 (medium, test gap; mutant M21). An entry of the row that is not finite
    /// gives `nil`. With `guard a.isFinite` weakened to "not a NaN" no test failed, and a
    /// row came back with an item of weight +∞.
    ///
    /// `∞·x + y ≤ 1` over binaries: `nil`. The contrast, `2x + y ≤ 1`: weights 2, 1 and
    /// capacity 1.
    @Test func anEntryThatIsNotFiniteGivesNoRow() {
        func row(_ a: Double) -> KnapsackRow? {
            let lp = denseMIP(
                c: [0, 0], rows: [[a, 1]], rl: [-.infinity], ru: [1], xl: [0, 0], xu: [1, 1], integer: [0, 1])
            return KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: lp)
        }
        #expect(row(2)?.items.map(\.weight) == [2, 1] && row(2)?.capacity == 1)
        #expect(row(.infinity) == nil)
        #expect(row(-.infinity) == nil)
    }

    /// Finding 3 (medium, proof gap: claims that are true and had no theorem): proved in
    /// `verification/lean/UpwardRounding.lean` and cited by the doc of `productUpward`
    /// (2026-12-12); this test, unchanged, was red before. As the finding was written:
    /// `verification/lean/KnapsackRow.lean` is over exact rationals and takes "the stored
    /// capacity is not below the exact one" as given. The code gets it from `productUpward`
    /// (a remainder by one fused multiply-add, a step up for a tiny product, factors of
    /// either sign) and `Tableau.sumUpward` (the remainder of the sum), and the test "the
    /// weights summed upward exceed the capacity" from the same: prose only. The reviewer
    /// found them true on 600,000 products and 600,000 sums compared in exact fractions.
    ///
    /// What should hold: `verification/lean/UpwardRounding.lean` proves the exact part, with
    /// the facts about doubles it assumes named as hypotheses, and the doc of
    /// `productUpward` cites it.
    @Test func theUpwardRoundingOfTheKnapsackRowHasItsProof() throws {
        let lean = (try? closingSource("verification/lean/UpwardRounding.lean")) ?? ""
        #expect(lean.contains("theorem U1"), "stepping up is safe: no theorem")
        #expect(lean.contains("theorem U2"), "an exact remainder decides: no theorem")
        #expect(lean.contains("theorem U5"), "a chain of upward operations is not below the exact capacity: no theorem")
        #expect(!lean.contains("sorry"))
        let text = try closingSource("Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift")
        #expect(text.contains("UpwardRounding.lean"), "the docs of the knapsack row do not cite the proof")
    }

    // MARK: - The reviews of steps CUT-09.1 to 09.5 (Opus 5.5 · high, 2026-12-12): the gaps of the tests
    // Reports: verification/implementation/handoff/review-cut09.N/report.md, N = 1 to 5. The
    // five reviewers ran 85 mutants of the steps; nine that change what the code answers
    // survived the steps' tests. The tests below kill them (the runs:
    // verification/implementation/handoff/redgreen-cut09/review-gaps-mutants.txt), and state
    // what the reviews confirmed and no test said.

    /// A knapsack row built directly: item p has `weights[p]` on column `columns[p]` (p itself
    /// when none are given) and is complemented when p is listed.
    private func reviewKnapsack(
        _ weights: [Double], capacity: Double, complemented: [Int] = [], columns: [Int32]? = nil
    ) -> KnapsackRow {
        KnapsackRow(
            items: weights.indices.map {
                (column: columns?[$0] ?? Int32($0), weight: weights[$0], complemented: complemented.contains($0))
            },
            capacity: capacity)
    }

    /// Review of CUT-09.1, finding 2 (medium, test gap; mutants M4 and M5). No test of the
    /// step had two items whose order by `(1 − x̂) / weight` differs from their order by
    /// `1 − x̂` or by `(1 − x̂) · weight`: the key without the weight, or times it, passed all
    /// nine. Weights 1 and 4 against 3 at (0.75, 0.5): the keys are 0.25 and 0.125, the
    /// heavy item goes first and is a cover alone.
    @Test func theKeyOfTheGreedyCoverDividesByTheWeight() {
        #expect(KnapsackCoverCuts.greedyCover(reviewKnapsack([1, 4], capacity: 3), x: [0.75, 0.5]) == [1])
    }

    /// Review of CUT-09.2, finding 1 (medium, a test gap on the side of validity; mutants
    /// M05, M04 and M08). The pass has two chains of sums, the weights still to be visited
    /// and the weights kept, and the step's tests pinned the direction of neither: with the
    /// first summed upward or to nearest, or the second to nearest, the pass returned sets
    /// whose exact weights equal the capacity (47, 4 and 1 of the reviewer's results), and
    /// only the test of `coverCut` after it kept them from becoming cuts. u = 2⁻⁵².
    @Test func thePassRoundsEachOfItsSumsDownward() {
        let u = 0x1p-52
        let x = [1, 0.5, 0.25, 0]                      // the visit: positions 3, 2, 1, 0
        // The weights to come summed upward (M05): 1, 1 + u, 1 + 2u, and position 3 is
        // dropped on 1 + 2u > 1 + u; what is left, 1 + u/2 + u/2, equals the capacity.
        let first = reviewKnapsack([1, u / 2, u / 2, 1], capacity: 1 + u)
        #expect(KnapsackCoverCuts.minimalCover(first, cover: [0, 1, 2, 3], x: x) == [0, 3])
        // To nearest (M04): 1 + u, 1 + 2u (a tie, to the even), 1 + 4u, and position 3 is
        // dropped on 1 + 4u > 1 + 3u; what is left, 1 + u + u/2 + 1.5u, equals the capacity.
        let second = reviewKnapsack([1 + u, u / 2, 1.5 * u, 1], capacity: 1 + 3 * u)
        #expect(KnapsackCoverCuts.minimalCover(second, cover: [0, 1, 2, 3], x: x) == [0, 3])
        // The weights kept summed to nearest (M08; the reviewer's row r334, seven items of
        // which the cover holds five): kept 1 + u, then with u/2 a tie that goes up to
        // 1 + 2u, then with 1.5u up to 1 + 4u, and the last item is dropped on 1 + 4u > 1 + 3u;
        // what is left, 1 + u + u/2 + 1.5u, equals the capacity. The visit: 6, 0, 3, 5, 2.
        let third = KnapsackRow(
            items: [
                (0, 1 + u, false), (1, 1, false), (2, u, false), (3, u / 2, false), (5, 1, false), (4, 1.5 * u, false),
                (6, 1.5 * u, true),
            ], capacity: 1 + 3 * u)
        #expect(
            KnapsackCoverCuts.minimalCover(third, cover: [2, 3, 5, 6, 0], x: [0.25, 0, 0.5, 0.25, 0.25, 0, 1])
                == [2, 3, 5, 0])
    }

    /// Review of CUT-09.2, mutant M03 (a test gap: the tie of the visit by the lower
    /// position, which no test of the step reached; it changed 6 of the reviewer's results,
    /// on rows that hold a column twice). Weights 2, 2, 2 on the columns 0, 0, 1 against 3
    /// at (1, 1): the three slacks are 0, the visit is 0, 1, 2, and position 0 goes.
    @Test func aTieOfThePassOnOneColumnGoesToTheLowerPosition() {
        let k = reviewKnapsack([2, 2, 2], capacity: 3, columns: [0, 0, 1])
        #expect(KnapsackCoverCuts.minimalCover(k, cover: [0, 1, 2], x: [1, 1]) == [1, 2])
    }

    /// Review of CUT-09.3, finding 2 (medium, test gap; mutant M7). No test of the step
    /// expected the first item of the row among the items added: a scan that begins at
    /// position 1 passed all of them. Weights 9, 5, 6 against 10 with the cover 1, 2: the
    /// largest weight of the cover is 6 and position 0 (9) is added.
    @Test func theExtensionLooksAtTheFirstItemOfTheRow() {
        #expect(KnapsackCoverCuts.extended(reviewKnapsack([9, 5, 6], capacity: 10), cover: [1, 2]) == [0])
    }

    /// Review of CUT-09.4, finding 3 (low, test gap; mutant M1). `coverCut` refuses a row
    /// with a weight below 0, and no test had a weight of exactly 0 (a row built by hand:
    /// `knapsackRow` stores none): `> 0` for `>= 0` passed all of them. A weight of 0
    /// outside the cover is within `hR` of `V2_extension`, and the cut comes.
    @Test func aWeightOfZeroIsNoReasonToRefuse() throws {
        let k = reviewKnapsack([3, 4, 0], capacity: 6)
        let cut = try #require(KnapsackCoverCuts.coverCut(k, cover: [0, 1], extension: []))
        #expect(cut.columns == [0, 1] && cut.coefficients == [-1, -1] && cut.lower == -1)
    }

    /// Review of CUT-09.4, finding 7 (low, test gap: nothing survived, and nothing said it).
    /// Row CUT-09.4 as amended says the cut of a cover with its extension is valid "with no
    /// need of minimality", and the step's enumeration ran on minimal covers only (the
    /// reviewer's own: 18,456 grown covers, all valid). Here the cover as `greedyCover`
    /// grew it, with its extension, on 200 knapsacks with whole weights from a fixed seed,
    /// at every 0/1 point of the row, in integers.
    @Test func theCutOfACoverThatIsNotMinimalHoldsAtEveryPointOfTheRow() throws {
        var generator = SeededGenerator(seed: 0x0947)
        var (rowPoints, cutOff, notMinimal) = (0, 0, 0)
        for index in 0..<200 {
            let count = generator.integer(in: 2...8)
            let weights = (0..<count).map { _ in generator.integer(in: 1...12) }
            let capacity = generator.integer(in: 0...(weights.reduce(0, +) - 1))
            let complemented = (0..<count).filter { _ in generator.chance(0.4) }
            let x = (0..<count).map { _ in Double(generator.integer(in: 0...8)) / 8 }
            let k = reviewKnapsack(weights.map { Double($0) }, capacity: Double(capacity), complemented: complemented)
            let name = "knapsack \(index): weights \(weights), capacity \(capacity), complemented \(complemented)"
            let grown = try #require(KnapsackCoverCuts.greedyCover(k, x: x), "\(name)")
            if KnapsackCoverCuts.minimalCover(k, cover: grown, x: x) != grown { notMinimal += 1 }
            let added = KnapsackCoverCuts.extended(k, cover: grown)
            let cut = try #require(KnapsackCoverCuts.coverCut(k, cover: grown, extension: added), "\(name)")
            for bits in 0..<(1 << count) {
                let hat = (0..<count).map { p -> Int in
                    let value = (bits >> p) & 1
                    return complemented.contains(p) ? 1 - value : value
                }
                let excess = (grown + added).reduce(0) { $0 + hat[$1] } - (grown.count - 1)
                let point = (0..<count).map { Double((bits >> $0) & 1) }
                #expect(cut.violation(at: point) == Double(excess), "\(name), point \(point)")
                if (0..<count).reduce(0, { $0 + weights[$1] * hat[$1] }) <= capacity {
                    #expect(excess <= 0, "the cut cuts off a point of the row: \(name), point \(point)")
                    rowPoints += 1
                } else if excess > 0 {
                    cutOff += 1
                }
            }
        }
        #expect(rowPoints > 200 && cutOff > 0 && notMinimal > 20, "\(rowPoints) points, \(cutOff) cut off, \(notMinimal) not minimal")
    }

    /// Review of CUT-09.5, finding 3 (medium, test gap; mutant M1). The round keeps a cut
    /// "violated by more than 1e-6", and no test stood at the 1e-6: `>=` for `>` passed all
    /// of them. `3x + 4y ≤ 3.5` over binaries: y alone is a cover, the cut is `y ≤ 0`, and
    /// its violation at (0, y) is y exactly. With `minEfficacy` 0 nothing else decides.
    @Test func aCoverCutViolatedByExactlyTheLeastViolationIsNotKept() {
        let lp = denseMIP(
            c: [0, 0], rows: [[3, 4]], rl: [-.infinity], ru: [3.5], xl: [0, 0], xu: [1, 1], integer: [0, 1])
        let least = KnapsackCoverCuts.minViolation
        #expect(KnapsackCoverCuts.coverCuts(lp: lp, x: [0, least], feasibility: 1e-7, minEfficacy: 0).isEmpty)
        #expect(KnapsackCoverCuts.coverCuts(lp: lp, x: [0, least.nextUp], feasibility: 1e-7, minEfficacy: 0).count == 1)
    }

    /// Review of CUT-09.5, finding 4, what the reviewer confirmed of the author's D (the
    /// open part, the wording of the registry, is a failing test of the findings). A cover
    /// cut has whole coefficients, so its norm is at least 1 and its violation at least its
    /// efficacy (`D_violation_from_efficacy` of `verification/lean/KnapsackCoverReview.lean`):
    /// at the default `minEfficacy`, 1e-5, a cut violated by between 1e-6 and 1e-5 is
    /// rejected by `Cut.clean` and the least violation never decides (`D_defaults`). The row
    /// of the test above at (0, 5e-6): above the least violation, below the least efficacy.
    @Test func atTheDefaultEfficacyTheLeastViolationOfACoverCutNeverDecides() {
        let lp = denseMIP(
            c: [0, 0], rows: [[3, 4]], rl: [-.infinity], ru: [3.5], xl: [0, 0], xu: [1, 1], integer: [0, 1])
        #expect(5e-6 > KnapsackCoverCuts.minViolation)
        #expect(KnapsackCoverCuts.coverCuts(lp: lp, x: [0, 5e-6], feasibility: 1e-7, minEfficacy: 1e-5).isEmpty)
        #expect(KnapsackCoverCuts.coverCuts(lp: lp, x: [0, 5e-6], feasibility: 1e-7, minEfficacy: 0).count == 1)
        #expect(KnapsackCoverCuts.coverCuts(lp: lp, x: [0, 2e-5], feasibility: 1e-7, minEfficacy: 1e-5).count == 1)
    }

    // The preconditions of the cover steps stop the process, as their docs say (reviews of
    // CUT-09.2, question 4, of CUT-09.3, finding 7, and of CUT-09.5, finding 7: graded low
    // by the reviewers, and tested by no test of the steps). One exit test per precondition,
    // since the closure of an exit test captures nothing.

    @Test func aCoverPositionOutsideTheRowStopsTheExtension() async {
        await #expect(processExitsWith: .failure) {
            let k = KnapsackRow(items: [(0, 3, false), (1, 4, false)], capacity: 5)
            _ = KnapsackCoverCuts.extended(k, cover: [2])
        }
    }

    @Test func aCoverPositionOutsideTheRowStopsThePass() async {
        await #expect(processExitsWith: .failure) {
            let k = KnapsackRow(items: [(0, 3, false), (1, 4, false)], capacity: 5)
            _ = KnapsackCoverCuts.minimalCover(k, cover: [0, 2], x: [1, 1])
        }
    }

    @Test func aPointOfTheWrongLengthStopsTheRoundOfCoverCuts() async {
        await #expect(processExitsWith: .failure) {
            let lp = denseMIP(
                c: [0, 0], rows: [[3, 4]], rl: [-.infinity], ru: [5], xl: [0, 0], xu: [1, 1], integer: [0, 1])
            _ = KnapsackCoverCuts.coverCuts(lp: lp, x: [1], feasibility: 1e-7, minEfficacy: 1e-5)
        }
    }

    @Test func boundsShorterThanTheColumnsStopTheRoundOfCoverCuts() async {
        await #expect(processExitsWith: .failure) {
            let lp = denseMIP(
                c: [0, 0], rows: [[3, 4]], rl: [-.infinity], ru: [5], xl: [0, 0], xu: [1, 1], integer: [0, 1])
            _ = KnapsackCoverCuts.coverCuts(
                lp: lp, x: [1, 0.5], bounds: GomoryCuts.Bounds(lower: [0], upper: [1]), feasibility: 1e-7, minEfficacy: 1e-5)
        }
    }

    /// Reviews of CUT-09.2, finding 4, of CUT-09.3, finding 3, and of CUT-09.5, finding 4
    /// (medium by the rubric: claims that are true and had no theorem). The reviewers wrote
    /// the proofs themselves, in core Lean; the session compiled them in the repository
    /// (`handoff/redgreen-cut09/lean-KnapsackCoverReview-compile.txt`, exit 0) and this
    /// test was red before the file was there.
    /// - The doc of `minimalCover` rests "a cover by the last test that dropped an item" on
    ///   V4 and V5, and V5 is about the pass on exact sums. `passT_from_cover`: a pass whose
    ///   every "yes" is true of the exact weights returns a cover, whatever the weights.
    /// - `V2_extension` is stated over the cover, the extension and the rest in that order,
    ///   and the row is summed by position. `lsum_perm`: the sum is the same in any order.
    /// - The author's D: `D_violation_from_efficacy`, `D_defaults`.
    @Test func theProofsTheReviewersOfTheCoverStepsWrote() throws {
        let lean = (try? closingSource("verification/lean/KnapsackCoverReview.lean")) ?? ""
        #expect(lean.contains("theorem passT_from_cover"), "a pass on lower bounds keeps a cover: no theorem")
        #expect(lean.contains("theorem lsum_perm"), "the sum of a row in any order: no theorem")
        #expect(lean.contains("theorem D_defaults"), "the least violation at the default efficacy: no theorem")
        #expect(!lean.contains("sorry"))
        let text = try closingSource("Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift")
        #expect(text.contains("passT_from_cover"), "the doc of `minimalCover` does not cite the proof")
        #expect(text.contains("lsum_perm"), "the doc of `coverCut` does not cite the proof")
    }

    // MARK: - The repairs of the cover cuts (fix cycle 1, 2026-12-12): the findings turned green
    // The two tests were red in `CutReviewFindingTests.swift` and are here as they were,
    // with `feasibility: 1e-7` handed to the round (the repair's new parameter).

    /// A problem over binaries, one row a line of `rows`.
    private func repairedBinaryProblem(
        _ rows: [[Double]], rl: [Double]? = nil, ru: [Double]? = nil, c: [Double]? = nil,
        sense: ObjectiveSense = .minimize
    ) -> CompiledLP {
        let (n, m) = (rows[0].count, rows.count)
        return denseMIP(
            c: c ?? [Double](repeating: 0, count: n), rows: rows,
            rl: rl ?? [Double](repeating: -.infinity, count: m), ru: ru ?? [Double](repeating: .infinity, count: m),
            xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 1, count: n), integer: Array(0..<n),
            sense: sense)
    }

    /// Reviews of CUT-09.1 and of CUT-09.5, finding 1 of each (critical; the session ran the
    /// first instance end to end before writing this). "The weights exceed the capacity" is
    /// decided on the stored doubles, exactly, and a point is admitted with a tolerance.
    /// - `0.8x + 1.1y ≤ 1.9` over binaries. On paper 0.8 + 1.1 = 1.9 and (1, 1) is a point of
    ///   the row. The doubles nearest 0.8 and 1.1 sum to one unit in the last place above the
    ///   double nearest 1.9, so {x, y} is certified a cover and `x + y ≤ 1` comes out. The
    ///   search admits (1, 1) (`IncumbentRule.admits`: the row is passed by 2⁻⁵²) and so does
    ///   the oracle of the tests (`IntegerEnumeration.feasiblePoints`): with the cut, the
    ///   answer of `max x + y` is 1 where it is 2.
    /// - `(2/3)·x + 2y ≥ 2 + 2⁻⁵¹`: the point (0, 1) misses the row by 4.4e-16 and is
    ///   admitted; the cut `x + y ≥ 2` removes it (at the LP optimum of `min 10x + y` too,
    ///   which the reviewer ran).
    /// - Five binaries and two equality rows (the reviewer's instance 352): the cut
    ///   `x0 − x1 + x2 + x3 + x4 ≥ 4` removes (1, 0, 1, 0, 1), the only point the oracle
    ///   lists: a search with the cut would answer "infeasible".
    /// 92 of 83,574 covers on 100,000 random rows with one or two decimals (review of
    /// CUT-09.1); 2 of 220 pure-integer runs (review of CUT-09.5).
    ///
    /// Repaired 2026-12-12 (fix cycle 1, Opus 5.5 · max): a cover is certified against the
    /// capacity of `admittedKnapsackRow`, which no admitted point can pass (`T9a_row_holds`,
    /// `T9_cover_with_K` of `verification/lean/KnapsackTolerance.lean`). Red before with 26
    /// issues (`handoff/redgreen-cut09/review-findings-after-wording.log`). What holds: no
    /// cut of `coverCuts` is violated at a point that the search or the oracle admits.
    @Test func noCoverCutRemovesAPointThatIsAdmitted() {
        func removed(_ lp: CompiledLP, at x: [Double], _ name: String) {
            let points = IntegerEnumeration.feasiblePoints(of: lp) ?? []
            #expect(!points.isEmpty, "\(name): the oracle lists a point")
            for cut in KnapsackCoverCuts.coverCuts(lp: lp, x: x, feasibility: 1e-7, minEfficacy: 1e-5) {
                for point in points {
                    #expect(IncumbentRule.admits(point, on: lp, feasibility: 1e-7), "\(name): the search admits \(point)")
                    #expect(
                        cut.violation(at: point) <= 1e-7,
                        "\(name): the cut \(cut.columns) \(cut.coefficients) ≥ \(cut.lower) removes \(point)")
                }
            }
        }
        removed(repairedBinaryProblem([[0.8, 1.1]], ru: [1.9], c: [1, 1], sense: .maximize), at: [1, 1], "0.8x + 1.1y ≤ 1.9")
        removed(repairedBinaryProblem([[2.0 / 3, 2]], rl: [2 + 0x1p-51], c: [10, 1]), at: [0, 1], "(2/3)x + 2y ≥ 2 + 2⁻⁵¹")
        let third = repairedBinaryProblem(
            [
                [2.3333333333333335, -5, 3, 0.6666666666666666, 3.3333333333333335],
                [-7, 8, 3.3333333333333335, 13, 6],
            ], rl: [8.666666666666668, 2.3333333333333335], ru: [8.666666666666668, 2.3333333333333335])
        #expect(IntegerEnumeration.feasiblePoints(of: third) == [[1, 0, 1, 0, 1]], "this holds today: one point")
        // At that point and beside it x̄3 has the smallest key of the lower side of row 0,
        // and alone it is a cover of the stored numbers.
        for point in [[1, 0, 1, 0, 1], [1, 0, 1, 0.05, 1]] { removed(third, at: point, "the two equalities") }
        // Rows of tenths whose capacity is the sum of a subset, at that subset: on paper the
        // subset fits. 4,000 rows from a fixed sequence.
        var state: UInt64 = 0x0905_1001
        func next(_ bound: Int) -> Int {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((state >> 33) % UInt64(bound))
        }
        for index in 0..<4_000 {
            let n = 2 + next(4)
            let tenths = (0..<n).map { _ in 1 + next(30) }
            let subset = (0..<n).filter { _ in next(2) == 0 }
            guard !subset.isEmpty else { continue }
            let capacity = Double(subset.reduce(0) { $0 + tenths[$1] }) / 10
            let lp = repairedBinaryProblem([tenths.map { Double($0) / 10 }], ru: [capacity])
            removed(lp, at: (0..<n).map { subset.contains($0) ? 1 : 0 }, "row \(index): tenths \(tenths), subset \(subset)")
        }
    }

    /// Reviews of CUT-09.3 and of CUT-09.5, finding 1 and finding 2 (high; the author's G).
    /// §6.6 step 2 extends a cover by every heavy item and §6.7 rejects a cut of more than
    /// `max(100, n / 2)` terms: a short cover in a row of many heavy items loses its cut,
    /// and the cut of the cover alone would have been kept.
    /// - 200 binaries, `6·x0 + 5·x1 + 7·(x2 + … + x199) ≤ 10` at (1, 0.8, 0, …): the cover is
    ///   {x0, x1}, the extension the 198 others, 200 terms: no cut. `x0 + x1 ≤ 1` alone has
    ///   the efficacy 0.5657.
    /// - 200 binaries, `Σ x ≤ 2.5` at (1, 1, 0.5, 0, …): the cover {x0, x1, x2}, 197 items
    ///   added: no cut. `x0 + x1 + x2 ≤ 2` alone has the efficacy 0.2887.
    /// Measured by the reviewer of CUT-09.5 on 90 optima of wide knapsacks: 66 cuts rejected
    /// for their terms, 15 of them for the extension alone.
    ///
    /// Repaired 2026-12-12 (fix cycle 1, Opus 5.5 · max): where the cover with its extension
    /// makes more terms than the limit, the round offers the cut of the cover alone
    /// (`V1_cover`), and it looks at the limit before it builds the cut. Red before with 2
    /// issues. What holds: each of the two points gets a cut.
    @Test func aCoverWhoseExtensionPassesTheTermLimitKeepsACut() {
        let n = 200
        var first = [Double](repeating: 0, count: n)
        (first[0], first[1]) = (1, 0.8)
        let wide = repairedBinaryProblem([[6, 5] + [Double](repeating: 7, count: n - 2)], ru: [10])
        #expect(KnapsackCoverCuts.coverCuts(lp: wide, x: first, feasibility: 1e-7, minEfficacy: 1e-5).count == 1)
        let alone = Cut(columns: [0, 1], coefficients: [1, 1], atMost: 1, family: .knapsackCover)
        #expect(
            alone.clean(against: wide, minEfficacy: 1e-5, at: first, lower: nil, upper: nil) != nil,
            "this holds today: the cut of the cover alone is kept")
        var second = [Double](repeating: 0, count: n)
        (second[0], second[1], second[2]) = (1, 1, 0.5)
        let cardinality = repairedBinaryProblem([[Double](repeating: 1, count: n)], ru: [2.5])
        #expect(KnapsackCoverCuts.coverCuts(lp: cardinality, x: second, feasibility: 1e-7, minEfficacy: 1e-5).count == 1)
        let text = (try? closingSource("Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift")) ?? ""
        #expect(text.contains("let limit = max(Cut.supportFloor, lp.n / 2)"), "the limit is looked at before the cut is built")
        #expect(
            !text.contains("Each cut holds at every point that satisfies its row of `lp`, lies within the bounds"),
            "the doc of `coverCuts` names the admitted points")
    }

    /// The fix agent of cycle 1, its note 1, measured by the session. The proof of the admitted
    /// capacity took the two rules with their tolerances computed exactly, and the rules
    /// round them (`theAdmittedCapacityCoversTheRulesAsTheyAreComputed`, below: red until the
    /// proof and the capacity followed the computed rules). What was looked for: a point that
    /// a rule admits by its own rounding and whose weights exceed the capacity. Rows of one to
    /// three binaries with weights from 2⁻¹⁰⁰ to 2⁶, a 0/1 point, and for the side each double
    /// within three of the edge of the oracle's rule, of the search's rule and of the row
    /// itself, at four feasibility tolerances. None in 60,000 rows of the session's run
    /// before the repair (1,326,747 sides at which a rule admits the point, 524,030 with a
    /// knapsack row) and none after it (522,192 with a row); the test repeats the first 1,000.
    @Test func noPointAtTheEdgeOfTheTwoRulesIsAboveTheAdmittedCapacity() {
        var generator = SeededGenerator(seed: 0x0B0D_A2F1)
        var (admitted, withRow) = (0, 0)
        for _ in 0..<1_000 {
            let n = generator.integer(in: 1...3)
            let weights = (0..<n).map { _ -> Double in
                let exponent = generator.integer(in: -100...6)
                let low = generator.chance(0.5) ? 0x1p-52 * Double(generator.integer(in: 0...7)) : 0
                let mantissa = 1 + Double(generator.integer(in: 0...(1 << 20))) * 0x1p-20 + low
                return (generator.chance(0.25) ? -1 : 1) * mantissa * Foundation.pow(2, Double(exponent))
            }
            let point = (0..<n).map { _ in Double(generator.integer(in: 0...1)) }
            var (activity, magnitude) = (0.0, 0.0)
            for j in 0..<n {
                activity += weights[j] * point[j]
                magnitude += abs(weights[j] * point[j])
            }
            let feasibility = [1e-7, 0, 1e-9, 1e-12][generator.integer(in: 0...3)]
            let unit = min(1, weights.map(abs).max() ?? 1)
            var sides: [Double] = []
            for edge in [
                activity - 1e-9, activity - 1e-9 * max(1, magnitude),
                activity - (feasibility * unit + IncumbentRule.roundoff * magnitude), activity,
            ] {
                var side = edge.nextDown.nextDown.nextDown
                for _ in 0..<7 {
                    sides.append(side)
                    side = side.nextUp
                }
            }
            for side in sides where side.isFinite {
                let lp = denseMIP(
                    c: [Double](repeating: 0, count: n), rows: [weights], rl: [-.infinity], ru: [side],
                    xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 1, count: n), integer: Array(0..<n))
                guard
                    (IntegerEnumeration.feasiblePoints(of: lp) ?? []).contains(point)
                        || IncumbentRule.admits(point, on: lp, feasibility: feasibility)
                else { continue }
                admitted += 1
                guard
                    let k = KnapsackCoverCuts.admittedKnapsackRow(
                        row: 0, upperSide: true, lp: lp, feasibility: feasibility)
                else { continue }
                withRow += 1
                // A lower bound of the weights at the point: above the capacity, the exact
                // weights are above it.
                var sum = 0.0
                for item in k.items where (item.complemented ? 1 - point[Int(item.column)] : point[Int(item.column)]) == 1 {
                    sum = KnapsackCoverCuts.sumDownward(sum, item.weight)
                }
                #expect(sum <= k.capacity, "weights \(weights), side \(side), feasibility \(feasibility), point \(point)")
            }
        }
        #expect(admitted > 15_000 && withRow > 6_000, "the rows reach the edge: \(admitted) admitted, \(withRow) with a row")
    }

    /// The fix agent of cycle 1, its note 1 (graded by the session: a claim without its proof;
    /// no admitted point was found above the capacity, see
    /// `noPointAtTheEdgeOfTheTwoRulesIsAboveTheAdmittedCapacity`). Repaired 2026-12-12: the
    /// proof first (section T10 of the Lean file), then fix cycle 2 (Opus 5.5 · max): the
    /// capacity takes `r′ = 2r·(1 + ulp) + ulp` for the search's `r`, `f₀′ = f₀·(1 + 2·ulp)`
    /// for the oracle's `f₀`, and 3η for 2η. Red before with 3 issues
    /// (`handoff/redgreen-cut09/fix2-red.log`). What was found: T1e, T8 and T9a of
    /// `verification/lean/KnapsackTolerance.lean` take the two rules with their tolerances
    /// computed exactly: (S) `act′ ≤ b + f·unit + r·mag′`, (O) `act′ − b ≤ f₀·max(1, mag′, |b|)`,
    /// a column within `f₀`. The rules compute those in doubles, to nearest:
    /// `act′ ≤ fl(b + fl(fl(f·unit) + fl(r·mag′)))` and `fl(act′ − b) ≤ fl(f₀·max(…))`, so the
    /// oracle can admit up to `f₀·(1 + u)/(1 − u)`, u = 2⁻⁵³, and the search up to twice its
    /// `r·mag′` and `u/(1 − u)·mag′` more. The capacity as coded is below the capacity that
    /// covers the rules as they are computed:
    /// - `0.001·x ≤ −1e-9` at the feasibility 1e-7: the capacity is 2⁻⁸² (one unit in the last
    ///   place of f₀), and the computed rule of the oracle needs `f₀·2u/(1 − u)`, 1.0737·2⁻⁸²;
    /// - `x + y ≤ −2e-9`, y continuous in [0, 5], at the feasibility 0: y is taken at `−f₀`,
    ///   and the oracle's column test can pass `f₀`.
    /// The two numbers are the capacities of T10 worked in exact fractions and rounded
    /// downward, so that a capacity above them is never asked for. (The second was first
    /// worked with the column within `f₀·(1 + u)/(1 − u)`, 0x1.2725ee5023ca3p-60, which is
    /// more than `T10c_oracle_lower` needs, `f₀/(1 − u)`: the fix agent of cycle 2 saw it, and
    /// the number below is the one of the theorem. The code meets both.)
    ///
    /// What holds: the capacity is at least the one the theorems give for the rules as they
    /// are computed, the doc cites those theorems (T10), and so does the entry of the
    /// oracle's tolerance in the registry.
    @Test func theAdmittedCapacityCoversTheRulesAsTheyAreComputed() throws {
        let first = denseMIP(c: [0], rows: [[0.001]], rl: [-.infinity], ru: [-1e-9], xl: [0], xu: [1], integer: [0])
        let a = try #require(KnapsackCoverCuts.admittedKnapsackRow(row: 0, upperSide: true, lp: first, feasibility: 1e-7))
        #expect(a.capacity >= 0x1.12e0be870a00dp-82, "the oracle's row test as computed: \(a.capacity)")
        let second = denseMIP(
            c: [0, 0], rows: [[1, 1]], rl: [-.infinity], ru: [-2e-9], xl: [0, 0], xu: [1, 5], integer: [0])
        let b = try #require(KnapsackCoverCuts.admittedKnapsackRow(row: 0, upperSide: true, lp: second, feasibility: 0))
        #expect(b.capacity >= 0x1.2725ec2a624d1p-60, "the oracle's column test as computed: \(b.capacity)")
        let text = try closingSource("Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift")
        #expect(text.contains("T10e_"), "the doc of `admittedKnapsackRow` cites no theorem on the rules as they are computed")
        let constants = try closingSource("Sources/ZTronLPBranchAndBound/Constants.swift")
        let entry = constants.components(separatedBy: "static let coverOracleFeasibility").first ?? ""
        #expect(
            (entry.components(separatedBy: "KnapsackCoverCuts.oracleFeasibility").last ?? "").contains("T10e_oracle"),
            "the entry of the oracle's tolerance cites the theorem on its rule as computed")
        let lean = try closingSource("verification/lean/KnapsackTolerance.lean")
        for theorem in ["T10a_search_row", "T10b_oracle_row", "T10c_oracle_lower", "T10d_constants", "T10e_both"] {
            #expect(lean.contains("theorem \(theorem) "), "\(theorem) is not in the Lean file")
        }
        #expect(!lean.contains("sorry"))
    }

    // MARK: The review of group CUT-12 (2026-12-17, Opus 5.5 · high; handoff/review-cut12/report.md)

    /// Finding 1. The covers are cut with the tolerance of the search: 5a + 7b + 4c + 3d ≤ 16 − 5e-8
    /// admits (1, 1, 1, 0) within 1e-7, with the value 25, and no cut of the loop may remove it.
    /// Mutant: the feasibility 0 handed to `coverCuts` in `separate`.
    @Test func theLoopKeepsAPointThatTheSearchAdmits() async throws {
        let lp = denseMIP(
            c: [8, 11, 6, 4], rows: [[5, 7, 4, 3]], rl: [-.infinity], ru: [16 - 5e-8], xu: [1, 1, 1, 1],
            integer: [0, 1, 2, 3], sense: .maximize)
        let admitted = [1.0, 1, 1, 0]
        let solved = try await roundsRoot(lp)
        let found = CutLoop.separate(
            lp: lp, x: solved.x, basis: solved.basis, propagated: nil, options: Cuts(gomory: false),
            tolerances: .default)
        // Without the tolerance a cover does remove it: the test says something.
        let strict = KnapsackCoverCuts.coverCuts(lp: lp, x: solved.x, feasibility: 0, minEfficacy: 1e-5)
        #expect(strict.contains { $0.violation(at: admitted) > 0.1 })
        for cut in found.cuts { #expect(cut.violation(at: admitted) <= 1e-7, "\(cut)") }
        let result = try await roundsRun(solved)
        for cut in result.cuts { #expect(cut.violation(at: admitted) <= 1e-7, "\(cut)") }
        #expect(result.bound <= -25 + 1e-6, "\(result.bound)")
    }

    /// Finding 2. The loop ends with the round whose LP is infeasible, also where the next would
    /// find a cut. Mutant: `!result.infeasible` left out of what `nextRound` returns.
    @Test func anInfeasibleRoundIsTheLast() async throws {
        // 1.5 ≤ x + y ≤ 1.75 over integers: no integer point, so every cut holds.
        let lp = denseMIP(c: [1, 2], rows: [[2, 2]], rl: [3], ru: [3.5], xu: [3, 3], integer: [0, 1])
        let result = try await roundsRun(try await roundsRoot(lp)) { result in
            let k = Double(result.summary.rounds)
            var cut = Cut(columns: [0, 1], coefficients: [1, 1 + k], atLeast: 10 + k, family: .gomory)
            cut.setEfficacy(at: result.x)
            return ([cut], [])
        }
        #expect(result.infeasible && result.summary.rounds == 1 && result.cuts.count == 1)
    }

    /// Finding 4. Both separators are handed `minEfficacy` of the options. Mutants: 1e-5, the
    /// default, in its place, in the call of the one and of the other.
    @Test func theSeparatorsAreHandedTheEfficacyOfTheOptions() async throws {
        var (gomoryDiffers, coverDiffers) = (0, 0)
        for solved in try await roundsRelaxations(seed: 0x12_02) {
            let (lp, x, basis) = (solved.lp, solved.x, solved.basis)
            let bounds = GomoryCuts.bounds(of: lp, lower: nil, upper: nil)
            func gomory(_ efficacy: Double) -> [Cut] {
                GomoryCuts.gomoryCuts(lp: lp, basis: basis, x: x, bounds: bounds, limit: 100, minEfficacy: efficacy).cuts
            }
            func covers(_ efficacy: Double) -> [Cut] {
                KnapsackCoverCuts.coverCuts(lp: lp, x: x, feasibility: 1e-7, minEfficacy: efficacy)
            }
            for efficacy in [0.0, 0.3] {
                let found = CutLoop.separate(
                    lp: lp, x: x, basis: basis, propagated: nil, options: Cuts(minEfficacy: efficacy),
                    tolerances: .default)
                #expect(roundsSame(found.cuts, gomory(efficacy) + covers(efficacy)), "\(efficacy)")
                if gomory(efficacy).count != gomory(1e-5).count { gomoryDiffers += 1 }
                if covers(efficacy).count != covers(1e-5).count { coverDiffers += 1 }
            }
        }
        #expect(gomoryDiffers > 0 && coverDiffers > 0, "\(gomoryDiffers), \(coverDiffers)")
    }

    /// Finding 7, its second case, as it is meant: a bound handed in that is above those of the
    /// rounds is kept, and the loop ends after three rounds that do not move it, however far the
    /// LP's optimum goes up below it (here from −10 to −7).
    @Test func aStartAboveTheRoundsEndsTheLoopAfterThree() async throws {
        let lp = denseMIP(c: [-1], rows: [[1]], rl: [-.infinity], ru: [10], xu: [20], integer: [0])
        let solved = try await roundsRoot(lp)
        var gate = WorkGate(deadline: .none)
        let result = try await CutLoop.runCutLoop(
            lp: lp, x: solved.x, basis: solved.basis, objective: -1, options: .default, tolerances: .default,
            context: SolveContext(),
            separator: { result in
                var cut = Cut(columns: [0], coefficients: [1], atMost: result.x[0] - 1, family: .gomory)
                cut.setEfficacy(at: result.x)
                return ([cut], [])
            }, gate: &gate)
        #expect(result.summary.rounds == 3 && result.bound == -1 && abs(result.x[0] - 7) <= 1e-9)
    }

    // MARK: The review of group CUT-13 (2026-12-18, Opus 5.5 · high; handoff/review-cut13/report.md)

    /// Finding 1, its first two mutants. A basis with one status too many is of another problem,
    /// and `bindingCuts` stops the process. `bindingCutsStopsOnABasisOfAnotherProblem` takes a
    /// status away, which an index out of range stops as well, so it passed without the
    /// precondition. Mutants: the precondition on the number of statuses left out, and `==`
    /// weakened to `>=`.
    @Test func bindingCutsStopsOnABasisWithAStatusTooMany() async {
        await #expect(processExitsWith: .failure) {
            let tests = CutTests()
            var result = try await tests.droppingResult(of: tests.droppingModel(), cuts: [tests.droppingSlackCut])
            result.basis.status.append(.atLower)
            _ = CutLoop.bindingCuts(of: result, originalRows: 1)
        }
    }

    /// Finding 1. A negative number of rows stops the process (`0 ≤ m`): without the check the
    /// status of a structural column is read as a cut's. Mutant: `0 <= m` left out.
    @Test func bindingCutsStopsOnANegativeNumberOfRows() async {
        await #expect(processExitsWith: .failure) {
            let tests = CutTests()
            let result = try await tests.droppingResult(of: tests.droppingModel(), cuts: [tests.droppingSlackCut])
            _ = CutLoop.bindingCuts(of: result, originalRows: -1)
        }
    }

    /// Finding 1. A problem with fewer columns than the result's LP stops the process;
    /// `droppingStopsOnAnotherProblem` tries a wider one. Mutant: `n == result.lp.n` weakened
    /// to `<=`.
    @Test func droppingStopsOnAProblemWithFewerColumns() async {
        await #expect(processExitsWith: .failure) {
            let tests = CutTests()
            let result = try await tests.droppingResult(of: tests.droppingModel(), cuts: [tests.droppingSlackCut])
            let narrower = denseMIP(c: [2], rows: [[2]], rl: [-.infinity], ru: [7], xu: [10], integer: [0])
            _ = CutLoop.droppingSlackCuts(result, original: narrower)
        }
    }

    /// Finding 1. A problem with fewer rows than the result's LP has above its cuts stops the
    /// process; `droppingStopsOnAnotherProblem` tries one with more. Mutant: the sum of rows and
    /// cuts weakened to `<=`.
    @Test func droppingStopsOnAProblemWithFewerRows() async {
        await #expect(processExitsWith: .failure) {
            let tests = CutTests()
            let two = tests.droppingModel().appendingRows(
                [(columns: [0], coefficients: [1], lower: -.infinity, upper: 10)], names: ["R2"])
            let result = try await tests.droppingResult(of: two, cuts: [tests.droppingSlackCut])
            _ = CutLoop.droppingSlackCuts(result, original: tests.droppingModel())
        }
    }

    /// Finding 1. The status of a kept logical is handed on as it is (row CUT-13.2: "followed by
    /// those of the kept logicals"). An engine gives the logical of a cut that is not basic
    /// `.atLower` alone, and takes any other for it when it loads a basis, so no test on loop
    /// results tells the status from a constant. Mutant: `.atLower` for every kept logical.
    @Test func aKeptLogicalKeepsItsOwnStatus() async throws {
        let lp = droppingModel()
        for status in [BasisStatus.atUpper, .free, .fixed] {
            var result = try await droppingResult(of: lp, cuts: [droppingSlackCut, droppingBindingCut])
            result.basis.status[lp.n + 2] = status
            let reduced = CutLoop.droppingSlackCuts(result, original: lp)
            #expect(reduced.cuts.count == 1 && reduced.basis.status[lp.n + 1] == status, "\(status)")
        }
    }

    /// Finding 2. A loop whose last re-solve ends at its budget hands back the round before, and
    /// the slack cuts of that round go like any other. Two rounds of one cut each, the second
    /// making the first slack; the third round's two cuts need two pivots and the budget is 2
    /// iterations, which the engine spends before it is done. Mutant: no dropping after a
    /// re-solve that did not end optimal or infeasible.
    @Test func aLoopThatEndsOnAResolveAtItsBudgetDropsItsSlackCuts() async throws {
        let lp = denseMIP(
            c: [-1, -1], rows: [[1, 0], [0, 1]], rl: [-.infinity, -.infinity], ru: [2.5, 2.5], xu: [10, 10],
            integer: [0, 1])
        let separator: @Sendable (CutLoopResult) -> CutLoop.Separation = { result in
            var cuts =
                result.summary.rounds < 2
                ? [Cut(columns: [0], coefficients: [1], atMost: result.x[0] - 4e-5, family: .gomory)]
                : [
                    Cut(columns: [0], coefficients: [1], atMost: result.x[0] - 0.5, family: .gomory),
                    Cut(columns: [1], coefficients: [1], atMost: result.x[1] - 0.5, family: .gomory),
                ]
            for k in cuts.indices { cuts[k].setEfficacy(at: result.x) }
            return (cuts, [])
        }
        let solved = try await roundsRoot(lp)
        let every = try await roundsRun(solved, iterationLimit: 2, separator: separator)
        try #require(every.summary.rounds == 2 && every.cuts.count == 2, "\(every.summary)")
        try #require(every.summary.lpIterations > 2, "the third re-solve did not run: \(every.summary.lpIterations)")
        let result = try await roundsRun(solved, iterationLimit: 2, separator: separator, keepingSlackCuts: false)
        #expect(result.summary.rounds == 2 && result.summary.applied == [.gomory: 2], "\(result.summary)")
        #expect(result.summary.kept == 1 && result.cuts.count == 1 && result.lp.m == 3)
        #expect(abs(result.x[0] - (2.5 - 8e-5)) <= 1e-9 && result.basis.status.count == 5)
    }

    /// From the review. The loop as the search calls it, on one round that applies a binding
    /// cut and a slack one: the binding one alone is left, as the row `cut1`.
    @Test func aLoopOfOneRoundDropsItsSlackCut() async throws {
        let solved = try await roundsRoot(droppingModel())
        let result = try await roundsRun(
            solved,
            separator: { result in
                guard result.summary.rounds == 0 else { return ([], []) }
                var cuts = [
                    Cut(columns: [0], coefficients: [1], atMost: 3, family: .gomory),
                    Cut(columns: [0, 1], coefficients: [2, 1], atMost: 6.9, family: .knapsackCover),
                ]
                for k in cuts.indices { cuts[k].setEfficacy(at: result.x) }
                return (cuts, [])
            }, keepingSlackCuts: false)
        #expect(result.summary.rounds == 1 && result.summary.applied.values.reduce(0, +) == 2, "\(result.summary)")
        #expect(result.summary.kept == 1 && result.cuts.count == 1 && result.cuts.first?.family == .gomory)
        #expect(result.lp.m == 2 && result.lp.names.rows.last == "cut1")
    }

    /// Finding 3, as the doc of `runCutLoop` now says it. A basis that has not one status for
    /// each column and row of `lp` stops the process also where the loop makes no round: the
    /// dropping reads the statuses before it knows that there is no cut. Before CUT-13 such a
    /// call came back as it was. Mutant: a result without a cut returned before the check.
    @Test func aLoopWithoutARoundStopsOnABasisOfAnotherSize() async {
        await #expect(processExitsWith: .failure) {
            let tests = CutTests()
            let solved = try await tests.roundsRoot(tests.roundsKnapsack())
            var gate = WorkGate(deadline: .none)
            _ = try await CutLoop.runCutLoop(
                lp: solved.lp, x: solved.x, basis: Basis(status: [], basic: []),
                objective: tests.loopObjective(solved), options: Cuts(maxRounds: 0), tolerances: .default,
                context: SolveContext(), gate: &gate)
        }
    }

    // MARK: The review of the switch `Cuts.afterDropping` (2026-12-18, Opus 5.5 · high; handoff/review-cut13-switch/report.md)

    /// Finding 1 of that review. A solve after the dropping that ends `.infeasible` leaves the
    /// result as it was handed in, `infeasible` included: it is no proof about the integer
    /// problem, since the LP with every cut had a point. The result is made by hand so that the
    /// engine does end infeasible. Mutant: such an outcome sets `infeasible`, and the search
    /// then answers that the problem has no solution.
    @Test func anInfeasibleSolveAfterTheDroppingProvesNothing() async throws {
        let lp = denseMIP(c: [-1], rows: [[1], [1]], rl: [-.infinity, 3], ru: [2.5, .infinity], xu: [10], integer: [0])
        let basis = Basis(status: [.atLower, .basic, .basic], basic: [1, 2])
        // The engine on this LP from this basis: infeasible, or the test proves nothing.
        var probe = WorkGate(deadline: .none)
        let outcome = try await CutLoop.resolve(lp: lp, from: basis, context: SolveContext(), gate: &probe)
        guard case .infeasible = outcome.status else {
            Issue.record("the solve ends \(outcome.status), not infeasible")
            return
        }
        let handed = CutLoopResult(
            lp: lp, x: [0], basis: basis, bound: -10, cuts: [], summary: .empty, infeasible: false, objective: 0,
            reducedCosts: [-1, 0, 0], roundBounds: [-10])
        var gate = WorkGate(deadline: .none)
        let after = try await CutLoop.solvedAgain(handed, context: SolveContext(), gate: &gate)
        #expect(!after.infeasible, "an infeasible solve of the smaller LP was taken as a proof")
        #expect(after.x == handed.x && after.basis == handed.basis && after.objective == handed.objective)
        #expect(after.reducedCosts == handed.reducedCosts && after.bound == handed.bound)
        #expect(after.summary.lpIterations == outcome.iterations, "\(after.summary.lpIterations)")
    }

    /// Finding 1. The gate is asked before the solve, not only inside it: a stop raised on a
    /// gate whose countdown has not run out is seen at once, and the result is the default's.
    /// (The engine ticks the gate, which looks only when its countdown runs out; the other
    /// tests of a stop use a gate that looks at every tick.) Mutant: the check before the
    /// solve removed.
    @Test func aStopIsSeenBeforeTheSolveWhateverTheGatesCountdown() async throws {
        let solved = try await solvedAgainMovingRoot()
        let left = try await droppingRun(solved)
        let flag = StopFlag()
        var gate = WorkGate(deadline: .none, checkEvery: 64)
        gate.stopFlag = flag
        // Quick checks double the stride: the countdown is then well above the two pivots.
        for _ in 0..<8 { try await gate.check() }
        flag.set()
        let stopped = try await CutLoop.solvedAgain(left, context: SolveContext(), gate: &gate)
        #expect(stopped.x == left.x && stopped.basis == left.basis && stopped.objective == left.objective)
        #expect(stopped.summary.withoutTime == left.summary.withoutTime, "\(stopped.summary.lpIterations)")
    }

    /// Finding 1. No solve where no cut went, where every cut is kept, or where the loop ends
    /// infeasible: with a gate that looks at every tick (`checkEvery: 1`, so that the count
    /// does not depend on the clock) the loop makes under the switch exactly the checks it
    /// makes without, and the same pivots. A solve that ran there would show in the count
    /// even at 0 pivots, where the point it hands back is the same to the last bit. Mutants:
    /// the solve run whether or not a row went; run with `keepingSlackCuts` too; run on an
    /// infeasible result.
    @Test func theSolveRunsOnlyWhereACutWent() async throws {
        func run(
            _ solved: SolvedLP, _ options: Cuts, keeping: Bool = false,
            separator: (@Sendable (CutLoopResult) -> CutLoop.Separation)? = nil
        ) async throws -> (result: CutLoopResult, checks: Int) {
            var gate = WorkGate(deadline: .none, checkEvery: 1)
            let result = try await CutLoop.runCutLoop(
                lp: solved.lp, x: solved.x, basis: solved.basis, objective: loopObjective(solved), options: options,
                tolerances: .default, context: SolveContext(), separator: separator, keepingSlackCuts: keeping,
                gate: &gate)
            return (result, gate.checks)
        }
        var (whole, keptAll) = (0, 0)
        for (k, (solved, _)) in try await droppingOptimumResults(count: 10).enumerated() {
            let left = try await run(solved, .default)
            let again = try await run(solved, solvingAgain)
            if left.result.summary.kept == left.result.summary.applied.values.reduce(0, +) && left.result.summary.rounds > 0 {
                whole += 1
                #expect(again.checks == left.checks, "result \(k): \(again.checks) checks, \(left.checks) without")
            }
            let keepingLeft = try await run(solved, .default, keeping: true)
            let keepingAgain = try await run(solved, solvingAgain, keeping: true)
            if keepingLeft.result.summary.rounds > 0 { keptAll += 1 }
            #expect(keepingAgain.checks == keepingLeft.checks, "result \(k), every cut kept: \(keepingAgain.checks) checks")
        }
        #expect(whole >= 1 && keptAll >= 1, "\(whole) results with no cut gone, \(keptAll) with rounds")
        // A loop that ends infeasible: the second round's cut leaves no point.
        let lp = denseMIP(c: [-1], rows: [[1]], rl: [-.infinity], ru: [2.5], xu: [10], integer: [0])
        let root = try await roundsRoot(lp)
        let separator: @Sendable (CutLoopResult) -> CutLoop.Separation = { result in
            if result.summary.rounds == 2 { return ([], []) }
            var cut =
                result.summary.rounds == 0
                ? Cut(columns: [0], coefficients: [1], atMost: result.x[0] - 4e-5, family: .gomory)
                : Cut(columns: [0], coefficients: [1], atLeast: 3, family: .gomory)
            cut.setEfficacy(at: result.x)
            return ([cut], [])
        }
        let left = try await run(root, .default, separator: separator)
        let again = try await run(root, solvingAgain, separator: separator)
        #expect(left.result.infeasible && again.result.infeasible, "the loop does not end infeasible")
        #expect(
            again.checks == left.checks && again.result.summary.withoutTime == left.result.summary.withoutTime,
            "infeasible: \(again.checks) checks, \(left.checks) without")
    }
}
