// Findings of the reviews of group CUT-05 that are not repaired: one test each, failing as
// the code stands, saying what should hold. The suite fails on purpose and is not part of the
// filter `CutTests`. A test leaves this file when its finding is repaired or decided.
// Reports: verification/implementation/handoff/review-cut05-*/report.md.

import Foundation
import Testing
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPCore
@testable import ZTronLPBranchAndBound

@Suite struct CutReviewFindingTests {
    private func measured(_ rho: [Double], rows: [Int32], _ values: [Double]) -> (value: Double, low: Double, error: Double) {
        let a = SparseCSC(rows: Int32(rho.count), cols: 1, colStart: [0, values.count], rowIndex: rows, values: values)
        return Tableau.measuredDot(rho, column: 0, of: a)
    }

    /// Review of CUT-05.7, finding 1 (the reviewer: high by the rubric's letter, a sum that is
    /// finite is refused; the session: low, the answer is +∞, never a wrong number, and it
    /// takes a term of exactly ±`greatestFiniteMagnitude`). `Tableau.sumRemainder` overflows
    /// in an intermediate when its second operand is the largest double although the sum is
    /// finite, so the two-sum is not exact there and the measured sum comes back unknown, in
    /// one order of the terms and not in the other.
    @Test func aFiniteSumWithATermAtTheLargestDoubleIsMeasured() {
        let greatest = Double.greatestFiniteMagnitude
        // 3·2⁹⁷⁰ − greatest = −(2¹⁰²⁴ − 5·2⁹⁷⁰), the pair (−0x1.ffffffffffffep1023, 2⁹⁷⁰), exactly.
        let exact: (Double, Double, Double) = (-0x1.ffffffffffffep1023, 0x1p970, 0)
        #expect(measured([-greatest, 0x1.8p971], rows: [0, 1], [1, 1]) == exact, "this order is measured today")
        #expect(measured([0x1.8p971, -greatest], rows: [0, 1], [1, 1]) == exact)
    }

    /// Review of CUT-05.7, finding 10: the doc of `Tableau.renormalized` lists when its error
    /// is +∞ (the addition overflowed, a part is not finite, the error came in as a NaN). Here
    /// none of the three holds.
    @Test func renormalizingAFinitePairKeepsItsError() {
        let pair = Tableau.renormalized(high: 0x1.8p971, low: -Double.greatestFiniteMagnitude, error: 0)
        #expect(pair.value == -0x1.ffffffffffffep1023)
        #expect(pair.error == 0)
    }

    /// Review of CUT-05.7, finding 5: the doc of `Tableau.addProduct` promises "+∞, never a
    /// NaN". A product skipped for a zero factor returns before the line that keeps that
    /// promise, so a state that comes in with a NaN error leaves with it.
    @Test func aStateWithAnErrorThatIsNotANumberLeavesAsUnknown() {
        var (high, low, error) = (1.0, 0.0, Double.nan)
        Tableau.addProduct(0, 5, high: &high, low: &low, error: &error)
        #expect(error == .infinity)
    }

    /// Review of CUT-05.7, finding 7: the doc of `Tableau.measuredDot` says "Nothing here is a
    /// tolerance or an a-priori bound: `error` is what the low part was seen to lose, and 0
    /// when it lost nothing." A product below 2⁻⁹⁶⁸ is charged 2⁻¹⁰⁷⁴ whether anything was
    /// lost or not: 1 × 2⁻⁹⁶⁹ is exact.
    @Test func aSumThatLostNothingHasNoError() {
        #expect(measured([1], rows: [0], [0x1p-969]) == (0x1p-969, 0, 0))
    }

    /// Review of CUT-05.7, finding 8: the same doc says "Where a product, a sum or a remainder
    /// is not finite, ρ and the column included, `error` is +∞". A ρ_i that is not finite in
    /// a row where the column stores no entry is never read.
    @Test func aRhoThatIsNotFiniteGivesAnErrorThatIsNot() {
        #expect(measured([.nan, 1], rows: [1], [1]).error == .infinity)
    }

    /// Review of CUT-05.7, finding 9: the doc of `Tableau.addProduct` says `RowActivity.add`
    /// "rounds its allowance upward by a step of `nextUp` on every loss". It takes two steps
    /// for a product with a loss: `(allowance + lost.nextUp).nextUp`.
    @Test func rowActivityStepsItsAllowanceOncePerLoss() {
        // The row 1·x₀ + 2⁻⁶⁰·x₁ + 2⁻¹²⁰·x₂ at bounds of 1: the third term's low part is lost,
        // 2⁻¹²⁰ of it.
        let lp = denseMIP(
            c: [0, 0, 0], rows: [[1, 0x1p-60, 0x1p-120]], rl: [-.infinity], ru: [.infinity],
            xl: [1, 1, 1], xu: [1, 1, 1], integer: [])
        let activity = RowActivity(lp: lp, lower: lp.xl, upper: lp.xu)
        #expect(activity.minFiniteError[0] == (0x1p-120).nextUp)
    }

    /// Review of CUT-05.8, finding 2: the doc of `Tableau.Row` calls a structural entry
    /// "`entry` the double nearest to the sum". It is the double nearest to `entry + low`; the
    /// exact sum is within `error` of that pair and can be far from `entry` in relative terms.
    /// Here the exact sum is 2⁻²⁰¹ + 2⁻²⁵⁴, whose nearest double is 2⁻²⁰¹, and the entry is 0.
    @Test func anEntryIsTheDoubleNearestToItsSum() {
        let u = 1 + 0x1p-52
        let rho = [u, 0x1p-75 * u, -1, -1]
        let column = [u, 0x1p-75 * u, 1 + 0x1p-51, 0x1p-104 + 0x1p-150]
        #expect(measured(rho, rows: [0, 1, 2, 3], column).value == 0x1p-201)
    }

    /// CUT-05.10, the quotient as one double (the row as written; the session: an open choice
    /// for the owner, not a defect: every number below is a true bound). `GomoryCuts.eliminate`
    /// takes q̂ = fl(entry_k / a_ik) and charges every column of the eliminating row
    /// ε·|a_ij|, with ε = (|rem| + u + |low_k| + error_k) / |a_ik| and rem the remainder of
    /// the division. Where the eliminated entry is noise, ε is of the second order (2⁻¹⁰⁸ / 3 in
    /// the row's own example). Where it is a real entry, rem is the rounding of q̂ itself and
    /// ε is of the first order: about 2⁻⁵³·|q̂|.
    ///
    /// The model of CUT-05.10 (rows x₀ + x₁ + 0.25·x₂ + x₄ = 2.5 and 3·x₁ − x₃ = 0, x₁ free)
    /// with the entry 1 on x₁, as the row of x₀ has it when x₁ is nonbasic: q̂ = fl(1/3),
    /// rem = 1 − 3·fl(1/3) = 2⁻⁵⁴, ε = 2⁻⁵⁴ / 3 = 1.85e-17. x₃ and the logical of row 1 each
    /// move by 1/3 and take the error 1.85e-17: 2⁻⁵⁴ of what they moved by.
    ///
    /// What that costs: the error of the right-hand side of the shifted row takes
    /// error·|bound| for each of them (§6.5 step 2). With x₃ measured from a bound of 1e9 that
    /// is 1.85e-8, and from 1e15 it is 0.0185, which at f₀ = 0.5 takes 0.037 off the cut.
    ///
    /// With the quotient as a pair (q₁ = fl(1/3), q₂ = fl(rem / 3), and the remainder of the
    /// pair, 2⁻¹⁰⁸, in ε) the same columns would take 2⁻¹⁰⁸ / 3 = 1.03e-33: 2⁻¹⁰⁸ of what they
    /// moved by. The test asks for the second order with room to spare: 2⁻¹⁰⁰ of the entry.
    @Test func anEliminatedRealEntryLeavesErrorsOfTheSecondOrder() {
        let (third, inf) = (1.0 / 3, Double.infinity)
        let lp = denseMIP(
            c: [1, 1, 1, 1, 1], rows: [[1, 1, 0.25, 0, 1], [0, 3, 0, -1, 0]], rl: [2.5, 0], ru: [2.5, 0],
            xl: [0, -inf, 0, 0, 0], xu: [10, inf, 10, 1e9, 10], integer: [0, 2])
        var row = Tableau.Row(structural: [(0, 1, 0, 0), (1, 1, 0, 0)], logical: [(0, -1, 0, 0)], basicColumn: 0, value: 2.5)
        #expect(GomoryCuts.eliminate(column: 1, in: &row, lp: lp, bounds: GomoryCuts.bounds(of: lp)), "this holds today")
        // Row 1 is taken (3 against 1): x₃ and its logical get the entry fl(1/3).
        let onX3 = row.structural.first { $0.column == 3 }
        let onLogical = row.logical.first { $0.row == 1 }
        #expect(onX3?.entry == third && onLogical?.entry == third, "this holds today")
        // Today both errors are (2⁻⁵⁴ / 3).nextUp = 1.8503717077085944e-17, 2⁻⁵⁴ of the entry.
        #expect((onX3?.error ?? inf) <= 0x1p-100 * third, "the error on x₃ is \(onX3?.error ?? .nan)")
        #expect((onLogical?.error ?? inf) <= 0x1p-100 * third, "the error on the logical is \(onLogical?.error ?? .nan)")
    }

    // MARK: Review of CUT-05.10 (`GomoryCuts.eliminate`)

    /// A row built by hand with x₁ eliminated from it, or `nil` when that is refused.
    private func eliminated(
        _ lp: CompiledLP, _ structural: [(column: Int32, entry: Double, low: Double, error: Double)],
        logical: [(row: Int32, entry: Double, low: Double, error: Double)] = []
    ) -> Tableau.Row? {
        var row = Tableau.Row(structural: structural, logical: logical, basicColumn: 0, value: 0)
        return GomoryCuts.eliminate(column: 1, in: &row, lp: lp, bounds: GomoryCuts.bounds(of: lp)) ? row : nil
    }

    /// Review of CUT-05.10, finding 5 (low; not reachable from a compiled model, `compile()`
    /// and `appendingRows` merge such entries): a matrix built by hand that stores two entries
    /// for the same row and column. `eliminate` takes one of them for a_ik and leaves the
    /// other out, where it adds up the parts of every other column. Column 1 stored as 1 and
    /// 2 in row 0 is the coefficient 3: the entry 3 on it has q = 1, and x₀ moves by −1.
    @Test func aCoefficientStoredInTwoPartsIsEliminatedThroughItsSum() {
        let inf = Double.infinity
        let lp = CompiledLP(
            a: SparseCSC(rows: 1, cols: 2, colStart: [0, 1, 3], rowIndex: [0, 0, 0], values: [1, 1, 2]), c: [1, 1],
            sense: .minimize, xl: [0, -inf], xu: [5, inf], rl: [-inf], ru: [8], integerColumns: [])
        let row = eliminated(lp, [(1, 3, 0, 0)])
        #expect(row != nil, "this holds today")
        let onX0 = row?.structural.first { $0.column == 0 }
        // Today: −1.5, the quotient of 3 by the stored 2.
        #expect(onX0?.entry == -1 && onX0?.low == 0 && onX0?.error == 0, "x₀ has \(String(describing: onX0))")
    }

    /// Review of CUT-05.10, finding 6 (low, wording): the doc of `eliminate` says of the row
    /// it eliminates through, the one with the largest |a_ik|, that it gives "the smallest
    /// quotient and the smallest ε". The quotient, yes. Not ε: on the step's own model
    /// (x₀ + x₁ + 0.25·x₂ + x₄ = 2.5 and 3·x₁ − x₃ = 0, the entry 2⁻⁵⁴ on x₁) row 1, which is
    /// taken, gives ε = 2⁻¹⁰⁸ / 3, and row 0 gives an exact quotient and ε = 0.
    @Test func theRowWithTheLargestCoefficientGivesTheSmallestEpsilon() {
        let (third, inf) = (1.0 / 3, Double.infinity)
        let lp = denseMIP(
            c: [1, 1, 1, 1, 1], rows: [[1, 1, 0.25, 0, 1], [0, 3, 0, -1, 0]], rl: [2.5, 0], ru: [2.5, 0],
            xl: [0, -inf, 0, 0, 0], xu: [10, inf, 10, 1e9, 10], integer: [0, 2])
        let structural: [(column: Int32, entry: Double, low: Double, error: Double)] =
            [(0, 1, 0, 0), (1, 0x1p-54, 0, 0), (2, 0.25, 0, 0), (3, third, 0, 0), (4, 1, 0, 0)]
        let logical: [(row: Int32, entry: Double, low: Double, error: Double)] = [(0, -1, 0, 0), (1, third, 0, 0)]
        /// The largest error of a row: ε times the largest coefficient of the eliminating row.
        func largestError(_ row: Tableau.Row?) -> Double {
            guard let row else { return .nan }
            return (row.structural.map(\.error) + row.logical.map(\.error)).max() ?? 0
        }
        // Row 1 is taken (3 against 1); with row 1 sideless, row 0.
        let throughRow1 = largestError(eliminated(lp, structural, logical: logical))
        let throughRow0 = largestError(eliminated(lp.withRowBounds(rl: [2.5, -inf], ru: [2.5, inf]), structural, logical: logical))
        #expect(throughRow0 == 0, "this holds today")
        #expect(throughRow1 <= throughRow0, "through the row taken the largest error is \(throughRow1)")
    }

    /// Review of CUT-05.10, finding 7 (low, wording): the doc of `Tableau.Row` says of an
    /// entry that `eliminate` has moved: "Its `low` is no longer 0 on a logical". It can be
    /// other than 0. It is 0 wherever −ρ_i + q̂ is a double: here q̂ = 2 on a logical that had
    /// no entry.
    @Test func theLowPartOfALogicalThatWasMovedIsNotZero() {
        let inf = Double.infinity
        let lp = denseMIP(c: [1, 1, 1], rows: [[1, 3, 0.5]], rl: [-inf], ru: [8], xl: [0, -inf, 0], xu: [5, inf, inf], integer: [])
        let moved = eliminated(lp, [(1, 6, 0, 0)])?.logical.first { $0.row == 0 }
        #expect(moved?.entry == 2, "this holds today")
        #expect(moved.map { $0.low != 0 } == true, "the logical has \(String(describing: moved))")
    }

    /// Review of CUT-05.10, finding 8 (low, wording), two of its three sentences. (The third,
    /// that `Tableau.quotientUpward` is +∞ where the quotient is the largest double and
    /// rounded down, did not hold: `aQuotientRoundedUpwardIsInfiniteOnlyWhereTheQuotientIs`
    /// of `CutTests`.)
    ///
    /// The doc of `Tableau.Row.structural`: "A column is absent only when its three numbers
    /// are 0: its exact coefficient is then 0 for this ρ". The column that `eliminate` takes
    /// out is absent, and its exact coefficient for the multiplier the row then has, ρ − q̂·e_i,
    /// is entry_k − q̂·a_ik, the remainder of the division: 2⁻⁵⁴ for 1 over 3.
    ///
    /// The doc of `eliminate`: "u = 2⁻¹⁰⁷⁴ where that remainder is not exact, 0 elsewhere". u
    /// is charged wherever the remainder is not certified, exact or not: 3·2⁻⁹⁶⁰ over 2⁹⁰ is
    /// 3·2⁻¹⁰⁵⁰, exactly, the remainder is 0, and ε is 2⁻¹⁰⁷⁴ all the same. Without it the
    /// logical would have the error 2⁻¹⁰⁷⁴ (its own product, below 2⁻⁹⁶⁸); it has twice that.
    @Test func theDocsOfTheEliminationOnAnAbsentColumnAndOnTheChargeOfU() {
        let (inf, tiny) = (Double.infinity, Double.leastNonzeroMagnitude)
        let lp = denseMIP(c: [1, 1, 1], rows: [[1, 3, 0.5]], rl: [-inf], ru: [8], xl: [0, -inf, 0], xu: [5, inf, inf], integer: [])
        let row = eliminated(lp, [(1, 1, 0, 0)])
        #expect(row.map { !$0.structural.contains { $0.column == 1 } } == true, "this holds today: x₁ is absent")
        let quotient = row?.logical.first { $0.row == 0 }?.entry ?? .nan
        #expect((1.0).addingProduct(-quotient, 3) == 0, "the exact coefficient of x₁ is \((1.0).addingProduct(-quotient, 3))")

        let large = denseMIP(c: [1, 1], rows: [[1, 0x1p90]], rl: [-inf], ru: [8], xl: [0, -inf], xu: [5, inf], integer: [])
        #expect((3 * 0x1p-960).addingProduct(-(3 * 0x1p-1050), 0x1p90) == 0, "this holds today: the division is exact")
        let onLogical = eliminated(large, [(1, 3 * 0x1p-960, 0, 0)])?.logical.first { $0.row == 0 }
        #expect(onLogical?.entry == 3 * 0x1p-1050, "this holds today")
        #expect(onLogical?.error == tiny, "the logical has the error \(String(describing: onLogical?.error))")
    }

    /// Review of CUT-05.10, finding 9 (low, a test): with the step the identity check of
    /// `aColumnWithoutABoundIsEliminatedExactly` became `abs(left.value + left.low) <= left.bound`,
    /// as if the low part were now compared. `leftSide` hands out a pair of
    /// `Tableau.renormalized`, whose low part is below half a step of its value: the double
    /// `value + low` is `value`, bit for bit, and the check is the one it was.
    @Test func addingTheLowPartOfARenormalizedPairChangesTheNumberCompared() {
        let pair = Tableau.renormalized(high: 1, low: 0x1p-60, error: 0)
        #expect(pair.low == 0x1p-60, "this holds today")
        #expect(pair.value + pair.low != pair.value)
    }

    // MARK: CUT-05.11 (`GomoryCuts.shifted`): two open choices, the author's

    /// CUT-05.11, a logical without a bound (the session: an open choice, not a defect: the
    /// refusal is valid and counted). The row sends every column without a finite bound to
    /// `eliminate`, which takes structural columns only, so a logical without a bound ends
    /// the row as `.unbounded`. Such a logical is that of a row with both sides infinite
    /// whose activity is not bounded either; it is always basic, and in the row of another
    /// basic column its entry is a 0 or the noise of the solve.
    ///
    /// Its entry can be taken out exactly, with no division: the logical of row i has the
    /// coefficient −ρ_i, and the multiplier ρ − ρ_i·e_i gives a row in which it is 0
    /// (`W3_logical_row` with q = ρ_i; `W3_entries` for the columns of row i, which move by
    /// −ρ_i·a_ij). That needs every column of row i to have a bound, as an elimination does.
    ///
    /// The model: x₀ integer in [0, 10] basic, x₁ and x₂ in [0, +∞) at lower; row 0,
    /// x₀ + x₁ = 2.5, fixed; row 1, x₁ − x₂, with no side, its logical basic. The row of x₀
    /// with the noise 2⁻⁵⁴ on the logical of row 1 is refused today with the column n + 1 = 4.
    /// Taken out, the noise goes to x₁ (0.5 + 2⁻⁵⁴) and x₂ (−2⁻⁵⁴), both at their bound 0, and
    /// the right-hand side stays 2.5.
    @Test func aNoiseEntryOnALogicalWithoutABoundDoesNotCostTheRow() {
        let inf = Double.infinity
        let lp = denseMIP(
            c: [1, 1, 1], rows: [[1, 1, 0], [0, 1, -1]], rl: [2.5, -inf], ru: [2.5, inf], xl: [0, 0, 0], xu: [10, inf, inf],
            integer: [0])
        let basis = Basis(status: [.basic, .atLower, .atLower, .fixed, .basic], basic: [0, 4])
        let row = Tableau.Row(
            structural: [(0, 1, 0, 0), (1, 0.5, 0, 0)], logical: [(0, -1, 0, 0), (1, 0x1p-54, 0, 0)], basicColumn: 0, value: 2.5)
        let result = GomoryCuts.shifted(row, lp: lp, basis: basis, x: [2.5, 0, 0])
        // Today: .failure(.unbounded(column: 4)).
        guard case .success(let shifted) = result else {
            Issue.record("the row is refused: \(result)")
            return
        }
        #expect(shifted.fraction == 0.5 && shifted.terms.map(\.column) == [0, 1, 2])
    }

