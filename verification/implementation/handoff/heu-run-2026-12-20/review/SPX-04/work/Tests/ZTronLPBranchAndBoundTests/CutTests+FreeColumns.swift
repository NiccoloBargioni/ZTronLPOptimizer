// A free column paid by a row (CUT-06.4, fix cycle 1 of the high finding 4 of the review of
// CUT-06.2): `GomoryCuts.Substitution.payFreeColumns(of:lp:bounds:)`, and the cuts of rows
// that touch a column without bounds. The claims are those of
// verification/lean/GomoryFreeColumn.lean; every expected double is derived in its comment.

import Testing
import ZTronLPCore
@testable import ZTronLPBranchAndBound

extension CutTests {
    // MARK: Helpers (named `free…`: the helpers of the other files are private to them)

    /// A cut in shifted variables with these terms. The step reads only the terms on logicals,
    /// for the sides that are the cut's.
    private func freeShiftedCut(
        _ terms: [(column: Int32, gamma: Double, atUpper: Bool, bound: Double)] = []
    ) -> GomoryCuts.GomoryRow {
        GomoryCuts.GomoryRow(terms: terms, fraction: 0.5, valueError: 0, dropped: 0, basicColumn: 0)
    }

    /// The pairs of the structural columns, then the sides of the rows: the `Bounds` of `[A −I]`.
    private func freeBounds(_ columns: [(Double, Double)], rows: [(Double, Double)]) -> GomoryCuts.Bounds {
        GomoryCuts.Bounds(lower: (columns + rows).map { $0.0 }, upper: (columns + rows).map { $0.1 })
    }

    /// A problem over `bounds` whose matrix stores exactly `entries`, in their order within a
    /// column: a 0 and a position given twice are stored as they are (`denseMIP` leaves out the
    /// one and `SparseCSC.fromTriplets` sums the other). The step reads the matrix of it.
    private func freeProblem(
        _ entries: [(row: Int, col: Int, value: Double)], bounds: GomoryCuts.Bounds, rows m: Int
    ) -> CompiledLP {
        let n = bounds.lower.count - m
        var start = [Int](repeating: 0, count: n + 1)
        for e in entries { start[e.col + 1] += 1 }
        for j in 0..<n { start[j + 1] += start[j] }
        var next = start
        var rowIndex = [Int32](repeating: 0, count: entries.count)
        var values = [Double](repeating: 0, count: entries.count)
        for e in entries {
            (rowIndex[next[e.col]], values[next[e.col]]) = (Int32(e.row), e.value)
            next[e.col] += 1
        }
        let a = SparseCSC(rows: Int32(m), cols: Int32(n), colStart: start, rowIndex: rowIndex, values: values)
        return CompiledLP(
            a: a, c: [Double](repeating: 0, count: n), xl: Array(bounds.lower[..<n]), xu: Array(bounds.upper[..<n]),
            rl: Array(bounds.lower[n...]), ru: Array(bounds.upper[n...]))
    }

