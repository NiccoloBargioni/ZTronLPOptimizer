// The candidates of a separation round (CUT-07.1): `GomoryCuts.gomoryCandidates(lp:basis:x:)`,
// and the round itself (CUT-07.2): `GomoryCuts.gomoryCuts(lp:basis:x:bounds:limit:minEfficacy:)`.
// No claim beyond an ordering and a count is tested here; every expected array is worked in
// its comment or taken from `gomoryCut` on the row alone.

import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

extension CutTests {
    // MARK: Helpers (named `separation…`: the helpers of the other files are private to them)

    /// One row per value, row i being `x_i = values[i]`: every structural column is basic at
    /// its value and every logical nonbasic (fixed). The columns of `integer` are integer.
    private func separationFixed(
        _ values: [Double], integer: [Int]
    ) -> (lp: CompiledLP, basis: Basis, x: [Double]) {
        let n = values.count
        let rows = (0..<n).map { i in (0..<n).map { $0 == i ? 1.0 : 0.0 } }
        let lp = denseMIP(
            c: [Double](repeating: 0, count: n), rows: rows, rl: values, ru: values,
            xl: [Double](repeating: -.infinity, count: n), integer: integer)
        let status = [BasisStatus](repeating: .basic, count: n) + [BasisStatus](repeating: .fixed, count: n)
        return (lp, Basis(status: status, basic: (0..<n).map { Int32($0) }), values)
    }

    /// The two-row example of Conforti, Cornuéjols and Zambelli (the one of
    /// `theCutIsViolatedByTheLPOptimum`, whose helper is private to its file): both columns
    /// integer and basic at (1.3, 3.3), both rows at their upper bounds.
    private func separationTextbook() -> (lp: CompiledLP, basis: Basis, x: [Double]) {
        let lp = denseMIP(
            c: [5.5, 2.1], rows: [[-1, 1], [8, 2]], rl: [-.infinity, -.infinity], ru: [2, 17], xu: [10, 10],
            integer: [0, 1], sense: .maximize)
        let basis = Basis(status: [.basic, .basic, .atUpper, .atUpper], basic: [0, 1])
        return (lp, basis, [-0.2 * 2 + 0.1 * 17, 0.8 * 2 + 0.1 * 17])
    }

    /// Three rows over two integer columns, x₁ nonbasic at its lower bound 0:
    /// row 0 is `2·x₀ + x₁` (free: its logical is basic, and integer), row 1 is `4·x₀ = 13`
    /// (its logical is fixed: x₀ = 3.25 is basic), row 2 is `0.5·x₀ + x₁` (free: its logical
    /// is basic, and not integer for the coefficient 0.5). Columns: x₀ 0, x₁ 1, logicals 2, 3, 4.
    /// The activities at (3.25, 0) are 6.5, 13 and 1.625, all exact in doubles.
    private func separationLogicals() -> (lp: CompiledLP, basis: Basis, x: [Double]) {
        let lp = denseMIP(
            c: [0, 0], rows: [[2, 1], [4, 0], [0.5, 1]], rl: [-.infinity, 13, -.infinity],
            ru: [.infinity, 13, .infinity], integer: [0, 1])
        let basis = Basis(status: [.basic, .atLower, .basic, .fixed, .basic], basic: [0, 2, 4])
        return (lp, basis, [3.25, 0])
    }

    // MARK: The order (the row's own test)

    @Test func candidatesAreMostFractionalFirst() {
        // Fractions 0.5, 0.4, 0.1, 0.6: distances from 0.5 of 0, 0.1, 0.4, 0.1. Column 0 first,
        // then columns 1 and 3 (a tie, by index), then column 2. In doubles 3.4 − 3 is
        // 0.3999999999999999 and 7.6 − 7 is 0.5999999999999996: the distances differ in the
        // sixteenth digit, the one of 7.6 the smaller, and they are a tie all the same.
        let (lp, basis, x) = separationFixed([2.5, 3.4, 1.1, 7.6], integer: [0, 1, 2, 3])
        #expect(GomoryCuts.gomoryCandidates(lp: lp, basis: basis, x: x) == [0, 1, 3, 2])
        #expect((3.4 - 3.0 - 0.5).magnitude > (7.6 - 7.0 - 0.5).magnitude, "the doubles do not tie")
        // 7.6 and 3.4 exchanged: still by index, now with the nearer double first.
        let (lp2, basis2, x2) = separationFixed([2.5, 7.6, 1.1, 3.4], integer: [0, 1, 2, 3])
        #expect(GomoryCuts.gomoryCandidates(lp: lp2, basis: basis2, x: x2) == [0, 1, 3, 2])
    }

