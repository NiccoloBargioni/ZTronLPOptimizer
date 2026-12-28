// The joint pay of the free columns of a Gomory cut, by itself: what `GomoryCuts.Substitution.payFreeColumnsTogether` does
// with rows that can pay and with rows that cannot, and its parts (`GomoryJointPay.swift`; the mathematics is in
// `verification/lean/GomoryJointPay.lean`). The cuts that come of it are tested in `CutTests+JointPay.swift`, where
// `ExpansionSum` is.

import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

@Suite struct CutJointPayPartsTests {
    private let none = Double.infinity

    // MARK: The guards, each with a healthy case beside it

    /// The numbers of a cut over `rows`, the free columns first, handed to the step with the rows' logicals nonbasic.
    private func together(
        _ coefficient: [Double], errors: [Double], rows: [[Double]], sides: [(Double, Double)], columns: [(Double, Double)]
    ) -> (isPaid: Bool, after: GomoryCuts.Substitution) {
        let lp = denseMIP(
            c: [Double](repeating: 0, count: coefficient.count), rows: rows, rl: sides.map { $0.0 }, ru: sides.map { $0.1 },
            xl: columns.map { $0.0 }, xu: columns.map { $0.1 }, integer: [])
        var substitution = GomoryCuts.Substitution(structuralColumns: coefficient.count)
        (substitution.coefficient, substitution.coefficientError) = (coefficient, errors)
        let gomory = GomoryCuts.GomoryRow(terms: [], fraction: 0.5, valueError: 0, dropped: 0, basicColumn: 0)
        var status = columns.map { $0.0 == -none && $0.1 == none ? BasisStatus.basic : BasisStatus.atLower }
        status += [BasisStatus](repeating: .atLower, count: sides.count)
        let isPaid = substitution.payFreeColumnsTogether(
            of: gomory, lp: lp, bounds: GomoryCuts.bounds(of: lp), basis: Basis(status: status, basic: []))
        return (isPaid, substitution)
    }

    /// Whether what the step left is implied by what it was handed, at each `x` within the rows' sides, for every exact cut
    /// that the numbers handed in allow: with each free coefficient at either end of its error, the left side lost is at
    /// most what the new errors cover. `x` has 0 on the columns with a bound.
    private func isImplied(
        _ coefficient: [Double], errors: [Double], by after: GomoryCuts.Substitution, at points: [[Double]]
    ) -> Bool {
        points.allSatisfy { x in
            let new = expansionDot(after.coefficient, x) - ExpansionSum(after.constant) + ExpansionSum(after.constantError)
            var old = expansionDot(coefficient, x)
            for (e, v) in zip(errors, x) { old = old + ExpansionSum(e) * ExpansionSum(abs(v)) }
            return (new - old).sign >= 0
        }
    }

    @Test func twoRowsWithEntriesFarApartArePaidTogether() throws {
        // Regular, though the entries of a row are 1.4e6 apart: the pivots are measured by their row, and the inverse
        // passes. Rows with two sides need no base multipliers: both free coefficients end as given and exact, and x₂ and
        // the constant take the price, the multipliers' margins.
        let (coefficient, errors) = ([1.5, -399_500, 1], [3e-16, 6e-11, 0])
        let paid = together(
            coefficient, errors: errors, rows: [[0.5, 700_000, 1], [1, -0.3, 2]], sides: [(0, 0), (1, 1)],
            columns: [(-none, none), (-none, none), (0, none)])
        #expect(paid.isPaid && paid.after.coefficientError[0] == 0 && paid.after.coefficientError[1] == 0)
        #expect(paid.after.coefficient == coefficient)
        #expect(paid.after.coefficientError[2] > 0 && paid.after.coefficientError[2] < 1e-14, "\(paid.after)")
        #expect(paid.after.constantError > 0 && paid.after.constantError < 1e-14)
    }