    /// The same from dense rows: every entry that is not 0.
    private func freeProblem(_ rows: [[Double]], bounds: GomoryCuts.Bounds) -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() {
            for (j, v) in row.enumerated() where v != 0 { entries.append((i, j, v)) }
        }
        return freeProblem(entries, bounds: bounds, rows: rows.count)
    }

    /// A substitution with these numbers.
    private func freeSubstitution(
        _ coefficient: [Double], errors: [Double], constant: Double = 0, constantError: Double = 0
    ) -> GomoryCuts.Substitution {
        var substitution = GomoryCuts.Substitution(structuralColumns: coefficient.count)
        (substitution.coefficient, substitution.coefficientError) = (coefficient, errors)
        (substitution.constant, substitution.constantError) = (constant, constantError)
        return substitution
    }

    /// The step on a copy of `substitution`: what it returns, and the substitution after it.
    private func freePaid(
        _ substitution: GomoryCuts.Substitution, cut: GomoryCuts.GomoryRow, lp: CompiledLP, bounds: GomoryCuts.Bounds
    ) -> (refusal: GomoryCuts.Refusal?, after: GomoryCuts.Substitution) {
        var after = substitution
        let refusal = after.payFreeColumns(of: cut, lp: lp, bounds: bounds)
        return (refusal, after)
    }

    /// Whether two substitutions hold the same numbers, bit for bit.
    private func freeSameBits(_ a: GomoryCuts.Substitution, _ b: GomoryCuts.Substitution) -> Bool {
        a.coefficient.map(\.bitPattern) == b.coefficient.map(\.bitPattern)
            && a.coefficientError.map(\.bitPattern) == b.coefficientError.map(\.bitPattern)
            && a.constant.bitPattern == b.constant.bitPattern && a.constantError.bitPattern == b.constantError.bitPattern
    }

    // MARK: The step (`Substitution.payFreeColumns`)

    @Test func anOrdinaryCoefficientOnAFreeColumnIsPaidByASideOfTheCut() {
        // x₀ in [0, 10] with the coefficient 1.5; x₁ free with ĉ = 0.75 and E = 2⁻²⁰; the
        // constant −2 without an error; one row 3x₀ + a·x₁ with one finite side, of the cut.
        // |ĉ| + E is far above the floor (`Cut.floorRatio` × 1.5, about 3e-6): the ordinary
        // pay (`R10_free_column_paid_by_a_row`). Its direction is s = sign(σ·a), and the stored
        // coefficient is c′ = ĉ + E for s = +1, ĉ − E for s = −1, both doubles (the bits of
        // 0.75 and 2⁻²⁰ are 19 places apart). The distance |c′ − ĉ| is E, so
        // Δ = (E + E) / |a| = 2⁻¹⁹ / 2 = 2⁻²⁰; x₀ gets Δ·3 = 3·2⁻²⁰ and the constant Δ·|b|,
        // b = 1 for the lower side (σ = +1) and 5 for the upper (σ = −1). Nothing rounds.
        let (e, none) = (0x1p-20, Double.infinity)
        for (sigma, a) in [(1.0, 2.0), (-1, 2), (1, -2), (-1, -2)] {
            let b = sigma > 0 ? 1.0 : 5.0
            let bounds = freeBounds([(0, 10), (-none, none)], rows: [sigma > 0 ? (b, none) : (-none, b)])
            let (refusal, after) = freePaid(
                freeSubstitution([1.5, 0.75], errors: [0, e], constant: -2),
                cut: freeShiftedCut([(0, 1.5, false, 0), (2, 0.5, sigma < 0, b)]), lp: freeProblem([[3, a]], bounds: bounds),
                bounds: bounds)
            let s = sigma * a > 0 ? 1.0 : -1.0
            #expect(refusal == nil, "σ \(sigma), a \(a)")
            #expect(after.coefficient == [1.5, 0.75 + s * e] && after.coefficientError == [3 * e, 0], "σ \(sigma), a \(a): \(after)")
            #expect(after.constant == -2 && after.constantError == b * e, "σ \(sigma), a \(a): \(after.constantError)")
            // On the side s of ĉ and E away: the multiplier (c′ − c) / (σ·a) is ≥ 0 for every c
            // within E of ĉ (`R1_delta_nonneg`); on the other side it is not, and the cut that
            // comes of it fails (`R8_wrong_side_fails`).
            #expect(s * (after.coefficient[1] - 0.75) == e, "σ \(sigma), a \(a)")
        }

        // The numbers of `R8_right_side_example`: ĉ = 1/4 + 1/1024, E = 1/512, the free column
        // x_k = x₀ held by 2x_k + y ≤ 3 (σ = −1, b = 3, s = −1), y = x₁ in [0, 10] with the
        // coefficient 1. c′ = ĉ − E = 255/1024, the right side (259/1024 would need
        // δ = −3/2048). Δ = (1/512 + 1/512) / 2 = 1/512: y gets 1/512, the constant 3/512.
        let r8Bounds = freeBounds([(-none, none), (0, 10)], rows: [(-none, 3)])
        let r8 = freePaid(
            freeSubstitution([257.0 / 1024, 1], errors: [1.0 / 512, 0]), cut: freeShiftedCut([(2, 1, true, 3)]),
            lp: freeProblem([[2, 1]], bounds: r8Bounds), bounds: r8Bounds)
        #expect(r8.refusal == nil && r8.after.coefficient == [255.0 / 1024, 1] && r8.after.coefficientError == [0, 1.0 / 512])
        #expect(r8.after.constant == 0 && r8.after.constantError == 3.0 / 512)
    }

    @Test func theMultiplierAndWhatItSpreadsAreRoundedUpward() {
        // x₁ free with ĉ = 0.75 and E = 2⁻²⁰; the row x₀ + 3x₁ + 3x₂ ≤ 3 (σ = −1, s = −1), x₀ and
        // x₂ in [0, 10] with the coefficient 1. c′ = ĉ − E, the distance E, and Δ = 2⁻¹⁹ / 3,
        // which is no double: 1/3 is 0x1.5555…p-2 with a 0 after the last bit kept, so to
        // nearest Δ is 0x1.5555555555555p-21, below the exact quotient, and upward
        // 0x1.5555555555556p-21. x₀ gets Δ·1, exact. x₂ and the constant get Δ·3 =
        // 0x40000000000002·2⁻⁷³ = 2⁻¹⁹ + 2⁻⁷², half a unit above 2⁻¹⁹: to nearest the tie goes
        // to the even 2⁻¹⁹, below the exact product; upward 2⁻¹⁹ + 2⁻⁷¹. A quotient or a
        // product to nearest fails this test.
        let (e, none) = (0x1p-20, Double.infinity)
        #expect(0x1p-19 / 3 == 0x1.5555555555555p-21 && 0x1.5555555555556p-21 * 3 == 0x1p-19)
        let bounds = freeBounds([(0, 10), (-none, none), (0, 10)], rows: [(-none, 3)])
        let (refusal, after) = freePaid(
            freeSubstitution([1, 0.75, 1], errors: [0, e, 0]), cut: freeShiftedCut([(3, 1, true, 3)]),
            lp: freeProblem([[1, 3, 3]], bounds: bounds), bounds: bounds)
        #expect(refusal == nil && after.coefficient == [1, 0.75 - e, 1])
        #expect(after.coefficientError == [0x1.5555555555556p-21, 0, 0x1.0000000000001p-19], "\(after.coefficientError)")
        #expect(after.constantError == 0x1.0000000000001p-19, "\(after.constantError)")
    }

    @Test func aSmallCoefficientOfKnownSignIsBroughtToExactlyZero() {
        // x₀ in [0, 10] with the coefficient 1, the largest: the floor is `Cut.floorRatio`, a
        // little below 2e-6. x₁ free with ĉ = ±2⁻³⁰ and E = 2⁻⁴⁰: |ĉ| + E is below the floor,
        // and the whole of [ĉ − E, ĉ + E] lies on one side of 0. One row x₀ + 2x₁ with one
        // finite side, of the cut.
        // - ĉ = 2⁻³⁰ with the upper side 4 (σ = −1, s = −1, the direction that lowers it):
        //   c′ = 0 (`R11_known_sign_reaches_zero`), the distance ĉ, Δ = (2⁻³⁰ + 2⁻⁴⁰) / 2 =
        //   2⁻³¹ + 2⁻⁴¹: x₀ gets Δ, the constant 4Δ = 2⁻²⁹ + 2⁻³⁹, and x₁ leaves the cut.
        // - ĉ = −2⁻³⁰ with the lower side −4 (σ = +1, s = +1): the mirror, the same numbers.
        // - The same coefficients with the other side only, whose direction leads away from 0:
        //   the ordinary pay, c′ = ĉ + s·E = ±(2⁻³⁰ + 2⁻⁴⁰), kept (`clean` decides on it); the
        //   distance E, Δ = 2E / 2 = 2⁻⁴⁰: x₀ gets 2⁻⁴⁰, the constant 4·2⁻⁴⁰ = 2⁻³⁸.
        let none = Double.infinity
        let (small, e) = (0x1p-30, 0x1p-40)
        #expect(small + e < Cut.floorRatio)
        for sign in [1.0, -1] {
            let toward = sign > 0 ? (-none, 4.0) : (-4.0, none)
            let away = sign > 0 ? (-4.0, none) : (-none, 4.0)
            for (side, toZero) in [(toward, true), (away, false)] {
                let bounds = freeBounds([(0, 10), (-none, none)], rows: [side])
                let atUpper = side.1.isFinite
                let (refusal, after) = freePaid(
                    freeSubstitution([1, sign * small], errors: [0, e]),
                    cut: freeShiftedCut([(2, 1, atUpper, atUpper ? side.1 : side.0)]), lp: freeProblem([[1, 2]], bounds: bounds),
                    bounds: bounds)
                #expect(refusal == nil, "ĉ \(sign * small), side \(side)")
                if toZero {
                    #expect(after.coefficient == [1, 0] && after.coefficientError == [0x1p-31 + 0x1p-41, 0], "\(sign): \(after)")
                    #expect(after.constantError == 0x1p-29 + 0x1p-39 && after.columns == [0], "\(sign): \(after)")
                } else {
                    #expect(after.coefficient == [1, sign * (small + e)] && after.coefficientError == [e, 0], "\(sign): \(after)")
                    #expect(after.constantError == 0x1p-38 && after.columns == [0, 1], "\(sign): \(after)")
                }
            }
        }
    }

    @Test func aSmallCoefficientOfUnknownSignIsBroughtToExactlyZeroByTwoRows() {
        // x₀ and x₂ in [0, 10] with the coefficients 1 (the largest) and 0.5; x₁ free with
        // ĉ = 2⁻⁴⁰ and E = 2⁻³⁰: [ĉ − E, ĉ + E] holds 0. Row 0: x₀ + 2x₁ ≤ 4 (σ = −1, s = −1),
        // row 1: 4x₁ + x₂ ≥ 1 (σ = +1, s = +1), both sides of the cut. `R12_two_pays_reach_zero`:
        // first row 1 up to H = ĉ + E = 2⁻³⁰ + 2⁻⁴⁰: the distance E, Δ₁ = 2E / 4 = 2⁻³¹, x₂ gets
        // 2⁻³¹ and the constant 2⁻³¹·1; then row 0 from H, now exact, to 0: the distance H,
        // Δ₂ = H / 2 = 2⁻³¹ + 2⁻⁴¹, x₀ gets that and the constant 4Δ₂ = 2⁻²⁹ + 2⁻³⁹, in all
        // 2⁻²⁹ + 2⁻³¹ + 2⁻³⁹. Every number is a double.
        let none = Double.infinity
        let both = freeBounds([(0, 10), (-none, none), (0, 10)], rows: [(-none, 4), (1, none)])
        let cutOfBoth = freeShiftedCut([(3, 1, true, 4), (4, 1, false, 1)])
        let (refusal, after) = freePaid(
            freeSubstitution([1, 0x1p-40, 0.5], errors: [0, 0x1p-30, 0]), cut: cutOfBoth,
            lp: freeProblem([[1, 2, 0], [0, 4, 1]], bounds: both), bounds: both)
        #expect(refusal == nil)
        #expect(after.coefficient == [1, 0, 0.5] && after.coefficientError == [0x1p-31 + 0x1p-41, 0, 0x1p-31], "\(after)")
        #expect(after.constantError == 0x1p-29 + 0x1p-31 + 0x1p-39 && after.columns == [0, 2], "\(after)")

        // Row 0 alone (s = −1 only): the ordinary pay, c′ = ĉ − E = 2⁻⁴⁰ − 2⁻³⁰, the distance
        // E, Δ = 2E / 2 = 2⁻³⁰: x₀ gets 2⁻³⁰, the constant 4·2⁻³⁰ = 2⁻²⁸.
        let one = freeBounds([(0, 10), (-none, none), (0, 10)], rows: [(-none, 4)])
        let alone = freePaid(
            freeSubstitution([1, 0x1p-40, 0.5], errors: [0, 0x1p-30, 0]), cut: freeShiftedCut([(3, 1, true, 4)]),
            lp: freeProblem([[1, 2, 0]], bounds: one), bounds: one)
        #expect(alone.refusal == nil)
        #expect(alone.after.coefficient == [1, 0x1p-40 - 0x1p-30, 0.5] && alone.after.coefficientError == [0x1p-30, 0, 0])
        #expect(alone.after.constantError == 0x1p-28)
    }

    @Test func whichRowsHoldAFreeColumn() {
        let none = Double.infinity
        // An equality row offers both directions: x₀ + 2x₁ = 3, x₁ free with ĉ = 2⁻⁴⁰ and
        // E = 2⁻³⁰. Two pays on the one row (`R12_two_pays_reach_zero`): its lower side up to
        // H = 2⁻³⁰ + 2⁻⁴⁰ (Δ₁ = 2E / 2 = 2⁻³⁰: x₀ gets 2⁻³⁰, the constant 3·2⁻³⁰), then its upper
        // side down to 0 (Δ₂ = H / 2 = 2⁻³¹ + 2⁻⁴¹: x₀ gets that, the constant 3Δ₂). In all x₀
        // 3·2⁻³¹ + 2⁻⁴¹ and the constant 9·2⁻³¹ + 3·2⁻⁴¹, each sum exact.
        let equality = freeBounds([(0, 10), (-none, none)], rows: [(3, 3)])
        let twoSides = freePaid(
            freeSubstitution([1, 0x1p-40], errors: [0, 0x1p-30]), cut: freeShiftedCut(),
            lp: freeProblem([[1, 2]], bounds: equality), bounds: equality)
        #expect(twoSides.refusal == nil && twoSides.after.coefficient == [1, 0])
        #expect(twoSides.after.coefficientError == [3 * 0x1p-31 + 0x1p-41, 0], "\(twoSides.after)")
        #expect(twoSides.after.constantError == 9 * 0x1p-31 + 3 * 0x1p-41, "\(twoSides.after)")

        // A row with two entries on the column is not used, a row whose entry on it is a stored
        // 0 does not hold it, and a stored 0 on another column is not charged. x₁ free with the
        // ordinary ĉ = 0.75, E = 2⁻²⁰; row 0 stores x₀ + x₁ + x₁ (two entries on x₁), row 1
        // stores 0·x₀ + 2x₁ + x₂ ≤ 8, row 2 stores x₀ + 0·x₁ ≤ 4. Only row 1 holds x₁ (σ = −1,
        // s = −1, of the cut like the others): c′ = ĉ − E, Δ = 2E / 2 = 2⁻²⁰, x₂ gets 2⁻²⁰ and
        // the constant 8·2⁻²⁰ = 2⁻¹⁷; x₀, stored as 0 there, gets nothing.
        let three = freeBounds([(0, 10), (-none, none), (0, 10)], rows: [(-none, 4), (-none, 8), (-none, 4)])
        let stored: [(row: Int, col: Int, value: Double)] = [
            (0, 0, 1), (0, 1, 1), (0, 1, 1), (1, 0, 0), (1, 1, 2), (1, 2, 1), (2, 0, 1), (2, 1, 0),
        ]
        let cutOfThree = freeShiftedCut([(3, 1, true, 4), (4, 1, true, 8), (5, 1, true, 4)])
        let ordinary = freeSubstitution([1, 0.75, 0.5], errors: [0, 0x1p-20, 0])
        let onlyRow1 = freePaid(ordinary, cut: cutOfThree, lp: freeProblem(stored, bounds: three, rows: 3), bounds: three)
        #expect(onlyRow1.refusal == nil && onlyRow1.after.coefficient == [1, 0.75 - 0x1p-20, 0.5])
        #expect(onlyRow1.after.coefficientError == [0, 0, 0x1p-20] && onlyRow1.after.constantError == 0x1p-17, "\(onlyRow1.after)")
        // Without row 1, neither of the others holds x₁: `.unbounded` with it, and nothing paid.
        let withoutRow1 = stored.filter { $0.row != 1 }
        let none1 = freePaid(ordinary, cut: cutOfThree, lp: freeProblem(withoutRow1, bounds: three, rows: 3), bounds: three)
        #expect(none1.refusal == .unbounded(column: 1))
        // A stored 0 beside the one entry on the column is no entry: 0·x₁ + 2x₁ + x₂ ≤ 8 holds
        // x₁ with 2, and pays as row 1 did.
        let zeroBeside: [(row: Int, col: Int, value: Double)] = [(1, 1, 0), (1, 1, 2), (1, 2, 1)]
        let besides = freePaid(ordinary, cut: cutOfThree, lp: freeProblem(zeroBeside, bounds: three, rows: 3), bounds: three)
        #expect(besides.refusal == nil && freeSameBits(besides.after, onlyRow1.after), "\(besides.after)")
    }

    @Test func theSideOfTheCutComesFirstThenTheLargerEntryThenTheLowerRowThenTheLowerSide() {
        // x₁ free with the ordinary ĉ = 0.75, E = 2⁻²⁰; x₀ and x₂ in [0, 10], 1 on x₀. Row 0:
        // x₀ + 2x₁ ≤ 4, row 1: 4x₁ + x₂ ≤ 8, both s = −1, so c′ = ĉ − E either way. Which row
        // paid shows in the column charged:
        // - row 0: Δ = 2E / 2 = 2⁻²⁰, x₀ gets 2⁻²⁰, the constant 4·2⁻²⁰ = 2⁻¹⁸;
        // - row 1: Δ = 2E / 4 = 2⁻²¹, x₂ gets 2⁻²¹, the constant 8·2⁻²¹ = 2⁻¹⁸.
        let none = Double.infinity
        let bounds = freeBounds([(0, 10), (-none, none), (0, 10)], rows: [(-none, 4), (-none, 8)])
        let lp = freeProblem([[1, 2, 0], [0, 4, 1]], bounds: bounds)
        let ordinary = freeSubstitution([1, 0.75, 0], errors: [0, 0x1p-20, 0])
        let byRow0: [Double] = [0x1p-20, 0, 0]
        let byRow1: [Double] = [0, 0, 0x1p-21]
        for (terms, expected, why) in [
            ([], byRow1, "neither row of the cut (both logicals basic): the larger |a|"),
            ([(3, 1, true, 4)], byRow0, "row 0's upper side of the cut: before the larger |a|"),
            ([(3, 1, false, 4)], byRow1, "a term on row 0's logical at lower: no side there is the cut's"),
            ([(3, 1, true, 4), (4, 1, true, 8)], byRow1, "both of the cut: the larger |a|"),
        ] as [([(column: Int32, gamma: Double, atUpper: Bool, bound: Double)], [Double], String)] {
            let (refusal, after) = freePaid(ordinary, cut: freeShiftedCut(terms), lp: lp, bounds: bounds)
            #expect(refusal == nil && after.coefficient == [1, 0.75 - 0x1p-20, 0], "\(why)")
            #expect(after.coefficientError == expected && after.constantError == 0x1p-18, "\(why): \(after)")
        }
        // Equal |a|, row 1 being 2x₁ + x₂ ≤ 8: the lower row, row 0.
        let equal = freePaid(ordinary, cut: freeShiftedCut(), lp: freeProblem([[1, 2, 0], [0, 2, 1]], bounds: bounds), bounds: bounds)
        #expect(equal.after.coefficientError == byRow0 && equal.after.constantError == 0x1p-18, "\(equal.after)")
        // An equality row x₀ + 2x₁ = 4: the lower side (s = +1, c′ = ĉ + E) before the upper
        // (s = −1, c′ = ĉ − E), unless the upper is the cut's. Δ = 2⁻²⁰ either way: x₀ gets
        // 2⁻²⁰, the constant 4·2⁻²⁰.
        let equality = freeBounds([(0, 10), (-none, none), (0, 10)], rows: [(4, 4)])
        let row = freeProblem([[1, 2, 0]], bounds: equality)
        let lowerSide = freePaid(ordinary, cut: freeShiftedCut(), lp: row, bounds: equality)
        #expect(lowerSide.after.coefficient == [1, 0.75 + 0x1p-20, 0] && lowerSide.after.coefficientError == byRow0)
        let upperSide = freePaid(ordinary, cut: freeShiftedCut([(3, 1, true, 4)]), lp: row, bounds: equality)
        #expect(upperSide.after.coefficient == [1, 0.75 - 0x1p-20, 0] && upperSide.after.coefficientError == byRow0)
        #expect(lowerSide.after.constantError == 0x1p-18 && upperSide.after.constantError == 0x1p-18)
    }

    @Test func aSecondFreeColumnIsPaidByARowWithoutTheFirst() {
        // x₀ in [0, 10] with the coefficient 1; x₁ free with ĉ = 0.75, E = 2⁻²⁰; x₂ free with
        // ĉ = 0.5 and no error. Row 0: 2x₁ + 4x₂ ≤ 4, row 1: x₀ + 2x₂ ≤ 8, both of the cut.
        // x₁ first, by row 0 (the only row that holds it; s = −1): c′ = 0.75 − 2⁻²⁰, Δ = 2⁻²⁰,
        // x₂ gets 4·2⁻²⁰ = 2⁻¹⁸ before it is paid, the constant 4·2⁻²⁰ = 2⁻¹⁸. Then x₂: row 0
        // holds x₁, which is paid (`R7_zero_entry_keeps_a_column` is what keeps it exact), so
        // row 1 (s = −1): c′ = 0.5 − 2⁻¹⁸, Δ = 2·2⁻¹⁸ / 2 = 2⁻¹⁸, x₀ gets 2⁻¹⁸, the constant
        // 8·2⁻¹⁸ = 2⁻¹⁵: in all 9·2⁻¹⁸.
        let none = Double.infinity
        let bounds = freeBounds([(0, 10), (-none, none), (-none, none)], rows: [(-none, 4), (-none, 8)])
        let cut = freeShiftedCut([(3, 1, true, 4), (4, 1, true, 8)])
        let first = freePaid(
            freeSubstitution([1, 0.75, 0.5], errors: [0, 0x1p-20, 0]), cut: cut,
            lp: freeProblem([[0, 2, 4], [1, 0, 2]], bounds: bounds), bounds: bounds)
        #expect(first.refusal == nil && first.after.coefficient == [1, 0.75 - 0x1p-20, 0.5 - 0x1p-18], "\(first.after)")
        #expect(first.after.coefficientError == [0x1p-18, 0, 0] && first.after.constantError == 9 * 0x1p-18, "\(first.after)")
        // The mirror, the column with the error above the other: x₂ (ĉ = 0.75, E = 2⁻²⁰) by
        // row 0, 4x₁ + 2x₂ ≤ 4, which gives x₁ its error; then x₁, below it, by row 1,
        // x₀ + 2x₁ ≤ 8. The same numbers, the columns exchanged.
        let mirror = freePaid(
            freeSubstitution([1, 0.5, 0.75], errors: [0, 0, 0x1p-20]), cut: cut,
            lp: freeProblem([[0, 4, 2], [1, 2, 0]], bounds: bounds), bounds: bounds)
        #expect(mirror.refusal == nil && mirror.after.coefficient == [1, 0.5 - 0x1p-18, 0.75 - 0x1p-20], "\(mirror.after)")
        #expect(mirror.after.coefficientError == [0x1p-18, 0, 0] && mirror.after.constantError == 9 * 0x1p-18)
        // Without row 1 the only row of x₂ holds x₁, paid: `.unbounded` with x₂.
        let onlyRow0 = freeBounds([(0, 10), (-none, none), (-none, none)], rows: [(-none, 4)])
        let unpaid = freePaid(
            freeSubstitution([1, 0.75, 0.5], errors: [0, 0x1p-20, 0]), cut: freeShiftedCut([(3, 1, true, 4)]),
            lp: freeProblem([[0, 2, 4]], bounds: onlyRow0), bounds: onlyRow0)
        #expect(unpaid.refusal == .unbounded(column: 2))
    }

    @Test func whatTheStepRefusesAndWhatItLeavesAlone() {
        let (e, none) = (0x1p-20, Double.infinity)
        let freeX1 = [(0.0, 10.0), (-none, none)]
        let ordinary = freeSubstitution([1, 0.75], errors: [0, e])
        // No row holds the free column: `.unbounded` with it. A row that holds it with no
        // finite side: the same.
        let noRow = freeBounds(freeX1, rows: [(-none, 4)])
        #expect(freePaid(ordinary, cut: freeShiftedCut(), lp: freeProblem([[1, 0]], bounds: noRow), bounds: noRow).refusal
            == .unbounded(column: 1))
        let noSide = freeBounds(freeX1, rows: [(-none, none)])
        #expect(freePaid(ordinary, cut: freeShiftedCut(), lp: freeProblem([[1, 2]], bounds: noSide), bounds: noSide).refusal
            == .unbounded(column: 1))
        // A coefficient or an error that is not finite, or an error below 0: `.notFinite`, as
        // `weakenedCut` has it, whether a row could pay or not.
        let oneSide = freeBounds(freeX1, rows: [(-none, 4)])
        let lp = freeProblem([[1, 2]], bounds: oneSide)
        for (c, error) in [(Double.nan, e), (.infinity, e), (-.infinity, e), (0.75, .nan), (0.75, .infinity), (0.75, -e)] {
            let refusal = freePaid(freeSubstitution([1, c], errors: [0, error]), cut: freeShiftedCut(), lp: lp, bounds: oneSide).refusal
            #expect(refusal == .notFinite, "ĉ \(c), E \(error)")
        }
        // No free column with an error: nothing changes, bit for bit (−0, a NaN error on a
        // column with bounds, a free column whose error is 0).
        let three = freeBounds([(0, 1), (-none, none), (-1, none)], rows: [(-none, 4)])
        let quiet = freeSubstitution([-0.0, 0.3, 1e-300], errors: [.nan, 0, 5], constant: 0.1, constantError: 0x1p-60)
        let untouched = freePaid(quiet, cut: freeShiftedCut(), lp: freeProblem([[1, 2, 3]], bounds: three), bounds: three)
        #expect(untouched.refusal == nil && freeSameBits(untouched.after, quiet), "\(untouched.after)")
        // A free column with error 0 that no row used touches keeps its numbers: x₂ free with
        // 0.3 and no error, in row 1 only; x₁ is paid by row 0 (Δ = 2⁻²⁰: x₀ gets 2⁻²⁰).
        let two = freeBounds([(0, 10), (-none, none), (-none, none)], rows: [(-none, 4), (-none, 5)])
        let kept = freePaid(
            freeSubstitution([1, 0.75, 0.3], errors: [0, e, 0]), cut: freeShiftedCut(),
            lp: freeProblem([[1, 2, 0], [1, 0, 1]], bounds: two), bounds: two)
        #expect(kept.refusal == nil && kept.after.coefficient == [1, 0.75 - e, 0.3] && kept.after.coefficientError == [e, 0, 0])
    }

    @Test func aColumnWithABoundIsNeverPaidHere() {
        // Columns with one or two finite bounds keep their errors, whatever they are and
        // whichever rows hold them: `weakenedCut` pays them.
        let none = Double.infinity
        let bounds = freeBounds([(0, none), (-none, 5), (-1, 1)], rows: [(-none, 4), (1, 1)])
        let lp = freeProblem([[1, 2, 3], [0.5, 0.25, 0.125]], bounds: bounds)
        let substitution = freeSubstitution([0x1p-40, 0.3, -7], errors: [0x1p-30, 0.1, 1e300], constant: 2, constantError: 0.5)
        let (refusal, after) = freePaid(substitution, cut: freeShiftedCut([(3, 1, true, 4)]), lp: lp, bounds: bounds)
        #expect(refusal == nil && freeSameBits(after, substitution), "\(after)")
    }

    // MARK: The cuts of rows that touch a free column (the family of the finding's model)

    /// One model of the family of `aRowThatTouchesAFreeColumnKeepsItsCut`: dense rows over x₀,
    /// an integer column in [0, 10], and one or two free columns; a basis by its statuses; the
    /// basic column whose row is cut; the free columns; the least violation of the cut at the
    /// vertex, as measured; and the row outside the cut without which the cut is refused, for
    /// the models that need one.
    private struct FreeColumnModel {
        var name: String
        var rows: [[Double]]
        var rl: [Double]
        var ru: [Double]
        var integer: [Int]
        var status: [BasisStatus]
        var rowOf: Int
        var free: [Int]
        var leastViolation = 1 - 3e-8
        var needsRow: Int? = nil
    }

    /// The family. Every row is tight at the vertex of its basis but a row whose logical is
    /// basic, every logical's side is the one its status names, and each row is accepted by
    /// `gomoryRow` because its f₀, the fraction of the basic column's value at the vertex, is
    /// inside [0.01, 0.99] and nothing it measures comes near the 1 of the cut.
    ///
    /// - **Cancellation** (the finding's own shape; the first model is the finding's): x₀ in
    ///   [0, 10] integer, x₁ free and continuous, 3x₀ + p·x₁ ≤ r and −q·x₁ ≤ 0 (or the same rows
    ///   written ≥), both structural columns basic: the vertex is (r/3, 0), the row of x₀ is
    ///   x₀ + (1/3)·t₀ + (p/(3q))·t₁ = r/3 with f₀ = 1/3 or 2/3, every entry ≥ 0, and the cut on
    ///   the continuous t's has x₁ cancelling: x₀ ≤ ⌊r/3⌋. In doubles x₁ gets a rounding with an
    ///   error, 0 lies within it, and the two rows hold x₁ in opposite directions: two pays to 0
    ///   (`R12_two_pays_reach_zero`).
    /// - **Ordinary**: 3x₀ − p·x₁ ≤ r and −q·x₁ ≤ 0, the same vertex and f₀: the row of x₀ has
    ///   −p/(3q) on t₁, whose γ is p/(3q)/(1 − f₀), and x₁ gets γ₀·p + γ₁·q > 0 (0.15 for the
    ///   first). Both rows raise it (s = +1); x₁ can go to 1e6.
    /// - **Own column**: x₁ free and integer, basic, the row of x₁: b·x₁ + a·x₀ ≤ r with x₀ at
    ///   its lower bound 0, the vertex x₁ = r/b, f₀ its fraction. Scaled to its own column the
    ///   row is x₁ + (a/b)·x₀ + (1/b)·t₀ = r/b; x₁ takes no part, and the term of t₀ gives it
    ///   −γ₀·b, a product that rounds, an ordinary coefficient. One model has a second row and
    ///   x₀ basic.
    /// - **Two free columns**: x₁ and x₂ free, 3x₀ + p₁·x₁ + p₂·x₂ ≤ r, −q₁·x₁ ≤ 0 and −q₂·x₂ ≤ 0
    ///   tight, a row on x₂ alone whose logical is basic. x₁ cancels and is brought to 0 by its
    ///   two rows, the first row among them, which gives x₂ an error and holds the paid x₁ from
    ///   then on. In the last model x₂ cancels as well and needs the direction of the first row,
    ///   which only the row outside the cut offers: without it the cut is refused (`.cleaned`,
    ///   a rounding kept on a free column). In the first two the row of x₀ carries x₂ with
    ///   −2.2e-18, which `shifted` eliminates through the row outside the cut: its logical comes
    ///   in as a term that `settleSmallTerms` raises to 2e-6 with the bound 50, which takes 1e-4
    ///   off the cut at the vertex and leaves x₂ the real coefficient −1e-6, brought to 0 by
    ///   −q₂·x₂ ≤ 0 alone (`R11_known_sign_reaches_zero`). The 1e-4 is `gomoryRow`'s, not the
    ///   pays': their charges come to 1e-15 there.
    private func freeColumnFamily() -> [FreeColumnModel] {
        let none = Double.infinity
        let twoUpper: [BasisStatus] = [.basic, .basic, .atUpper, .atUpper]
        var family: [FreeColumnModel] = []
        // Cancellation, the finding's model first.
        for (p, q, r) in [(0.1, 0.7, 7.0), (0.3, 0.7, 7), (0.1, 0.3, 8), (0.7, 0.1, 10), (0.2, 0.6, 11), (0.3, 0.1, 5)] {
            family.append(FreeColumnModel(
                name: "cancellation 3x₀ + \(p)x₁ ≤ \(r), −\(q)x₁ ≤ 0", rows: [[3, p], [0, -q]], rl: [-none, -none], ru: [r, 0],
                integer: [0], status: twoUpper, rowOf: 0, free: [1]))
        }
        family.append(FreeColumnModel(
            name: "cancellation 3x₀ + 0.1x₁ ≤ 7, 0.7x₁ ≥ 0", rows: [[3, 0.1], [0, 0.7]], rl: [-none, 0], ru: [7, none],
            integer: [0], status: [.basic, .basic, .atUpper, .atLower], rowOf: 0, free: [1]))
        family.append(FreeColumnModel(
            name: "cancellation −3x₀ − 0.1x₁ ≥ −7, −0.7x₁ ≤ 0", rows: [[-3, -0.1], [0, -0.7]], rl: [-7, -none], ru: [none, 0],
            integer: [0], status: [.basic, .basic, .atLower, .atUpper], rowOf: 0, free: [1]))
        family.append(FreeColumnModel(
            name: "cancellation −3x₀ − 0.3x₁ ≥ −8, 0.7x₁ ≥ 0", rows: [[-3, -0.3], [0, 0.7]], rl: [-8, 0], ru: [none, none],
            integer: [0], status: [.basic, .basic, .atLower, .atLower], rowOf: 0, free: [1]))
        // Ordinary.
        for (p, q, r) in [(0.1, 0.7, 7.0), (0.3, 0.7, 8), (0.7, 0.1, 10), (0.2, 0.6, 11)] {
            family.append(FreeColumnModel(
                name: "ordinary 3x₀ − \(p)x₁ ≤ \(r), −\(q)x₁ ≤ 0", rows: [[3, -p], [0, -q]], rl: [-none, -none], ru: [r, 0],
                integer: [0], status: twoUpper, rowOf: 0, free: [1]))
        }
        family.append(FreeColumnModel(
            name: "ordinary 3x₀ − 0.1x₁ ≤ 7, 0.7x₁ ≥ 0", rows: [[3, -0.1], [0, 0.7]], rl: [-none, 0], ru: [7, none],
            integer: [0], status: [.basic, .basic, .atUpper, .atLower], rowOf: 0, free: [1]))
        // Own column.
        for (a, b, r) in [(0.3, 0.7, 2.0), (0.1, 0.3, 1), (0.7, 3, 7), (0.3, -0.7, 2)] {
            family.append(FreeColumnModel(
                name: "own column \(b)x₁ + \(a)x₀ ≤ \(r)", rows: [[a, b]], rl: [-none], ru: [r], integer: [0, 1],
                status: [.atLower, .basic, .atUpper], rowOf: 1, free: [1]))
        }
        family.append(FreeColumnModel(
            name: "own column 0.7x₁ + 0.3x₀ ≥ 2", rows: [[0.3, 0.7]], rl: [2], ru: [none], integer: [0, 1],
            status: [.atLower, .basic, .atLower], rowOf: 1, free: [1]))
        family.append(FreeColumnModel(
            name: "own column 0.7x₁ + 0.3x₀ ≤ 2, x₀ − 0.2x₁ ≤ 1.3", rows: [[0.3, 0.7], [1, -0.2]], rl: [-none, -none],
            ru: [2, 1.3], integer: [0, 1], status: twoUpper, rowOf: 1, free: [1]))
        // Two free columns, a row outside the cut.
        let outside: [BasisStatus] = [.basic, .basic, .basic, .atUpper, .atUpper, .atUpper, .basic]
        family.append(FreeColumnModel(
            name: "two free 3x₀ + 0.1x₁ + 0.2x₂ ≤ 7, −0.7x₁ ≤ 0, −0.3x₂ ≤ 0, 0.5x₂ ≤ 50",
            rows: [[3, 0.1, 0.2], [0, -0.7, 0], [0, 0, -0.3], [0, 0, 0.5]], rl: [-none, -none, -none, -none],
            ru: [7, 0, 0, 50], integer: [0], status: outside, rowOf: 0, free: [1, 2], leastViolation: 1 - 1.0001e-4))
        family.append(FreeColumnModel(
            name: "two free 3x₀ + 0.1x₁ + 0.2x₂ ≤ 7, −0.7x₁ ≤ 0, −0.3x₂ ≤ 0, −0.5x₂ ≥ −50",
            rows: [[3, 0.1, 0.2], [0, -0.7, 0], [0, 0, -0.3], [0, 0, -0.5]], rl: [-none, -none, -none, -50],
            ru: [7, 0, 0, none], integer: [0], status: outside, rowOf: 0, free: [1, 2], leastViolation: 1 - 1.0001e-4))
        family.append(FreeColumnModel(
            name: "two free 3x₀ + 0.3x₁ + 0.1x₂ ≤ 8, −0.1x₁ ≤ 0, −0.7x₂ ≤ 0, 0.25x₂ ≤ 10",
            rows: [[3, 0.3, 0.1], [0, -0.1, 0], [0, 0, -0.7], [0, 0, 0.25]], rl: [-none, -none, -none, -none],
            ru: [8, 0, 0, 10], integer: [0], status: outside, rowOf: 0, free: [1, 2], needsRow: 3))
        return family
    }

    /// The problem of a model: x₀ in [0, 10], the free columns without bounds.
    private func freeProblem(of model: FreeColumnModel) -> CompiledLP {
        let n = model.rows[0].count
        let xl = (0..<n).map { model.free.contains($0) ? -Double.infinity : 0 }
        let xu = (0..<n).map { model.free.contains($0) ? Double.infinity : 10 }
        return denseMIP(
            c: [Double](repeating: 0, count: n), rows: model.rows, rl: model.rl, ru: model.ru, xl: xl, xu: xu,
            integer: model.integer)
    }

    /// The vertex of a basis: every nonbasic structural column at the bound its status names
    /// (0 for a free one), every row whose logical is nonbasic at the side its status names,
    /// and the basic structural columns from those rows, by elimination with partial pivoting.
    private func freeVertex(of lp: CompiledLP, status: [BasisStatus]) -> [Double] {
        let n = lp.n
        var x = [Double](repeating: 0, count: n)
        for j in 0..<n where status[j] != .basic {
            x[j] = status[j] == .atUpper ? lp.xu[j] : (lp.xl[j].isFinite ? lp.xl[j] : 0)
        }
        let unknowns = (0..<n).filter { status[$0] == .basic }
        let equations = (0..<lp.m).filter { status[n + $0] != .basic }
        var matrix = equations.map { i in unknowns.map { lp.a[i, $0] } }
        var rhs = equations.map { i in
            (0..<n).reduce(status[n + i] == .atUpper ? lp.ru[i] : lp.rl[i]) { $0 - (status[$1] == .basic ? 0 : lp.a[i, $1] * x[$1]) }
        }
        let size = unknowns.count
        for col in 0..<size {
            let pivot = (col..<size).max { abs(matrix[$0][col]) < abs(matrix[$1][col]) } ?? col
            matrix.swapAt(col, pivot)
            rhs.swapAt(col, pivot)
            for r in (col + 1)..<size {
                let factor = matrix[r][col] / matrix[col][col]
                for c in col..<size { matrix[r][c] -= factor * matrix[col][c] }
                rhs[r] -= factor * rhs[col]
            }
        }
        var y = [Double](repeating: 0, count: size)
        for r in stride(from: size - 1, through: 0, by: -1) {
            var sum = rhs[r]
            for c in (r + 1)..<size { sum -= matrix[r][c] * y[c] }
            y[r] = sum / matrix[r][r]
        }
        for (t, j) in unknowns.enumerated() { x[j] = y[t] }
        return x
    }

    /// Whether `x` is within the bounds of `lp` and every row within its sides, to 1e-12 of
    /// the size of its terms.
    private func freeHolds(_ lp: CompiledLP, _ x: [Double]) -> Bool {
        for k in 0..<lp.n where !(x[k] >= lp.xl[k] && x[k] <= lp.xu[k]) { return false }
        for i in 0..<lp.m {
            var (activity, size) = (0.0, 0.0)
            for k in 0..<lp.n {
                activity += lp.a[i, k] * x[k]
                size += abs(lp.a[i, k] * x[k])
            }
            let allowance = 1e-12 * (1 + size)
            guard activity >= lp.rl[i] - allowance, activity <= lp.ru[i] + allowance else { return false }
        }
        return true
    }

    /// The feasible points of a grid: x₀ at every integer of [0, 10]; each free column, in
    /// index order, at the values from −1e6 to 1e6 of `far` and at every value that puts a row
    /// at one of its sides given the columns before it (the later ones at 0), and where it is
    /// an integer column at the integers on either side of those and at −20 … 20.
    private func freeGrid(of lp: CompiledLP, integer: Set<Int>) -> [[Double]] {
        let far: [Double] = [-1e6, -1e3, -100, -10, -1, -0.5, 0, 0.5, 1, 10, 100, 1e3, 1e6]
        var points: [[Double]] = [[]]
        for k in 0..<lp.n {
            var next: [[Double]] = []
            for partial in points {
                var values: Set<Double>
                if lp.xl[k].isFinite && lp.xu[k].isFinite {
                    values = Set(stride(from: lp.xl[k], through: lp.xu[k], by: 1))
                } else {
                    var list = far
                    for i in 0..<lp.m where lp.a[i, k] != 0 {
                        let before = partial.indices.reduce(0.0) { $0 + lp.a[i, $1] * partial[$1] }
                        for side in [lp.rl[i], lp.ru[i]] where side.isFinite { list.append((side - before) / lp.a[i, k]) }
                    }
                    if integer.contains(k) {
                        list = list.flatMap { [$0.rounded(.down), $0.rounded(.up)] } + (-20...20).map(Double.init)
                    }
                    values = Set(list)
                }
                for v in values.sorted() { next.append(partial + [v]) }
            }
            points = next
        }
        return points.filter { freeHolds(lp, $0) }
    }

    /// The cut of the row of `model` by the product's own steps, with the problem, the vertex
    /// and the substitution before the step; `nil` for a row that `gomoryRow` refuses.
    private func freeCutOfTheRow(of model: FreeColumnModel) throws -> (
        lp: CompiledLP, point: [Double], unpaid: GomoryCuts.Substitution, today: Result<Cut, GomoryCuts.Refusal>,
        result: Result<Cut, GomoryCuts.Refusal>
    )? {
        let lp = freeProblem(of: model)
        let basis = Basis(status: model.status, basic: model.status.indices.filter { model.status[$0] == .basic }.map { Int32($0) })
        let point = freeVertex(of: lp, status: model.status)
        let row = try Tableau(lp: lp, basis: basis, x: point).row(ofBasicColumn: model.rowOf)
        guard let gomory = try? GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: point).get() else { return nil }
        var unpaid = GomoryCuts.Substitution(structuralColumns: lp.n)
        unpaid.substituteStructurals(of: gomory)
        unpaid.substituteLogicals(of: gomory, lp: lp)
        let today = GomoryCuts.weakenedCut(of: unpaid, row: gomory, bounds: GomoryCuts.bounds(of: lp))
        let result = GomoryCuts.gomoryCut(fromRow: row, lp: lp, basis: basis, x: point, minEfficacy: 0)
        return (lp, point, unpaid, today, result)
    }

    @Test func theRowsOfAFamilyThatTouchesFreeColumnsKeepTheirCuts() throws {
        // For each model of `freeColumnFamily`: the row is accepted by `gomoryRow`; without the
        // step the cut is refused as `.unbounded` on a free column (the finding); with it a cut
        // comes back, violated at the vertex by the whole 1 of the cut on the shifted variables
        // less what the derivation and the cleaning take off (1e-9·(1 + |lower|) of §6.7 and
        // the measured errors, 1e-8 at most here; 1e-4 more in the two models where `gomoryRow`
        // raises a term on the row outside the cut), and holding to 1e-9 at every feasible point
        // of the grid, the points far out on a free column among them where the rows let it go
        // there. Measured: violated by 0.99999998 to 0.999999998 (0.9998999930 in the two), 9 to
        // 279 points a model, 11 of them at ±1e6 in each of the 10 models whose free column has
        // a side open to it (the ordinary ones and all but the last of the own column); the least spare 2.5e-9, at the points on the cut x₀ = ⌊r/3⌋.
        let family = freeColumnFamily()
        #expect(family.count == 23)
        var modelsFarOut = 0
        for model in family {
            let cutOfTheRow = try #require(try freeCutOfTheRow(of: model), "\(model.name): the row is refused")
            if case .failure(.unbounded(let column)) = cutOfTheRow.today {
                #expect(model.free.contains(Int(column)), "\(model.name): \(cutOfTheRow.today)")
            } else {
                Issue.record("\(model.name): no free column with an error, \(cutOfTheRow.unpaid)")
            }
            guard case .success(let cut) = cutOfTheRow.result else {
                Issue.record("\(model.name): \(cutOfTheRow.result)")
                continue
            }
            let (lp, point) = (cutOfTheRow.lp, cutOfTheRow.point)
            let violation = cut.violation(at: point)
            #expect(violation >= model.leastViolation && violation < 1, "\(model.name): \(violation)")
            let grid = freeGrid(of: lp, integer: Set(model.integer))
            var worst = (violation: -Double.infinity, at: [Double]())
            for x in grid where cut.violation(at: x) > worst.violation { worst = (cut.violation(at: x), x) }
            #expect(worst.violation <= 1e-9 && grid.count >= 9, "\(model.name): \(cut) at \(worst.at), \(grid.count) points")
            let farOut = grid.filter { x in model.free.contains { abs(x[$0]) >= 1e6 } }.count
            #expect(farOut == 0 || farOut == 11, "\(model.name): \(farOut) points far out")
            if farOut > 0 { modelsFarOut += 1 }
            // The row outside the cut is needed: without it the cut is refused.
            if let needed = model.needsRow {
                var without = model
                without.rows.remove(at: needed)
                without.rl.remove(at: needed)
                without.ru.remove(at: needed)
                without.status.remove(at: model.rows[0].count + needed)
                let refused = try #require(try freeCutOfTheRow(of: without), "\(model.name) without row \(needed)")
                #expect(freeRefusedAsCleaned(refused.result), "\(model.name) without row \(needed): \(refused.result)")
            }
        }
        #expect(modelsFarOut == 10)
    }

    /// Whether the cut was refused by `Cut.clean`.
    private func freeRefusedAsCleaned(_ result: Result<Cut, GomoryCuts.Refusal>) -> Bool {
        if case .failure(.cleaned) = result { return true }
        return false
    }

    // MARK: An exact small coefficient on a free column (fix cycle 1 of finding 1 of the closing
    // review of CUT-06): brought to 0 by a row where the cut of today is refused as `.cleaned`

    /// The row of y₁ in a problem of the shape of the finding's instance: y₀ ≤ −7 continuous,
    /// y₁ integer in [−3, 2], the other columns free, max y₁; the statuses name the basis and
    /// `point` is its vertex. With the problem, the cut of the row on the shifted variables, the
    /// substitution before the step, the bounds `gomoryCut` reads, and what `gomoryCut` answers.
    private func freeExactRow(
        _ rows: [[Double]], rl: [Double], ru: [Double], status: [BasisStatus], point: [Double]
    ) throws -> (
        lp: CompiledLP, gomory: GomoryCuts.GomoryRow, unpaid: GomoryCuts.Substitution, bounds: GomoryCuts.Bounds,
        result: Result<Cut, GomoryCuts.Refusal>
    ) {
        let n = rows[0].count
        let free = [Double](repeating: .infinity, count: n - 2)
        let lp = denseMIP(
            c: [0, 1] + [Double](repeating: 0, count: n - 2), rows: rows, rl: rl, ru: ru, xl: [-.infinity, -3] + free.map { -$0 },
            xu: [-7, 2] + free, integer: [1], sense: .maximize)
        let basis = Basis(status: status, basic: status.indices.filter { status[$0] == .basic }.map { Int32($0) })
        let row = try Tableau(lp: lp, basis: basis, x: point).row(ofBasicColumn: 1)
        let gomory = try GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: point).get()
        var unpaid = GomoryCuts.Substitution(structuralColumns: lp.n)
        unpaid.substituteStructurals(of: gomory)
        unpaid.substituteLogicals(of: gomory, lp: lp)
        let result = GomoryCuts.gomoryCut(fromRow: row, lp: lp, basis: basis, x: point, minEfficacy: 0)
        return (lp, gomory, unpaid, GomoryCuts.bounds(of: lp), result)
    }

    /// The cut `gomoryCut` makes of a substitution after the step: `weakenedCut`, then `clean`
    /// against the structural bounds with `minEfficacy` 0, as `gomoryCut` composes them.
    private func freeCleanedCut(
        of substitution: GomoryCuts.Substitution, gomory: GomoryCuts.GomoryRow, lp: CompiledLP, bounds: GomoryCuts.Bounds,
        at point: [Double]
    ) -> Cut? {
        guard case .success(let cut) = GomoryCuts.weakenedCut(of: substitution, row: gomory, bounds: bounds) else { return nil }
        return cut.clean(
            against: lp, minEfficacy: 0, at: point, lower: Array(bounds.lower[..<lp.n]), upper: Array(bounds.upper[..<lp.n]))
    }

    /// Whether two cuts are the same, bit for bit: columns, coefficients, right-hand side, efficacy.
    private func freeSameCut(_ a: Cut, _ b: Cut) -> Bool {
        a.columns == b.columns && a.coefficients.map(\.bitPattern) == b.coefficients.map(\.bitPattern)
            && a.lower.bitPattern == b.lower.bitPattern && a.efficacy.bitPattern == b.efficacy.bitPattern
            && a.family == b.family
    }

    /// Points of these problems with y₁ integer, y₀ from −7 to −256 and y₂ = ±y₀/2 (exact in
    /// doubles), extra columns as `rest` gives them: every row holds (the first row leaves
    /// y₁ ≤ 1 for every y₀ ≥ −1e24, as in the finding's test).
    private func freeExactFeasible(sign: Double, rest: (Double) -> [Double] = { _ in [] }) -> [[Double]] {
        [-7.0, -8, -100, -256].flatMap { y0 in [-3.0, -1, 0, 1].map { y1 in [y0, y1, sign * y0 / 2] + rest(y0) } }
    }

    @Test func anExactSmallCoefficientIsBroughtToZeroByTheSideItsSignNeeds() throws {
        // The finding's instance with a third row on y₂ alone whose logical is basic:
        // −5.000000000000004e-10·y₀ + y₁ + 1e-9·y₂ ≤ 1.5, −0.5·y₀ + y₂ = 0 and 2·y₂ ≥ −256 or
        // 2·y₂ ≤ 256; y₁, y₂ and the third logical basic, at (−7, 1.5, −3.5). The third row is
        // no term of the cut, which is the finding's: before the step (1e-9, −2, −2e-9), every
        // error 0 (pinned below), the constant −3 with an error of some 5.8e-24 from the term
        // on y₀. y₂ is exact and below the floor of the step, `Cut.floorRatio`·2 (about 4e-6),
        // and below 0: it needs a side that raises it, s = sign(σ·a) = +1
        // (`R11_known_sign_reaches_zero` with E = 0). Today no column has an error, nothing is
        // paid, and `clean` refuses the free column: `.cleaned`.
        // - 2·y₂ ≥ −256 (σ = +1, a = 2: raises, b = −256) and the lower side of the equality
        //   (σ = +1, a = 1: raises, b = 0); neither is of the cut, and the larger |a| comes
        //   first: the third row. Δ = |ĉ| / |a| = 2e-9 / 2 = 1e-9, exact (the coefficient is
        //   2 × the double 1e-9); the row holds nothing else; the constant's error grows by
        //   Δ·256 = 2.56e-7, exact, upward: the double above it, the 5.8e-24 being below its
        //   unit in the last place (5.3e-23).
        // - 2·y₂ ≤ 256 (σ = −1, a = 2: lowers) is not of the direction, though its |a| is the
        //   larger: the equality's lower side pays, Δ = 2e-9 / 1 = 2e-9, y₀ gets Δ·0.5 = 1e-9,
        //   exact, and the constant Δ·0 = 0.
        // The mirror, y₂ replaced by −y₂ in every row (ĉ = +2e-9, s = −1 needed): −2·y₂ ≥ −256
        // (σ = +1, a = −2: lowers) pays as the first; −2·y₂ ≤ 256 (σ = −1, a = −2: raises) is
        // not used, and the equality's lower side (σ = +1, a = −1: lowers) pays as the second.
        // The same numbers. The cut is then what `weakenedCut` and `clean` make of them: y₀,
        // with its error 1e-9 and the upper bound −7 only, moves to 1e-9 − 1e-9 = 0 and leaves,
        // or keeps 1e-9 and is dropped at −7; −2·y₁ ≥ about −2: y₁ ≤ 1.
        let c0 = -5.000000000000004e-10
        let (none, d) = (Double.infinity, 2 * 1e-9)
        for sign in [1.0, -1] {
            for (third, byTheThird) in [((-256.0, none), true), ((-none, 256.0), false)] {
                let (cut, why) = try freeExactRowPaid(
                    rows: [[c0, 1, sign * 1e-9], [-0.5, 0, sign], [0, 0, sign * 2]], rl: [-none, 0, third.0],
                    ru: [1.5, 0, third.1], sign: sign,
                    paid: { unpaid in
                        var after = unpaid
                        after.coefficient[2] = 0
                        if byTheThird {
                            #expect(Tableau.sumUpward(unpaid.constantError, 0x1p8 * (d / 2)) == (0x1p8 * (d / 2)).nextUp)
                            after.constantError = (0x1p8 * (d / 2)).nextUp
                        } else {
                            after.coefficientError[0] = d / 2
                        }
                        return after
                    })
                #expect(cut != nil, "\(why)")
            }
        }
    }

    /// The finding's instance with `rows` (three columns, the third row's logical basic, the
    /// sign of y₂ as `sign`): the substitution before the step is pinned, and `gomoryCut` gives
    /// exactly the cut of the substitution that `paid` derives from it, which is violated at
    /// the vertex by more than 0.99 and holds at the points of `freeExactFeasible`.
    private func freeExactRowPaid(
        rows: [[Double]], rl: [Double], ru: [Double], sign: Double,
        paid: (GomoryCuts.Substitution) -> GomoryCuts.Substitution
    ) throws -> (cut: Cut?, why: String) {
        let point: [Double] = [-7, 1.5, sign * -3.5]
        let status: [BasisStatus] = [.atUpper, .basic, .basic, .atUpper, .fixed, .basic]
        let (lp, gomory, unpaid, bounds, result) = try freeExactRow(rows, rl: rl, ru: ru, status: status, point: point)
        let why = "rows \(rows), sides \(rl) \(ru)"
        try #require(unpaid.coefficient == [1e-9, -2, -sign * 2e-9] && unpaid.coefficientError == [0, 0, 0], "this holds today: \(why)")
        try #require(unpaid.constant == -3 && unpaid.constantError > 0 && unpaid.constantError < 1e-23, "this holds today: \(why)")
        try #require(2e-9 + 0 < Cut.floorRatio * 2, "below the floor of the step")
        let expected = try #require(
            freeCleanedCut(of: paid(unpaid), gomory: gomory, lp: lp, bounds: bounds, at: point), "the derived cut: \(why)")
        guard case .success(let cut) = result else {
            Issue.record("\(why): \(result), expected \(expected)")
            return (nil, why)
        }
        #expect(freeSameCut(cut, expected), "\(why): \(cut), expected \(expected)")
        #expect(cut.violation(at: point) > 0.99, "\(why): \(cut)")
        for x in freeExactFeasible(sign: sign) {
            #expect(cut.violation(at: x) <= 1e-9 * max(1, abs(x[0])), "\(why): \(x), \(cut)")
        }
        return (cut, why)
    }

    @Test func anExactSmallCoefficientWithoutASideOfItsDirectionKeepsTheAnswerOfToday() throws {
        // −2⁻²¹·y₀ + y₁ + 2⁻²⁰·y₂ ≤ 1.5 and −2⁻⁵·y₀ + 2⁻⁴·y₂ ≤ 0, both at their upper sides,
        // y₁ and y₂ basic, at (−7, 1.5, −3.5). The row of y₁ is y₁ = 1.5 − t₀ + 2⁻¹⁶·t₁ (t₀ and t₁
        // the two slacks, y₀'s entry 2⁻²¹ − 2⁻²⁰·0.5 = 0), f₀ = 0.5, γ₀ = 1 / (1 − f₀) = 2 and
        // γ₁ = 2⁻¹⁶ / f₀ = 2⁻¹⁵ (no small term: 2⁻¹⁵ is above 2e-6 × 2). y₂ gets −2·2⁻²⁰ − 2⁻¹⁵·2⁻⁴
        // = −2⁻¹⁸, about −3.81e-6: exact, below the floor (about 4e-6) and below 0. Both sides
        // that hold it lower it (σ = −1, a = 2⁻²⁰ and 2⁻⁴ > 0): no side raises it, nothing can
        // bring it to 0, and the answer is today's, `.cleaned`.
        let none = Double.infinity
        let (_, _, unpaid, _, result) = try freeExactRow(
            [[-0x1p-21, 1, 0x1p-20], [-0x1p-5, 0, 0x1p-4]], rl: [-none, -none], ru: [1.5, 0],
            status: [.atUpper, .basic, .basic, .atUpper, .atUpper], point: [-7, 1.5, -3.5])
        try #require(unpaid.coefficient == [0x1p-19, -2, -0x1p-18] && unpaid.coefficientError == [0, 0, 0], "\(unpaid)")
        try #require(0x1p-18 < Cut.floorRatio * 2)
        #expect(freeRefusedAsCleaned(result), "\(result)")
    }

    @Test func aSecondFreeColumnChargedByTheZeroingIsPaidByARowOfItsOwn() throws {
        // The finding's instance with a fourth column y₃, free, in the equality row, and a row of
        // its own: −0.5·y₀ + y₂ + y₃ = 4 and y₃ = 4, both fixed, y₁, y₂ and y₃ basic, at
        // (−7, 1.5, −3.5, 4). The row of y₁ and its cut are the finding's: before the step
        // (1e-9, −2, −2e-9, 0), every error 0, the constant −3 with its error of 5.8e-24.
        // y₂ is brought to 0 by the lower side of the equality row (σ = +1, a = 1, b = 4; the
        // first row lowers it): Δ = 2e-9, y₀ gets Δ·0.5 = 1e-9, y₃ gets Δ·1 = 2e-9 and the
        // constant Δ·4 = 8e-9, each exact and the sum upward. y₃ now carries an error, and the
        // pays of today take it (step 3: 0 within ±2e-9, below the floor): the equality row holds
        // the paid y₂, so y₃'s own row, both of its sides (`R12_two_pays_reach_zero`): up to
        // H = 2e-9, Δ₁ = (2e-9 + 2e-9) / 1 = 4e-9 and the constant 4·Δ₁ = 1.6e-8; then from H, now
        // exact, to 0, Δ₂ = 2e-9 and the constant 4·Δ₂ = 8e-9. y₃ leaves the cut, y₀ keeps its
        // error 1e-9, the constant's error is 5.8e-24 + 8e-9 + 1.6e-8 + 8e-9, each sum upward.
        let c0 = -5.000000000000004e-10
        let (none, d) = (Double.infinity, 2 * 1e-9)
        let point: [Double] = [-7, 1.5, -3.5, 4]
        let (lp, gomory, unpaid, bounds, result) = try freeExactRow(
            [[c0, 1, 1e-9, 0], [-0.5, 0, 1, 1], [0, 0, 0, 1]], rl: [-none, 4, 4], ru: [1.5, 4, 4],
            status: [.atUpper, .basic, .basic, .basic, .atUpper, .fixed, .fixed], point: point)
        try #require(unpaid.coefficient == [1e-9, -2, -d, 0] && unpaid.coefficientError == [0, 0, 0, 0], "\(unpaid)")
        var paid = unpaid
        (paid.coefficient[2], paid.coefficientError[0]) = (0, d / 2)
        paid.constantError = Tableau.sumUpward(Tableau.sumUpward(Tableau.sumUpward(unpaid.constantError, 4 * d), 8 * d), 4 * d)
        let expected = try #require(freeCleanedCut(of: paid, gomory: gomory, lp: lp, bounds: bounds, at: point))
        // Without the pays of y₃ the cut is refused: y₃ keeps its error 2e-9 and no bound.
        var unpaidY3 = paid
        (unpaidY3.coefficientError[3], unpaidY3.constantError) = (d, Tableau.sumUpward(unpaid.constantError, 4 * d))
        #expect(GomoryCuts.weakenedCut(of: unpaidY3, row: gomory, bounds: bounds).map { _ in 0 } == .failure(.unbounded(column: 3)))
        guard case .success(let cut) = result else {
            Issue.record("\(result), expected \(expected)")
            return
        }
        #expect(freeSameCut(cut, expected), "\(cut), expected \(expected)")
        #expect(cut.violation(at: point) > 0.99, "\(cut)")
        for x in freeExactFeasible(sign: 1, rest: { _ in [4] }) {
            #expect(cut.violation(at: x) <= 1e-9 * max(1, abs(x[0])), "\(x), \(cut)")
        }
    }

    @Test func aSecondFreeColumnChargedByTheZeroingWithoutARowKeepsTheAnswerOfToday() throws {
        // The finding's instance with y₃ free in two equality rows that both hold y₂:
        // −y₀ + y₂ + y₃ = 0 and y₂ − y₃ = 0, both fixed, y₁, y₂ and y₃ basic, at
        // (−7, 1.5, −3.5, −3.5); the row of y₁ and its cut are the finding's, (1e-9, −2, −2e-9, 0)
        // before the step, every error 0. Either row raises y₂ (σ = +1, a = 1); the lower row
        // pays it to 0 and charges y₃ with 2e-9; then every row that holds y₃ holds the paid y₂,
        // and y₃ keeps its error: the step gives no cut, and the answer is today's, `.cleaned`
        // (not `.unbounded`, which is the step's and not the row's).
        let c0 = -5.000000000000004e-10
        let none = Double.infinity
        let (_, _, unpaid, _, result) = try freeExactRow(
            [[c0, 1, 1e-9, 0], [-1, 0, 1, 1], [0, 0, 1, -1]], rl: [-none, 0, 0], ru: [1.5, 0, 0],
            status: [.atUpper, .basic, .basic, .basic, .atUpper, .fixed, .fixed], point: [-7, 1.5, -3.5, -3.5])
        try #require(unpaid.coefficient == [1e-9, -2, -2e-9, 0] && unpaid.coefficientError == [0, 0, 0, 0], "\(unpaid)")
        #expect(freeRefusedAsCleaned(result), "\(result)")
    }

    @Test func aRowThatHasACutTodayKeepsItBitForBit() throws {
        // A row with a cut today whose substitution holds an exact coefficient below the floor
        // of the step on a free column. −2⁻²¹·y₀ + y₁ + 2⁻²⁰·y₂ + 0.5·y₃ ≤ 1.5 and
        // −2⁻⁵·y₀ + 2⁻⁴·y₂ + 2⁻⁴⁵·y₃ ≤ 0 at their upper sides, y₃ = 0 fixed, 2·y₂ ≥ −256 with
        // its logical basic; y₁, y₂, y₃ basic, at (−7, 1.5, −3.5, 0). The row of y₁ is that of
        // `anExactSmallCoefficientWithoutASideOfItsDirectionKeepsTheAnswerOfToday` (γ₀ = 2,
        // γ₁ = 2⁻¹⁵); y₂ gets the exact −2⁻¹⁸, below the floor, and y₃ gets −2·0.5 − 2⁻¹⁵·2⁻⁴⁵
        // = −1 − 2⁻⁶⁰, stored −1 with the error 2⁻⁶⁰. Today's pays: y₃ by the first row's side
        // (of the cut, the larger |a|), which charges y₂; y₂ then carries an error and is
        // brought to 0 by 2·y₂ ≥ −256 (step 3). Bringing the exact y₂ to 0 first, as the
        // reviewer's experiment did for every row, takes that row for y₂ and leaves y₃ to
        // y₃ = 0: another cut. The cut of today, pinned from the code before the repair:
        // columns [1, 3], (−1.9999999999999993, −1.0000000000000002), the right-hand side
        // −2.00047493281005 and the efficacy 0.4470011990903542, bit for bit.
        let none = Double.infinity
        let (_, _, unpaid, _, result) = try freeExactRow(
            [[-0x1p-21, 1, 0x1p-20, 0.5], [-0x1p-5, 0, 0x1p-4, 0x1p-45], [0, 0, 0, 1], [0, 0, 2, 0]],
            rl: [-none, -none, 0, -256], ru: [1.5, 0, 0, none],
            status: [.atUpper, .basic, .basic, .basic, .atUpper, .atUpper, .fixed, .basic], point: [-7, 1.5, -3.5, 0])
        try #require(unpaid.coefficient == [0x1p-19, -2, -0x1p-18, -1] && unpaid.coefficientError == [0, 0, 0, 0x1p-60], "\(unpaid)")
        try #require(0x1p-18 < Cut.floorRatio * 2)
        let cut = try #require(try? result.get(), "\(result)")
        #expect(cut.columns == [1, 3] && cut.family == .gomory, "\(cut)")
        #expect(cut.coefficients.map(\.bitPattern) == [0xbfff_ffff_ffff_fffd, 0xbff0_0000_0000_0001], "\(cut)")
        #expect(cut.lower.bitPattern == 0xc000_00f9_0067_1880 && cut.efficacy.bitPattern == 0x3fdc_9baa_ead7_6a30, "\(cut)")
    }
}