    /// CUT-05.11, a column whose two bounds are equal (the session: an open choice). The row
    /// sends a column to the right-hand side alone, with no term, when its status is `.fixed`
    /// and its two bounds are equal. A column whose pair is equal under another status is a
    /// term with the range 0: its t is 0 at every feasible point, so the term says nothing,
    /// and it is a coefficient all the same for what follows to carry (CUT-05.13 drops it
    /// when it is small and it costs less than raising it; on a tie of the two costs, which
    /// is the case when the point sits on the bound, it is raised to the floor).
    ///
    /// The case that occurs: the logical of an equality row that is basic at its side (a
    /// degenerate basis). On the 70 solved problems of the suite's helpers, 9 of the 76
    /// logicals of equality rows are basic, the other 67 `.fixed`.
    ///
    /// The model: x₀ integer in [0, 10] basic, x₁ in [0, 10] at lower; row 0, x₀ + x₁ = 2.5,
    /// fixed; row 1, x₁ = 0 as a row, its logical basic. The row of x₀ with the noise 2⁻⁵⁴ on
    /// the logical of row 1 gives a term on it today (column 3, range 0).
    @Test func aColumnWhoseBoundsAreEqualHasNoTermWhateverItsStatus() throws {
        let lp = denseMIP(c: [1, 1], rows: [[1, 1], [0, 1]], rl: [2.5, 0], ru: [2.5, 0], xl: [0, 0], xu: [10, 10], integer: [0])
        let basis = Basis(status: [.basic, .atLower, .fixed, .basic], basic: [0, 3])
        let row = Tableau.Row(
            structural: [(0, 1, 0, 0), (1, 0.5, 0, 0)], logical: [(0, -1, 0, 0), (1, 0x1p-54, 0, 0)], basicColumn: 0, value: 2.5)
        let shifted = try GomoryCuts.shifted(row, lp: lp, basis: basis, x: [2.5, 0]).get()
        #expect(shifted.fraction == 0.5, "this holds today")
        // Today: [0, 1, 3], the last with the range 0.
        #expect(shifted.terms.map(\.column) == [0, 1])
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

    /// The reason a row was refused for; `nil` when it was shifted.
    private func reason(_ result: Result<GomoryCuts.Shifted, GomoryCuts.Refusal>) -> GomoryCuts.Refusal? {
        if case .failure(let reason) = result { return reason }
        return nil
    }

    /// Review of CUT-05.11, finding 7 (low, wording): the doc of `shifted` says of the third
    /// operation of the fraction, f₀ = fl(f − ⌊f⌋), that it "does nothing unless the low part
    /// took f out of [0, 1)". A right-hand side of −2⁻⁶⁰ has no low part, and taking off its
    /// floor already gives 1: the third operation is what brings it to 0. (The outcome,
    /// `.fraction`, is right.) What is true: it does nothing unless f is outside [0, 1) after
    /// the first two operations.
    @Test func withoutALowPartTheFractionIsInRangeAfterItsFirstOperation() {
        let high = -0x1p-60
        let aboveFloor = high - high.rounded(.down)
        #expect(aboveFloor < 1, "fl(high − ⌊high⌋) is \(aboveFloor)")
    }

    /// Review of CUT-05.11, finding 8 (low, wording), two doc sentences. (A third, on
    /// `Shifted.terms`, said that an integer column without a bound whose entry is an integer
    /// has no term; it holds only where the entry is exactly one, low part and error 0. The
    /// sentence was corrected with fix cycle 1 of the closing review, and
    /// `aRowThatCannotBeShiftedSaysWhy` and `everyColumnOfTheRowIsShifted` hold the behaviour.)
    ///
    /// `Shifted.Term.distance`: "0 for a column at the bound its status names, else its
    /// distance from `bound` at `x`". A column `.atLower` in (−∞, 5] is measured from 5, which
    /// its status does not name; at 0 its distance from 5 is 5, and the term says 0 (the row's
    /// words: 0 for a nonbasic column).
    ///
    /// `Refusal`: "A row is refused only where no cut can come of it". A fraction of 0.005 is
    /// refused by the range of `gomoryFraction`, which is a choice: a cut comes of any
    /// fraction in (0, 1).
    @Test func theDocsOfTheShiftOnADistanceAndOnARefusal() {
        let inf = Double.infinity
        let far = shiftOf([(0, 0.5, 0, 0), (1, 0.125, 0, 0)], xl: [-inf, 1], xu: [5, 1], status: [.atLower, .fixed], x: [0, 1])
        let term = (try? far.get())?.terms.first
        #expect(term?.bound == 5 && term?.atUpper == true, "this holds today")
        #expect(term?.distance == 5, "the distance is \(String(describing: term?.distance))")

        let small = shiftOf([(0, -0.005, 0, 0), (1, 0.5, 0, 0)], xl: [1, 0], xu: [1, 5], status: [.fixed, .atLower], x: [1, 0])
        #expect(reason(small) == nil, "the row is refused: \(String(describing: reason(small)))")
    }

    /// Review of CUT-05.11, finding 9 (low, the row; no LP data reaches it): the row says
    /// "`.failure(.notFinite)` for an entry, a low part, an error, a product or a sum that is
    /// not finite". Two sums escape it. The error of a term, |low| + error, is not looked at:
    /// here it overflows and the row is shifted, with a term whose error is +∞ (the next step
    /// refuses it). And an elimination that fails because its quotient overflows ends as
    /// `.unbounded`, the answer for a column that no row eliminates. Both refusals would be
    /// valid; it is the reason counted that differs.
    @Test func aSumThatIsNotFiniteIsRefusedAsNotFinite() {
        let (inf, greatest) = (Double.infinity, Double.greatestFiniteMagnitude)
        // x₀ in [0, 5] at its lower bound 0 with the entry (2¹⁰²³, 2⁹⁶⁹, greatest); x₁, fixed at 1,
        // gives the fraction.
        let overflowing = shiftOf(
            [(0, 0x1p1023, 0x1p969, greatest), (1, 0.375, 0, 0)], xl: [0, 1], xu: [5, 1], status: [.atLower, .fixed], x: [0, 1])
        #expect(reason(overflowing) == .notFinite, "the row has \(String(describing: reason(overflowing)))")
        // x₁ free with the entry 1e300, in a row where its coefficient is 1e-300.
        let steep = shiftOf(
            [(0, 0.375, 0, 0), (1, 1e300, 0, 0)], xl: [1, -inf], xu: [1, inf], status: [.fixed, .free], x: [1, 0],
            rows: [[0, 1e-300]])
        #expect(reason(steep) == .notFinite, "the row has \(String(describing: reason(steep)))")
    }

    // MARK: CUT-05.12, review (Opus 5.5 · high): finding 1

    /// Review of CUT-05.12, finding 1 (low, wording): the doc of `gomoryRow` of a whole row
    /// says of the one kind of term that is left out, "It is the basic column of the row
    /// itself, where that column is integer, is measured from an integral bound and has the
    /// coefficient 1 with no rounding." That is one instance, not the kind: any integer t
    /// whose entry is exactly an integer, with no low part and no error, is left out, a
    /// nonbasic one included (here x₁ with the entry 3), and so is an exact 0 on any column.
    /// And "An integer column measured from an integral bound whose coefficient is 1 exactly
    /// has no term" leaves out "with no low part and no error". The test reads the source.
    @Test func theDocOfTheCutOfARowSaysWhichTermsAreLeftOut() throws {
        let lp = denseMIP(
            c: [1, 1, 1], rows: [[1, 1, 1]], rl: [-.infinity], ru: [7], xl: [1, 0, 0], xu: [1, 10, 10], integer: [1])
        let row = Tableau.Row(
            structural: [(0, -0.3, 0, 0), (1, 3, 0, 0), (2, 0.5, 0, 0)], logical: [], basicColumn: 3, value: 0)
        let basis = Basis(status: [.fixed, .atLower, .atLower, .basic], basic: [3])
        let cut = try GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: [1, 0, 0]).get()
        #expect(cut.terms.map(\.column) == [2], "this holds today: the nonbasic x₁ is left out")

        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let text = try String(
            contentsOf: root.appendingPathComponent("Sources/ZTronLPBranchAndBound/Cuts/GomoryCuts.swift"), encoding: .utf8)
        let flat = text.replacingOccurrences(of: "\n    /// ", with: " ")
        #expect(flat.contains("**One kind of term is left out**"), "this holds today: the file is the one meant")
        #expect(!flat.contains("It is the basic column of the row itself, where that column is integer"))
        #expect(!flat.contains("whose coefficient is 1 exactly has no term;"))
    }

    // MARK: CUT-05.13, review (Opus 5.5 · high): findings 5 and 7