    @Test func twoRowsInWhichTheFreeColumnsAreParallelKeepTheRefusal() {
        // `J8_equal_columns_cannot_be_paid`: x₁ is twice x₀ in both rows, and nothing moves the one without the other. A
        // second column that differs by 2⁻⁵⁰ is no better: the inverse is rounding, and nothing is changed.
        for skew in [0, 0x1p-50] {
            let (coefficient, errors) = ([1.0, 2, 1], [1e-16, 1e-16, 0])
            let paid = together(
                coefficient, errors: errors, rows: [[0.7, 1.4, 1], [3, 6 + 6 * skew, 1]], sides: [(0, 0), (1, 1)],
                columns: [(-none, none), (-none, none), (0, none)])
            #expect(!paid.isPaid && paid.after.coefficient == coefficient && paid.after.coefficientError == errors, "\(skew)")
        }
    }

    @Test func threeRowsWithOneSideEachBringBothColumnsToZero() {
        // Coefficients that are rounding, 0 ± E, have to end at exactly 0, and every row pays in one direction only: with
        // 3x₁ ≥ 0, x₀ + x₁/3 ≤ 5 and x₀ − 0.3·x₁ ≥ 2 the three directions (0, 3), (−1, −1/3), (1, −0.3) reach every side of
        // 0 together, and no two of them do (the instance is the shape of the review's problem 187).
        let (coefficient, errors) = ([1e-17, -2e-17, 1], [1e-16, 1e-15, 0])
        let rows: [[Double]] = [[0, 3, -1], [1, 1.0 / 3, 2], [1, -0.3, 1]]
        let paid = together(
            coefficient, errors: errors, rows: rows, sides: [(0, none), (-none, 5), (2, none)],
            columns: [(-none, none), (-none, none), (0, none)])
        #expect(paid.isPaid && paid.after.coefficient[0] == 0 && paid.after.coefficient[1] == 0, "\(paid.after)")
        #expect(paid.after.coefficientError[0] == 0 && paid.after.coefficientError[1] == 0 && paid.after.coefficientError[2] > 0)
        #expect(paid.after.constantError < 1e-13)
        // Within the three sides with x₂ = 0: x₁ ≥ 0, 2 + 0.3·x₁ ≤ x₀ ≤ 5 − x₁/3.
        let points: [[Double]] = [[2, 0, 0], [5, 0, 0], [3, 1, 0], [3.25, 4, 0], [2.5, 0.5, 0], [3.4, 4.5, 0]]
        #expect(isImplied(coefficient, errors: errors, by: paid.after, at: points), "\(paid.after)")
    }

    @Test func rowsWhoseSidesAllPushOneWayKeepTheRefusal() {
        // The same three rows with the last one's side turned: x₀ is lowered by both rows that hold it, and a coefficient
        // that may lie below 0 cannot be brought to 0 (`J9_the_sign_is_asked`).
        let (coefficient, errors) = ([1e-17, -2e-17, 1], [1e-16, 1e-15, 0])
        let rows: [[Double]] = [[0, 3, -1], [1, 1.0 / 3, 2], [1, -0.3, 1]]
        let paid = together(
            coefficient, errors: errors, rows: rows, sides: [(0, none), (-none, 5), (-none, 2)],
            columns: [(-none, none), (-none, none), (0, none)])
        #expect(!paid.isPaid && paid.after.coefficient == coefficient && paid.after.coefficientError == errors)
        // An ordinary coefficient may end anywhere near its value, and one row that lowers it is enough.
        let ordinary = together(
            [1, 0.5, 1], errors: errors, rows: rows, sides: [(0, none), (-none, 5), (-none, 2)],
            columns: [(-none, none), (-none, none), (0, none)])
        #expect(ordinary.isPaid && ordinary.after.coefficientError[0] == 0 && ordinary.after.coefficientError[1] == 0)
        #expect(ordinary.after.coefficient[0] < 1 && ordinary.after.coefficient[0] > 1 - 1e-12, "\(ordinary.after)")
    }

    /// Coefficients 1e-7 on x₀ and ±3e-20 on x₁, both below the floor of 2e-6, with x₀ ≤ 5 to lower the one and x₁ ≥ 0 to
    /// raise the other: each column has a row of its own.
    private func farApart(_ second: Double) -> (isPaid: Bool, after: GomoryCuts.Substitution) {
        together(
            [1e-7, second, 1], errors: [1e-23, 1e-22, 0], rows: [[1, 0, 1], [0, 1, 1]], sides: [(-none, 5), (0, none)],
            columns: [(-none, none), (-none, none), (0, none)])
    }