    // MARK: Which columns

    @Test func onlyBasicIntegerColumnsWithAFractionInTheRangeAreCandidates() {
        // Columns 0 to 6 are basic at 3.5, 4, 0.005, 0.995, 0.01, 0.99 and 6.5; column 7 is an
        // integer column, nonbasic at its lower bound 2.5, in no row. Column 0 is continuous.
        //   0: 3.5 continuous                 → no
        //   1: 4, fraction 0                  → no
        //   2: fraction 0.005 < 0.01          → no
        //   3: fraction 0.995 > 0.99          → no
        //   4: fraction 0.01, the lower end   → yes, distance 0.49
        //   5: fraction 0.99, the upper end   → yes, distance 0.49
        //   6: fraction 0.5                   → yes, distance 0
        //   7: 2.5 but nonbasic               → no
        // Order: 6, then 4 and 5 by index.
        let values = [3.5, 4, 0.005, 0.995, 0.01, 0.99, 6.5]
        let rows = (0..<7).map { i in (0..<8).map { $0 == i ? 1.0 : 0.0 } }
        let lp = denseMIP(
            c: [Double](repeating: 0, count: 8), rows: rows, rl: values, ru: values,
            xl: [Double](repeating: -.infinity, count: 7) + [2.5], integer: [1, 2, 3, 4, 5, 6, 7])
        let status = [BasisStatus](repeating: .basic, count: 7) + [.atLower] + [BasisStatus](repeating: .fixed, count: 7)
        let basis = Basis(status: status, basic: (0..<7).map { Int32($0) })
        #expect(GomoryCuts.gomoryCandidates(lp: lp, basis: basis, x: values + [2.5]) == [6, 4, 5])
    }

    @Test func theEndsOfTheRangeAreCandidatesAsGomoryFractionHasThem() {
        // 2.01 − 2 is below the double 0.01 and 2.99 − 2 above the double 0.99, by 2.1e-16:
        // `gomoryFraction` keeps both (its slack), so both are candidates. 2.009 and 2.991 are
        // out by 1e-3. Distances 0.49, 0.49: by index.
        let (lp, basis, x) = separationFixed([2.99, 2.009, 2.01, 2.991], integer: [0, 1, 2, 3])
        #expect(GomoryCuts.gomoryFraction(2.01) != nil && GomoryCuts.gomoryFraction(2.99) != nil)
        #expect(2.01 - 2.0 < 0.01 && 2.99 - 2.0 > 0.99)
        #expect(GomoryCuts.gomoryCandidates(lp: lp, basis: basis, x: x) == [0, 2])
    }

    @Test func aBasicIntegerLogicalIsACandidateWithItsRowsActivity() {
        // `separationLogicals`: x₀ = 3.25 (column 0, distance 0.25); the logical of row 0
        // (column 2) is integer and basic at the activity 2·3.25 + 0 = 6.5 (distance 0); the
        // logical of row 1 (column 3) is nonbasic; the logical of row 2 (column 4) is basic at
        // 0.5·3.25 = 1.625, a fraction in the range, and not integer. x₁ (column 1) is nonbasic.
        // Order: the logical 2 first, then column 0.
        let (lp, basis, x) = separationLogicals()
        #expect(GomoryCuts.logicalIsInteger(row: 0, lp: lp) && !GomoryCuts.logicalIsInteger(row: 2, lp: lp))
        #expect(lp.rowActivity(x) == [6.5, 13, 1.625])
        #expect(GomoryCuts.gomoryCandidates(lp: lp, basis: basis, x: x) == [2, 0])
    }

    // MARK: The value is the tableau's