    /// The source of the cuts, with the doc comments' line breaks taken out.
    private func sourceOfTheCuts() throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let text = try String(
            contentsOf: root.appendingPathComponent("Sources/ZTronLPBranchAndBound/Cuts/GomoryCuts.swift"), encoding: .utf8)
        return text.replacingOccurrences(of: "\n    ///   ", with: " ").replacingOccurrences(of: "\n    /// ", with: " ")
    }

    /// Review of CUT-05.13, finding 5 (low, wording): the doc of `settleSmallTerms` says of a
    /// term whose range is 0, "It is the basic logical of an equality row. Its two costs
    /// below are both 0". That names one instance as the kind (any column whose pair of
    /// bounds is one point is in that case: here a structural column), and the costs are both
    /// 0 only at a distance of 0: with a distance, as a point that misses the bound by
    /// rounding has, dropping costs −γ·distance. The test reads the source.
    @Test func theDocOfTheSmallTermsOnARangeOfZero() throws {
        let column = GomoryCuts.Shifted.Term(
            column: 1, coefficient: 0, error: 0, bound: 3, atUpper: false, isInteger: false, isBasic: true, range: 0,
            distance: 0x1p-40)
        var large = column
        (large.column, large.range, large.distance) = (0, 10, 0)
        let settled = GomoryCuts.settleSmallTerms([(large, 1), (column, 0x1p-60)], structuralColumns: 2)
        #expect(settled.terms.map(\.column) == [0] && settled.dropped == 0, "this holds today: dropped, nothing taken off")
        let flat = try sourceOfTheCuts()
        #expect(flat.contains("static func settleSmallTerms("), "this holds today: the file is the one meant")
        #expect(!flat.contains("(It is the basic logical of an equality row."))
        #expect(!flat.contains("Its two costs below are both 0, and"))
    }

    /// Review of CUT-05.13, finding 7 (low, the row's wording): the doc of `Refusal` says "A
    /// row is refused only where no cut can come of it". A row that is `.trivial` by what its
    /// dropped terms take off has a valid cut left: the one with those terms raised. (That
    /// cut is never violated at the point of the LP: each term was dropped because that was
    /// the cheaper, so no cut that cuts the point off is lost.) The test reads the source.
    @Test func theDocOfARefusalOnARowMadeTrivialByItsDroppedTerms() throws {
        let flat = try sourceOfTheCuts()
        #expect(flat.contains("enum Refusal: Error, Hashable"), "this holds today: the file is the one meant")
        #expect(!flat.contains("A row is refused only where no cut can come of it"))
    }

    // MARK: CUT-05.13, fix cycle 1: found while building it

    /// Found while building fix cycle 1 of CUT-05.13 (the rule of the cycle: neither change may
    /// refuse a row that was accepted for a reason other than its fraction). `Tableau.wholeRow`
    /// sets to 0 the multiplier of every row whose logical is basic and is not the row's own
    /// column. A column whose entry the multiplier of the solve made exactly 0 then has the
    /// entry those components took away: where it has no bound and no row eliminates it, the
    /// row that was shifted before is refused as `.unbounded`. On the 13 netlib LPs and the
    /// 70 generated problems no row's refusal changed; the case is built by hand.
    ///
    /// The model, with the factorization of another matrix (the seam of
    /// `modelWithASolveThatIsOff`): x₀ integer in [0, 10] basic at 2.5, x₁ in [0, 10] basic at
    /// 0, x₂ integer in [0, 10] at lower, x₃ and x₄ free and nonbasic; row 0, x₀ + 0.25·x₂ = 2.5,
    /// fixed; row 1, x₁ + x₃ + x₄ ≤ 10, its logical basic; row 2, x₁ − x₃ − x₄ = 0, fixed. The
    /// factorization of [[1, −ε, −ε], [0, 1, 0], [0, 0, 1]] gives ρ = (1, ε, ε) for x₀, ε = 1e-12.
    /// With it x₃ and x₄ have ε − ε = 0, exactly, and no entry, and the row has a cut (f₀ =
    /// 0.5 + 1e-11). With ρ₁ at 0 each has −ε, and neither row 1 nor row 2 eliminates it: each
    /// holds the other free column.
    ///
    /// What should hold: the row of x₀ still has its cut.
    @Test func aMultiplierSetToZeroDoesNotGiveAColumnWithoutABoundAnEntry() throws {
        let epsilon = 1e-12
        let lp = denseMIP(
            c: [1, 1, 1, 1, 1], rows: [[1, 0, 0.25, 0, 0], [0, 1, 0, 1, 1], [0, 1, 0, -1, -1]], rl: [2.5, -.infinity, 0],
            ru: [2.5, 10, 0], xl: [0, 0, 0, -.infinity, -.infinity], xu: [10, 10, 10, .infinity, .infinity], integer: [0, 2])
        let other = denseMIP(
            c: [1, 1, 1], rows: [[1, -epsilon, -epsilon], [0, 1, 0], [0, 0, 1]], rl: [0, 0, 0], ru: [1, 1, 1], integer: [])
        let basis = Basis(status: [.basic, .basic, .atLower, .free, .free, .fixed, .basic, .fixed], basic: [0, 1, 6])
        var factorization = Simplex().makeFactorization(rows: 3)
        try factorization.refactor(basic: [0, 1, 2], lp: other)
        let point: [Double] = [2.5, 0, 0, 0, 0]
        let tableau = try Tableau(
            lp: lp, basis: basis, x: point, scaled: Scaler.scale(lp, mode: .none), factorization: factorization)
        try #require(tableau.rho(position: 0) == [1, epsilon, epsilon], "this holds today")
        let row = tableau.row(ofBasicColumn: 0)
        // Today: x₃ and x₄ have −ε, and the row is refused with the column 3.
        let result = GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: point)
        guard case .success(let cut) = result else {
            Issue.record("the row is refused: \(result); its structural entries \(row.structural)")
            return
        }
        #expect(cut.fraction > 0.5 && cut.fraction < 0.5 + 1e-10)
    }

    // MARK: CUT-05.14: a small coefficient is dropped or raised for whatever it costs (the author's, with the build)

    /// CUT-05.14, the owner's open choice (known before the build; the row's reading is
    /// built and nothing is repaired: "where one of the two bounds is infinite, the one that
    /// is left"). A coefficient below the floor, 2e-6 of the largest, on a column with no
    /// upper bound cannot be dropped and is raised to the floor about its lower bound. The
    /// raise costs `(floor − a)` times the distance of the column from that bound, with
    /// nothing to hold it. Here the coefficient is noise, 1e-16 of the largest, and the
    /// column is at 1e6 from 0: the cut is violated by 1 at the point, and after the cleaning
    /// its left side there is 2 against a right-hand side of 1. `clean` rejects it for its
    /// efficacy: a healthy cut is lost.
    ///
    /// What should hold: the cleaned cut of a healthy cut is still violated at the point.
    ///
    /// Measured on the 13 netlib LPs (the preview of
    /// `CutTests.theCostOfRaisingSmallTermsOnTheNetlibProblemsIsMeasured`, to nearest): of
    /// 620 cuts violated by 1, the rule leaves 322 with more than 99% of their violation
    /// and 562 with more than 50%, and 46 lose all of it; the 23,332 coefficients that can
    /// only be raised take 508.75 together. With such a coefficient left as it is the three
    /// counts are 540, 616 and 1.
    @Test func aNoiseCoefficientThatCanOnlyBeRaisedDoesNotCostTheCut() {
        // x₀ + 1e-16·x₁ ≥ 1 with x₀ in [0, 10] and x₁ in [0, +∞), at the point (0, 1e6).
        let lp = denseMIP(
            c: [0, 0], rows: [[1, 1]], rl: [-.infinity], ru: [.infinity], xl: [0, 0], xu: [10, .infinity], integer: [])
        let point: [Double] = [0, 1e6]
        let cut = Cut(columns: [0, 1], coefficients: [1, 1e-16], atLeast: 1, family: .gomory)
        #expect(cut.violation(at: point) > 0.99, "the cut is violated by 1 before the cleaning")
        let cleaned = cut.clean(against: lp, minEfficacy: Cuts.default.minEfficacy, at: point)
        #expect((cleaned?.violation(at: point) ?? -.infinity) > 0)
    }

    /// CUT-05.14, the other side of the same rule, found in the build (not repaired). A
    /// coefficient below the floor that can only be dropped, the bound a raise needs being
    /// infinite, is dropped for `|a|` times the distance of its column from the bound it is
    /// dropped at. Such a coefficient need not be noise: here it is 1e-6 of the largest, half
    /// the floor, on a column at 2e6 from its bound, and its term is worth 2 beside a
    /// right-hand side of 1. The cut is violated by 0.5 at the point; without the term it is
    /// x₀ ≥ 1, which the point satisfies, and `clean` rejects it for its efficacy.
    ///
    /// What should hold: the cleaned cut of a healthy cut is still violated at the point.
    ///
    /// Measured on the 13 netlib LPs (the same preview): the 5,313 coefficients that can
    /// only be dropped take 6.13 together; 80 of the 620 cuts lose more than 1% of their
    /// violation to them, and one loses all of it (scagr7, the row of column 69: 1.24). It
    /// is the one cut that is still lost when the coefficients that can only be raised are
    /// left as they are; with those that can only be dropped left as well, no cut loses
    /// anything.
    @Test func aSmallCoefficientThatCanOnlyBeDroppedDoesNotCostTheCut() {
        // x₀ − 1e-6·x₁ ≥ 1 with x₀ in [0, 10] and x₁ in [0, +∞), at the point (2.5, 2e6).
        let lp = denseMIP(
            c: [0, 0], rows: [[1, 1]], rl: [-.infinity], ru: [.infinity], xl: [0, 0], xu: [10, .infinity], integer: [])
        let point: [Double] = [2.5, 2e6]
        let cut = Cut(columns: [0, 1], coefficients: [1, -1e-6], atLeast: 1, family: .gomory)
        #expect(cut.violation(at: point) > 0.49, "the cut is violated by 0.5 before the cleaning")
        let cleaned = cut.clean(against: lp, minEfficacy: Cuts.default.minEfficacy, at: point)
        #expect((cleaned?.violation(at: point) ?? -.infinity) > 0)
    }

    /// CUT-05.14, the same rule with both bounds finite, found in the build (not repaired;
    /// low: it takes a range of 1e13, and no coefficient of the 83 measured problems loses a
    /// cut this way: on netlib every small coefficient has one infinite bound, and on the 70
    /// generated problems the cheaper way takes 2.8e-6 of a cut at most). The cheaper of the
    /// two ways is taken whatever it costs. Here the coefficient is 1e-13 of the largest on a
    /// column in [0, 1e13] at 1e6: a raise costs 2 and a drop 1, the cut is violated by 0.5,
    /// and the drop leaves x₀ ≥ (about) 0. (`CutTests.lowEfficacyRejects` has the same
    /// numbers, for the efficacy test that then rejects the cut.)
    ///
    /// What should hold: the cleaned cut of a healthy cut is still violated at the point.
    @Test func theCheaperWayOfASmallCoefficientDoesNotCostTheCut() {
        // x₀ + 1e-13·x₁ ≥ 1 with x₀ in [0, 1] and x₁ in [0, 1e13], at the point (0.5, 1e6).
        let lp = denseMIP(
            c: [0, 0], rows: [[1, 1]], rl: [-.infinity], ru: [.infinity], xl: [0, 0], xu: [1, 1e13], integer: [])
        let point: [Double] = [0.5, 1e6]
        let cut = Cut(columns: [0, 1], coefficients: [1, 1e-13], atLeast: 1, family: .gomory)
        #expect(cut.violation(at: point) > 0.49, "the cut is violated by 0.5 before the cleaning")
        let cleaned = cut.clean(against: lp, minEfficacy: Cuts.default.minEfficacy, at: point)
        #expect((cleaned?.violation(at: point) ?? -.infinity) > 0)
    }

    // MARK: CUT-05.14, review (Opus 5.5 · high): findings 5, 6, 7, 10 and 11

    /// Review of CUT-05.14, finding 5 (low: one double of strength). `Cut.loweredBound` steps
    /// one double down whenever the product a·bound is not a double, also where the rounded
    /// difference is already at or below the exact one. Over the reviewer's 236,954 cases
    /// none is above the exact value, 63.4% are the best double and 36.6% the one below it.
    /// On the row's own case, 1 − fl(1e-9)·10, the largest double not above the exact value is
    /// 0.99999999 (0.45 of a step below it, in exact fractions) and the function returns the
    /// double below that. The row first said that `lower` "falls by exactly fl(1e-9 × 10)":
    /// no double meets that, and the row is amended to what is built.
    ///
    /// What should hold: the largest double that is not above the exact value.
    @Test func theRightHandSideAfterADropIsTheLargestDoubleNotAboveTheExactOne() {
        #expect(Cut.loweredBound(1, dropping: 1e-9, at: 10) == 0.99999999)
    }

    /// Review of CUT-05.14, finding 6 (low: strength, never validity). A raise moves the
    /// right-hand side by two products, a·bound out and floor·bound in, each rounded down on
    /// its own: what is lost grows with |a·bound| and not with |(floor − a)·bound|. With the
    /// coefficient one double below the floor and the column raised about −1e10, the exact
    /// right-hand side is 1 − 4.235e-12 (the best double is 0x1.fffffffff6afdp-1, in exact
    /// fractions), and the code is about 2e-12 below it: half of the fall again. At −1e15
    /// the reviewer measures 2.0e-7, at −1e20 0.042.
    ///
    /// What should hold: the right-hand side is within the rounding of the one product
    /// (floor − a)·bound of the exact value.
    @Test func aRaiseLosesNoMoreThanTheRoundingOfWhatTheCoefficientGrewBy() throws {
        let floor = Cut.floorRatio
        let lp = denseMIP(
            c: [0, 0], rows: [[1, 1]], rl: [-.infinity], ru: [.infinity], xl: [0, -1e10], xu: [10, .infinity],
            integer: [])
        let cut = Cut(columns: [0, 1], coefficients: [1, floor.nextDown], atLeast: 1, family: .knapsackCover)
        let cleaned = try #require(cut.clean(against: lp, minEfficacy: -.infinity, at: [0, -1e10]))
        let best: Double = 0x1.fffffffff6afdp-1
        #expect(cleaned.coefficients == [1, floor] && cleaned.lower <= best, "this holds today: raised, never above")
        #expect(cleaned.lower >= best - 4 * best.ulp)
    }

    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let text = try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
        return text.replacingOccurrences(of: "\n    ///   ", with: " ").replacingOccurrences(of: "\n    /// ", with: " ")
    }

    /// Review of CUT-05.14, finding 7 (low, wording). Three sentences say how far apart the
    /// coefficients of a cleaned cut can be, and each is short of what the doubles do. The
    /// largest is 749,999 times the smallest where the largest is 749,999 steps of the
    /// smallest double: the floor is then 1.5 steps, rounded to 1, and a coefficient of one
    /// step is at the floor and stays. (Over normal magnitudes the reviewer measures at most
    /// 500000.0000252.) The docs say "at most 1 / `floorRatio`" (`Cut.clean`, part 2) and "a
    /// little more than 5e5" (`Cut.floorRatio`, `BranchAndBoundConstants.floorRatio`). The
    /// same doc of `clean` says of the dynamism test that "no cut is known to reach it": none
    /// can, the ratio being below 1e6 after the cleaning whatever the cut (the reviewer: every
    /// largest coefficient of up to 3e6 steps checked one by one, the rest by argument).
    ///
    /// What should hold: the docs say the ratio the code can leave, and that the dynamism
    /// test cannot be reached.
    @Test func theDocOfTheSpreadAfterTheCleaning() throws {
        let step = Double.leastNonzeroMagnitude
        let lp = denseMIP(
            c: [0, 0], rows: [[1, 1]], rl: [-.infinity], ru: [.infinity], xl: [0, 0], xu: [10, 10], integer: [])
        let cut = Cut(columns: [0, 1], coefficients: [749_999 * step, step], atLeast: step, family: .knapsackCover)
        let cleaned = try #require(cut.clean(against: lp, minEfficacy: -.infinity, at: [0, 0]))
        #expect(cleaned.coefficients == [749_999 * step, step], "this holds today: a ratio of 749,999 is left")
        #expect(1 / Cut.floorRatio < 500_001, "this holds today")
        let cuts = try source("Sources/ZTronLPBranchAndBound/Cuts/Cut.swift")
        let constants = try source("Sources/ZTronLPBranchAndBound/Constants.swift")
        #expect(cuts.contains("static let floorRatio") && constants.contains("static let floorRatio"), "the files meant")
        #expect(!cuts.contains("the ratio is at most 1 / `floorRatio`"))
        #expect(!cuts.contains("no cut is known to reach it"))
        #expect(!cuts.contains("a little more than 5e5 with the doubles"))
        #expect(!constants.contains("the largest coefficient is a little more than 5e5 times the smallest"))
    }

    /// Review of CUT-05.14, finding 10 (low there: the row's own rule, and the doc says so;
    /// the closing review of the group takes it with its finding 2, high, the rule of §6.7
    /// that is the owner's to choose). A
    /// raised coefficient is a term of the cut. One coefficient of 1 and 100 of 1e-15 on
    /// columns in [0, 1], every column at 0: a raise takes nothing at the point and a drop
    /// 1e-15, so all 100 are raised, the cut has 101 terms, one more than the support limit
    /// max(100, n / 2), and it is refused. The first rule dropped the 100 and returned
    /// x₀ ≥ 0.5 − 1e-13.
    ///
    /// What should hold: a cut that has a cleaning within the support limit is returned.
    @Test func coefficientsRaisedForNothingDoNotCostTheCutItsSupport() {
        let n = 101
        let zeros = [Double](repeating: 0, count: n), ones = [Double](repeating: 1, count: n)
        let lp = denseMIP(c: zeros, rows: [ones], rl: [-.infinity], ru: [.infinity], xl: zeros, xu: ones, integer: [])
        let cut = Cut(
            columns: (0..<n).map { Int32($0) }, coefficients: [1] + [Double](repeating: 1e-15, count: n - 1),
            atLeast: 0.5, family: .knapsackCover)
        #expect(cut.clean(against: lp, minEfficacy: -.infinity, at: zeros) != nil)
    }

    /// Review of CUT-05.14, finding 11 (low: magnitudes at the end of the range). Where both
    /// costs round to 0 the term is dropped as on a tie, although one way is the cheaper
    /// exactly: in the reviewer's runs about 0.13% of the cases, all at such magnitudes, and
    /// none where the computed costs were finite and not 0. Here x₁ is in [0, 1e-315] at
    /// 1e-321: the drop takes 1e-10·1e-315, the raise 2e-6·1e-321, a fiftieth of it.
    ///
    /// What should hold: the cheaper way is taken.
    @Test func theCheaperWayIsTakenWhereBothCostsRoundToZero() throws {
        let lp = denseMIP(
            c: [0, 0], rows: [[1, 1]], rl: [-.infinity], ru: [.infinity], xl: [0, 0], xu: [10, 1e-315], integer: [])
        let cut = Cut(columns: [0, 1], coefficients: [1, 1e-10], atLeast: 1, family: .knapsackCover)
        let cleaned = try #require(cut.clean(against: lp, minEfficacy: -.infinity, at: [0, 1e-321]))
        #expect(cleaned.columns == [0, 1])
    }

    // MARK: CUT-05.15, review (Opus 5.5 · high): findings 8 and 9

    /// Review of CUT-05.15, finding 8 (low, wording). The doc of `gomoryFraction` says of the
    /// rounding of `1 + value` that `shifted` "does not meet it: what it hands in lies in
    /// [0, 1), where the floor is 0 and the subtraction changes nothing". `shifted` can hand
    /// in exactly 1.0, and its own doc says so: a right-hand side of 3 − 1e-17, carried as
    /// (3, −1e-17), is −1e-17 once the floor of its high part is off, and 1.0 after the next
    /// operation. The floor of 1.0 is 1, the fraction 0, and the row is refused as
    /// `.fraction`: the outcome is right, the sentence is not.
    @Test func theDocOfTheFractionOnWhatTheShiftHandsIn() throws {
        let refused = shiftOf([(0, -3, 1e-17, 0)], xl: [1], xu: [10], status: [.atLower], x: [1])
        #expect(reason(refused) == .fraction && GomoryCuts.gomoryFraction(1.0) == nil, "this holds today")
        let cuts = try source("Sources/ZTronLPBranchAndBound/Cuts/GomoryCuts.swift")
        #expect(cuts.contains("static func gomoryFraction("), "the file meant")
        #expect(!cuts.contains("what it hands in lies in [0, 1), where the floor is 0 and the subtraction changes nothing"))
    }

    /// Review of CUT-05.15, finding 9 (low, wording, stale since that step). The doc of
    /// `BranchAndBoundConstants.smallestCertifiedProduct` says "Protects: a row's error from
    /// a remainder that rounded to 0". The row error left with the first design. What the
    /// constant protects now is every measured error that rests on a product's remainder:
    /// of an entry and of the right-hand side (`addProduct`), of a product or a quotient
    /// rounded upward, of an elimination.
    @Test func theDocOfTheSmallestCertifiedProductNamesWhatItProtectsNow() throws {
        let constants = try source("Sources/ZTronLPBranchAndBound/Constants.swift")
        #expect(constants.contains("static let smallestCertifiedProduct"), "the file meant")
        #expect(!constants.contains("Protects: a row's error from a remainder that rounded to 0"))
    }

    // MARK: - The closing review of group CUT-05 (Fable 5.2 · xhigh, 2026-12-12)
    // Report: verification/implementation/handoff/review-cut05-closing/report.md.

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

    /// Closing review, finding 3 (medium; the code, between the elimination and the
    /// multipliers set to 0). `eliminate` takes the row with the largest coefficient of the
    /// column and does not look at whether that row's logical is basic. That logical then has
    /// the quotient as its entry: a term on the basic logical of another row, which the row
    /// no longer has since fix cycle 1 of CUT-05.13, without a range, raised to the floor at
    /// the floor times its distance. Here the logical of row 2 is 5e6 from its only side and
    /// the cut is not violated at all; with 2 for the 5 the equality of row 1 is taken and
    /// the cut is violated by 1. Reviewer: 0 of the netlib cuts, 15 generated cuts on
    /// problems with large numbers where this is the largest loss.
    @Test func anEliminationLeavesNoTermOnTheBasicLogicalOfAnotherRow() throws {
        let lp = denseMIP(
            c: [1, 1, 1, 1, 1], rows: [[1, 1, 0.25, 0, 0], [0, 3, 0, -1, 0], [0, 5, 0, 0, 1]],
            rl: [2.5, 0, -.infinity], ru: [2.5, 0, 5e6], xl: [0, -.infinity, 0, 0, 0], xu: [10, .infinity, 10, 1e9, 10],
            integer: [0, 2])
        let basis = Basis(status: [.basic, .basic, .atLower, .atLower, .atLower, .fixed, .fixed, .basic], basic: [0, 1, 7])
        let x: [Double] = [2.5, 0, 0, 0, 0]
        let (row, result) = try cutOfTheRow(of: 0, lp: lp, basis: basis, at: x)
        try #require(row.logical.allSatisfy { $0.row != 2 }, "this holds today: the basic logical has no entry in the row")
        guard case .success(let cut) = result else {
            Issue.record("the row is refused: \(result)")
            return
        }
        // Today: a term on column 7 (the logical of row 2) at 1.33e-6, and a left side of 6.67.
        #expect(!cut.terms.contains { $0.column == 7 }, "the terms \(cut.terms)")
        #expect(violation(of: cut, lp: lp, at: x) >= 0.99)
    }

    /// Closing review, finding 4 (medium; the code and the specification). A term is an
    /// integer where its column is flagged and its bound is an integer. An integer column
    /// measured from a bound that is not an integer is taken as continuous, in its own row
    /// too, where it then has γ = 1/f₀ or 1/(1 − f₀) and takes the whole violation. Neither
    /// the doc of `bounds(of:)` nor row CUT-05.9 says that the caller rounds the bounds of
    /// integer columns first; `gomoryRow` reads the problem's by default. An integer column
    /// in [0.5, 10] is in [1, 10], and from 1 the row gives a cut violated by 1. Reviewer:
    /// 307 of 307 such generated cuts are not violated.
    @Test func anIntegerColumnWithABoundThatIsNotAnIntegerHasACutThatIsViolated() throws {
        // 2·x0 + x1 = 4.6: x0 an integer in [0.5, 10], basic at 2.3; x1 in [0, 10] at 0.
        let lp = denseMIP(c: [1, 1], rows: [[2, 1]], rl: [4.6], ru: [4.6], xl: [0.5, 0], xu: [10, 10], integer: [0])
        let x: [Double] = [2.3, 0]
        let (_, result) = try cutOfTheRow(of: 0, lp: lp, basis: Basis(status: [.basic, .atLower, .fixed], basic: [0]), at: x)
        guard case .success(let cut) = result else {
            Issue.record("the row is refused: \(result)")
            return
        }
        // Today: a term on x0 with γ = 1.25 and a left side of 2.25.
        #expect(!cut.terms.contains { $0.column == 0 }, "the terms \(cut.terms)")
        #expect(violation(of: cut, lp: lp, at: x) >= 0.99)
    }

    /// Closing review, finding 5 (medium; the code): a third variant of the two findings on
    /// a noise entry on a column without a bound. Here the column is a basic structural
    /// column whose exact entry is 0, and every row that holds it holds another column
    /// without a bound, so no row eliminates it and the row is refused as `.unbounded`. The
    /// reviewer's instance (seed 20261212, problem 2008): the row of x2 = −7.787 has
    /// 4.6e-18 on x4, and the only row of x4 holds the free x1 as well. 9 of 521 generated
    /// rows on plain problems with another free column; none on the netlib problems.
    @Test func aNoiseEntryOnABasicColumnWithoutABoundDoesNotCostTheRow() throws {
        let third = 0.3333333333333333
        let lp = denseMIP(
            c: [1, 1, 1, 1, 1],
            rows: [[1, -4, 0, 0, -0.6666666666666666], [3, 0, 1, -1, 0], [0, 2, 0, -third, 0], [3, -0.875, 0, 4, 0]],
            rl: [-13, -0.99, -3.333333333333333, 27.38501], ru: [-13, third, 10.666666666666668, .infinity],
            xl: [1, -.infinity, -.infinity, 4, -.infinity], xu: [4, .infinity, 9, 11, .infinity], integer: [0, 1, 2, 3, 4])
        let basis = Basis(
            status: [.atUpper, .basic, .basic, .basic, .basic, .fixed, .atLower, .atUpper, .atLower], basic: [1, 2, 3, 4])
        let x: [Double] = [4.0, 6.200432864864865, -7.787402810810811, 5.20259718918919, -11.702597189189193]
        let (row, result) = try cutOfTheRow(of: 2, lp: lp, basis: basis, at: x)
        try #require(
            row.structural.contains { $0.column == 4 && abs($0.entry) < 1e-15 && $0.entry != 0 },
            "this holds today: the row of x2 has the noise of the solve on x4, \(row.structural)")
        // Today: `.unbounded(column: 4)`.
        guard case .success(let cut) = result else {
            Issue.record("the row of x2 = −7.787 is refused: \(result)")
            return
        }
        #expect(violation(of: cut, lp: lp, at: x) >= 0.99)
    }

    /// Closing review, finding 6 (medium; the specification and the name of a test). With
    /// ranges of 1e15 a correctly factored basis does lose a row: the noise of the solve on
    /// another basic column, 1.2e-16, has γ = 5.9e-16 (the noise over 1 − f₀ = 0.2), and
    /// dropping it over the range 2e15 takes 1.19 off the right-hand side: `.trivial`. §6.5
    /// step 3 gives "0.2 on a range of 2e15", which is the figure for γ = 1.1e-16, and
    /// `aCorrectlyFactoredBasisKeepsItsCutsWhateverTheBounds` shows 1e15 on one model. The
    /// row can be off by that much for this ρ; a ρ without the noise has the cut. The
    /// reviewer's instance (seed 20261212, problem 1362, column 1); of 1,423 generated rows
    /// on problems with large numbers, 23 are refused as `.trivial`.
    @Test func aCorrectlyFactoredBasisKeepsItsCutWithRangesOf1e15() throws {
        let lp = denseMIP(
            c: [1, 1], rows: [[-2, -0.125], [-1.6666666666666667, 0]], rl: [-0.5, 0], ru: [-0.2399999999, 0],
            xl: [-1e15, -999999999999998], xu: [1000000000000000.2, 3], integer: [0, 1])
        let x: [Double] = [-0.0, 1.9199999992]
        let (row, result) = try cutOfTheRow(of: 1, lp: lp, basis: Basis(status: [.basic, .basic, .atUpper, .fixed], basic: [0, 1]), at: x)
        try #require(
            row.structural.contains { $0.column == 0 && abs($0.entry) < 1e-15 && $0.entry != 0 },
            "this holds today: the row of x1 has the noise of the solve on x0, \(row.structural)")
        // Today: `.trivial`.
        guard case .success(let cut) = result else {
            Issue.record("the row of x1 = 1.92 is refused: \(result)")
            return
        }
        #expect(violation(of: cut, lp: lp, at: x) >= 0.99)
    }

    /// Closing review, finding 8 (low; the code). Two refusals are declared and returned by
    /// nothing: `.continuousBasicColumn` and `.cleaned` wait for `gomoryCut` (CUT-06.3 and
    /// CUT-06.4), and the doc of `Refusal` does not say so. `Shifted.Term.isBasic` is written
    /// by the shift and read by no code of the product, only by tests.
    @Test func everyRefusalIsReturnedAndEveryFieldOfATermIsRead() throws {
        let cuts = try source("Sources/ZTronLPBranchAndBound/Cuts/GomoryCuts.swift")
        #expect(cuts.contains("case continuousBasicColumn") && cuts.contains("case cleaned"), "the file meant")
        #expect(cuts.contains(".failure(.continuousBasicColumn)"))
        #expect(cuts.contains(".failure(.cleaned)"))
        // The declaration and the one place that writes it.
        #expect(cuts.components(separatedBy: "isBasic").count - 1 > 2)
    }

    /// Closing review, finding 9 (low, wording). (a) The doc of `Tableau.rho` says that
    /// `row(ofBasicColumn:)` hands out what this ρ gives. Since fix cycle 1 of CUT-05.13 the
    /// row is the row of this ρ with the multiplier of every other basic logical at 0. (b) A
    /// comment of `theTextbookExampleGivesItsCut` still speaks of "the published cut": the
    /// first closing review (L-2) had the name changed and the comment stayed.
    @Test func theDocOfRhoAndACommentOfTheTextbookExample() throws {
        let tableau = try source("Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift")
        #expect(tableau.contains("func rho(position r: Int) -> [Double]"), "the file meant")
        #expect(!tableau.contains("hands out what this one gives on the basic columns as entries of the row"))
        let tests = try source("Tests/ZTronLPBranchAndBoundTests/CutTests.swift")
        #expect(tests.contains("func theTextbookExampleGivesItsCut"), "the file meant")
        #expect(!tests.contains("The published cut is"))
    }

    /// Found while verifying fix cycle 1 of the closing review, on problem 459 of the review's
    /// generated set (seed 20261212): the one row in 2,263 (the product's own factorization at
    /// the optimum) that had a cut violated by 0.99 or more before the row was scaled to its
    /// own column and is refused after it. Medium, with findings 5 and 6: the scaling is not
    /// what loses the cut.
    ///
    /// x₂, an integer in [−999999999999995, ∞), is basic at 480.0625. Its row has −2.8e-18 on
    /// x₄, a basic column without a bound whose exact entry is 0. `eliminate` removes that
    /// entry with row 3 (the one row of x₄ without another such column), which holds 20·x₂:
    /// the entry of x₂ moves by 5.55e-17, and on a column measured from −1e15 that moves β by
    /// 0.0555. The scaled row has exactly 1 on x₂, so the fraction goes from 0.0625 to 0.007
    /// and the row is refused as `.fraction`. Before the scaling the own entry was
    /// 1 + 5.55e-17 and the same elimination happened to cancel it.
    ///
    /// What should hold: the basis is correct and x₂ is 0.0625 from an integer, so its row
    /// has a cut with f₀ = 0.0625, violated by nearly 1 (as the row gave before the scaling).
    @Test func aNoiseEntryBesideAnOwnColumnWithAFarBoundDoesNotMoveTheFraction() throws {
        let lp = denseMIP(
            c: [0, 0, 0, 0, 0],
            rows: [
                [-0.00625, -4, 0, 3e-06, -4], [-0.00625, -4, 0, 3e-06, -3.999], [1, 0, 0, 0, 0],
                [200000, 0, 20, 5, -1],
            ],
            rl: [-19.9874955, -15.9852455, -2, -399894.75], ru: [.infinity, -10.4852455, -2, -399894.75],
            xl: [-4, -.infinity, -999999999999995, 1.25, -.infinity],
            xu: [.infinity, .infinity, .infinity, .infinity, .infinity], integer: [0, 1, 2])
        let basis = Basis(
            status: [.basic, .basic, .basic, .atLower, .basic, .atLower, .atUpper, .fixed, .fixed], basic: [0, 1, 2, 4])
        let x: [Double] = [-2, -9497.25000018855, 480.0625000000524, 1.25, 9502.250000001048]
        let (row, result) = try cutOfTheRow(of: 2, lp: lp, basis: basis, at: x)
        try #require(
            row.structural.contains { $0.column == 4 && abs($0.entry) < 1e-15 && $0.entry != 0 },
            "this holds today: x₄ has a noise entry, \(row.structural)")
        guard case .success(let cut) = result else {
            Issue.record("the row of x2 = 480.0625 is refused: \(result)")
            return
        }
        #expect(abs(cut.fraction - 0.0625) <= 1e-9 && violation(of: cut, lp: lp, at: x) >= 0.99, "\(cut)")
    }

    // MARK: CUT-06.1, review (Opus 5.5 · high): findings 4, 5 and 6

    /// A cut in shifted variables with these terms: (column, γ, at upper, bound).
    private func shiftedCut(_ terms: [(column: Int32, gamma: Double, atUpper: Bool, bound: Double)]) -> GomoryCuts.GomoryRow {
        GomoryCuts.GomoryRow(terms: terms, fraction: 0.5, valueError: 0, dropped: 0, basicColumn: 0)
    }

    /// Review of CUT-06.1, finding 4 (the reviewer: medium, the shape; the session: low while
    /// the one caller to come, `gomoryCut` of CUT-06.3, makes the value from `lp.n`).
    /// `substituteStructurals` takes as structural the terms whose column is below
    /// `coefficient.count`, and nothing in it checks that count against the problem: with one
    /// column too few a structural term is taken for a logical's and left out, without a
    /// trace. A term left out makes the cut stronger (γ ≥ 0 and t ≥ 0): the cut would be
    /// invalid. (`substituteLogicals` of CUT-06.2 traps on the count; this step alone does
    /// not.)
    ///
    /// What should hold: the term is not lost in silence. (A trap is an answer too, which a
    /// test of this kind cannot show: the test goes when the count is checked or stored.)
    @Test func aStructuralTermBeyondTheColumnsGivenIsNotLostInSilence() {
        var cut = GomoryCuts.Substitution(structuralColumns: 1)
        cut.substituteStructurals(of: shiftedCut([(1, 2, false, 3)]))
        #expect(cut.coefficient != [0] || cut.constant != 0, "2·t₁ is gone: \(cut)")
    }

    /// Review of CUT-06.1, finding 5 (low: it takes magnitudes of 2¹⁰²¹ and more, which
    /// `gomoryRow` hands out in no known case). An error of a `Substitution` that is not
    /// finite comes out as a NaN, not as +∞ (`Tableau.addProduct` says of its own: "+∞, never
    /// a NaN"), and `E > 0`, the test in the words of row CUT-06.4, is false for a NaN. And a
    /// finite coefficient can get one from finite terms: the two-sum of
    /// `Tableau.sumRemainder` overflows in an intermediate where the sum itself does not
    /// (CUT-05.7, finding 1), so the type's own contract, an error at least what the number
    /// is off by, is not met there, and the doc's "A γ or a bound that is not finite is
    /// carried" names one of two ways to an error that is not finite.
    ///
    /// What should hold: an error that is not known is +∞.
    @Test func anErrorOfASubstitutionThatIsNotKnownIsInfinite() throws {
        var carried = GomoryCuts.Substitution(structuralColumns: 1)
        carried.substituteStructurals(of: shiftedCut([(0, .infinity, false, 3)]))
        #expect(carried.coefficientError == [.infinity], "the error of the coefficient is \(carried.coefficientError)")
        #expect(carried.constantError == .infinity, "the error of the constant is \(carried.constantError)")

        var finite = GomoryCuts.Substitution(structuralColumns: 1)
        finite.substituteStructurals(
            of: shiftedCut([(0, 0x1.1d98a62559b1ep+1021, false, 0), (0, .greatestFiniteMagnitude, true, 0)]))
        try #require(finite.coefficient == [-0x1.b899d676a9938p+1023], "this holds today: the sum is finite")
        #expect(finite.coefficientError[0] >= 0, "the error of a finite coefficient is \(finite.coefficientError[0])")
    }

    /// Review of CUT-06.1, finding 6 (low, wording), three doc sentences. The test reads the
    /// sources.
    ///
    /// The doc of `Substitution`: "Both remainders are exact, so the bound is one". The
    /// remainder of a product is exact from 2⁻⁹⁶⁸ on only (the next sentence says so), and the
    /// remainder of a sum only where the two-sum does not overflow in an intermediate
    /// (`anErrorOfASubstitutionThatIsNotKnownIsInfinite`).
    ///
    /// The same doc: "A product below 2⁻⁹⁶⁸ has a remainder that proves nothing …: the
    /// smallest double is charged beside it." A product with a factor of 0 is below 2⁻⁹⁶⁸ and
    /// is not charged, rightly: the doc does not say it.
    ///
    /// The doc of `Tableau.sumRemainder`: "Not a number when `s` overflowed or an operand is
    /// not finite." Also for a finite s, where s − x overflows.
    @Test func theDocsOfASubstitutionOnItsRemaindersAndOfTheSumsRemainder() throws {
        let cuts = try sourceOfTheCuts()
        #expect(cuts.contains("struct Substitution: Sendable"), "this holds today: the file is the one meant")
        #expect(!cuts.contains("Both remainders are exact, so the bound is one;"))
        let charge = "has a remainder that proves nothing (`Tableau.smallestCertifiedProduct`): the smallest double is charged beside it."
        #expect(cuts.contains(charge), "this holds today: the sentence is there")
        #expect(cuts.contains(charge + " A product with a factor of 0") || cuts.contains("zero factor is not charged"))

        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let tableau = try String(
            contentsOf: root.appendingPathComponent("Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift"), encoding: .utf8
        ).replacingOccurrences(of: "\n    /// ", with: " ")
        #expect(tableau.contains("static func sumRemainder("), "this holds today: the file is the one meant")
        #expect(!tableau.contains("Not a number when `s` overflowed or an operand is not finite. static func sumRemainder(")
            && !tableau.contains("Not a number when `s` overflowed or an operand is not finite.\n    static func sumRemainder("))
    }

    // MARK: CUT-06.2, review (Opus 5.5 · high): findings 5, 6 and 7

    /// The source of `substituteLogicals`: its doc and its body, the doc's line breaks taken
    /// out.
    private func sourceOfTheLogicalsStep() throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let text = try String(
            contentsOf: root.appendingPathComponent("Sources/ZTronLPBranchAndBound/Cuts/GomoryCuts.swift"), encoding: .utf8)
        let start = try #require(text.range(of: "        /// §6.5 step 4 for the terms of `row` on logicals"))
        let from = text[start.lowerBound...]
        let end = try #require(from.range(of: "\n        }\n"))
        return from[..<end.upperBound].replacingOccurrences(of: "\n        /// ", with: " ")
    }

    /// Review of CUT-06.2, findings 5 and 6 (low), and the wording of finding 7 (low). The
    /// test reads the source.
    ///
    /// Finding 5: `gomoryRow` traps on a scaled problem; `substituteLogicals` does not, and
    /// its doc does not say which problem it wants ("the problem the row was taken from").
    /// Handed the scaled working copy it would expand the rows of the scaled matrix against
    /// the γ and the bounds of the unscaled space, a wrong cut in silence. (`gomoryCut` calls
    /// `gomoryRow` first, which traps: unreachable through it.)
    ///
    /// Finding 6: a term on a column at or beyond n + m traps on an index of the transpose,
    /// with no message; neither the doc nor a precondition says the columns are below n + m.
    ///
    /// Finding 7, wording: "Cost: O(Σ length of the rows of the terms)" leaves out the walk
    /// over every term of the row; "The problem is read for the coefficients of the row and
    /// for nothing else": `lp.n` is read too.
    @Test func theLogicalsStepSaysWhichProblemAndWhichColumnsItTakes() throws {
        let step = try sourceOfTheLogicalsStep()
        #expect(step.contains("mutating func substituteLogicals(of row: GomoryRow, lp: CompiledLP)"),
            "this holds today: the function is the one meant")
        #expect(step.contains("scaling") || step.contains("unscaled"), "finding 5: nothing says the problem is the unscaled one")
        #expect(step.contains("n + m") || step.contains("lp.m"), "finding 6: nothing says the columns are below n + m")
        #expect(!step.contains("Cost: O(Σ length of the rows of the terms)."), "finding 7: the walk over the terms is a cost too")
        #expect(!step.contains("The problem is read for the coefficients of the row and for nothing else."), "finding 7: `lp.n` is read")
    }

    /// Review of CUT-06.2, finding 7 (low), the part that is behaviour: since this step a
    /// coefficient that is not finite needs no γ or bound that is not finite (the type's doc
    /// names those alone): γ = 1e200 on a logical whose row has 1e200 overflows in the
    /// product, and the error of that coefficient is a NaN, not +∞ (the review of CUT-06.1,
    /// finding 5, for the same from a sum).
    ///
    /// What should hold: an error that is not known is +∞.
    @Test func aCoefficientThatOverflowsInAProductHasAnInfiniteError() throws {
        let lp = denseMIP(c: [1], rows: [[1e200]], rl: [-.infinity], ru: [.infinity], integer: [])
        var cut = GomoryCuts.Substitution(structuralColumns: 1)
        cut.substituteLogicals(of: shiftedCut([(1, 1e200, false, 0)]), lp: lp)
        try #require(cut.coefficient == [.infinity], "this holds today: the product overflows")
        #expect(cut.coefficientError == [.infinity], "the error of the coefficient is \(cut.coefficientError)")
    }

    // MARK: CUT-06.3, review (Opus 5.5 · high): findings 4, 6 and 7

    /// The source of `gomoryCut`: its doc and its body, the doc's line breaks taken out.
    private func sourceOfTheCutOfARow() throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let text = try String(
            contentsOf: root.appendingPathComponent("Sources/ZTronLPBranchAndBound/Cuts/GomoryCuts.swift"), encoding: .utf8)
        let start = try #require(text.range(of: "    /// The Gomory mixed-integer cut of one tableau row over the structural columns"))
        return text[start.lowerBound...].replacingOccurrences(of: "\n    ///   ", with: " ")
            .replacingOccurrences(of: "\n    /// ", with: " ")
    }

    /// Review of CUT-06.3, finding 4 (low, wording, in the doc and in the row of the
    /// specification): the reason given for `.continuousBasicColumn`, "`gomoryRow` assumes an
    /// integer basic column and cannot see the flag of a column that is not among its terms",
    /// is false. The basic column is in the row, `shifted` reads its flag like any other, and
    /// what `gomoryRow` hands out for a continuous basic column is a valid cut (x continuous
    /// in [0, 10] and basic, y integer at 0, the row x + y = 2.5: 2·t_x ≥ 1, x ≥ 0.5, true
    /// at y = 0, 1, 2). The reason to refuse is that such a cut is never violated at the LP
    /// point: the term of the basic column itself, measured from a bound, is worth at least 1
    /// there. The test reads the source.
    @Test func theReasonGivenForRefusingAContinuousBasicColumn() throws {
        let cut = try sourceOfTheCutOfARow()
        #expect(cut.contains("static func gomoryCut("), "this holds today: the function is the one meant")
        #expect(!cut.contains("assumes an integer basic column and cannot see"))
    }

    /// Review of CUT-06.3, findings 6 and 7 (low). The test reads the source.
    ///
    /// Finding 6, wording: "before any work" (with no flags handed in, `integerFlags(of:)`
    /// is built first, a pass over the matrix); no line on the cost (the dense arrays of the
    /// substitution, O(n) a cut, and the flags and bounds when none are handed in), and none
    /// telling a caller with many rows to hand in `bounds` and `integer` once, as
    /// `gomoryRow`'s doc does.
    ///
    /// Finding 7, the code against "Precondition: as `gomoryRow`": with flags handed in, a
    /// basic column flagged continuous is refused before `gomoryRow`'s trap on a scaled
    /// problem is reached, and flags of n entries trap on a bare index for a basic logical.
    @Test func theDocAndThePreconditionsOfTheCutOfARow() throws {
        let cut = try sourceOfTheCutOfARow()
        #expect(cut.contains("static func gomoryCut("), "this holds today: the function is the one meant")
        #expect(!cut.contains("integer, before any work"), "finding 6: the flags are built before the check")
        #expect(cut.contains("Cost:"), "finding 6: no line on the cost")
        let body = try #require(cut.range(of: "static func gomoryCut(")).lowerBound
        #expect(cut[body...].contains("lp.scaling == nil"), "finding 7: a scaled problem is not refused before the flag")
        #expect(cut[body...].contains("flags.count") || cut[body...].contains("integer.count"),
            "finding 7: the number of flags is not checked")
    }

    // MARK: CUT-06.2, review, finding 4, after the two fix cycles: what is still refused

    /// What fix cycle 1 of the free columns leaves, first part: the order and the row
    /// (measured by the session on the 3,000 generated problems: 7 of the 213 rows at the
    /// product's own optimum are still `.unbounded`, 47 at the other bases).
    /// `payFreeColumns` pays the free columns from the lowest index up and gives each the
    /// side it prefers (of the cut, then the larger entry); a row that holds a column
    /// already paid cannot be used again. Here x₃ has a row of its own (the first, an
    /// equality) and is paid through the second row, which it prefers and which holds x₁:
    /// x₁, exact until then, takes an error, and its only row holds x₃.
    ///
    /// Problem 860 of the generated ones, at the optimum of the product's simplex: x₁ and
    /// x₃ integer and free, x₀ + x₂ + 4x₃ = 7.75 and −9.05 ≤ −2x₁ − 0.1·x₂ + 0.7·x₃ ≤
    /// −6.2166…, the row of x₁ = 5.2.
    ///
    /// What should hold: the row has its cut, violated at the LP point by more than 0.99 and
    /// holding at every feasible point with x₁ and x₃ integer, far out along the free
    /// directions too. Fix cycle 2 (a ranking of the columns, built and not applied: it
    /// loses other cuts, `handoff/review-cut06-4/free-columns-fix2.md`) gives this cut,
    /// violated by 0.9999999755, by paying x₃ through its own row: each pay is
    /// `R10_free_column_paid_by_a_row` of `verification/lean/GomoryFreeColumn.lean`.
    @Test func aFreeColumnWithARowOfItsOwnDoesNotSpendTheRowOfAnother() throws {
        let rows: [[Double]] = [[1, 0, 1, 4], [0, -2, -0.1, 0.7000000000000001]]
        let (rl, ru): ([Double], [Double]) = ([7.75, -9.05], [7.75, -6.216666666666667])
        let (xl, xu): ([Double], [Double]) = (
            [-3.5, -.infinity, -3.5, -.infinity], [.infinity, .infinity, 2.25, .infinity])
        let lp = denseMIP(c: [0, 1, 0, 0], rows: rows, rl: rl, ru: ru, xl: xl, xu: xu, integer: [1, 3])
        let basis = Basis(status: [.atLower, .basic, .atUpper, .basic, .fixed, .atLower], basic: [1, 3])
        let point: [Double] = [-3.5, 5.2, 2.25, 2.25]
        let row = try Tableau(lp: lp, basis: basis, x: point).row(ofBasicColumn: 1)
        let shifted = GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: point)
        try #require((try? shifted.get()) != nil, "this holds today: the row is accepted, \(shifted)")
        let result = GomoryCuts.gomoryCut(fromRow: row, lp: lp, basis: basis, x: point, minEfficacy: 0)
        let cut = try #require(try? result.get(), "the row of x₁ has no cut: \(result)")
        #expect(cut.violation(at: point) > 0.99, "\(cut)")
        // Feasible points with x₁ and x₃ integer (checked in exact fractions by the session):
        // x₀ = 7.75 − x₂ − 4x₃, exact in doubles; the last ones are a million out along x₃.
        let feasible: [[Double]] = [
            [-2.5, 4, 2.25, 2], [-2.5, 5, 2.25, 2], [-3.5, 5, -0.75, 3], [3.25, 4, -3.5, 2], [3.25, 5, -3.5, 2],
            [7.75, 4, 0, 0], [15.25, 3, -3.5, -1], [15.25, 4, -3.5, -1], [33.5, 1, 2.25, -7], [46.75, 0, 1, -10],
            [169.75, -10, -2, -40], [4007.25, -346, 0.5, -1000], [4000007.75, -349996, 0, -1000000],
            [4000005.5, -349997, 2.25, -1000000], [4000005.5, -349996, 2.25, -1000000],
        ]
        for x in feasible {
            #expect(x[0] + x[2] + 4 * x[3] == 7.75 && x[0] >= -3.5 && x[2] >= -3.5 && x[2] <= 2.25, "\(x)")
            let second = -2 * x[1] - 0.1 * x[2] + 0.7000000000000001 * x[3]
            #expect(second >= rl[1] - 1e-9 && second <= ru[1] + 1e-9, "\(x): \(second)")
            #expect(cut.violation(at: x) <= 1e-9 * max(1, abs(x[3])), "\(x): \(cut)")
        }
    }

    /// What the two fix cycles leave, second part: a coefficient that is exact, tiny, and
    /// cannot be brought to 0. Problem 1295 of the generated ones, 5 columns and 4 rows, at
    /// the optimum of the product's simplex. x₂ and x₃ have no bound, x₃ is the integer
    /// column, and the row is its own. Before the pays x₂ carries 4.4e-16 with an error of
    /// 1.1e-16: a coefficient of known sign, far below the floor of the cleaning (2.3e-5
    /// here), which rejects a cut with a small coefficient on a free column. To reach 0 it
    /// needs a side that lowers it, and only the second and the third row offer one; both
    /// hold x₃, and they are the only rows of x₃. So (the agent of fix cycle 2, confirmed by
    /// the session's run of both cycles):
    /// - x₂ first, to 0 through a shared row: x₃ takes an error and has no row left. This is
    ///   fix cycle 1, in the checkout: `.unbounded(column: 3)`;
    /// - x₃ first, then x₂ through its own row (the first), which can only raise it: both
    ///   end exact, x₂ at 8.9e-16, and the cleaning refuses the cut. This is fix cycle 2:
    ///   `.cleaned`.
    ///
    /// No order of the pays as they are built gives this row its cut. The cut exists (the
    /// exact cut of the row is valid, and its coefficient on x₂ is 0 for exact multipliers).
    /// One way that is not proved and not built: a pay moves every other column of its row
    /// to one known side, by δ·σ·a with δ between two known numbers; kept as a shift and an
    /// error, in place of an error alone, x₃ can be paid downward far enough through a
    /// shared row that the coefficient of x₂ is known to be below 0, and x₂ then raised to 0
    /// by its own row (`R11_known_sign_reaches_zero`).
    ///
    /// What should hold: the row of x₃ has its cut, violated at the LP point by more than
    /// 0.99 and holding at every feasible point with x₃ integer.
    @Test func anExactTinyCoefficientOnAFreeColumnThatNoRowCanBringToZeroKeepsItsCut() throws {
        let rows: [[Double]] = [
            [-4, -1.5, -2, 0, -3], [-0.6666666666666666, -0.625, -3, -3, 2], [-1, 3, 4, 4, 0], [-0.125, 0.875, -3, 0, 4],
        ]
        let (rl, ru): ([Double], [Double]) = (
            [-.infinity, 11.770833333333332, -7.73999, -.infinity], [2.7600000001, 19.104166666666664, -4.25, .infinity])
        let (xl, xu): ([Double], [Double]) = (
            [-2.25, -.infinity, -.infinity, -.infinity, -0.5], [1.75, -1.5, .infinity, .infinity, 1000000000003.5])
        let lp = denseMIP(c: [0, 0, 0, 1, 0], rows: rows, rl: rl, ru: ru, xl: xl, xu: xu, integer: [3], sense: .maximize)
        let basis = Basis(
            status: [.atUpper, .atUpper, .basic, .basic, .basic, .atUpper, .atUpper, .atUpper, .basic], basic: [2, 3, 4, 8])
        let point: [Double] = [1.75, -1.5, -19.380000000049996, 19.880000000049996, 10.416666666666666]
        let row = try Tableau(lp: lp, basis: basis, x: point).row(ofBasicColumn: 3)
        let shifted = GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: point)
        try #require((try? shifted.get()) != nil, "this holds today: the row is accepted, \(shifted)")
        let result = GomoryCuts.gomoryCut(fromRow: row, lp: lp, basis: basis, x: point, minEfficacy: 0)
        let cut = try #require(try? result.get(), "the row of x₃ has no cut: \(result)")
        #expect(cut.violation(at: point) > 0.99, "\(cut)")
        // Feasible points with x₃ integer (checked in exact fractions by the session; the
        // first is 1/100 of a row away from the LP point's corner, the third is on a row).
        let feasible: [[Double]] = [
            [1.75, -1.5, -18.5, 19, 10.4], [1.75, -1.5, -18.5, 19, 10], [-2.25, -1.5, 17.125, -18, 5],
            [1.75, -5, -11.375, 14, 10], [-2, -1.5, 57.75, -59, 5], [1.75, -5, 12.5, -10, 10], [0, -40, 77.875, -49, 40],
            [1, -3, 36, -35, 10], [1, -5, 14.625, -12, 10], [1.75, -3, 1, 0, 10], [1.75, -40, -1.375, 30, 40],
            [0.5, -3, -13.875, 15, 10], [1, -40, -27.375, 56, 40], [-2, -3, 0, 0, 5], [-2.25, -1.5, 31.75, -33, 5],
            [1.75, -40, 61, -32, 40],
        ]
        for x in feasible {
            for i in 0..<3 {
                let activity = zip(rows[i], x).reduce(0.0) { $0 + $1.0 * $1.1 }
                #expect(activity >= rl[i] - 1e-9 && activity <= ru[i] + 1e-9, "row \(i) at \(x): \(activity)")
            }
            #expect(zip(x, zip(xl, xu)).allSatisfy { $0 >= $1.0 && $0 <= $1.1 }, "\(x)")
            #expect(cut.violation(at: x) <= 1e-9, "\(x): \(cut)")
        }
    }

    // MARK: CUT-06.4, review (Opus 5.5 · high): the findings that are open

    /// What `gomoryCut` does after the substitution, on a substitution built by hand:
    /// `weakenedCut`, then the cleaning at `x` against the bounds, `minEfficacy` 0.
    private func finished(
        _ coefficients: [Double], errors: [Double], lower: [Double], upper: [Double], at x: [Double],
        row: GomoryCuts.GomoryRow? = nil
    ) throws -> (weakened: Result<Cut, GomoryCuts.Refusal>, cleaned: Cut?) {
        let n = coefficients.count
        var substitution = GomoryCuts.Substitution(structuralColumns: n)
        (substitution.coefficient, substitution.coefficientError) = (coefficients, errors)
        let weakened = GomoryCuts.weakenedCut(
            of: substitution, row: row ?? shiftedCut([]), bounds: GomoryCuts.Bounds(lower: lower, upper: upper))
        let lp = denseMIP(
            c: [Double](repeating: 1, count: n), rows: [[Double](repeating: 1, count: n)], rl: [-.infinity],
            ru: [.infinity], xl: lower, xu: upper, integer: [])
        let cleaned = (try? weakened.get())?.clean(against: lp, minEfficacy: 0, at: x, lower: lower, upper: upper)
        return (weakened, cleaned)
    }

    /// Review of CUT-06.4, finding 1 (medium, strength: the two steps together). A column
    /// whose coefficient cancelled to 0 and that carries an error E is a term ±E after
    /// `weakenedCut` (before CUT-06.4 it was left out). On a column with one bound the
    /// cleaning cannot drop it and raises it to `Cut.floorRatio` times the largest
    /// coefficient: the price of the error is E·x*, 2.8e-11 here, the price of the raise is
    /// 2e-6·x*, 2 here, and the cut is lost.
    ///
    /// What should hold: an error of 2⁻⁵⁵ costs what it measures.
    @Test func aTermThatIsARoundingErrorOnlyCostsTheErrorAndNotTheFloor() throws {
        // x₀ + (0 ± 2⁻⁵⁵)·x₁ ≥ 1, x₀ in [0, 10], x₁ in [0, ∞), at the point (0, 1e6).
        let point: [Double] = [0, 1e6]
        let (weakened, cleaned) = try finished([1, 0], errors: [0, 0x1p-55], lower: [0, 0], upper: [10, .infinity], at: point)
        let before = try weakened.get()
        try #require(before.violation(at: point) > 0.99, "this holds today: \(before)")
        let cut = try #require(cleaned, "the cleaning rejects the cut: its term on x₁ was raised from 2⁻⁵⁵ to the floor")
        #expect(cut.violation(at: point) > 0.99, "\(cut)")
    }

    /// The same finding at its measured size, on the 13 netlib LPs (every structural
    /// column flagged integer, each at its optimum, `minEfficacy` 0): of 72,840 columns of
    /// the 620 cuts before the cleaning, 895 are an error only (the computed coefficient is
    /// within its error of 0), all on columns with a lower bound only, in 253 cuts. Were
    /// they 0, 4 cuts that are lost now would be kept and 42 would be violated by 0.01 more
    /// (7 by 0.1 more); the count of cuts violated by more than 0.99 would be 249, not 225.
    /// Medium: the dense cuts (219) and the 28,513 coefficients below the floor that are
    /// not an error only are what the rule of §6.7 itself costs.
    ///
    /// What should hold: no cut is lost, and none is weakened by 0.01, for terms that are a
    /// rounding error only.
    @Test func theErrorOnlyTermsOfTheNetlibCutsCostNoCut() async throws {
        var (lost, weakenedBy, errorOnly) = (0, 0, 0)
        for instance in ReferenceValues.netlib {
            let lp = try NetlibFixtures.load(instance.name)
            let analysis = try await Simplex(presolve: false).solve(lp)
            let x = try #require(analysis.primal, "\(instance.name)")
            let (basis, n) = (analysis.basis, lp.n)
            let tableau = try Tableau(lp: lp, basis: basis, x: x)
            let bounds = GomoryCuts.bounds(of: lp)
            var flags = GomoryCuts.integerFlags(of: lp)
            for j in 0..<n { flags[j] = true }
            let (xl, xu) = (Array(bounds.lower[..<n]), Array(bounds.upper[..<n]))
            for column in tableau.basic where Int(column) < n {
                let row = tableau.row(ofBasicColumn: Int(column))
                guard let gomory = try? GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: x, bounds: bounds, integer: flags).get()
                else { continue }
                var substitution = GomoryCuts.Substitution(structuralColumns: n)
                substitution.substituteStructurals(of: gomory)
                substitution.substituteLogicals(of: gomory, lp: lp)
                var without = substitution
                for k in substitution.columns.map({ Int($0) })
                where substitution.coefficientError[k] != 0 && abs(substitution.coefficient[k]) <= substitution.coefficientError[k] {
                    errorOnly += 1
                    (without.coefficient[k], without.coefficientError[k]) = (0, 0)
                }
                func cleaned(_ s: GomoryCuts.Substitution) -> Cut? {
                    (try? GomoryCuts.weakenedCut(of: s, row: gomory, bounds: bounds).get())?
                        .clean(against: lp, minEfficacy: 0, at: x, lower: xl, upper: xu)
                }
                switch (cleaned(substitution), cleaned(without)) {
                case (nil, .some): lost += 1
                case (.some(let now), .some(let then)) where then.violation(at: x) - now.violation(at: x) > 0.01: weakenedBy += 1
                default: break
                }
            }
        }
        try #require(errorOnly == 895, "the measurement moved: \(errorOnly) columns that are an error only")
        #expect(lost == 0, "\(lost) cuts are lost to terms that are a rounding error only")
        #expect(weakenedBy == 0, "\(weakenedBy) cuts lose more than 0.01 of their violation to such terms")
    }

    /// Review of CUT-06.4, finding 2 (medium, strength; the row's own rule): where both
    /// bounds of a column are finite the lower one is taken, whatever it costs. On
    /// [−1e9, 0] with E = 2⁻³⁰ the move upward takes 2·E·1e9 = 1.86 off the right-hand side
    /// where the move downward takes nothing; and the cleaning then drops a small
    /// coefficient at the upper bound for nothing, after the move upward was paid for.
    /// Valid either way (`F4c_all_columns_rounded` takes a move per column).
    ///
    /// What should hold: the side that costs less is taken, the lower one on a tie. The
    /// row of the specification says "the lower bound where both are finite", so this is a
    /// choice for the owner: a switch is offered, not built.
    @Test func whereBothBoundsAreFiniteTheSideThatCostsLessIsTaken() throws {
        let wide = try finished([0.5], errors: [0x1p-30], lower: [-1e9], upper: [0], at: [0]).weakened.get()
        #expect(wide.coefficients == [0.5 - 0x1p-30] && wide.lower == 1, "\(wide)")
        // Beside a coefficient 1 on [0, 10]: 1e-8 ± 1e-12 on [−1e9, 0] is charged 2e-3 for
        // its move upward, and then dropped at 0 by the cleaning.
        let (_, cleaned) = try finished([1, 1e-8], errors: [0, 1e-12], lower: [0, -1e9], upper: [10, 0], at: [0, 0])
        let cut = try #require(cleaned)
        #expect(cut.columns == [0] && cut.lower > 1 - 1e-6, "\(cut)")
    }

    /// Review of CUT-06.4, finding 6 (low; not reachable through `gomoryRow`, which hands out
    /// `dropped` ≥ 0): only the sum `relaxation` is tested for being below 0, so that a
    /// `dropped` below 0 beside a larger `valueError` passes, and the right-hand side is
    /// 1e-9 above what the row measured.
    ///
    /// What should hold: a number of the row below 0 bounds nothing and is `.notFinite`,
    /// as the doc says of an error.
    @Test func aDroppedBelowZeroBesideALargerValueErrorIsRefused() throws {
        let row = GomoryCuts.GomoryRow(terms: [], fraction: 0.25, valueError: 9e-9, dropped: -1e-9, basicColumn: 0)
        let result = try finished([0.5], errors: [0], lower: [0], upper: [1], at: [0], row: row).weakened
        guard case .failure(.notFinite) = result else {
            Issue.record("a row with dropped −1e-9 is taken: \(result)")
            return
        }
    }

    /// Review of CUT-06.4, finding 7 (low): the doc of `weakenedCut` says a number that is
    /// not finite is `.notFinite` "on a free column too, before `.unbounded`". That holds
    /// within one column. Across columns the first one in ascending order decides: a free
    /// column with a finite error before a column whose error is not a number is
    /// `.unbounded`.
    ///
    /// What should hold: what the doc says, or a doc that says what the code does.
    @Test func aNumberThatIsNotFiniteIsRefusedAsThatWhicheverColumnComesFirst() throws {
        let result = try finished(
            [0.5, 0.5], errors: [0x1p-30, .nan], lower: [-.infinity, 0], upper: [.infinity, 1], at: [0, 0]
        ).weakened
        guard case .failure(.notFinite) = result else {
            Issue.record("a free column 0 with an error and an error that is not a number on column 1: \(result)")
            return
        }
    }

    /// Review of CUT-06.4, findings 5 and 7 (low, wording and contract), with finding 8 of
    /// the review of CUT-06.3 (the part on the doc of `Refusal.unbounded` is settled by fix
    /// cycle 1 of the free columns and pinned in `CutTests+ReviewGaps.swift`):
    /// - the doc of `gomoryCut` gives the bounds of a node a meaning ("the cut of a node's
    ///   bounds is not a cut of the whole tree"), while `bounds(of:)` and the assumptions of
    ///   `shifted` say the bounds are "not a node's", as the caller's promise. The
    ///   mathematics holds within whatever bounds are handed in; CUT-07.2 needs one reading;
    /// - a cut without a column and with a right-hand side above 0 says that no point lies
    ///   within the bounds. The cleaning returns `nil` for it and `gomoryCut` reports
    ///   `.cleaned`, as for a cut that is too dense: the doc of `.cleaned` does not say so.
    @Test func theDocsOnANodesBoundsAndOnAnEmptyCut() throws {
        let text = try source("Sources/ZTronLPBranchAndBound/Cuts/GomoryCuts.swift")
            .replacingOccurrences(of: "\n        /// ", with: " ").replacingOccurrences(of: "\n    /// ", with: " ")
        let givesANodeAMeaning = text.contains("the cut of a node's bounds")
        let forbidsANode = text.contains("not a node's")
        #expect(!(givesANodeAMeaning && forbidsANode), "a node's bounds are given a meaning in one doc and forbidden in two others")

        let cleaned = try #require(text.range(of: "case cleaned"))
        let cleanedDoc = text[..<cleaned.lowerBound].suffix(400)
        let ofCleaned = cleanedDoc[(try #require(cleanedDoc.range(of: "case continuousBasicColumn", options: .backwards))).upperBound...]
        #expect(
            ofCleaned.contains("no column") || ofCleaned.contains("infeasib"),
            "the doc of `.cleaned` does not say that a cut without a column, a proof of infeasibility, is among them: \(ofCleaned)")
        // What happens to such a cut, as `gomoryCut` composes the two steps: this holds today.
        var empty = GomoryCuts.Substitution(structuralColumns: 1)
        empty.constant = 2
        let proof = try GomoryCuts.weakenedCut(
            of: empty, row: shiftedCut([]), bounds: GomoryCuts.Bounds(lower: [0], upper: [1])
        ).get()
        try #require(proof.columns.isEmpty && proof.lower == 3)
        let lp = denseMIP(c: [1], rows: [[1]], rl: [-.infinity], ru: [.infinity], xu: [1], integer: [])
        #expect(proof.clean(against: lp, minEfficacy: 0, at: [0]) == nil, "this holds today")
    }

    // MARK: - The closing review of group CUT-06 (Fable 5.2 · xhigh, 2026-12-12)
    // Report: verification/implementation/handoff/review-cut06-closing/report.md. No cut of
    // the group was found invalid (52,366 finished cuts of the reviewer's own generator hold
    // in exact arithmetic). The tests below are its open findings; its test gaps are closed
    // in `CutTests+ReviewGaps.swift`. Findings 1 (repaired by its fix cycle 1), 9 (proved:
    // `verification/lean/GomoryChain.lean`) and 11 (the two sentences corrected) are settled:
    // their tests, unchanged, are green in `CutTests+ReviewGaps.swift`.

    /// Finding 2 (high: what the two failing tests above leave unsaid; the finding is the
    /// free-column finding of the review of CUT-06.2, which has had its two fix cycles). On
    /// the reviewer's problems, where free columns share rows, 112 of 2,387 accepted
    /// candidate rows at the product's optimum are `.unbounded` (4.7%), not "7 of 213". 79 of
    /// the 112 have a cut under another order of the columns or with a row that holds no
    /// other unpaid free column first: the class of
    /// `aFreeColumnWithARowOfItsOwnDoesNotSpendTheRowOfAnother`. The other 33 (235 of 841
    /// over all bases) have **no order of single pays at all**, and in 226 of the 235 the
    /// sided rows have full column rank on the free columns: a combination of rows could
    /// pay. No test stated that class, and the sentence of §6.5 step 4 "rejected only where
    /// no row is left to pay with" was false of it (corrected with this test).
    ///
    /// The reviewer's problem 48: six columns, two rows, x₀ integer and free, x₅ free; both
    /// rows hold both free columns, so whichever is paid first takes the only rows of the
    /// other. The two rows together determine x₀ and x₅.
    ///
    /// What should hold: the row of x₀ = −25.386… has its cut, violated at the LP point and
    /// holding at every feasible point with x₀ integer. A repair the reviewer reasons to be
    /// sound, not proved in Lean and not built: one joint pay of the free columns with the
    /// targets ĉ + Mᵀμ, μ ≥ |M⁻ᵀ|·E componentwise, rounded outward.
    @Test func freeColumnsThatOnlyTwoRowsTogetherCanPayKeepTheirCut() throws {
        let rows: [[Double]] = [
            [-1.7000000000000002, -5, 0, 0.1, 0, -0.30000000000000004],
            [1.8571428571428572, -1.7000000000000002, 1.8571428571428572, -1.7000000000000002, 0, 0.30000000000000004],
        ]
        let (rl, ru): ([Double], [Double]) = (
            [-3.8700000000000014, 13.404285714285715], [3.1299999999999986, 13.404285714285715])
        let (xl, xu): ([Double], [Double]) = (
            [-.infinity, -4.75, -4.75, 1.5499999999999998, -4, -.infinity], [.infinity, 2.5, .infinity, .infinity, -4, .infinity])
        let lp = denseMIP(c: [1, 0, 0, 0, 0, 0], rows: rows, rl: rl, ru: ru, xl: xl, xu: xu, integer: [0], sense: .maximize)
        let basis = Basis(status: [.basic, .atLower, .atLower, .atLower, .fixed, .basic, .atUpper, .fixed], basic: [0, 5])
        let point: [Double] = [-25.386363636363672, -4.75, -4.75, 1.5499999999999998, -4, 213.1060606060608]
        let row = try Tableau(lp: lp, basis: basis, x: point).row(ofBasicColumn: 0)
        let shifted = GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: point)
        try #require((try? shifted.get()) != nil, "this holds today: the row is accepted, \(shifted)")
        let result = GomoryCuts.gomoryCut(fromRow: row, lp: lp, basis: basis, x: point, minEfficacy: 0)
        let cut = try #require(try? result.get(), "the row of x₀ has no cut: \(result)")
        #expect(cut.violation(at: point) > 0, "\(cut)")
        // Feasible points with x₀ integer: x₁ to x₃ chosen within their bounds, x₀ the least,
        // a middle and the greatest integer the first row allows, x₅ from the equality row in
        // exact fractions and rounded to a double (the session; the second row is then met
        // to 6e-14, the first with a margin of 0.03 or more).
        let feasible: [[Double]] = [
            [-69, -4.75, -4.75, 1.5499999999999998, -4, 483.095238095238],
            [-48, -4.75, -4.75, 1.5499999999999998, -4, 353.0952380952381],
            [-26, -4.75, -4.75, 1.5499999999999998, -4, 216.90476190476187],
            [240, 2.5, -4.75, 1.5499999999999998, -4, -1388.6785714285713],
            [261, 2.5, -4.75, 1.5499999999999998, -4, -1518.6785714285713],
            [283, 2.5, -4.75, 1.5499999999999998, -4, -1654.8690476190475],
            [82, 0, 0, 2, -4, -451.60476190476186], [103, 0, 0, 2, -4, -581.6047619047619],
            [125, 0, 0, 2, -4, -717.795238095238],
            [-244, -4.75, 10, 1.5499999999999998, -4, 1475.1190476190475],
            [-222, -4.75, 10, 1.5499999999999998, -4, 1338.9285714285713],
            [-200, -4.75, 10, 1.5499999999999998, -4, 1202.7380952380952],
            [641, 2.5, 3, 50, -4, -3644.485714285714], [663, 2.5, 3, 50, -4, -3780.67619047619],
            [685, 2.5, 3, 50, -4, -3916.8666666666663],
        ]
        for x in feasible {
            let activity = rows.map { zip($0, x).reduce(0) { $0 + $1.0 * $1.1 } }
            #expect(activity[0] >= rl[0] && activity[0] <= ru[0] && abs(activity[1] - rl[1]) <= 1e-9, "\(x): \(activity)")
            #expect((0..<6).allSatisfy { x[$0] >= xl[$0] && x[$0] <= xu[$0] }, "\(x)")
            #expect(cut.violation(at: x) <= 1e-7, "\(x): \(cut)")
        }
    }

    /// Finding 3 (medium, the code: the seam of the two floors). `payFreeColumns` decides
    /// "small" by |ĉ| + E against `Cut.floorRatio` times the largest coefficient **before**
    /// any change; `Cut.clean` decides by the stored coefficient against the floor of the
    /// **weakened** cut, after the largest coefficient has moved outward by its error. A
    /// coefficient on a free column that is exactly at the first floor is below the second
    /// by one step of the largest, and the cut is lost (measured by the reviewer: 39 of 754
    /// `.cleaned` rows had a free column not small for the pay and small for the cleaning).
    ///
    /// Here the second coefficient is exactly `floorRatio` times the first, the first has an
    /// error of 6.5e-11 and a lower bound, the second column is free and exact. The pay
    /// changes nothing, the weakening moves the first to 3750000.000000002, and the
    /// cleaning finds the second below its floor on a column without a bound.
    ///
    /// What should hold: the cut is kept (or the column is brought to 0 by a row).
    @Test func aCoefficientAtTheFloorOnAFreeColumnIsNotLostToTheRoundingOfTheLargest() throws {
        let lp = denseMIP(
            c: [0, 0], rows: [[1, 1]], rl: [-.infinity], ru: [.infinity], xl: [0, -.infinity], xu: [.infinity, .infinity],
            integer: [0])
        let bounds = GomoryCuts.bounds(of: lp)
        var substitution = GomoryCuts.Substitution(structuralColumns: 2)
        substitution.coefficient = [3750000.0000000014, -(Cut.floorRatio * 3750000.0000000014)]
        substitution.coefficientError = [6.471623237302992e-11, 0]
        try #require(substitution.coefficient[1] == -7.500000000000003, "this holds today: exactly at the floor")
        #expect(substitution.payFreeColumns(of: shiftedCut([]), lp: lp, bounds: bounds) == nil, "this holds today")
        let weakened = try GomoryCuts.weakenedCut(of: substitution, row: shiftedCut([]), bounds: bounds).get()
        #expect(weakened.coefficients == [3750000.000000002, -7.500000000000003], "this holds today: \(weakened)")
        let cleaned = weakened.clean(against: lp, minEfficacy: -.infinity, at: [0, 0])
        #expect(cleaned != nil, "the cut is lost to one step of the floor")
    }

    /// Finding 7 (medium, design; for the round of CUT-07 and the sweep). `.cleaned` hides
    /// six causes: a small coefficient on a free column, a right-hand side of −∞, a cut
    /// without a column, the dynamism, the support, the efficacy before or after the
    /// relaxation. On the reviewer's problems the first is nearly all of them, on the netlib
    /// problems 219 of 232 are the support. `.unbounded(column:)` has two sources (the row's
    /// elimination and the pay) and a structural index does not say which. A cut without a
    /// column and with a right-hand side above 0, which says what `.noTerm` says, arrives as
    /// `.cleaned` (5 seen). CUT-07.2 counts the refusals and is told to settle `.noTerm`; it
    /// cannot do so for these, and a sweep cannot count the cuts lost to free columns.
    ///
    /// What should hold: a caller can tell the causes apart. The test reads the source: the
    /// case carries nothing today.
    @Test func theRefusalOfTheCleaningSaysWhichOfItsTestsRefused() throws {
        let text = try source("Sources/ZTronLPBranchAndBound/Cuts/GomoryCuts.swift")
        #expect(text.contains("case cleaned\n"), "this holds today: one case without a cause")
        #expect(text.contains("case cleaned("), "`.cleaned` names no cause: six tests of the cleaning arrive as one refusal")
    }

    /// Finding 8 (medium, strength; the rule of CUT-05 and of §6.5 step 2, seen from the
    /// whole). A basic column is measured from its finite bound nearer to the point. Where
    /// the row's own column is an integer column with a bound that is not an integer, its t
    /// is not integer-valued, the row is cut as a continuous one, and the cut is the LP
    /// point itself. On the reviewer's tame problems 25 of 950 candidate cuts at the optimum
    /// are not violated, 23 of them rows of basic integer logicals.
    ///
    /// The reviewer's problem 3402: x₀ integer and free, x₁ in [−0.35, 4.4], five rows, the
    /// last x₀ ≤ 6.5; at x₀ = 6.00375 the logical of the last row is basic, is an integer
    /// column and has the bound 6.5. Its row is accepted with the fraction 0.50375 (of
    /// 6.5 − 6.00375) and gives x₀ ≤ 6.00375, which the cleaning rejects for its efficacy;
    /// the row of x₀ itself, the same quantity, is refused for its fraction (0.00375).
    ///
    /// What should hold: the row is cut by its own column's fraction: refused as
    /// `.fraction` here, or, where that fraction is in range, a cut the LP point violates.
    @Test func aRowWhoseOwnIntegerColumnHasABoundThatIsNotAnIntegerIsCutByItsOwnFraction() throws {
        let rows: [[Double]] = [[1, 0], [2.6666666666666665, 0], [-1.75, 2], [0.14285714285714285, 1.3], [1, 0]]
        let lp = denseMIP(
            c: [1, 0], rows: rows, rl: [-.infinity, -.infinity, -10.7, 1.7771428571428571, -.infinity],
            ru: [6.01, 16.01, .infinity, .infinity, 6.5], xl: [-.infinity, -0.35], xu: [.infinity, 4.4], integer: [0],
            sense: .maximize)
        let basis = Basis(status: [.basic, .basic, .basic, .atUpper, .basic, .atLower, .basic], basic: [0, 1, 2, 4, 6])
        let point: [Double] = [6.003750000000001, 0.7072802197802197]
        let tableau = try Tableau(lp: lp, basis: basis, x: point)
        let ofTheColumn = GomoryCuts.gomoryCut(
            fromRow: tableau.row(ofBasicColumn: 0), lp: lp, basis: basis, x: point, minEfficacy: 0)
        func refusal(_ result: Result<Cut, GomoryCuts.Refusal>) -> GomoryCuts.Refusal? {
            if case let .failure(refusal) = result { return refusal }
            return nil
        }
        #expect(refusal(ofTheColumn) == .fraction, "this holds today: the row of x₀ is refused for its fraction")
        let result = GomoryCuts.gomoryCut(fromRow: tableau.row(ofBasicColumn: 6), lp: lp, basis: basis, x: point, minEfficacy: 0)
        let violated = ((try? result.get())?.violation(at: point) ?? -1) > 0
        #expect(refusal(result) == .fraction || violated, "the row of the logical of x₀ ≤ 6.5: \(result)")
    }

    /// Finding 10 (medium, cost). One call of `gomoryCut` costs O(n) whatever the cut's
    /// size: two dense arrays of n per cut, the scan for the largest coefficient, the `paid`
    /// array, `first(where:)` over n in every pass of the pay, `columns` over n, and two
    /// copies of n bounds for the cleaning. The reviewer's debug build, m = 1000: 33 ms a
    /// call at n = 1e5, 330 ms at n = 1e6 for a cut of 999 terms (949 ms when no bounds are
    /// handed in); 100 cuts a round at n = 1e6 is 33 s.
    ///
    /// Here the same cut of one term (x₀ ≤ 2) is taken from the same row in a problem of
    /// 2,000 columns and in one of 200,000 that the row does not touch, with the bounds and
    /// the flags handed in. The session measured 0.6 ms against 55 ms, a factor of 93.
    ///
    /// What should hold: the cost of a cut follows the row, not the problem's width (a
    /// factor below 10 for a width a hundred times larger).
    @Test func theCostOfACutDoesNotGrowWithTheColumnsItsRowDoesNotTouch() throws {
        func seconds(columns n: Int) throws -> Double {
            var row = [Double](repeating: 0, count: n)
            (row[0], row[1]) = (2, 1)
            let lp = denseMIP(
                c: [Double](repeating: 0, count: n), rows: [row], rl: [-.infinity], ru: [5],
                xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 10, count: n), integer: [0, 1])
            var status = [BasisStatus](repeating: .atLower, count: n + 1)
            (status[0], status[n]) = (.basic, .atUpper)
            let basis = Basis(status: status, basic: [0])
            var x = [Double](repeating: 0, count: n)
            x[0] = 2.5
            let tableauRow = try Tableau(lp: lp, basis: basis, x: x).row(ofBasicColumn: 0)
            let (bounds, flags) = (GomoryCuts.bounds(of: lp), GomoryCuts.integerFlags(of: lp))
            var best = Double.infinity
            for _ in 0..<7 {
                let start = DispatchTime.now().uptimeNanoseconds
                let result = GomoryCuts.gomoryCut(
                    fromRow: tableauRow, lp: lp, basis: basis, x: x, bounds: bounds, integer: flags, minEfficacy: 0)
                best = min(best, Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9)
                let cut = try #require(try? result.get(), "this holds today: \(result)")
                try #require(cut.columns == [0] && cut.coefficients == [-2], "this holds today: x₀ ≤ 2, \(cut)")
            }
            return best
        }
        let (narrow, wide) = (try seconds(columns: 2_000), try seconds(columns: 200_000))
        #expect(wide < 10 * narrow, "\(wide) s against \(narrow) s: a factor of \(wide / narrow)")
    }

    // MARK: - The review of group CUT-07 (Opus 5.5 · high, 2026-12-12)
    // Report: verification/implementation/handoff/review-cut07/report.md. No invalid cut and
    // no cut given to the wrong row (720 generated instances in four families, every cut
    // checked at every feasible integer point); the hypotheses of `N3_row_by_min` are met
    // on the path that answers `.noTerm`. The tests below are its open findings; its test
    // gaps are closed in `CutTests+ReviewGaps.swift`.

    /// Finding 1 (medium, "leaning high" in the reviewer's words: the code against row
    /// CUT-07.2). A basis whose `status` has not n + m entries makes the round trap:
    /// `gomoryCuts` calls `gomoryCandidates` first, and its precondition on the count fires
    /// before `Tableau(lp:basis:x:)` is reached, which throws `.factorizationFailed` for
    /// exactly this basis; its doc says it throws "because the basis comes out of an
    /// engine's solve and the cut loop answers a failed tableau by separating nothing", and
    /// the row says "both empty when the tableau cannot be factored".
    ///
    /// What should hold: 2·x₀ = 5 with one status for two columns gives two empty arrays.
    /// The call runs in a process of its own, since today it ends it.
    @Test func aBasisWithTheWrongNumberOfStatusesGivesTwoEmptyArrays() async {
        await #expect(processExitsWith: .success) {
            let lp = denseMIP(c: [0], rows: [[2]], rl: [5], ru: [5], xl: [0], xu: [10], integer: [0])
            let round = GomoryCuts.gomoryCuts(
                lp: lp, basis: Basis(status: [.basic], basic: [0]), x: [2.5], limit: 5, minEfficacy: 0)
            precondition(round.cuts.isEmpty && round.refused.isEmpty)
        }
    }

    /// Finding 2 (medium, the specification and the test of CUT-07.4). The row says:
    /// "whenever the LP optimum is fractional on an integer column, at least one returned
    /// cut has `violation(at:) > 0` there". §6.5 tries only the rows whose fraction is in
    /// [0.01, 0.99], so the claim is false of an optimum within a hundredth of an integer;
    /// the test of the step passes because none of its 200 instances has one (its
    /// "fractional" is "more than 1e-6 from an integer", not the specification's).
    ///
    /// The reviewer's instance, within the row's wording (pure integer, 7 columns):
    /// `randomMILP(rows: 3, columns: 7, seed: 7165, integerFraction: 1, upper: 2,
    /// integralData: false)`. The dual simplex's optimum has x₆ = 0.9981…; the round has no
    /// candidate, no cut and no refusal.
    ///
    /// What should hold: the row's claim as it is written, or a row that says "fractional
    /// within the range of §6.5" with a test that defines it by `gomoryFraction`.
    @Test func aFractionalOptimumIsCutOffWhereverRowCUT074SaysSo() async throws {
        let lp = InstanceGenerator.randomMILP(
            rows: 3, columns: 7, seed: 7165, integerFraction: 1, upper: 2, integralData: false)
        try #require(lp.integerMask().allSatisfy { $0 }, "this holds today: pure integer")
        let analysis = try await Simplex(.dual, presolve: false).solve(lp)
        try #require(analysis.status == .optimal)
        let x = try #require(analysis.primal)
        try #require(x.contains { ($0 - $0.rounded()).magnitude > 1e-6 }, "this holds today: a fractional optimum, \(x)")
        let round = GomoryCuts.gomoryCuts(lp: lp, basis: analysis.basis, x: x, limit: lp.n + lp.m, minEfficacy: 0)
        #expect(
            round.cuts.contains { $0.violation(at: x) > 0 },
            "the optimum \(x) is fractional and no cut is violated: \(round.cuts.count) cuts, refused \(round.refused)")
    }

    /// Finding 3 (medium, the specification: the author's own observation, graded). A basis
    /// that cannot be factored gives two empty arrays, as row CUT-07.2 asks, and the result
    /// does not tell it from a round without a candidate. §6.5 step 3 says a failure is
    /// counted, never silent, and the doc of `gomoryCuts` says "`cuts.count + refused.count`
    /// is the number of rows tried": with two candidates and a limit of 5 the sum is 0. A
    /// caller of §6.8 needs to tell "nothing to separate" from "the basis could not be
    /// factored", to count it, refactor or stop the cut loop: a third field of the result
    /// (a refusal for each candidate would put the failure on rows that were never read).
    ///
    /// What should hold: the round says that its two candidates were not tried for a failed
    /// factorization. As the result is today, the sum is the only place it could show.
    @Test func aRoundWhoseBasisCannotBeFactoredSaysSo() {
        let lp = denseMIP(
            c: [0, 0], rows: [[1, 2], [2, 4]], rl: [-.infinity, -.infinity], ru: [10, 10], xu: [10, 10], integer: [0, 1])
        let basis = Basis(status: [.basic, .basic, .atLower, .atLower], basic: [0, 1])
        #expect(throws: NumericalError.self, "this holds today") { _ = try Tableau(lp: lp, basis: basis, x: [0.5, 0.5]) }
        let candidates = GomoryCuts.gomoryCandidates(lp: lp, basis: basis, x: [0.5, 0.5])
        #expect(candidates == [0, 1], "this holds today")
        let round = GomoryCuts.gomoryCuts(lp: lp, basis: basis, x: [0.5, 0.5], limit: 5, minEfficacy: 0)
        #expect(
            round.cuts.count + round.refused.count == candidates.count,
            "two candidates, a limit of 5, and nothing says that neither was tried")
    }

    /// Finding 7 (low, the code; reasoned by the reviewer, not run). `gomoryCuts` builds its
    /// `Tableau(lp:basis:x:)` with the default strategy of `Simplex()` (its scaling mode and
    /// factorization), not the one the basis came from; §6.5 step 1 says the factorization
    /// is "the matrix an engine factors". No cut is invalid for it (any ρ gives an
    /// identity), but the tableau can differ from the engine's, or fail where the engine's
    /// would not, and there is no parameter to hand the strategy in.
    ///
    /// What should hold: the round can be given the strategy of the solve. The test reads
    /// the source.
    @Test func theRoundCanBeGivenTheStrategyOfTheSolve() throws {
        let text = try source("Sources/ZTronLPBranchAndBound/Cuts/GomorySeparation.swift")
        #expect(text.contains("static func gomoryCuts("), "this holds today: the function is the one meant")
        #expect(text.contains("strategy"), "the round has no strategy: its tableau is that of `Simplex()`")
    }

    /// Finding 8 (low, wording of the doc of `gomoryCuts`):
    /// - "one factorization of the basis" under Cost: `Tableau.init` also makes a relaxed
    ///   copy of the problem and runs the scaler over the whole of it (about 65 sweeps over
    ///   the entries, by its own doc), every round;
    /// - the paragraph on `.noTerm` says "every term left with an exact integer coefficient
    ///   on an integer-valued t" and leaves out "or an exact 0 on any t", half of what
    ///   `N3_row_by_min` covers.
    /// (Its third point, "a node's bounds give cuts of that node, not of the tree" against
    /// "not a node's" in the docs of `bounds(of:)` and `shifted`, is the contradiction that
    /// `theDocsOnANodesBoundsAndOnAnEmptyCut` above already states; the reviewer adds that
    /// the code is valid within a node's bounds, so the other two docs are the stale ones.)
    @Test func theDocOfTheRoundOnItsCostAndOnARowWithNoTerm() throws {
        let text = try source("Sources/ZTronLPBranchAndBound/Cuts/GomorySeparation.swift")
        let cost = try #require(text.range(of: "Cost: O(n + m + nnz) and a sort for the candidates"))
        let ofCost = text[cost.lowerBound...].prefix(600)
        #expect(ofCost.contains("scal"), "the cost of a round: the scaling of the whole problem is not named")
        let noTerm = try #require(text.range(of: "**`.noTerm`.**"))
        let ofNoTerm = text[noTerm.lowerBound...].prefix(700)
        #expect(ofNoTerm.contains("exact 0"), "a row with no term: the terms with an exact 0 are not named")
    }

    // MARK: - Group CUT-08 (the knapsack row, 2026-12-12)

    /// Found by the author while building the group (the specification's own rows against
    /// each other). Row CUT-08.4 says of its test `aBoundedContinuousColumnIsSubstituted`:
    /// "`3x + 4y + w ≤ 9`, w in [1, 5], gives capacity 8". Row CUT-08.5 returns `nil` "when
    /// the weights sum to at most the capacity (no cover exists)": 3 + 4 = 7 fits in 8, so
    /// the finished function answers `nil` for the example of the row before it. The step's
    /// own test now expects `nil` there and shows the capacity 8 on `3x + 4y + 2z + w ≤ 9`.
    ///
    /// What should hold: the claim of row CUT-08.4 as it is written, or a row whose example
    /// has a cover.
    @Test func theExampleOfRowCUT084GivesItsKnapsackRow() {
        let lp = denseMIP(
            c: [0, 0, 0], rows: [[3, 4, 1]], rl: [-.infinity], ru: [9], xl: [0, 0, 1], xu: [1, 1, 5], integer: [0, 1])
        let row = KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: lp)
        #expect(row?.capacity == 8, "3x + 4y + w ≤ 9 with w in [1, 5]: \(String(describing: row))")
    }

    // The review of group CUT-08 (Opus 5.5 · high, 2026-12-12). Report:
    // verification/implementation/handoff/review-cut08/report.md. No knapsack row was found
    // invalid. The tests below are its open findings; its test gaps (findings 1, 4, 5) are
    // closed in `CutTests+ReviewGaps.swift`, its finding 3 is proved
    // (`verification/lean/UpwardRounding.lean`; its test, unchanged, is green there), and its
    // finding 9 is four mutants that change nothing.

    /// Finding 2 (medium, strength; the code and §6.6, which does not say what a binary
    /// column is). `knapsackRow` takes a column for binary when it is integer and its bounds
    /// are exactly 0 and 1. An integer column whose integer values within its bounds are 0
    /// and 1 is substituted at a bound instead, and the row loses its cover:
    /// - `3x + 4y + 5z ≤ 8`, z integer in [0, 1.5]: z goes at 0, 3 + 4 fits in 8, `nil`;
    ///   read as a binary the row is weights 3, 4, 5 with capacity 8;
    /// - `3x + 4y − 5z ≤ 3`, z integer in [−0.5, 1]: z goes at 1, `3x + 4y ≤ 8`, `nil`;
    ///   read as a binary it is weights 3, 4, 5 (z complemented) with capacity 8.
    /// On the reviewer's 40,000 generated sides 197 answers of `nil` have a cover under that
    /// reading. Every row returned is valid either way.
    ///
    /// What should hold: an integer column whose bounds leave it the values 0 and 1 is an
    /// item of the knapsack row.
    @Test func anIntegerColumnWhoseValuesAreZeroAndOneIsAnItem() {
        let upper = KnapsackCoverCuts.knapsackRow(
            row: 0, upperSide: true,
            lp: denseMIP(
                c: [0, 0, 0], rows: [[3, 4, 5]], rl: [-.infinity], ru: [8], xl: [0, 0, 0], xu: [1, 1, 1.5],
                integer: [0, 1, 2]))
        #expect(upper?.items.map(\.weight) == [3, 4, 5] && upper?.capacity == 8, "\(String(describing: upper))")
        let lower = KnapsackCoverCuts.knapsackRow(
            row: 0, upperSide: true,
            lp: denseMIP(
                c: [0, 0, 0], rows: [[3, 4, -5]], rl: [-.infinity], ru: [3], xl: [0, 0, -0.5], xu: [1, 1, 1],
                integer: [0, 1, 2]))
        #expect(
            lower?.items.map(\.weight) == [3, 4, 5] && lower?.items.map(\.complemented) == [false, false, true]
                && lower?.capacity == 8, "\(String(describing: lower))")
    }

    /// Finding 6 (low, wording). Two sentences of the doc of `KnapsackRow` are false of the
    /// code:
    /// - "the weights sum to more than it" (the capacity): the function compares the weights
    ///   summed upward. `x + 2⁻⁵³·y + 2⁻⁵³·z ≤ 1 + 2⁻⁵²` over binaries is returned, and its
    ///   weights sum to exactly the capacity: there is no cover (35 of the reviewer's 4,678
    ///   rows; the doc of `knapsackRow` says so, the doc of the struct does not);
    /// - "No column is there twice": true of a matrix without repeated entries only (325 of
    ///   the reviewer's rows, built from a matrix with repeats, hold a column twice; they are
    ///   valid).
    @Test func theSentencesOnWhatAKnapsackRowHolds() throws {
        let text = try source("Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift")
        #expect(
            !text.contains("and at least 0, and the weights sum to more than it."),
            "the doc of `KnapsackRow`: the weights summed upward exceed the capacity; the exact sum can equal it")
        #expect(
            !text.contains("- No column is there twice, and"),
            "the doc of `KnapsackRow`: only where the matrix holds no column twice in the row")
        // The row without a cover, as the reviewer gave it: returned today.
        let row = KnapsackCoverCuts.knapsackRow(
            row: 0, upperSide: true,
            lp: denseMIP(
                c: [0, 0, 0], rows: [[1, 0x1p-53, 0x1p-53]], rl: [-.infinity], ru: [1 + 0x1p-52], xl: [0, 0, 0],
                xu: [1, 1, 1], integer: [0, 1, 2]))
        #expect(row != nil, "this holds today: the row is returned, and its exact weights fit")
    }

    /// Finding 7 (low, the code: a cover lost to the rounding of the capacity). The capacity
    /// is rounded upward, which K3 needs; where the exact capacity is just below a weight
    /// the stored one is not, and the cover is gone. The lower side of `1e-300 ≤ 0.3·x`, x
    /// binary, is `0.3·x̄ ≤ 0.3 − 1e-300`: x̄ alone is a cover (the cut is x ≥ 1). The stored
    /// capacity is 0.3 and the answer `nil`. 168 of the reviewer's 40,000 sides, 3 of them
    /// with ordinary data and an excess near 1e-16.
    ///
    /// What should hold: the side has its knapsack row.
    @Test func aCoverIsNotLostToTheRoundingOfTheCapacity() {
        let row = KnapsackCoverCuts.knapsackRow(
            row: 0, upperSide: false,
            lp: denseMIP(c: [0], rows: [[0.3]], rl: [1e-300], ru: [.infinity], xl: [0], xu: [1], integer: [0]))
        #expect(row != nil, "0.3·x̄ ≤ 0.3 − 1e-300: x̄ is a cover")
    }

    /// Finding 8 (low, a corner: a capacity that overflows). `1e308·x + 1e308·z − 1e308·y ≤
    /// 1.5e308` over binaries: complementing y gives the capacity 2.5e308, which is no
    /// double, and the weights sum to 3e308: a cover exists, and the answer is `nil`.
    ///
    /// What should hold: the row has its knapsack row (in another scale, if need be).
    @Test func aCapacityThatOverflowsStillHasItsRow() {
        let row = KnapsackCoverCuts.knapsackRow(
            row: 0, upperSide: true,
            lp: denseMIP(
                c: [0, 0, 0], rows: [[1e308, 1e308, -1e308]], rl: [-.infinity], ru: [1.5e308], xl: [0, 0, 0],
                xu: [1, 1, 1], integer: [0, 1, 2]))
        #expect(row != nil, "weights 3e308 against a capacity of 2.5e308")
    }

    // MARK: - The reviews of steps CUT-09.1 to 09.5 (Opus 5.5 · high, 2026-12-12)
    // Reports: verification/implementation/handoff/review-cut09.N/report.md, N = 1 to 5.

    /// A knapsack row built directly: item p has `weights[p]` on column `columns[p]` (p itself
    /// when none are given) and is complemented when p is listed.
    private func knapsack(
        _ weights: [Double], capacity: Double, complemented: [Int] = [], columns: [Int32]? = nil
    ) -> KnapsackRow {
        KnapsackRow(
            items: weights.indices.map {
                (column: columns?[$0] ?? Int32($0), weight: weights[$0], complemented: complemented.contains($0))
            },
            capacity: capacity)
    }

    /// Review of CUT-09.1, finding 3 (low, wording; the author's A). The doc of
    /// `greedyCover` says "growing in any order gives a cover where the test can be passed
    /// at all (`V6_grow_is_cover`)", and row CUT-09.1 said "Any order gives a cover where one
    /// exists" until the session corrected its own amendment after this test was red. V6 is
    /// about exact sums. Of the downward sums it is false: the weights 1, 2⁻⁵³, 2⁻⁵³ exceed
    /// the capacity 1 (by 2⁻⁵²); taken as 1, 2⁻⁵³, 2⁻⁵³ the downward sums stay at 1 and the
    /// answer is `nil`; taken as 2⁻⁵³, 2⁻⁵³, 1 they are exact and the cover is found. 1,095
    /// `nil` answers on the reviewer's 30,000 rows have exact weights above the capacity,
    /// always by less than 4 units in the last place of it.
    ///
    /// What should hold: neither sentence is there (the order decides whether a cover within
    /// the rounding of the sums is found).
    @Test func theSentencesOnGrowingACoverInAnyOrder() throws {
        let specification = try source("SPECIFICATION-v0.2.md")
        #expect(
            !specification.contains("Any order gives a cover where one exists (`V6_grow_is_cover`); `nil`"), "row CUT-09.1")
        let text = try source("Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift")
        #expect(
            !text.contains("growing in any order gives a cover where the test can be passed at all"),
            "the doc of `greedyCover`")
        let k = knapsack([1, 0x1p-53, 0x1p-53], capacity: 1)
        #expect(KnapsackCoverCuts.greedyCover(k, x: [1, 1, 1]) == nil, "this holds today: no cover in this order")
        #expect(KnapsackCoverCuts.greedyCover(k, x: [0.5, 1, 1]) == [1, 2, 0], "this holds today: a cover in that one")
    }

    /// Review of CUT-09.1, finding 4 (low: no weight of a knapsack row is there; the cause
    /// is the one of `aFiniteSumWithATermAtTheLargestDoubleIsMeasured`). `Tableau.sumUpward`
    /// can return a sum below the exact one and `sumDownward` one above it. With operands of
    /// opposite signs next to the largest double an intermediate of the two-sum overflows
    /// (`s − x`), the remainder is a NaN, "the remainder is above 0" is false and the sum to
    /// nearest is returned. greatest − (2¹⁰²² + 3·2⁹⁷⁰) is 3·2¹⁰²² − 5·2⁹⁷⁰, halfway between
    /// the doubles 3·2¹⁰²² − 6·2⁹⁷⁰ and 3·2¹⁰²² − 4·2⁹⁷⁰; to nearest it is the upper one. The
    /// docs say "Never below the exact sum, for operands of either sign" and "never above
    /// the exact sum, for operands of either sign", and `UpwardRounding.lean` called the
    /// remainder of a sum "always exact" (5 of the reviewer's 190,623 finite pairs).
    ///
    /// What should hold: the downward sum is the lower neighbour, and the upward sum of the
    /// negated operands its negation.
    @Test func theRoundedSumsKeepTheirSideNextToTheLargestDouble() {
        let (x, greatest) = (-(0x1p1022 + 0x1.8p971), Double.greatestFiniteMagnitude)
        #expect(KnapsackCoverCuts.sumDownward(x, greatest) == 0x1.7fffffffffffdp1023)
        #expect(Tableau.sumUpward(-x, -greatest) == -0x1.7fffffffffffdp1023)
    }

    /// Review of CUT-09.1, finding 5 (low, the order only; the author's F). The key of a
    /// complemented item is `(1 − (1 − x)) / weight`, both subtractions to nearest: for
    /// x = 1e-20 it is 0 where the paper says 1e-20. A plain item at 1 has the key 0: an
    /// order that is strict on paper becomes a tie, taken by the lower column. (`x / weight`
    /// is the key of a complemented item without the rounding.)
    ///
    /// What should hold: the items come in the order of the paper keys, the plain item
    /// (key 0) before the complemented one (key 1e-20).
    @Test func theKeyOfAComplementedItemIsNotRounded() {
        let k = knapsack([1, 1], capacity: 1.5, complemented: [0])
        #expect(KnapsackCoverCuts.greedyCover(k, x: [1e-20, 1]) == [1, 0])
    }

    /// Review of CUT-09.2, finding 2 (i) (medium, strength). What `minimalCover` returns is
    /// not minimal for the exact weights where the downward sums round: 80 of the reviewer's
    /// 2,141 results have an item that can go, most with the capacity within a unit in the
    /// last place of a sum of weights, and whole items where the magnitudes are mixed.
    /// Weights 1e16, 1, 1 against the capacity 1e16: the heavy item and one light one are a
    /// cover (1e16 + 1 > 1e16), but 1e16 + 1 is no double and goes down to 1e16, so neither
    /// light item is dropped.
    ///
    /// What should hold: two items are left.
    @Test func theMinimalCoverIsMinimalWhereTheSumsRound() {
        let k = knapsack([1e16, 1, 1], capacity: 1e16)
        #expect(KnapsackCoverCuts.minimalCover(k, cover: [0, 1, 2], x: [1, 0.5, 0.25])?.count == 2)
    }

    /// Review of CUT-09.2, finding 2 (ii) (low, wording; the author's C). The doc of
    /// `minimalCover` says of a result whose sums round "minimal for the downward sums, a
    /// cover all the same", and row CUT-09.2 said "otherwise minimal for the downward sums"
    /// until the session corrected its own amendment after this test was red. There is no
    /// one downward sum of a set: it depends on the order of the additions. The pass tests,
    /// for each item it keeps, the weights kept before it (summed downward as they were
    /// kept) plus the downward sum of the items after it, and nothing else. Weights 1, u,
    /// 1.5u, 1.5u, 1 (u = 2⁻⁵²) against 1 + 2u at (1, 0.5, 0.75, 1, 0.25): the pass keeps
    /// positions 0 to 3, and without position 1 the weights 1.5u, 1.5u, 1 summed downward in
    /// that order are 1 + 3u, above the capacity (the session's own search: 4,132 of 400,000
    /// rows at the edge of the rounding).
    ///
    /// What should hold: neither sentence is there.
    @Test func theSentencesOnACoverMinimalForTheDownwardSums() throws {
        let specification = try source("SPECIFICATION-v0.2.md")
        #expect(!specification.contains("and otherwise minimal for the downward sums"), "row CUT-09.2")
        let text = try source("Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift")
        #expect(!text.contains("minimal for the downward sums, a cover all the same"), "the doc of `minimalCover`")
        let u = 0x1p-52
        let k = knapsack([1, u, 1.5 * u, 1.5 * u, 1], capacity: 1 + 2 * u)
        let kept = KnapsackCoverCuts.minimalCover(k, cover: [0, 1, 2, 3, 4], x: [1, 0.5, 0.75, 1, 0.25])
        #expect(kept == [0, 1, 2, 3], "this holds today: what the pass keeps")
        let without = KnapsackCoverCuts.sumDownward(KnapsackCoverCuts.sumDownward(1.5 * u, 1.5 * u), 1)
        #expect(without > k.capacity, "this holds today: without position 1 the downward sum, in this order, exceeds the capacity")
    }

    /// Reviews of CUT-09.2, finding 2 (iii), and of CUT-09.4, finding 1 (medium: a cut lost,
    /// none invalid; the author's B). `minimalCover` certifies what it keeps on one grouping
    /// of the downward sums, and `coverCut` takes the sum again in the order given: a cover
    /// the pass certified can come back `nil`. Items 1.4, 1.2, 0.4, 0.8 against the capacity
    /// `1.4 + 1.2 + 0.8` as computed in doubles, at (1, 1, 0.8246007794123266, 1): the grown
    /// cover has its cut, the minimal one has none. Measured by the reviewer of CUT-09.4: 23
    /// of 18,456 minimal covers refused, none with whole weights, every one with exact
    /// weights above the capacity by less than 1e-15 of it. The author's own test
    /// `aSetThatIsNotCertifiedACoverGivesNoCut` pins the refusal (weights 1, 1, u/2, u/2).
    ///
    /// What should hold: the cover that the pass certified has its cut.
    @Test func theCoverThePassCertifiedHasItsCut() throws {
        let k = knapsack([1.4, 1.2, 0.4, 0.8], capacity: 1.4 + 1.2 + 0.8)
        let x = [1, 1, 0.8246007794123266, 1]
        let grown = try #require(KnapsackCoverCuts.greedyCover(k, x: x))
        #expect(grown == [0, 1, 3, 2] && KnapsackCoverCuts.coverCut(k, cover: grown, extension: []) != nil, "this holds today")
        let cover = try #require(KnapsackCoverCuts.minimalCover(k, cover: grown, x: x))
        #expect(cover == [0, 1, 3], "this holds today: what the pass keeps")
        #expect(KnapsackCoverCuts.coverCut(k, cover: cover, extension: []) != nil)
        let u = 0x1p-52
        #expect(KnapsackCoverCuts.coverCut(knapsack([1, 1, u / 2, u / 2], capacity: 1), cover: [1, 2, 3], extension: []) != nil)
    }

    /// Reviews of CUT-09.2, finding 3, and of CUT-09.4, finding 2 (low, wording). Two doc
    /// sentences and one of row CUT-09.2 take whole weights below 2⁵³ to have exact sums:
    /// "minimal for the exact weights wherever the sums are exact (whole weights below 2⁵³"
    /// (`minimalCover`), "Not on whole weights below 2⁵³, whose sums are exact" (`coverCut`),
    /// and the row's "(the example and knapsacks with whole weights)", which the session
    /// corrected after this test was red. The weights are below 2⁵³ and their sums are not:
    /// - 2⁵³ − 1, 2⁵³ − 1, 1, 1 against 2⁵⁴ − 2 at (0.5, 0.5, 0, 0.25): all four are kept,
    ///   and without position 2 the weights are 2⁵⁴ − 1, a cover still;
    /// - 2⁵³ − 1, 1, 1, 1, 1 against 2⁵³: the list 1, 2, 3, 0, 4 has its cut; the pass keeps
    ///   2, 3, 0, 4, which weigh 2⁵³ + 2, and `coverCut` refuses them.
    ///
    /// What should hold: the sentences say "whole weights whose total is at most 2⁵³".
    @Test func theSentencesOnWholeWeights() throws {
        let text = try source("Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift")
        #expect(!text.contains("sums are exact (whole weights below 2⁵³:"), "the doc of `minimalCover`")
        #expect(!text.contains("on whole weights below 2⁵³, whose sums are exact"), "the doc of `coverCut`")
        let specification = try source("SPECIFICATION-v0.2.md")
        #expect(
            !specification.contains("wherever the sums are exact (the example and knapsacks with whole weights)"),
            "row CUT-09.2")
        let first = knapsack([0x1p53 - 1, 0x1p53 - 1, 1, 1], capacity: 0x1p54 - 2)
        #expect(
            KnapsackCoverCuts.minimalCover(first, cover: [0, 1, 2, 3], x: [0.5, 0.5, 0, 0.25]) == [0, 1, 2, 3],
            "this holds today: nothing is dropped, and position 2 could be")
        let second = knapsack([0x1p53 - 1, 1, 1, 1, 1], capacity: 0x1p53)
        let zeros = [Double](repeating: 0, count: 5)
        #expect(KnapsackCoverCuts.coverCut(second, cover: [1, 2, 3, 0, 4], extension: []) != nil, "this holds today")
        #expect(KnapsackCoverCuts.minimalCover(second, cover: [1, 2, 3, 0, 4], x: zeros) == [2, 3, 0, 4], "this holds today")
        #expect(KnapsackCoverCuts.coverCut(second, cover: [2, 3, 0, 4], extension: []) == nil, "this holds today: refused")
    }

    /// Review of CUT-09.2, finding 5 (low: a broken precondition, which no caller in the
    /// lane breaks and `coverCut` refuses). A position given twice is weighed twice, as the
    /// doc says, and then items go that the rest does not carry: weights 3 and 1 against 5
    /// with the list 0, 0, 1 (which is no cover: 4 ≤ 5) comes back as 0, 0.
    ///
    /// What should hold: a list that is no cover of the row comes back as it is, which is
    /// what the doc says of one without a repeat.
    @Test func aListWithAPositionTwiceThatIsNoCoverComesBackAsItIs() {
        let k = knapsack([3, 1], capacity: 5)
        #expect(KnapsackCoverCuts.minimalCover(k, cover: [0, 0, 1], x: [1, 0]) == [0, 0, 1])
    }

    /// Reviews of CUT-09.2, finding 6, of CUT-09.4, finding 6, and of CUT-09.5, finding 5
    /// (low, cost). No behaviour tells these apart, so the test reads the source, and a
    /// repair may well word the code otherwise: then this test is rewritten with it.
    /// - `minimalCover` sums the weights of the whole cover (`after[0]`), which no test of
    ///   the pass reads: one addition per call.
    /// - `coverCut` reads every weight of the row and fills an array as long as the row for
    ///   a cover of any size (66 ms a call on a row of a million items, debug build).
    /// (A third note, of the review of CUT-09.5: `coverCuts` built the cut of a side before
    /// the limit on its terms was looked at. Settled with the repair of the term limit: the
    /// green test `aCoverWhoseExtensionPassesTheTermLimitKeepsACut` in
    /// `CutTests+ReviewGaps.swift`.)
    ///
    /// What should hold: neither of the two.
    @Test func theCoverStepsDoNoWorkThatIsThrownAway() throws {
        let text = try source("Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift")
        #expect(!text.contains("for v in visit.indices.reversed() {"), "`minimalCover`: the sum over the whole cover")
        #expect(!text.contains("guard k.items.allSatisfy({ $0.weight >= 0 }) else { return nil }"), "`coverCut`: every weight read")
    }

    /// Review of CUT-09.3, findings 4 to 6 (low: rows built by hand only; `knapsackRow`
    /// stores weights above 0 and `coverCut` refuses the others). The doc of `extended`
    /// says an item is added when it weighs "at least the largest weight in the cover".
    /// - A NaN among the cover's weights has no place in an order: the code skips it and
    ///   takes the largest of the others (weights NaN, 6, 5, 7, 9 with the cover 0, 1: 7 and
    ///   9 are added).
    /// - Weights below 0: −3, −2, −1, 0.5 with the cover 0, 1 adds −1 and 0.5, and
    ///   `V2_extension` needs the largest weight of the cover to be at least 0.
    /// The reviewer's mutants M3 (the largest starts at 0) and M5 (`max` with its arguments
    /// exchanged) differ from the code on such rows only, which no test of the step has.
    ///
    /// What should hold: nothing is added where the proof of the extension does not apply.
    @Test func nothingIsAddedToACoverWhoseWeightsTheProofDoesNotCover() {
        #expect(KnapsackCoverCuts.extended(knapsack([.nan, 6, 5, 7, 9], capacity: 10), cover: [0, 1]) == [])
        #expect(KnapsackCoverCuts.extended(knapsack([-3, -2, -1, 0.5], capacity: 10), cover: [0, 1]) == [])
    }

    /// Review of CUT-09.4, finding 4 (low: rows built by hand only). `coverCut` refuses a
    /// row with any weight below 0, and its doc gives `hR` and `hm0` of `V2_extension` as
    /// the reason. `hR` asks it of the items outside the cut only, and `hm0` holds by the
    /// code (the heaviest starts at 0), not by that check: the weights of the cover need no
    /// sign (the reviewer's mutant M17, which checks where the proof asks, is valid and
    /// survives). −1, 5, 4 against 3: the three are a cover (8 > 3) and `x + y + z ≤ 2`
    /// holds at every point of `−x + 5y + 4z ≤ 3`.
    ///
    /// What should hold: the cut is returned, and the doc names the hypothesis it defends.
    @Test func aWeightBelowZeroInTheCoverIsNoReasonToRefuse() throws {
        #expect(KnapsackCoverCuts.coverCut(knapsack([-1, 5, 4], capacity: 3), cover: [0, 1, 2], extension: []) != nil)
        let text = try source("Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift")
        #expect(!text.contains("is below 0 or a NaN (`hR` and `hm0`;"), "the doc of `coverCut`")
    }

    /// Review of CUT-09.4, finding 5 (low: a row built by hand; `knapsackRow` returns no
    /// capacity below 0). An empty cover against a capacity below 0 passes the test of the
    /// weights (0 > −1) and gives the cut without a term `0 ≥ 1`.
    ///
    /// What should hold: no cut from an empty cover.
    @Test func anEmptyCoverGivesNoCut() {
        #expect(KnapsackCoverCuts.coverCut(knapsack([1], capacity: -1), cover: [], extension: []) == nil)
    }

    /// Review of CUT-09.5, finding 4 (low, the specification and the registry; the author's
    /// D, which the reviewer proved: `D_defaults` of `verification/lean/KnapsackCoverReview.lean`).
    /// §6.6 step 3 keeps a cover cut "violated by more than 1e-6". A cover cut has whole
    /// coefficients, so its norm is at least 1 and an efficacy of at least `minEfficacy`
    /// is a violation of at least `minEfficacy`: at the default, 1e-5, the test of §6.7
    /// already asks more and the 1e-6 never decides. The entry of the constant gives a
    /// protection ("Protects: a round from keeping a cover cut that the point violates by
    /// no more than the feasibility tolerance of the LP solve behind it") that the default
    /// settings never call on.
    ///
    /// What should hold: the entry says when the constant decides (a `minEfficacy` below
    /// it), or §6.6 drops the test.
    @Test func theEntryOfTheCoverViolationSaysWhenItDecides() throws {
        let constants = try source("Sources/ZTronLPBranchAndBound/Constants.swift")
        let entry = constants.components(separatedBy: "static let coverMinViolation").first ?? ""
        let doc = entry.components(separatedBy: "// MARK: - Knapsack cover cuts").last ?? ""
        #expect(doc.contains("minEfficacy"), "the entry of `coverMinViolation` does not name what makes it decide")
    }

    /// Review of CUT-09.5, finding 6 (low, wording).
    /// - The head of `Constants.swift` says of the registry "These are the ones DEF-14.4 and
    ///   DEF-14.5 found", and CUT-09.5 added one.
    /// - A cut whose right-hand side is 0 is stored with `lower` −0.0 (`3x − 2y ≤ 2` gives
    ///   `x − y ≤ 0`, stored `−x + y ≥ −0.0`): it compares as 0 and prints as −0.0.
    /// (A third, the sentence of the doc of `coverCuts` on the points its cuts hold at, was
    /// rewritten with the repair of the tolerance: `noCoverCutRemovesAPointThatIsAdmitted`
    /// in `CutTests+ReviewGaps.swift`.)
    ///
    /// What should hold: neither of the two.
    @Test func theWordsOfTheRoundOfCoverCuts() throws {
        let constants = try source("Sources/ZTronLPBranchAndBound/Constants.swift")
        #expect(!constants.contains("These are the ones DEF-14.4 and DEF-14.5 found"), "the head of the registry")
        let cut = KnapsackCoverCuts.coverCut(knapsack([3, 2], capacity: 4, complemented: [1]), cover: [0, 1], extension: [])
        #expect(cut?.lower.sign == .plus, "a right-hand side of 0 is stored as −0.0")
    }

    // MARK: The closing review of group CUT-09

    /// One row over binaries, `row · x ≤ side`, and its cover cuts at `x` with the defaults of a run.
    private func closingCoverCuts(_ row: [Double], atMost side: Double, at x: [Double]) -> [Cut] {
        let n = row.count
        let lp = denseMIP(
            c: [Double](repeating: 0, count: n), rows: [row], rl: [-.infinity], ru: [side],
            xu: [Double](repeating: 1, count: n), integer: Array(0..<n))
        return KnapsackCoverCuts.coverCuts(lp: lp, x: x, feasibility: 1e-7, minEfficacy: 1e-5)
    }

    /// Closing review of CUT-09, finding 3 (medium: at the default `minEfficacy` none of 2,764
    /// violated cuts at LP optima was lost this way; at 0.1, 36 of 503 rejections). The
    /// fallback to the cover alone looks at the count of terms. The extension also divides the
    /// efficacy by √(terms), so `clean` can reject the extended cut where it would keep the
    /// cover's own: 100 binaries, `6x0 + 5x1 + 7·(the others) ≤ 10` at (0.5, 0.50005, 0, …)
    /// is violated by 5e-5, an efficacy of 5e-6 over 100 terms and of 3.5e-5 over two.
    ///
    /// What should hold (§6.6 (e) with the efficacy beside the terms): the cover alone is
    /// offered where `clean` rejects the cut with the extension.
    @Test func theCoverAloneIsOfferedWhereTheExtensionCostsTheEfficacy() {
        let cuts = closingCoverCuts(
            [6, 5] + [Double](repeating: 7, count: 98), atMost: 10, at: [0.5, 0.50005] + [Double](repeating: 0, count: 98))
        #expect(cuts.count == 1)
    }

    /// Closing review of CUT-09, finding 4 (medium). The margin takes the oracle's tolerance
    /// `f₀·max(1, Σ|a·x|, |b|)` as the sum `f₀·max(1, |b|) + f₀·Σ|a·x|` (`max3_le` of
    /// `KnapsackTolerance.lean`): for a cover near the side about twice what that rule needs.
    /// `600000001x + 200000000y ≤ 800000000`: (1, 1) passes the side by 1 and both rules
    /// refuse it, and the capacity comes out near 800000001.6, so the cover is lost. (Nearly
    /// all of what the margin costs is the oracle's tolerance itself: the open choice of
    /// §6.6 (d).) With this, the sentence of the doc of `admittedKnapsackRow`, "the tolerance
    /// of the two rules as they compute it, and nothing more", is not true.
    ///
    /// What should hold: the capacity is the largest of three, one for each part of the
    /// maximum; the reviewer's proof of the split, `MarginMax.lean`, is kept with the report.
    @Test func theMarginDoesNotCountTheToleranceOfTheOracleTwice() {
        let row = [600_000_001.0, 200_000_000]
        let lp = denseMIP(
            c: [0, 0], rows: [row], rl: [-.infinity], ru: [800_000_000], xu: [1, 1], integer: [0, 1])
        #expect(!IncumbentRule.admits([1, 1], on: lp, feasibility: 1e-7), "the search refuses the point")
        #expect(IntegerEnumeration.feasiblePoints(of: lp)?.contains([1, 1]) == false, "the oracle refuses the point")
        #expect(closingCoverCuts(row, atMost: 800_000_000, at: [1, 0.99]).count == 1)
    }

    /// What the repair of finding 1 of that review costs (the fix agent's measurement; low).
    /// A row with a bound whose `Σ|a·x|` overflows is refused, and a point whose terms cancel
    /// there is feasible: `x − y ≤ 1` at x = y = 1e308, accepted before the repair (its
    /// allowance was +∞, as for any other point). It takes numbers within a factor of two of
    /// the largest double; the oracle refuses the point too.
    ///
    /// What should hold if that range is to be served: the activity and the magnitude of such
    /// a row are computed again with every term scaled down by a power of two (offered, not
    /// built).
    @Test func termsThatCancelAtTheTopOfTheRangeAreAdmitted() {
        let lp = denseMIP(c: [0, 0], rows: [[1, -1]], rl: [-.infinity], ru: [1], integer: [])
        #expect(IncumbentRule.admits([8e307, 8e307], on: lp, feasibility: 1e-7), "the magnitude is finite")
        #expect(IncumbentRule.admits([1e308, 1e308], on: lp, feasibility: 1e-7), "the magnitude overflows")
    }

    /// Closing review of CUT-09, finding 8 (low, wording; its first sentence is the test above,
    /// its second became true with the repair of finding 2). The doc of `coverCuts` provides
    /// for "a matrix that holds an entry of the row twice", while `knapsackRow` assumes
    /// there is none; under that assumption `termCount` never decides.
    ///
    /// What should hold: one of the two, in both places.
    @Test func theRoundAndTheRowAgreeOnAnEntryGivenTwice() throws {
        let text = try source("Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift")
        #expect(!text.contains("(a matrix that holds an entry"), "`coverCuts` provides for what `knapsackRow` excludes")
    }

    /// Closing review of CUT-09, finding 9 (low, strength: 659 of 8,928 sides whose cut the
    /// point satisfies). The cover is grown by (1 − x̂) / weight, as §6.6 asks. Grown by 1 − x̂
    /// alone it can give a violated cut where the step's gives none: `9a + 9b + c ≤ 9` at
    /// (0.3, 0.15, 0.85): the step takes {a, b}, and a + b ≤ 1 holds there; {c, a} with b
    /// added gives a + b + c ≤ 1, violated by 0.3.
    ///
    /// What should hold if the owner wants the strength: a side whose cut the point satisfies
    /// is tried a second time with the other key (offered, not built).
    @Test func aSideWithoutAViolatedCutIsTriedWithTheOtherKey() {
        #expect(closingCoverCuts([9, 9, 1], atMost: 9, at: [0.3, 0.15, 0.85]).count == 1)
    }

    // MARK: Group CUT-10 (selection)

    /// Found by the proof before `CutPool` was built (`S4_order_dependent` of
    /// `verification/lean/CutSelection.lean`; the session: low, every cut chosen is valid
    /// and a round adds its cuts in a fixed order). Row CUT-10.1 keeps the first of two
    /// identical cuts, and "equal to 1e-9" is not transitive, so the selection of a round can
    /// depend on the order in which its cuts are added, against the name of row CUT-10.5's
    /// test:
    /// - coefficients 1, 1 + 8e-10 and 1 + 16e-10 in this order are two cuts of the pool, and
    ///   one when the second comes first;
    /// - of one inequality found by two families the one added first stays, with its family.
    ///
    /// The pool of HiGHS keeps the first as well (`handoff/redgreen-cut10/highs-cutpool.md`).
    /// What should hold if the owner wants the order to have no effect: identical cuts are
    /// removed after sorting (`S8`; offered, not built, §13.17).
    @Test func theSelectionDoesNotDependOnTheOrderWhereCutsAreNearlyIdentical() {
        func cut(_ coefficient: Double, family: CutFamily = .gomory) -> Cut {
            var cut = Cut(columns: [0], coefficients: [coefficient], atLeast: 0, family: family)
            cut.efficacy = 1
            return cut
        }
        func selected(_ cuts: [Cut]) -> [String] {
            var pool = CutPool()
            for cut in cuts { pool.add(cut) }
            // The parallelism filter is off: it would hide the second of two parallel cuts.
            return pool.select(Cuts(maxParallelism: 1)).map { "\($0.family) \($0.coefficients)" }
        }
        let (a, b, c) = (cut(1), cut(1 + 8e-10), cut(1 + 16e-10))
        #expect(selected([a, b, c]) == selected([b, a, c]), "three cuts, each near the next")
        let cover = cut(1, family: .knapsackCover)
        #expect(selected([a, cover]) == selected([cover, a]), "one inequality from two families")
    }

    /// Review of group CUT-10, finding 3 (medium by the growth, low by the likelihood: a round
    /// has about one Gomory cut a row and few cuts on one list of columns). `CutPool.add`
    /// compares a new cut with every stored one on the same columns: 20,000 distinct cuts on
    /// three columns took 223 s in a debug build (the reviewer's run; 100,000 cuts of an
    /// ordinary round on 50,000 lists of columns took 0.13 s).
    ///
    /// What should hold: four times the cuts take about four times as long, not sixteen (the
    /// cuts of one list of columns found by a rounded coefficient, as HiGHS finds them by a
    /// hash of its scaled ones; offered, not built).
    @Test func addingDistinctCutsOnTheSameColumnsIsNotQuadratic() {
        func seconds(_ n: Int) -> Double {
            let cuts = (0..<n).map { k in
                Cut(columns: [0, 1, 2], coefficients: [1, 1, 1 + Double(k) * 1e-7], atLeast: 1, family: .gomory)
            }
            return (0..<3).map { _ in
                var pool = CutPool()
                let time = ContinuousClock().measure { for cut in cuts { pool.add(cut) } }
                #expect(pool.count == n)
                return time / .seconds(1)
            }.min()!
        }
        let (few, many) = (seconds(400), seconds(1600))
        #expect(many < 8 * few, "400 cuts \(few) s, 1600 cuts \(many) s")
    }

    // MARK: Group CUT-11 (the re-solve), on the wide-scale LPs of `loopWideCase`

    /// How far `x` misses the rows and bounds of `lp`: the largest miss, and the largest
    /// relative to the largest term of its row (floor 1).
    private func missed(_ lp: CompiledLP, at x: [Double]) -> (absolute: Double, relative: Double) {
        var (activity, scale) = ([Double](repeating: 0, count: lp.m), [Double](repeating: 1, count: lp.m))
        for j in 0..<lp.n {
            for p in lp.a.range(ofColumn: j) {
                let (i, term) = (Int(lp.a.rowIndex[p]), lp.a.values[p] * x[j])
                activity[i] += term
                scale[i] = max(scale[i], abs(term))
            }
        }
        let rows = (0..<lp.m).map { (max(lp.rl[$0] - activity[$0], activity[$0] - lp.ru[$0], 0), scale[$0]) }
        let columns = (0..<lp.n).map { (max(lp.xl[$0] - x[$0], x[$0] - lp.xu[$0], 0), max(1, abs(x[$0]))) }
        return (rows + columns).reduce((0, 0)) { (max($0.0, $1.0), max($0.1, $1.0 / $1.1)) }
    }

    /// The LP of `seed` with its rows appended, its re-solve, and a cold solve of it.
    private func wideResolve(
        _ seed: UInt64
    ) async throws -> (lp: CompiledLP, extended: Basis, resolve: SimplexOutcome, cold: SimplexAnalysis) {
        let cutTests = CutTests()
        let (solved, cuts) = try #require(try await cutTests.loopWideCase(seed: seed))
        let lp = CutLoop.augmented(solved.lp, with: cuts, firstName: 1)
        return (
            lp, solved.basis.extended(byRows: cuts.count), try await cutTests.loopResolve(solved, with: cuts),
            try await Simplex(.dual, presolve: false).solve(lp)
        )
    }

    /// Review of group CUT-11, finding 2 (medium: the loop would end early, with no wrong
    /// answer). A re-solve uses up its 4,000 iterations, nearly all of them in the primal
    /// simplex that takes over from the dual, where a cold solve of the same LP takes 28
    /// pivots. With no budget it runs to the engine's cap of 50,000. The same from a node's
    /// start, so it is not the start's doing but the engine's; 4 of the session's 2,652
    /// re-solves do it. The LP is the reviewer's, its 8 rows cut down to 4 short ones.
    @Test func aResolveEndsWhereAColdSolveTakesFewPivots() async throws {
        var options = ConstructedOptions()
        options.density = 6.0 / 18
        options.scaleSpread = 6
        options.freeColumns = true
        let lp = InstanceGenerator.constructedOptimum(
            rows: 18, columns: 21, seed: 7_043_957_764_947_059_877, options: options
        ).lp
        let rows: [(columns: [Int32], coefficients: [Double], lower: Double)] = [
            ([13, 14], [-8000, 2e-6], 40000),
            ([1, 9, 17, 20], [3e-6, -600, 1e-6, -0.002], 1600),
            ([13, 20], [-0.02, 0.2], 3000),
            ([3, 9, 13, 20], [200, -4, -9, -0.3], 400),
        ]
        let (augmented, outcome) = try await resolve(lp, with: rows)
        let cold = try await Simplex(.dual, presolve: false).solve(augmented)
        try #require(cold.status == .optimal && cold.iterations < 100)
        #expect(outcome.status == .optimal, "\(outcome.iterations) iterations, \(cold.iterations) cold")
    }

    /// `lp` with `rows` appended, and the re-solve from the optimal basis of `lp`.
    private func resolve(
        _ lp: CompiledLP, with rows: [(columns: [Int32], coefficients: [Double], lower: Double)]
    ) async throws -> (lp: CompiledLP, outcome: SimplexOutcome) {
        let cuts = rows.map {
            Cut(columns: $0.columns, coefficients: $0.coefficients, atLeast: $0.lower, family: .gomory)
        }
        let augmented = CutLoop.augmented(lp, with: cuts, firstName: 1)
        let basis = try await Simplex(.dual, presolve: false).solve(lp).basis
        var gate = WorkGate(deadline: .none)
        return (
            augmented, try await CutLoop.resolve(lp: augmented, from: basis, context: SolveContext(), gate: &gate)
        )
    }

    /// Review of group CUT-11, finding 3 (medium), with a worse LP of the session's. The point
    /// of an optimal re-solve meets the rows within the tolerance of the engine's scaled copy,
    /// and on the LP as given misses one by 0.0126 (seed 162) and by 9.72, or 1.6e-3 of its
    /// largest term (seed 362). A whole solve looks again at tighter tolerances and on the LP
    /// before scaling; a run of the engine does not. 13 of 791 re-solves miss by more than
    /// 1e-8 of a term.
    @Test(arguments: [162, 362] as [UInt64])
    func thePointOfAnOptimalResolveMeetsTheProblemAsGiven(seed: UInt64) async throws {
        let (lp, _, resolve, _) = try await wideResolve(seed)
        try #require(resolve.status == .optimal)
        let miss = missed(lp, at: resolve.x)
        #expect(miss.relative <= 1e-8, "missed by \(miss.absolute), \(miss.relative) of a term")
    }

    /// Found by the session while it settled finding 7 (low: 2 of 2,652 re-solves). A re-solve
    /// starts as `.basis`, which the simplex may perturb (row CUT-11.4); a node starts as
    /// `.incremental`, which it never does. On these LPs the perturbed run ends
    /// `.numericalFailure` and the node's start is optimal in 3 and 30 pivots. Over all the
    /// re-solves the two starts are as good: 17,574 pivots against 17,680, never two
    /// objectives. The start as a switch is offered, not built (§13.17).
    @Test(arguments: [16, 448] as [UInt64])
    func aResolveSucceedsWhereTheStartOfANodeDoes(seed: UInt64) async throws {
        let (lp, extended, resolve, _) = try await wideResolve(seed)
        let node = try await CutTests().loopRun(lp, from: .incremental(parent: extended, changes: []))
        try #require(node.status == .optimal)
        #expect(resolve.status == .optimal, "\(resolve.iterations) iterations, \(node.iterations) as a node")
    }

    /// Left by the repair of finding 1 (medium). The bound of a re-solve reads a missing bound
    /// of a column as 1,000 times the re-solve's point (`CutLoop.bound`), and is above the
    /// optimum where every optimal solution is farther **outside the box**. Here the cost of
    /// x is −1e-10 and a row lets it go to 1e9: the simplex ends at x = 0, optimal within its
    /// tolerance of 1e-9, with 0.5. The bound is 0.4999999, the optimum 0.4.
    ///
    /// What would hold: the bound that the rows imply for the column in the place of the box
    /// (the propagator of CUT-12.1 has it). It does not help the three LPs of the test below,
    /// whose rows imply none (§13.17, item 44 (a)).
    @Test func theBoundHoldsWhereTheOptimumIsOutsideTheBoxAndARowSaysSo() async throws {
        let cutTests = CutTests()
        let lp = cutTests.boundProblem(
            c: [-1e-10, 1], xl: [0, 0], xu: [.infinity, 1], rows: [([(0, 1)], -.infinity, 1e9)])
        let cut = Cut(columns: [1], coefficients: [1], atLeast: 0.5, family: .gomory)
        let analysis = try await Simplex(.dual, presolve: false).solve(lp)
        let solved = SolvedLP(lp: lp, basis: analysis.basis, x: try #require(analysis.primal))
        let outcome = try await cutTests.loopResolve(solved, with: [cut])
        let bound = try #require(outcome.dualBound)
        // x = 1e9 and z = 1/2 is a point of the LP.
        #expect(bound <= 0.5 - 1e-10 * 1e9 + 1e-9, "\(bound)")
    }

    /// The same on the 3 of 4,831 re-solves of wide scale that are left: above a point of the LP
    /// by 5e-5, 8e-6 and 1.3e-9 of it. Checked in exact arithmetic
    /// (`handoff/redgreen-cut11/bound-exact.txt`): the optimum outside the box accounts for all
    /// of each excess, and the doubles for none. In the first, x₇ is 8.7 in the re-solve and
    /// 1.65e6 at the optimum.
    @Test(arguments: [3070, 3379, 4431] as [UInt64])
    func theBoundHoldsWhereTheOptimumIsOutsideTheBox(seed: UInt64) async throws {
        let (lp, _, resolve, _) = try await wideResolve(seed)
        try #require(resolve.status == .optimal)
        let bound = try #require(resolve.dualBound)
        let value = try #require(try await CutTests().loopCeiling(lp, y: resolve.y))
        #expect(bound <= value + 1e-9 * max(1, abs(value)), "\(bound), a point with \(value)")
    }

    /// Found while CUT-12.1 was built (strength, not validity: no cut is wrong). The bounds that the
    /// rows imply go to the Gomory separator alone (row CUT-12.1), and the LP keeps its own. Where
    /// they move the end that a basic column is measured from, the tableau row can have no
    /// fraction left, and its cut is lost; the LP, which does not know the bound either, stays
    /// where it is. Here the loop ends with 0 and the integer optimum is 1, which the
    /// problem's own bounds reach in a round and the LP with the implied bounds reaches without a
    /// cut (`propagatedBoundsCanCostTheCutOfARow`).
    ///
    /// What would hold: the implied bounds given to the LP as well, as HiGHS does (§13.17, item
    /// 46). Not built.
    @Test func theLoopLosesNoCutToThePropagatedBounds() async throws {
        let lp = denseMIP(c: [0, 1], rows: [[2, 1]], rl: [1], ru: [1], xl: [-1, 0], xu: [1, 3], integer: [0, 1])
        let cutTests = CutTests()
        let result = try await cutTests.roundsRun(try await cutTests.roundsRoot(lp))
        #expect(result.bound >= 1 - 1e-6, "\(result.bound), refused \(result.summary.gomoryRowsRefused)")
    }

    /// Review of CUT-12, finding 7, its first case (low). A loop that starts without a bound and
    /// whose rounds give none has nothing that could move, and the stall rule does not see it:
    /// −∞ − (−∞) is a NaN, which is not below the threshold. Here the costs are so large that the
    /// bound of a round overflows, and the loop runs to `maxRounds`. It ends either way.
    @Test func roundsWithoutABoundAreStalled() async throws {
        let cutTests = CutTests()
        let lp = denseMIP(c: [-1e308], rows: [[1]], rl: [-.infinity], ru: [2.5], xu: [10], integer: [0])
        let solved = try await cutTests.roundsRoot(lp)
        var gate = WorkGate(deadline: .none)
        let result = try await CutLoop.runCutLoop(
            lp: lp, x: solved.x, basis: solved.basis, objective: -.infinity, options: .default,
            tolerances: .default, context: SolveContext(),
            separator: { result in
                var cut = Cut(columns: [0], coefficients: [1], atMost: result.x[0] - 4e-5, family: .gomory)
                cut.setEfficacy(at: result.x)
                return ([cut], [])
            }, gate: &gate)
        try #require(result.bound == -Double.infinity && result.summary.rounds > 0, "\(result.bound)")
        #expect(result.summary.rounds == 3)
    }

    /// Review of CUT-12, finding 9 (low). The rows of the cuts are named `cut1`, `cut2`, …
    /// (row CUT-11.2), and a problem can have a row of that name already: two rows then share it.
    @Test func aCutRowHasANameOfItsOwn() async throws {
        let cutTests = CutTests()
        let lp = denseMIP(
            c: [8, 11, 6, 4], rows: [[1, 1, 1, 1]], rl: [-.infinity], ru: [4], xu: [1, 1, 1, 1],
            integer: [0, 1, 2, 3], sense: .maximize
        ).appendingRows(
            [(columns: [0, 1, 2, 3], coefficients: [5, 7, 4, 3], lower: -.infinity, upper: 14)], names: ["cut1"])
        let result = try await cutTests.roundsRun(try await cutTests.roundsRoot(lp))
        try #require(result.summary.rounds > 0)
        #expect(Set(result.lp.names.rows).count == result.lp.m, "\(result.lp.names.rows)")
    }

    // MARK: - Group CUT-13 (dropping slack cuts, 2026-12-17): what the step and its measurements found

    /// Found while CUT-13.3 was built (strength, not validity: the loop's bound stays below both
    /// optima). Row CUT-13.3: "the reduced LP has the same optimum to 1e-9". Which cuts go is
    /// decided by the status of the logical alone, and a basis that the engine calls optimal can
    /// hold as basic a cut that its point misses within the tolerance. Such a cut is binding at
    /// the true optimum, and without it the LP is a wider one. Here (result 18 of the 30 of
    /// `droppingKeepsTheOptimum`) a Gomory cut that goes is missed by 2.5e-8, and the cold
    /// optimum of the reduced LP is 1.1e-8 (relative) below that of the LP with every cut. Over
    /// 599 loop results the two differed by more than 1e-9 on 9, by 4.2e-7 at worst, and on each
    /// of the 9 a cut that goes is missed by the loop's point.
    ///
    /// What would hold: a cut kept unless its slack is beyond the tolerance (§13.17, item 47).
    /// Not built.
    @Test func theLPWithoutTheSlackCutsHasTheOptimumOfTheLPWithThem() async throws {
        let cutTests = CutTests()
        let (solved, result) = try #require(try await cutTests.droppingOptimumResults(count: 19).last)
        let reduced = CutLoop.droppingSlackCuts(result, original: solved.lp)
        let m = solved.lp.m
        let binding = Set(CutLoop.bindingCuts(of: result, originalRows: m))
        let leastSlack = (m..<result.lp.m).filter { !binding.contains($0) }.map { i -> Double in
            let cut = result.cuts[i - m]
            return zip(cut.columns, cut.coefficients).reduce(-cut.lower) { $0 + $1.1 * result.x[Int($1.0)] }
        }.min()
        try #require(try #require(leastSlack) < 0, "no cut that goes is missed: \(String(describing: leastSlack))")
        let without = try await Simplex(.dual, presolve: false).solve(reduced.lp)
        let with = try await Simplex(.dual, presolve: false).solve(result.lp)
        try #require(without.status == .optimal && with.status == .optimal)
        let (a, b) = (try #require(without.objectiveValue), try #require(with.objectiveValue))
        #expect(abs(a - b) <= 1e-9 * max(1, abs(b)), "without the slack cuts \(a), with every cut \(b)")
    }

    /// Found while CUT-13.3 was built, by a release run of its test (low: the loop's point stays
    /// feasible for the reduced LP and optimal within the engine's tolerance, and its bound
    /// holds). Row CUT-13.3: the reduced LP, warm-started with the reduced basis, "is optimal in
    /// 0 pivots". By the engine's own run (`loopRun`), which takes none on the LP with every cut
    /// from the loop's basis (the `#require`), result 18 takes two: the loop's last basis has a
    /// column at its bound whose reduced cost has the wrong sign by 2.3e-6, within the
    /// tolerance, and a cut that goes is what kept the column from moving. The engine then ends
    /// 1.75 away in two entries, one of them an integer column that was whole. Over 599 other
    /// loop results the run took a pivot on 4.
    ///
    /// What would hold: a re-solve after the dropping, as HiGHS does after
    /// `removeObsoleteRows`, so that the point handed back is the engine's for the LP handed
    /// back (§13.17, item 47). Not built.
    @Test func theRunFromTheReducedBasisTakesNoPivot() async throws {
        let cutTests = CutTests()
        let (solved, result) = try #require(try await cutTests.droppingOptimumResults(count: 19).last)
        let reduced = CutLoop.droppingSlackCuts(result, original: solved.lp)
        let control = try await cutTests.loopRun(result.lp, from: .basis(result.basis))
        try #require(control.iterations == 0, "\(control.iterations) pivots with every cut")
        let run = try await cutTests.loopRun(reduced.lp, from: .basis(reduced.basis))
        let moved = zip(run.x, result.x).map { abs($0 - $1) }.max() ?? 0
        #expect(run.iterations == 0, "\(run.iterations) pivots, the point moves by \(moved)")
    }

    /// Found while CUT-13.3 was built (low, and not the dropping's: see the message). Row
    /// CUT-13.3 in its own words: "`Simplex(.dual, presolve: false)` warm-started with `.basis`
    /// is optimal in 0 pivots". A whole solve from a basis takes pivots where the engine's run
    /// from the same basis takes none: over 599 loop results on 86 of the reduced LPs, and on
    /// 170 of the LPs with every cut from the loop's own basis. Among the first ten results of
    /// `droppingKeepsTheOptimum` it does on two reduced LPs (3 and 7) and on four with every
    /// cut (3, 4, 5 and 7).
    @Test func aWholeSolveFromTheReducedBasisTakesNoPivot() async throws {
        let cutTests = CutTests()
        var (withPivots, withEveryCut) = ([Int](), [Int]())
        for (k, (solved, result)) in try await cutTests.droppingOptimumResults(count: 10).enumerated() {
            let reduced = CutLoop.droppingSlackCuts(result, original: solved.lp)
            var context = SolveContext()
            context.warmStart = .basis(reduced.basis)
            let whole = try await Simplex(.dual, presolve: false).solve(reduced.lp, context: context)
            try #require(whole.status == .optimal, "result \(k)")
            if whole.iterations > 0 { withPivots.append(k) }
            var own = SolveContext()
            own.warmStart = .basis(result.basis)
            if try await Simplex(.dual, presolve: false).solve(result.lp, context: own).iterations > 0 {
                withEveryCut.append(k)
            }
        }
        #expect(withPivots.isEmpty, "pivots on the reduced LPs \(withPivots); with every cut, on \(withEveryCut)")
    }

    // MARK: - The switch `Cuts.afterDropping` (2026-12-18): the open finding of its review

    /// Found by the review of the switch `Cuts.AfterDropping.solvedAgain` (2026-12-18, finding
    /// 2; low to medium: no wrong answer was found). §6.4: "The LP handed to the tree therefore
    /// holds the binding cuts only". Under the switch the solve after the dropping can end with
    /// the logical of a kept cut basic, and which cuts stay is not decided again: on result 18
    /// of `droppingOptimumResults`, the one that the solve moves, 2 of the 3 cuts handed back
    /// are binding at the basis handed back. Under the default all are (the `#require`).
    ///
    /// What would hold: dropping once more after the solve, and solving again where a cut went,
    /// until none goes; or §6.4 saying that under the switch a cut handed back can be slack
    /// (§13.17, item 47). Not built.
    @Test func underTheSwitchEveryCutHandedBackIsBinding() async throws {
        let cutTests = CutTests()
        let solved = try await cutTests.solvedAgainMovingRoot()
        let left = try await cutTests.droppingRun(solved)
        try #require(CutLoop.bindingCuts(of: left, originalRows: solved.lp.m).count == left.cuts.count)
        let again = try await cutTests.droppingRun(solved, cutTests.solvingAgain)
        let binding = CutLoop.bindingCuts(of: again, originalRows: solved.lp.m)
        #expect(binding.count == again.cuts.count, "\(binding.count) of \(again.cuts.count) cuts handed back are binding")
    }
}