    @Test func aCoefficientFarBelowTheOtherIsPaidOnItsOwnScale() {
        // 3e-20 is 3e-13 of 1e-7, and is not taken for the rounding of it: both columns end at 0.
        let paid = farApart(-3e-20)
        #expect(paid.isPaid && paid.after.coefficient[0] == 0 && paid.after.coefficient[1] == 0, "\(paid.after)")
        #expect(abs(paid.after.constant + 5e-7) < 1e-20 && paid.after.constantError < 1e-20, "\(paid.after)")
        let points: [[Double]] = [[5, 0, 0], [5, 1e30, 0], [-1e30, 0, 0], [-1e30, 1e30, 0]]
        #expect(isImplied([1e-7, -3e-20, 1], errors: [1e-23, 1e-22, 0], by: paid.after, at: points), "\(paid.after)")
    }

    @Test func aCoefficientFarBelowTheOtherThatItsRowPushesAwayKeepsTheRefusal() {
        // With +3e-20 the row x₁ ≥ 0 would have to be subtracted: to drop the term would cut off every point with x₁
        // large enough, however small it is beside the other.
        let refused = farApart(3e-20)
        #expect(!refused.isPaid && refused.after.coefficient == [1e-7, 3e-20, 1], "\(refused.after)")
        #expect(refused.after.coefficientError == [1e-23, 1e-22, 0])
    }

    @Test func aRowWithTwoSidesWhoseSignIsNotKnownIsChargedItsLargerSide() {
        // One free column, 0.7·x₀ + x₁ in [−3, 50], the coefficient 2 ± 1e-15: the multiplier is within about 1.4e-15 of 0
        // on either side, so either side of the row may be the one added, and the constant takes 50 times that as an
        // error. With both sides 50 it is the same number, whatever the sign, and nothing more is charged.
        let free: [(Double, Double)] = [(-none, none), (0, none)]
        let ranged = together([2, 1], errors: [1e-15, 0], rows: [[0.7, 1]], sides: [(-3, 50)], columns: free)
        #expect(ranged.isPaid && ranged.after.coefficient[0] == 2 && ranged.after.coefficientError[0] == 0)
        let margin = ranged.after.coefficientError[1]
        #expect(margin >= 1e-15 / 0.7 && margin < 1.01e-15 / 0.7, "\(margin)")
        #expect(abs(ranged.after.constantError / margin - 50) < 0.01, "\(ranged.after)")
        let fixed = together([2, 1], errors: [1e-15, 0], rows: [[0.7, 1]], sides: [(50, 50)], columns: free)
        #expect(fixed.isPaid && abs(fixed.after.constantError / margin - 50) < 0.01, "\(fixed.after)")
        // At the lower side with x₁ = 0, and at the upper one.
        let ends: [[Double]] = [[-4.2857142857, 0], [71.428571428, 0]]
        #expect(isImplied([2, 1], errors: [1e-15, 0], by: ranged.after, at: ends))
    }