    @Test func aCandidatesFractionIsTheOneOfItsTableauRow() throws {
        // For every candidate the row of the tableau has the value this function read (a
        // structural column's x, a logical's activity), bit for bit, so the fraction is the
        // same double; and `gomoryCut` does not refuse the row as one of a continuous column.
        // Conversely every basic column that is no candidate is continuous or has no fraction.
        let models = [separationTextbook(), separationLogicals(), separationFixed([2.5, 3.4, 1.1, 7.6], integer: [0, 2, 3])]
        let expected: [[Int32]] = [
            // (1.3, 3.3): fractions 0.3 both (1.3 − 1 and 3.3 − 3 differ past the ninth digit).
            [0, 1],
            [2, 0],
            // Column 1 continuous: 2.5, then 7.6 (0.1), then 1.1 (0.4).
            [0, 3, 2],
        ]
        for (model, want) in zip(models, expected) {
            let (lp, basis, x) = model
            let candidates = GomoryCuts.gomoryCandidates(lp: lp, basis: basis, x: x)
            #expect(candidates == want)
            let tableau = try Tableau(lp: lp, basis: basis, x: x)
            let activity = lp.rowActivity(x)
            let flags = GomoryCuts.integerFlags(of: lp)
            for column in candidates {
                let j = Int(column)
                let row = tableau.row(ofBasicColumn: j)
                let read = j < lp.n ? x[j] : activity[j - lp.n]
                #expect(row.value.bitPattern == read.bitPattern, "column \(j): \(row.value) and \(read)")
                let (ofTheRow, ofTheRead) = (GomoryCuts.gomoryFraction(row.value), GomoryCuts.gomoryFraction(read))
                #expect(ofTheRow != nil && ofTheRow?.bitPattern == ofTheRead?.bitPattern, "column \(j)")
                if case .failure(.continuousBasicColumn) = GomoryCuts.gomoryCut(
                    fromRow: row, lp: lp, basis: basis, x: x, minEfficacy: 0)
                {
                    Issue.record("column \(j) is a candidate and gomoryCut calls it continuous")
                }
            }
            for j in basis.status.indices where basis.status[j] == .basic && !candidates.contains(Int32(j)) {
                let value = tableau.row(ofBasicColumn: j).value
                #expect(!flags[j] || GomoryCuts.gomoryFraction(value) == nil, "column \(j) is left out")
            }
        }
    }

    // MARK: The key is an order

    @Test func distancesThatChainAreOrderedByTheKeyThenTheColumn() {
        // Values below 1 are their own fractions. Distances from 0.5, and the key (the distance
        // in whole multiples of the slack 1e-9, to the nearest):
        //   column 0: 0.6000000012 → 0.1000000012 → 100000001.2 → 100000001
        //   column 1: 0.6000000006 → 0.1000000006 → 100000000.6 → 100000001
        //   column 2: 0.6          → 0.1          → 100000000.0 → 100000000
        // Each is within 1e-9 of the next and the first and the last are 1.2e-9 apart: "equal
        // within the slack" would call 2 = 1 and 1 = 0 and 2 ≠ 0. By the key: column 2, then
        // 0 and 1 by index.
        let (lp, basis, x) = separationFixed([0.6000000012, 0.6000000006, 0.6], integer: [0, 1, 2])
        let first = GomoryCuts.gomoryCandidates(lp: lp, basis: basis, x: x)
        #expect(first == [2, 0, 1])
        #expect(GomoryCuts.gomoryCandidates(lp: lp, basis: basis, x: x) == first)
        // The same three in another arrangement of the columns: the key decides, then the index.
        let (lp2, basis2, x2) = separationFixed([0.6000000006, 0.6, 0.6000000012], integer: [0, 1, 2])
        #expect(GomoryCuts.gomoryCandidates(lp: lp2, basis: basis2, x: x2) == [1, 0, 2])
    }

    // MARK: Values that are no numbers

    @Test func aValueThatIsNotFiniteGivesNoCandidate() {
        // Columns 0 to 3 basic and integer at NaN, +∞, −∞ and 2.5: only column 3.
        let (lp, basis, _) = separationFixed([0, 0, 0, 2.5], integer: [0, 1, 2, 3])
        #expect(GomoryCuts.gomoryCandidates(lp: lp, basis: basis, x: [.nan, .infinity, -.infinity, 2.5]) == [3])
        // A logical whose activity is no number: in `separationLogicals` with x₁ = NaN the
        // activities of rows 0 and 2 are NaN, with x₁ = ∞ they are ∞. x₀ = 3.25 stays.
        let (lp2, basis2, _) = separationLogicals()
        #expect(GomoryCuts.gomoryCandidates(lp: lp2, basis: basis2, x: [3.25, .nan]) == [0])
        #expect(GomoryCuts.gomoryCandidates(lp: lp2, basis: basis2, x: [3.25, .infinity]) == [0])
    }

    // MARK: - The separator (CUT-07.2)

    /// `separationTextbook` with a third integer column in a row of its own, `k·x₂ = rhs`
    /// (the logical of that row fixed, x₂ basic at rhs / k, in [0, 10]). Columns: x₀ 0, x₁ 1,
    /// x₂ 2, logicals 3, 4, 5. The third row shares no column with the other two, so the rows
    /// of x₀ and x₁ are those of the textbook example and the row of x₂ is `x₂ = rhs / k`.
    private func separationTextbookAnd(
        _ k: Double, equals rhs: Double
    ) -> (lp: CompiledLP, basis: Basis, x: [Double]) {
        let lp = denseMIP(
            c: [5.5, 2.1, 0], rows: [[-1, 1, 0], [8, 2, 0], [0, 0, k]], rl: [-.infinity, -.infinity, rhs],
            ru: [2, 17, rhs], xu: [10, 10, 10], integer: [0, 1, 2], sense: .maximize)
        let basis = Basis(status: [.basic, .basic, .basic, .atUpper, .atUpper, .fixed], basic: [0, 1, 2])
        return (lp, basis, [-0.2 * 2 + 0.1 * 17, 0.8 * 2 + 0.1 * 17, rhs / k])
    }

    /// What `gomoryCut` gives for each of the first `limit` candidates, one row at a time, with
    /// its own flags (`integer` left to its default): the cuts and the refusals, each in the
    /// candidates' order, and beside each cut the column whose row gave it.
    private func separationRowByRow(
        _ model: (lp: CompiledLP, basis: Basis, x: [Double]), bounds: GomoryCuts.Bounds? = nil, limit: Int,
        minEfficacy: Double
    ) throws -> (cuts: [Cut], of: [Int32], refused: [GomoryCuts.Refusal]) {
        let (lp, basis, x) = model
        let tableau = try Tableau(lp: lp, basis: basis, x: x)
        var result: (cuts: [Cut], of: [Int32], refused: [GomoryCuts.Refusal]) = ([], [], [])
        for column in GomoryCuts.gomoryCandidates(lp: lp, basis: basis, x: x).prefix(max(0, limit)) {
            switch GomoryCuts.gomoryCut(
                fromRow: tableau.row(ofBasicColumn: Int(column)), lp: lp, basis: basis, x: x, bounds: bounds,
                minEfficacy: minEfficacy)
            {
            case .success(let cut):
                result.cuts.append(cut)
                result.of.append(column)
            case .failure(let refusal): result.refused.append(refusal)
            }
        }
        return result
    }

    /// Whether two cuts are the same in every stored field, the doubles bit for bit.
    private func separationSame(_ a: Cut, _ b: Cut) -> Bool {
        a.columns == b.columns && a.coefficients.map(\.bitPattern) == b.coefficients.map(\.bitPattern)
            && a.lower.bitPattern == b.lower.bitPattern && a.efficacy.bitPattern == b.efficacy.bitPattern
            && a.family == b.family
    }

    /// Whether two lists of cuts are the same, cut by cut in their order.
    private func separationSame(_ a: [Cut], _ b: [Cut]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy { separationSame($0, $1) }
    }

    @Test func theSeparatorRespectsItsLimit() throws {
        // The textbook example: candidates [0, 1] (`aCandidatesFractionIsTheOneOfItsTableauRow`).
        let (lp, basis, x) = separationTextbook()
        let candidates = GomoryCuts.gomoryCandidates(lp: lp, basis: basis, x: x)
        try #require(candidates == [0, 1])
        // With limit 1: one row tried, at most one cut.
        let one = GomoryCuts.gomoryCuts(lp: lp, basis: basis, x: x, limit: 1, minEfficacy: 0)
        #expect(one.cuts.count <= 1)
        #expect(one.cuts.count + one.refused.count == 1)
        // The textbook example gives at least one cut.
        let all = GomoryCuts.gomoryCuts(lp: lp, basis: basis, x: x, limit: 10, minEfficacy: 0)
        #expect(all.cuts.count >= 1)
        // The rows tried are min(limit, candidates), none for a limit of 0 or less: here
        // 0, 1, 2, 2, 2 and 0 of the 2 candidates.
        for (limit, tried) in [(0, 0), (1, 1), (2, 2), (3, 2), (Int.max, 2), (-1, 0), (Int.min, 0)] {
            let result = GomoryCuts.gomoryCuts(lp: lp, basis: basis, x: x, limit: limit, minEfficacy: 0)
            #expect(result.cuts.count + result.refused.count == tried, "limit \(limit)")
            #expect(tried == min(max(limit, 0), candidates.count))
        }
        // The same count on a model with three candidates, one of them refused.
        let three = separationTextbookAnd(2, equals: 5)
        try #require(GomoryCuts.gomoryCandidates(lp: three.lp, basis: three.basis, x: three.x).count == 3)
        for (limit, tried) in [(0, 0), (1, 1), (2, 2), (3, 3), (4, 3), (-5, 0)] {
            let result = GomoryCuts.gomoryCuts(
                lp: three.lp, basis: three.basis, x: three.x, limit: limit, minEfficacy: 0)
            #expect(result.cuts.count + result.refused.count == tried, "limit \(limit)")
        }
        // An LP optimum with every integer column at an integer: no candidate, so no cut and
        // no refusal, whatever the limit. Columns 0 and 2 integer at 2 and 7, column 1
        // continuous at 3.5.
        let (lp2, basis2, x2) = separationFixed([2, 3.5, 7], integer: [0, 2])
        let none = GomoryCuts.gomoryCuts(lp: lp2, basis: basis2, x: x2, limit: 10, minEfficacy: 0)
        #expect(none.cuts.isEmpty && none.refused.isEmpty)
    }