    @Test func sixteenColumnsArePaidTogetherAndSeventeenAreNot() {
        // Rows 0.7·x_i + 0.3·x_{i+1} + y = i, one for each free column, the last without a next: every column shares its row
        // with the next, so the first one's error takes all of them into the system. `jointPayColumns` is 16.
        for size in [15, 16, 17] {
            var rows = [[Double]](repeating: [Double](repeating: 0, count: size) + [1], count: size)
            for i in 0..<size {
                rows[i][i] = 0.7
                if i + 1 < size { rows[i][i + 1] = 0.3 }
            }
            let coefficient = [Double](repeating: 1, count: size + 1)
            let errors = [1e-16] + [Double](repeating: 0, count: size)
            var columns = [(Double, Double)](repeating: (-none, none), count: size)
            columns.append((0, none))
            let paid = together(
                coefficient, errors: errors, rows: rows, sides: (0..<size).map { (Double($0), Double($0)) }, columns: columns)
            #expect(paid.isPaid == (size <= GomoryCuts.Substitution.jointPayColumns), "\(size)")
            if !paid.isPaid { #expect(paid.after.coefficient == coefficient && paid.after.coefficientError == errors) }
        }
        #expect(GomoryCuts.Substitution.jointPayColumns == 16)
    }

    // MARK: `payTogether`, which proves and applies, handed choices that the step never makes

    /// What `payTogether` makes of `inverse` and `base` for the numbers of a cut over `rows`, in the order given; the columns
    /// without a bound are to be made exact, and none of them is brought to 0.
    private func proved(
        _ coefficient: [Double], errors: [Double], rows: [[Double]], sides: [(Double, Double)], columns: [(Double, Double)],
        inverse: [[Double]], base: [Double]
    ) -> (isPaid: Bool, after: GomoryCuts.Substitution) {
        let lp = denseMIP(
            c: [Double](repeating: 0, count: coefficient.count), rows: rows, rl: sides.map { $0.0 }, ru: sides.map { $0.1 },
            xl: columns.map { $0.0 }, xu: columns.map { $0.1 }, integer: [])
        var substitution = GomoryCuts.Substitution(structuralColumns: coefficient.count)
        (substitution.coefficient, substitution.coefficientError) = (coefficient, errors)
        let free: [Int] = columns.indices.filter { columns[$0].0 == -none && columns[$0].1 == none }
        let entries: [[Double]] = rows.map { row in free.map { row[$0] } }
        let isPaid = substitution.payTogether(
            (free, Array(rows.indices), entries), inverse: inverse, base: base,
            broughtToZero: [Bool](repeating: false, count: free.count), lp: lp, bounds: GomoryCuts.bounds(of: lp))
        return (isPaid, substitution)
    }

    /// Whether the numbers of a cut Σ c_k·x_k ≥ 1 + constant, each known to within its error, admit `x`: whether the loosest
    /// cut within the errors holds there, decided without rounding. An infinite error admits every point.
    private func admits(_ numbers: GomoryCuts.Substitution, _ x: [Double]) -> Bool {
        guard numbers.constantError.isFinite && numbers.coefficientError.allSatisfy(\.isFinite) else { return true }
        let left = expansionDot(numbers.coefficient, x) + expansionDot(numbers.coefficientError, x.map { abs($0) })
        let right = ExpansionSum(1) + ExpansionSum(numbers.constant) - ExpansionSum(numbers.constantError)
        return (left - right).sign >= 0
    }

    @Test func anInverseThatIsNotOneIsRefusedAndNothingIsChanged() throws {
        // Rows with both sides and the base 0, which every margin suits, and rows with a lower side alone and the base 1,
        // far beyond the margins: what is handed in as the inverse decides alone (`hG` and `htest` of
        // `J7_free_columns_paid_together`). Beside an entry of 7e5 an error of 1e-3 makes a residual of 700. On the diagonal
        // that is refused. Beside the diagonal it is not: the margin of the one column pays for the other's, and the
        // hypotheses hold.
        let (coefficient, errors) = ([1.0, -2, 1], [0x1p-30, 0x1p-30, 0])
        let columns: [(Double, Double)] = [(-none, none), (-none, none), (0, none)]
        func pay(_ rows: [[Double]], _ inverse: [[Double]], oneSided: Bool) -> (isPaid: Bool, after: GomoryCuts.Substitution) {
            let sides: [(Double, Double)] = oneSided ? [(0, none), (0, none)] : [(1, 1), (3, 5)]
            let base: [Double] = oneSided ? [1, 1] : [0, 0]
            return proved(
                coefficient, errors: errors, rows: rows, sides: sides, columns: columns, inverse: inverse, base: base)
        }
        let ordinary: [[Double]] = [[2, 1, 1], [0, 1, 2]]
        let right: [[Double]] = [[0.5, 0], [-0.5, 1]]
        let apart: [[Double]] = [[0.5, 700_000, 1], [1, -0.3, 2]]
        let (chosen, lines) = try #require(GomoryCuts.Substitution.inverse(ofRowsIn: apart.map { Array($0[..<2]) }))
        var rightApart: [[Double]] = [[0, 0], [0, 0]]
        for (a, row) in chosen.enumerated() { rightApart[row] = lines[a] }
        var (offOnTheDiagonal, offBesideIt) = (rightApart, rightApart)
        offOnTheDiagonal[0][1] += 1e-3
        offBesideIt[0][0] += 1e-3
        let wrong: [(name: String, rows: [[Double]], inverse: [[Double]])] = [
            ("transposed", ordinary, [[0.5, -0.5], [0, 1]]),
            ("of another matrix", ordinary, [[0.5, 0.5], [0.5, -0.5]]),
            ("zero", ordinary, [[0, 0], [0, 0]]),
            ("not a number", ordinary, [[.nan, 0], [-0.5, 1]]),
            ("infinite", ordinary, [[.infinity, 0], [-0.5, 1]]),
            ("off by 1e-3 beside 7e5", apart, offOnTheDiagonal),
        ]
        for oneSided in [false, true] {
            #expect(pay(ordinary, right, oneSided: oneSided).isPaid && pay(apart, rightApart, oneSided: oneSided).isPaid)
            #expect(pay(apart, offBesideIt, oneSided: oneSided).isPaid)
            for (name, rows, inverse) in wrong {
                let refused = pay(rows, inverse, oneSided: oneSided)
                #expect(!refused.isPaid, "\(name), one side: \(oneSided)")
                #expect(refused.after.coefficient == coefficient && refused.after.coefficientError == errors, "\(name)")
                #expect(refused.after.constant == 0 && refused.after.constantError == 0, "\(name)")
            }
        }
    }

    /// The cut (1 ± 2⁻³⁰)·x₀ − x₁ ≥ 1 and the row x₀ − x₁ = 0, which both admit (2³⁰, 2³⁰), the cut with nothing to spare:
    /// the multiplier can be anywhere within 2⁻³⁰ of 0, and a margin below that cuts the point off.
    private func tight(inverse: Double) -> (isPaid: Bool, after: GomoryCuts.Substitution) {
        proved(
            [1, -1], errors: [0x1p-30, 0], rows: [[1, -1]], sides: [(0, 0)], columns: [(-none, none), (0, none)],
            inverse: [[inverse]], base: [0])
    }

    @Test func anInverseThatIsOffByAThousandthIsPaidForInTheMargins() {
        // Beside entries of ordinary size 1e-3 is no reason to refuse: the residual is 1e-3, and the margin grows by it to
        // no less than the 2⁻³⁰ needed. With the residual taken for 0 the margin of 0.999 is 0.999999·2⁻³⁰.
        for inverse in [0.999, 1, 1.001] {
            let paid = tight(inverse: inverse)
            let margin = paid.after.coefficientError[1]
            #expect(paid.isPaid && margin >= 0x1p-30 && margin < 1.004 * 0x1p-30, "\(inverse): \(margin / 0x1p-30)")
            #expect(admits(paid.after, [0x1p30, 0x1p30]), "\(inverse): cuts off a point, margin \(margin / 0x1p-30)")
        }
    }

    @Test func aWrongInverseTakenForExactWouldCutOffAPoint() {
        // The inverse of 1024 for the entry 1. Measured on 2026-12-28 with the residual of step 3 taken for 0: the step says
        // `true` with the margin 1.001·2⁻⁴⁰ on x₁ where 2⁻³⁰ is needed, and (2³⁰, 2³⁰), which the cut before and the row
        // admit, falls short of the new cut's right side 1 by 0.99902.
        let refused = tight(inverse: 0x1p-10)
        #expect(!refused.isPaid && refused.after.coefficientError == [0x1p-30, 0], "\(refused.after)")
        #expect(admits(refused.after, [0x1p30, 0x1p30]), "cuts off a point: \(refused.after)")
    }

    @Test func aRowWithOneSideNeedsTheSignOfItsMultiplierByTheMargin() {
        // The coefficient 0 ± 2⁻³⁰ on x₀ and the row x₀ + x₁ ≥ 0 alone, or ≤ 0 alone: `hlo` and `hup` of
        // `J7_free_columns_paid_together`. The point (±2³⁰, 0) is on the row's side, and the cut (0 ± 2⁻³⁰)·x₀ + x₁ ≥ 1
        // admits it. Measured on 2026-12-28: with step 6 taken out the step says `true` and still cuts off nothing, for
        // `addSide` charges the side that is not there, and `weakenedCut` refuses an infinite error. With the finite side
        // taken there as well, the point falls short of the new cut by 1 for the base 0 and by 2³⁰ + 1 for the base −1.
        for side in [1.0, -1] {
            let point = [side * 0x1p30, 0]
            func pay(_ base: Double, inverse: Double = 1) -> (isPaid: Bool, after: GomoryCuts.Substitution) {
                proved(
                    [0, 1], errors: [0x1p-30, 0], rows: [[1, 1]], sides: [side > 0 ? (0, none) : (-none, 0)],
                    columns: [(-none, none), (0, none)], inverse: [[inverse]], base: [side * base])
            }
            let known = pay(1)
            let margin = known.after.coefficientError[1]
            #expect(known.isPaid && margin >= 0x1p-30 && margin < 1.002 * 0x1p-30, "\(side): \(known.after)")
            #expect(pay(margin).isPaid && admits(pay(margin).after, point), "\(side): exactly the margin")
            let unknown: [Double] = [0, -1, -margin, margin / 2, margin.nextDown, .nan, .infinity, -.infinity]
            for base in unknown {
                let refused = pay(base)
                #expect(!refused.isPaid, "\(side): \(base) with the margin \(margin): \(refused.after)")
                #expect(refused.after.coefficient == [0, 1] && refused.after.coefficientError == [0x1p-30, 0], "\(side): \(base)")
                #expect(admits(refused.after, point), "\(side): \(base) cuts off a point: \(refused.after)")
            }
            // A margin that is not a number comes only of an inverse that is not one.
            #expect(!pay(1, inverse: .nan).isPaid && !pay(1, inverse: .infinity).isPaid)
        }
    }

    @Test func aRowBeyondTheInverseMayHaveTheMultiplierZeroAndNoneOfTheWrongSign() {
        // Two rows and one free column: the first row, with both sides, is the one of the inverse, and the second, with one
        // side, has the margin 0.
        for side in [1.0, -1] {
            func pay(_ base: Double) -> Bool {
                proved(
                    [1, 1], errors: [0x1p-30, 0], rows: [[1, 1], [1, 2]], sides: [(0, 0), side > 0 ? (0, none) : (-none, 0)],
                    columns: [(-none, none), (0, none)], inverse: [[1]], base: [0, side * base]).isPaid
            }
            #expect(pay(0) && pay(1) && pay(.leastNonzeroMagnitude), "\(side)")
            #expect(!pay(-1) && !pay(-.leastNonzeroMagnitude) && !pay(.nan), "\(side)")
        }
    }

    // MARK: The parts of the step

    @Test func multipliersAreFoundWhereThereAreSomeAndOnlyThere() throws {
        // 500 seeded systems with an answer by construction: 1 to 4 equations over 2 to 9 rows, a third of them with two
        // sides, values from multipliers at or beyond the least of each row on its side. Each is answered, with every
        // row at or beyond its least and the equations met to rounding. The same equations with every entry and every row
        // on one side and a value on the other have no answer: `nil`.
        var g = SeededGenerator(seed: 20_261_228)
        /// Σ_a line[a]·λ[a] for each line.
        func meet(_ equations: [[Double]], _ lambda: [Double]) -> [Double] {
            equations.map { line -> Double in
                var sum = 0.0
                for a in line.indices { sum += line[a] * lambda[a] }
                return sum
            }
        }
        for _ in 0..<500 {
            let r = Int.random(in: 2...9, using: &g)
            var equations = [[Double]](repeating: [Double](repeating: 0, count: r), count: Int.random(in: 1...4, using: &g))
            for e in equations.indices {
                for a in 0..<r where Int.random(in: 0...3, using: &g) > 0 { equations[e][a] = Double.random(in: -3...3, using: &g) }
            }
            var (signs, least) = ([Double](repeating: 0, count: r), [Double](repeating: 0, count: r))
            var known = signs
            for a in 0..<r {
                signs[a] = Double(Int.random(in: -1...1, using: &g))
                if signs[a] == 0 {
                    known[a] = Double.random(in: -2...2, using: &g)
                } else {
                    least[a] = Double.random(in: 0...1, using: &g)
                    known[a] = signs[a] * (least[a] + Double.random(in: 0...2, using: &g))
                }
            }
            let values = meet(equations, known)
            guard let found = GomoryCuts.Substitution.multipliers(
                meeting: equations, values: values, signs: signs, least: least)
            else {
                Issue.record("no multipliers for \(equations), \(values), \(signs), \(least)")
                continue
            }
            for a in 0..<r where signs[a] != 0 { #expect(signs[a] * found[a] >= least[a], "\(a): \(found) \(signs) \(least)") }
            let met = meet(equations, found)
            for e in equations.indices { #expect(abs(met[e] - values[e]) <= 1e-9, "\(e): \(met) for \(values)") }
            let positive: [[Double]] = equations.map { line in line.map { (a: Double) -> Double in abs(a) + 0.1 } }
            let answer = GomoryCuts.Substitution.multipliers(
                meeting: positive, values: [Double](repeating: -1, count: positive.count),
                signs: [Double](repeating: 1, count: r), least: least)
            #expect(answer == nil)
        }
    }

    @Test func theInverseIsThatOfTheRowsItNames() throws {
        // 300 seeded r × p tables, 1 to 5 columns and up to 4 rows more than columns: the product of the rows named and the
        // inverse is the unit matrix to 1e-9. A table with a column of zeros has none.
        var g = SeededGenerator(seed: 7)
        for _ in 0..<300 {
            let p = Int.random(in: 1...5, using: &g)
            let r = p + Int.random(in: 0...4, using: &g)
            var entries = [[Double]](repeating: [Double](repeating: 0, count: p), count: r)
            for a in 0..<r { for k in 0..<p { entries[a][k] = Double.random(in: -5...5, using: &g) } }
            let (rows, inverse) = try #require(GomoryCuts.Substitution.inverse(ofRowsIn: entries))
            #expect(Set(rows).count == p && rows.count == p && inverse.count == p)
            for k in 0..<p {
                for l in 0..<p {
                    var sum = k == l ? -1.0 : 0.0
                    for a in 0..<p { sum += entries[rows[a]][k] * inverse[a][l] }
                    #expect(abs(sum) <= 1e-9, "\(entries)")
                }
            }
            for a in 0..<r { entries[a][p - 1] = 0 }
            #expect(GomoryCuts.Substitution.inverse(ofRowsIn: entries) == nil)
        }
    }

    @Test func theMarginsPassTheirTestAndABadInverseHasNone() throws {
        // E + G·ζ < ζ, decided without rounding; with a residual of 1 on the diagonal no ζ passes.
        let errors = [1e-16, 0, 3e-10]
        let residual: [[Double]] = [[1e-12, 0.2, 0], [1e-3, 0, 1e-9], [0, 0, 0.25]]
        let zeta = try #require(GomoryCuts.Substitution.margins(errors: errors, residual: residual))
        for k in 0..<3 {
            #expect((ExpansionSum(zeta[k]) - ExpansionSum(errors[k]) - expansionDot(residual[k], zeta)).sign > 0, "\(k): \(zeta)")
        }
        #expect(zeta[2] < 5e-10, "\(zeta)")
        #expect(GomoryCuts.Substitution.margins(errors: [1e-16], residual: [[1]]) == nil)
        #expect(GomoryCuts.Substitution.margins(errors: [.nan], residual: [[0]]) == nil)
        #expect(GomoryCuts.Substitution.margins(errors: [.infinity], residual: [[0]]) == nil)
    }
}