    @Test func everyCutOfTheSeparatorIsTheCutOfItsRowAlone() throws {
        // The textbook example with every row tried: both rows give a cut (required below, so
        // that the order is tested on two cuts that differ), and each is the cut `gomoryCut`
        // gives for that row alone, in the candidates' order [0, 1].
        let model = separationTextbook()
        let alone = try separationRowByRow(model, limit: 2, minEfficacy: 0)
        try #require(alone.of == [0, 1] && alone.refused.isEmpty)
        try #require(!separationSame(alone.cuts[0], alone.cuts[1]), "a swap of the two would not show")
        let result = GomoryCuts.gomoryCuts(lp: model.lp, basis: model.basis, x: model.x, limit: 2, minEfficacy: 0)
        #expect(separationSame(result.cuts, alone.cuts))
        #expect(result.refused.isEmpty)
        #expect(result.cuts.allSatisfy { $0.family == .gomory })
        // With limit 1 it is the first candidate's cut, the one of column 0.
        let first = GomoryCuts.gomoryCuts(lp: model.lp, basis: model.basis, x: model.x, limit: 1, minEfficacy: 0)
        #expect(separationSame(first.cuts, [alone.cuts[0]]) && first.refused.isEmpty)
    }

    @Test func refusalsAreCountedInTheOrderTried() throws {
        // `2·x₂ = 5` beside the textbook rows: x₂ = 2.5 has the fraction 0.5 (distance 0) and
        // goes first, then columns 0 and 1 (fractions 0.3). Candidates [2, 0, 1]. The row of
        // x₂ is `x₂ = 2.5` with no other column: `.noTerm`. The other two give their cuts.
        let model = separationTextbookAnd(2, equals: 5)
        let (lp, basis, x) = model
        try #require(GomoryCuts.gomoryCandidates(lp: lp, basis: basis, x: x) == [2, 0, 1])
        let alone = try separationRowByRow(model, limit: 3, minEfficacy: 0)
        try #require(alone.of == [0, 1] && alone.refused == [.noTerm])
        let all = GomoryCuts.gomoryCuts(lp: lp, basis: basis, x: x, limit: 3, minEfficacy: 0)
        #expect(all.refused == [.noTerm])
        #expect(separationSame(all.cuts, alone.cuts))
        // Limit 1 tries the refused row alone; limit 2 that row and the row of column 0.
        let one = GomoryCuts.gomoryCuts(lp: lp, basis: basis, x: x, limit: 1, minEfficacy: 0)
        #expect(one.cuts.isEmpty && one.refused == [.noTerm])
        let two = GomoryCuts.gomoryCuts(lp: lp, basis: basis, x: x, limit: 2, minEfficacy: 0)
        #expect(separationSame(two.cuts, [alone.cuts[0]]) && two.refused == [.noTerm])
        // Two refusals of different kinds, in both orders. An efficacy of 1e6 is one no cut
        // of these rows reaches, so the rows of columns 0 and 1 are `.cleaned`; the row of
        // x₂ is `.noTerm` before any efficacy is looked at. Tried as [2, 0, 1]:
        let high = GomoryCuts.gomoryCuts(lp: lp, basis: basis, x: x, limit: 3, minEfficacy: 1e6)
        #expect(high.cuts.isEmpty && high.refused == [.noTerm, .cleaned, .cleaned])
        // With `4·x₂ = 13` instead, x₂ = 3.25 has the distance 0.25 and goes last: [0, 1, 2].
        let last = separationTextbookAnd(4, equals: 13)
        try #require(GomoryCuts.gomoryCandidates(lp: last.lp, basis: last.basis, x: last.x) == [0, 1, 2])
        let reversed = GomoryCuts.gomoryCuts(lp: last.lp, basis: last.basis, x: last.x, limit: 3, minEfficacy: 1e6)
        #expect(reversed.cuts.isEmpty && reversed.refused == [.cleaned, .cleaned, .noTerm])
        let firstTwo = GomoryCuts.gomoryCuts(lp: last.lp, basis: last.basis, x: last.x, limit: 2, minEfficacy: 1e6)
        #expect(firstTwo.cuts.isEmpty && firstTwo.refused == [.cleaned, .cleaned])
    }

    @Test func aRowWithNoTermIsARefusalOfTheSeparatorLikeTheOthers() {
        // `2·x₀ = 5`, x₀ integer in [0, 10], basic at 2.5: the row is `x₀ = 2.5`, an integer
        // equal to a number that is not one (`aRowWithItsFractionInRangeAndNoTermHasNoIntegerPoint`).
        // The separator counts it and concludes nothing: no cut, one refusal.
        let lp = denseMIP(c: [1], rows: [[2]], rl: [5], ru: [5], xl: [0], xu: [10], integer: [0])
        let basis = Basis(status: [.basic, .fixed], basic: [0])
        let result = GomoryCuts.gomoryCuts(lp: lp, basis: basis, x: [2.5], limit: 5, minEfficacy: 0)
        #expect(result.cuts.isEmpty)
        #expect(result.refused == [.noTerm])
    }

    @Test func aBasisThatCannotBeFactoredGivesNoCutAndNoRefusal() {
        // The two structural columns are parallel, (1, 2) and (2, 4): with both basic, B is
        // singular and `Tableau` throws. Both columns are candidates at 0.5 all the same (the
        // candidates need no factorization), and the separator returns two empty arrays.
        let lp = denseMIP(
            c: [0, 0], rows: [[1, 2], [2, 4]], rl: [-.infinity, -.infinity], ru: [10, 10], xu: [10, 10],
            integer: [0, 1])
        let basis = Basis(status: [.basic, .basic, .atLower, .atLower], basic: [0, 1])
        #expect(throws: NumericalError.self) { _ = try Tableau(lp: lp, basis: basis, x: [0.5, 0.5]) }
        #expect(GomoryCuts.gomoryCandidates(lp: lp, basis: basis, x: [0.5, 0.5]) == [0, 1])
        let result = GomoryCuts.gomoryCuts(lp: lp, basis: basis, x: [0.5, 0.5], limit: 5, minEfficacy: 0)
        #expect(result.cuts.isEmpty && result.refused.isEmpty)
    }

    @Test func theBoundsHandedInAreTheOnesTheRowsAreCutWith() throws {
        // The textbook example with the upper bound of the logical of row 0 (column 2, nonbasic
        // at its upper bound 2) taken as 3 in the bounds handed in. The terms of both rows on
        // that column are measured from it, so the result is another one than with the
        // problem's own bounds; and it is what `gomoryCut` gives for each row with those bounds.
        let model = separationTextbook()
        let (lp, basis, x) = model
        var bounds = GomoryCuts.bounds(of: lp)
        try #require(bounds.upper[2] == 2)
        bounds.upper[2] = 3
        let own = try separationRowByRow(model, limit: 2, minEfficacy: 0)
        let moved = try separationRowByRow(model, bounds: bounds, limit: 2, minEfficacy: 0)
        try #require(
            !separationSame(own.cuts, moved.cuts) || own.refused != moved.refused,
            "the bound does not change what the rows give")
        let result = GomoryCuts.gomoryCuts(lp: lp, basis: basis, x: x, bounds: bounds, limit: 2, minEfficacy: 0)
        #expect(separationSame(result.cuts, moved.cuts) && result.refused == moved.refused)
        #expect(!(separationSame(result.cuts, own.cuts) && result.refused == own.refused))
        // And `nil` is the problem's own.
        let byDefault = GomoryCuts.gomoryCuts(lp: lp, basis: basis, x: x, limit: 2, minEfficacy: 0)
        let named = GomoryCuts.gomoryCuts(
            lp: lp, basis: basis, x: x, bounds: GomoryCuts.bounds(of: lp), limit: 2, minEfficacy: 0)
        #expect(separationSame(byDefault.cuts, own.cuts) && byDefault.refused == own.refused)
        #expect(separationSame(named.cuts, own.cuts) && named.refused == own.refused)
    }

    @Test func theLeastEfficacyIsHandedOnToEveryRow() throws {
        // The textbook example gives two cuts at a threshold of 0. At a threshold above the
        // efficacy of the first and at most that of the second, only the second is left; above
        // both, none, and each row is a `.cleaned` refusal.
        let (lp, basis, x) = separationTextbook()
        let all = GomoryCuts.gomoryCuts(lp: lp, basis: basis, x: x, limit: 2, minEfficacy: 0)
        try #require(all.cuts.count == 2 && all.refused.isEmpty)
        let efficacies = all.cuts.map(\.efficacy)
        try #require(efficacies.allSatisfy { $0 > 0 && $0.isFinite })
        let above = GomoryCuts.gomoryCuts(
            lp: lp, basis: basis, x: x, limit: 2, minEfficacy: 2 * efficacies.max()!)
        #expect(above.cuts.isEmpty && above.refused == [.cleaned, .cleaned])
        let first = GomoryCuts.gomoryCuts(lp: lp, basis: basis, x: x, limit: 1, minEfficacy: 2 * efficacies[0])
        #expect(first.cuts.isEmpty && first.refused == [.cleaned])
    }

    // MARK: - The separator on random pure-integer models (CUT-07.3 to CUT-07.5)

    /// One random pure-integer MILP with the basis and the point of the optimum of its LP
    /// relaxation, and the list of its feasible integer points.
    private struct SeparationInstance {
        let rows: Int, columns: Int, upper: Int
        let seed: UInt64
        let lp: CompiledLP
        let basis: Basis
        let x: [Double]
        let points: [[Double]]
        var name: String { "rows \(rows), columns \(columns), upper \(upper), seed \(seed)" }
    }

    /// The first `count` of the instances, `randomMILP(rows:columns:seed:upper:)` with every
    /// column integer (`integerFraction` 1), solved by `Simplex(.dual, presolve: false)`.
    ///
    /// Sizes, by the index k: 2 to 5 rows (2 + k % 4); 4 to 12 columns (4 + k % 9); `upper` 3
    /// for up to 6 columns, 2 for 7 to 9, 1 for 10 to 12. The boxes then hold at most 4⁶ =
    /// 4096, 3⁹ = 19683 and 2¹² = 4096 points, all under the 200 000 `feasiblePoints` takes
    /// (the largest columns get the smallest `upper` so that the enumeration stays a list and
    /// stays fast in a debug build). k % 4 and k % 9 are coprime, so every pair of
    /// (rows, columns) of 36 comes up in 36 consecutive instances. The seed is 7000 + k.
    private func separationInstances(_ count: Int) async throws -> [SeparationInstance] {
        var instances: [SeparationInstance] = []
        for k in 0..<count {
            let (rows, columns) = (2 + k % 4, 4 + k % 9)
            let upper = columns <= 6 ? 3 : columns <= 9 ? 2 : 1
            let seed = UInt64(7000 + k)
            let lp = InstanceGenerator.randomMILP(
                rows: rows, columns: columns, seed: seed, integerFraction: 1, upper: upper)
            let name = "rows \(rows), columns \(columns), upper \(upper), seed \(seed)"
            try #require(lp.integerMask().allSatisfy { $0 }, "pure integer: \(name)")
            let analysis = try await Simplex(.dual, presolve: false).solve(lp)
            try #require(analysis.status == .optimal, "\(name)")
            let x = try #require(analysis.primal, "\(name)")
            let points = try #require(IntegerEnumeration.feasiblePoints(of: lp), "no list: \(name)")
            instances.append(
                SeparationInstance(
                    rows: rows, columns: columns, upper: upper, seed: seed, lp: lp, basis: analysis.basis, x: x,
                    points: points))
        }
        return instances
    }

    /// 200 instances; 40 in a debug build.
    private var separationInstanceCount: Int {
        #if DEBUG
        return 40
        #else
        return 200
        #endif
    }

    /// The round on one instance: every candidate tried (`limit` is the number of columns of
    /// `[A -I]`, at least the number of candidates), no least efficacy, the problem's bounds.
    private func separationRound(_ instance: SeparationInstance) -> (cuts: [Cut], refused: [GomoryCuts.Refusal]) {
        GomoryCuts.gomoryCuts(
            lp: instance.lp, basis: instance.basis, x: instance.x, limit: instance.lp.n + instance.lp.m,
            minEfficacy: 0)
    }

    /// Whether the optimum is fractional on an integer column: more than 1e-6 from an integer.
    private func separationIsFractional(_ x: [Double]) -> Bool {
        x.contains { ($0 - $0.rounded()).magnitude > 1e-6 }
    }

    @Test func gomoryCutsAreValidByEnumeration() async throws {
        // Every cut of every round holds, to 1e-7, at every feasible integer point of its model.
        let instances = try await separationInstances(separationInstanceCount)
        var (cuts, points, withCuts, fractional) = (0, 0, 0, 0)
        var refusals: [String: Int] = [:]
        for instance in instances {
            let round = separationRound(instance)
            cuts += round.cuts.count
            withCuts += round.cuts.isEmpty ? 0 : 1
            fractional += separationIsFractional(instance.x) ? 1 : 0
            for refusal in round.refused { refusals[String(describing: refusal), default: 0] += 1 }
            for (t, cut) in round.cuts.enumerated() {
                var worst = -Double.infinity
                var worstPoint: [Double] = []
                for point in instance.points {
                    points += 1
                    let violation = cut.violation(at: point)
                    if violation > worst { (worst, worstPoint) = (violation, point) }
                }
                #expect(
                    worst <= 1e-7,
                    "\(instance.name): cut \(t) (columns \(cut.columns), coefficients \(cut.coefficients), lower \(cut.lower)) is violated by \(worst) at \(worstPoint)"
                )
            }
        }
        let tally = "instances \(instances.count), fractional optimum \(fractional), with a cut \(withCuts), cuts \(cuts), refusals \(refusals), points checked \(points)"
        print("MEASURED \(tally)")
        #expect(instances.count == separationInstanceCount)
        #expect(cuts > 0 && points > 0, "the check is vacuous: \(tally)")
    }

    @Test func aFractionalOptimumIsCutOff() async throws {
        // Whenever the LP optimum is fractional on an integer column, at least one cut of the
        // round has a positive violation at it. "Fractional": more than 1e-6 from an integer.
        let instances = try await separationInstances(separationInstanceCount)
        var (fractional, cutOff, cuts) = (0, 0, 0)
        var refusals: [String: Int] = [:]
        var failing: [String] = []
        for instance in instances where separationIsFractional(instance.x) {
            fractional += 1
            let round = separationRound(instance)
            cuts += round.cuts.count
            for refusal in round.refused { refusals[String(describing: refusal), default: 0] += 1 }
            let violations = round.cuts.map { $0.violation(at: instance.x) }
            if violations.contains(where: { $0 > 0 }) {
                cutOff += 1
            } else {
                let fractions = zip(instance.x.indices, instance.x).filter { ($1 - $1.rounded()).magnitude > 1e-6 }
                    .map { "x[\($0)] = \($1)" }
                failing.append(
                    "\(instance.name): not cut off; fractional \(fractions); cuts \(round.cuts.count) with violations \(violations); refused \(round.refused)"
                )
                #expect(Bool(false), "\(failing.last!)")
            }
        }
        let tally = "instances \(instances.count), fractional optimum \(fractional), cut off \(cutOff), not cut off \(failing.count), cuts \(cuts) (of fractional ones), refusals \(refusals)"
        print("MEASURED \(tally)")
        #expect(instances.count == separationInstanceCount)
        #expect(fractional > 0, "the test is vacuous: \(tally)")
    }

    @Test func theGomorySeparatorIsDeterministic() async throws {
        // Two calls on each of 50 instances give the same cuts, element for element: columns,
        // coefficients and `lower` (and, beyond the row, `efficacy`, `family` and the refusals),
        // the doubles bit for bit.
        let instances = try await separationInstances(50)
        var (cuts, withCuts) = (0, 0)
        for instance in instances {
            let first = separationRound(instance)
            let second = separationRound(instance)
            #expect(first.cuts.count == second.cuts.count, "\(instance.name)")
            #expect(first.refused == second.refused, "\(instance.name)")
            for (a, b) in zip(first.cuts, second.cuts) {
                #expect(a.columns == b.columns, "\(instance.name)")
                #expect(a.coefficients.map(\.bitPattern) == b.coefficients.map(\.bitPattern), "\(instance.name)")
                #expect(a.lower.bitPattern == b.lower.bitPattern, "\(instance.name): \(a.lower) and \(b.lower)")
            }
            #expect(separationSame(first.cuts, second.cuts), "\(instance.name)")
            cuts += first.cuts.count
            withCuts += first.cuts.isEmpty ? 0 : 1
        }
        #expect(instances.count == 50)
        #expect(cuts > 0, "the test is vacuous: instances \(instances.count), with a cut \(withCuts)")
        print("MEASURED instances \(instances.count), with a cut \(withCuts), cuts \(cuts)")
    }
}
