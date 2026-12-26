// Specification §5.3 and §14.2 ("Presolve/postsolve"): every rule and its postsolve, on
// problems small enough to solve by hand. No engine is involved: the optimal primal and dual
// values of each reduced problem are worked out in the comments and fed to the postsolve.

import Testing
import ZTronLPCore
import ZTronLPNumerics                // `DenseLUBasis`: is an expanded basis one the engines can factor
import ZTronLPTestSupport
@testable import ZTronLPCore          // `PresolveWorkspace` is internal (PRE-01.2)

private func maxAbsDifference(_ a: [Double], _ b: [Double]) -> Double {
    zip(a, b).reduce(0) { Swift.max($0, abs($1.0 - $1.1)) }
}

/// The number of basic entries of a basis.
private func basicCount(_ basis: Basis) -> Int {
    basis.status.filter { $0 == .basic }.count
}

/// Whether the basic columns of `basis` are a basis of `lp` for the product's own
/// factorization: m of them, and the dense LU that the simplex engines use on a basis of
/// this size (`DenseLUBasis`, with its own singularity tolerance) finds no deficient pivot.
private func isFactorable(_ basis: Basis, of lp: CompiledLP) -> Bool {
    guard basis.basic.count == lp.m else { return false }
    // No row, no column: the empty basis of a problem that presolve solved.
    if lp.m == 0 { return true }
    var factorization = DenseLUBasis()
    do {
        try factorization.refactor(basic: basis.basic, lp: lp)
        return true
    } catch {
        return false
    }
}

/// Σ over rows of y·(the bound the sign of y selects) plus Σ over columns of d·(the bound the
/// sign of d selects): the dual objective of the minimization form, without the constant.
/// Values within rounding noise of zero select no bound (the bound may be infinite).
private func dualObjective(_ lp: CompiledLP, _ y: [Double]) -> Double {
    let d = lp.reducedCosts(forDuals: y)
    var total = 0.0
    for i in 0..<lp.m where abs(y[i]) > 1e-9 { total += y[i] * (y[i] > 0 ? lp.rl[i] : lp.ru[i]) }
    for j in 0..<lp.n where abs(d[j]) > 1e-9 { total += d[j] * (d[j] > 0 ? lp.xl[j] : lp.xu[j]) }
    return total
}

@Suite("Presolve and postsolve")
struct PresolveTests {
    // MARK: Modes

    @Test func offIsTheIdentity() {
        let lp = denseLP(rows: [[1, 1]], rl: [1], ru: [inf], c: [1, 2], xl: [0, 3], xu: [inf, 3])
        let pre = Presolve.run(lp, mode: .off)
        #expect(pre.outcome == .reduced)
        #expect(pre.reduced == lp && pre.original == lp)
        #expect(pre.isIdentityMapping && pre.removedRows == 0 && pre.removedColumns == 0)
        #expect(pre.columnOrigin == [0, 1] && pre.rowOrigin == [0])
        #expect(pre.expandPrimal([4, 3]) == [4, 3])
        #expect(pre.expandDual([1.5]) == [1.5])
        #expect(pre.reducePrimal([4, 3]) == [4, 3])
        let basis = Basis.allLogical(for: lp)
        #expect(pre.expandBasis(basis) == basis && pre.reduceBasis(basis) == basis)
        #expect(Presolve.identity(lp).reduced == lp)
    }

    // MARK: Rule 1 — fixed columns (and the singleton row they leave behind)

    /// min x + 2y + 3z   s.t.  x + y + z ≥ 4,  x − z ≤ 1,  z = 1,  x, y ≥ 0.
    ///
    /// Substituting z = 1 leaves x + y ≥ 3 and the singleton row x ≤ 2, which becomes a bound.
    /// Reduced problem: min x + 2y + 3 s.t. x + y ≥ 3, 0 ≤ x ≤ 2, y ≥ 0. Its optimum is
    /// x = 2, y = 1 (objective 7); the row's dual is 2 (y is basic: 2 − dual = 0) and x rests
    /// on its upper bound with reduced cost 1 − 2 = −1.
    private static let fixedColumnProblem = denseLP(
        rows: [[1, 1, 1], [1, 0, -1]], rl: [4, -inf], ru: [inf, 1], c: [1, 2, 3], xl: [0, 0, 1], xu: [inf, inf, 1])

    @Test func fixedColumnsAreSubstituted() {
        let lp = Self.fixedColumnProblem
        let pre = Presolve.run(lp)
        #expect(pre.outcome == .reduced)
        #expect(pre.reduced.n == 2 && pre.reduced.m == 1)
        #expect(pre.removedColumns == 1 && pre.removedRows == 1)
        #expect(pre.columnOrigin == [0, 1] && pre.rowOrigin == [0])
        #expect(pre.reduced.c == [1, 2] && pre.reduced.c0 == 3)
        #expect(pre.reduced.rl == [3] && pre.reduced.ru == [inf])
        #expect(pre.reduced.xl == [0, 0] && pre.reduced.xu == [2, inf])
        #expect(pre.reduced.a[0, 0] == 1 && pre.reduced.a[0, 1] == 1 && pre.reduced.nnz == 2)
        #expect(pre.reduced.names.columns == ["x1", "x2"] && pre.reduced.names.rows == ["c1"])
        #expect(pre.unboundedColumn == nil)
        #expect(!pre.isIdentityMapping)

        // Primal.
        let x = pre.expandPrimal([2, 1])
        #expect(x == [2, 1, 1])
        #expect(lp.internalObjective(at: x) == 7)
        #expect(pre.reduced.internalObjective(at: [2, 1]) == 7)
        #expect(pre.reducePrimal(x) == [2, 1])
        let violation = lp.maxViolation(at: x)
        #expect(violation.bounds == 0 && violation.rows == 0)
    }

    @Test func theDualOfARemovedSingletonRowComesFromTheReducedCost() {
        let lp = Self.fixedColumnProblem
        let pre = Presolve.run(lp)
        // The removed row x − z ≤ 1 created the bound x ≤ 2 that x rests on, so it takes x's
        // reduced cost: −1 / (+1) = −1. A row at its upper bound has a nonpositive dual.
        let y = pre.expandDual([2])
        #expect(y == [2, -1])
        let d = lp.reducedCosts(forDuals: y)
        #expect(d == [0, 0, 0, 2, -1])                    // x is basic in the original problem
        // Strong duality in the original problem: 2·4 + (−1)·1 = 7.
        #expect(dualObjective(lp, y) == 7)
    }

    @Test func aBasisIsMappedBothWays() {
        let lp = Self.fixedColumnProblem
        let pre = Presolve.run(lp)
        // Optimal basis of the reduced problem: y basic, x at its upper bound, the row's
        // logical at its lower bound.
        let reduced = Basis(status: [.atUpper, .basic, .atLower], basic: [1])
        let expanded = pre.expandBasis(reduced)
        // In the original problem x has no upper bound: it is basic and the logical of the
        // removed row is the one that is nonbasic, at the row's upper bound. z is fixed.
        #expect(expanded.status == [.basic, .basic, .fixed, .atLower, .atUpper])
        #expect(basicCount(expanded) == lp.m)
        #expect(expanded.basic.count == lp.m && Set(expanded.basic) == [0, 1])
        #expect(expanded.basic.first == 1)                // kept basics first, in the reduced order

        let back = pre.reduceBasis(expanded)
        #expect(back.status == reduced.status)
        #expect(back.basic == reduced.basic)

        // A basis of the wrong size is answered with the all-logical basis of the reduced problem.
        let nonsense = Basis(status: [.basic], basic: [0])
        #expect(pre.reduceBasis(nonsense) == Basis.allLogical(for: pre.reduced))
    }

    // MARK: Rule 2 — singleton rows

    /// min 3x + y   s.t.  x ≥ 1,  2x ≥ 4,  x + y ≥ 5,  x, y ≥ 0.
    ///
    /// Both singleton rows become bounds; the second is the tighter one (x ≥ 2). Reduced
    /// problem: min 3x + y s.t. x + y ≥ 5, x ≥ 2, y ≥ 0, optimum x = 2, y = 3 (objective 9),
    /// row dual 1, reduced cost of x = 3 − 1 = 2.
    /// The default rules as they were before rule P8 joined them (PRE-16.6). For the tests of
    /// the older rules whose small models hold two columns that are multiples of one another
    /// once a row has left: rule P8 merges such a pair, or fixes one of the two, and the model
    /// is then decided before the rule under test has anything to show. What the default
    /// rules answer on those models now is in `duplicateColumnsAreInTheDefaultRules`.
    /// (Since PRE-14.6 the set holds rule P7, the duplicate rows, which joined the default
    /// rules after P8: it is the default rules without P8.)
    private static let beforeDuplicateColumns = Presolve.Options(
        rules: Presolve.Options.Rules.all.subtracting(.duplicateColumns))

    private static let twoSingletons = denseLP(
        rows: [[1, 0], [2, 0], [1, 1]], rl: [1, 4, 5], ru: [inf, inf, inf], c: [3, 1], xl: [0, 0], xu: [inf, inf])

    @Test func ofSeveralRowsOnOneColumnTheTightestClaimsTheDual() {
        let lp = Self.twoSingletons
        // (The rules before P8: by default x and y, multiples of one another once the two
        // singleton rows have left, are decided by rule P8, and the model is solved; PRE-16.6.)
        let pre = Presolve.run(lp, options: Self.beforeDuplicateColumns)
        #expect(pre.outcome == .reduced)
        #expect(pre.reduced.m == 1 && pre.reduced.n == 2 && pre.rowOrigin == [2])
        #expect(pre.reduced.xl == [2, 0] && pre.reduced.xu == [inf, inf])

        // 2x ≥ 4 is the active one: its dual is 2 / 2 = 1; x ≥ 1 is slack and gets 0.
        let y = pre.expandDual([1])
        #expect(y == [0, 1, 1])
        #expect(lp.reducedCosts(forDuals: y) == [0, 0, 0, 1, 1])
        #expect(dualObjective(lp, y) == 9)                // 1·4 + 1·5
        #expect(lp.internalObjective(at: pre.expandPrimal([2, 3])) == 9)

        // The same rows in the opposite order: the weaker one, now second, tightens nothing.
        let swapped = denseLP(
            rows: [[2, 0], [1, 0], [1, 1]], rl: [4, 1, 5], ru: [inf, inf, inf], c: [3, 1], xl: [0, 0], xu: [inf, inf])
        #expect(Presolve.run(swapped).expandDual([1]) == [1, 0, 1])
    }

    @Test func aSlackSingletonRowGetsAZeroDual() {
        // With cost x + y the reduced optimum has x strictly above its bound (any point of
        // x + y = 5 with x ≥ 2): the reduced cost of x is 0 and no removed row takes anything.
        let lp = denseLP(
            rows: [[1, 0], [2, 0], [1, 1]], rl: [1, 4, 5], ru: [inf, inf, inf], c: [1, 1], xl: [0, 0], xu: [inf, inf])
        #expect(Presolve.run(lp).expandDual([1]) == [0, 0, 1])
    }

    @Test func aNegativeCoefficientFlipsTheSideOfTheBound() {
        // min −x  s.t.  −2x ≥ −6,  x ≥ 0.   The row is x ≤ 3; everything is presolved away.
        let lp = denseLP(rows: [[-2]], rl: [-6], ru: [inf], c: [-1], xl: [0], xu: [inf])
        let pre = Presolve.run(lp)
        #expect(pre.outcome == .solved)
        #expect(pre.reduced.n == 0 && pre.reduced.m == 0)
        #expect(pre.reduced.c0 == -3)
        #expect(pre.expandPrimal([]) == [3])
        // d = −1 on the upper bound the row created: dual = −1 / −2 = 0.5 ≥ 0, as it must be
        // for a row resting on its lower bound. Dual objective: 0.5 · (−6) = −3.
        let y = pre.expandDual([])
        #expect(y == [0.5])
        #expect(dualObjective(lp, y) == -3)
        // Basis: x is basic (its value is set by the row); the row's logical is at its lower bound.
        let basis = pre.expandBasis(Basis(status: [], basic: []))
        #expect(basis.status == [.basic, .atLower])
        #expect(basis.basic == [0])
        #expect(pre.reduceBasis(basis) == Basis(status: [], basic: []))
    }

    @Test func anEqualitySingletonFixesItsColumn() {
        // min x + y  s.t.  2x = 3,  x + y ≥ 4.   x = 1.5 is substituted, then y ≥ 2.5 is a bound.
        let lp = denseLP(rows: [[2, 0], [1, 1]], rl: [3, 4], ru: [3, inf], c: [1, 1], xl: [0, 0], xu: [inf, inf])
        // (The rules before P8: with P8 the answer is the same and the basis another one, y
        // nonbasic at 2.5 and the logical of row 0 basic; PRE-16.6.)
        let pre = Presolve.run(lp, options: Self.beforeDuplicateColumns)
        #expect(pre.outcome == .solved)
        #expect(pre.expandPrimal([]) == [1.5, 2.5])
        #expect(pre.reduced.c0 == 4)
        // Duals: y basic ⇒ dual of row 2 is 1; x basic ⇒ 1 − 2·y₁ − 1 = 0 ⇒ y₁ = 0.
        #expect(pre.expandDual([]) == [0, 1])
        let basis = pre.expandBasis(Basis(status: [], basic: []))
        #expect(basis.status == [.basic, .basic, .fixed, .atLower])
        #expect(basicCount(basis) == 2)
    }

    // MARK: Rule 3 — empty rows

    @Test func emptyRowsAreCheckedAndRemoved() {
        // Row 0 has no entries and allows zero; row 1 is an ordinary row.
        let feasible = denseLP(rows: [[0, 0], [1, 1]], rl: [-1, 2], ru: [2, inf], c: [1, 1], xl: [0, 0], xu: [inf, inf])
        // (The rules before P8: by default the two columns of row 1, identical, are decided by
        // rule P8 and nothing is left to hand a dual to; PRE-16.6.)
        let pre = Presolve.run(feasible, options: Self.beforeDuplicateColumns)
        #expect(pre.outcome == .reduced)
        #expect(pre.reduced.m == 1 && pre.rowOrigin == [1])
        #expect(pre.expandDual([1]) == [0, 1])
        let basis = pre.expandBasis(Basis(status: [.basic, .atLower, .atLower], basic: [0]))
        #expect(basis.status == [.basic, .atLower, .basic, .atLower])      // the empty row's logical is basic
        #expect(basicCount(basis) == 2)

        // 1 ≤ 0 ≤ 2 cannot hold.
        let infeasible = denseLP(rows: [[0, 0], [1, 1]], rl: [1, 2], ru: [2, inf], c: [1, 1], xl: [0, 0], xu: [inf, inf])
        guard case .infeasible(let reason) = Presolve.run(infeasible).outcome else {
            Issue.record("an infeasible empty row was accepted")
            return
        }
        #expect(reason.contains("c1"))
    }

    @Test func aRowEmptiedBySubstitutionIsChecked() {
        // z is fixed at 1. "z ≤ 1.5" becomes "0 ≤ 0.5" and is dropped; "z ≤ 0.5" becomes
        // "0 ≤ −0.5" and proves infeasibility.
        let fine = denseLP(rows: [[1, 1, 0], [0, 0, 1]], rl: [1, -inf], ru: [inf, 1.5], c: [1, 1, 1], xl: [0, 0, 1], xu: [inf, inf, 1])
        let pre = Presolve.run(fine, options: Self.beforeDuplicateColumns)       // the rules before P8, which solves it (PRE-16.6)
        #expect(pre.outcome == .reduced && pre.reduced.m == 1 && pre.reduced.n == 2)
        #expect(pre.expandPrimal([1, 0]) == [1, 0, 1])

        let broken = denseLP(rows: [[1, 1, 0], [0, 0, 1]], rl: [1, -inf], ru: [inf, 0.5], c: [1, 1, 1], xl: [0, 0, 1], xu: [inf, inf, 1])
        guard case .infeasible = Presolve.run(broken).outcome else {
            Issue.record("0 <= -0.5 was accepted")
            return
        }
    }

    // MARK: Rule 4 — empty columns

    @Test func emptyColumnsGoToTheBoundThatImprovesTheObjective() {
        // No rows at all: every column is empty.
        let lp = denseLP(
            rows: [], rl: [], ru: [], c: [2, -3, 0, 0, 0, 0], xl: [1, 1, -inf, -inf, 5, 2],
            xu: [4, 4, 7, inf, inf, 2], c0: 1)
        let pre = Presolve.run(lp)
        #expect(pre.outcome == .solved)
        #expect(pre.unboundedColumn == nil)
        // cost > 0 → lower; cost < 0 → upper; cost 0 → a finite bound, or 0 for a free column.
        #expect(pre.expandPrimal([]) == [1, 4, 7, 0, 5, 2])
        #expect(pre.reduced.c0 == 1 + 2 - 12)
        let basis = pre.expandBasis(Basis(status: [], basic: []))
        #expect(basis.status == [.atLower, .atUpper, .atUpper, .free, .atLower, .fixed])
        #expect(basis.basic.isEmpty)
    }

    @Test func anEmptyColumnThatImprovesForeverIsRecordedNotDecided() {
        // min −x, x ≥ 0 and nothing else: unbounded if the rest is feasible, which presolve
        // cannot know in general. The column is parked at a finite value and reported.
        let up = denseLP(rows: [], rl: [], ru: [], c: [-1], xl: [0], xu: [inf])
        let preUp = Presolve.run(up)
        #expect(preUp.outcome == .solved)
        #expect(preUp.unboundedColumn == 0 && preUp.unboundedDirection == 1)
        #expect(preUp.expandPrimal([]) == [0])
        #expect(preUp.expandPrimalRay([]) == [0])

        let down = denseLP(rows: [[1, 1, 0]], rl: [1], ru: [inf], c: [1, 1, 1], xl: [0, 0, -inf], xu: [inf, inf, 5])
        let preDown = Presolve.run(down, options: Self.beforeDuplicateColumns)       // the rules before P8, which solves the rest (PRE-16.6)
        #expect(preDown.outcome == .reduced)
        #expect(preDown.unboundedColumn == 2 && preDown.unboundedDirection == -1)
        #expect(preDown.reduced.n == 2)
        #expect(preDown.expandPrimal([1, 0]) == [1, 0, 5])            // parked at its finite bound
        // A ray of the reduced problem does not move the removed column.
        #expect(preDown.expandPrimalRay([1, -1]) == [1, -1, 0])
    }

    // MARK: Rule 6 — integer bounds

    @Test func fractionalBoundsOfIntegerColumnsAreRoundedInward() {
        let lp = denseLP(
            rows: [[1, 1, 1, 1]], rl: [1], ru: [inf], c: [1, 1, 1, 1], xl: [0.2, -2.5, 1.0000000001, 0.5],
            xu: [3.7, -0.5, 4.9999999999, 9.5], integer: [0, 1, 2])
        let pre = Presolve.run(lp)
        #expect(pre.outcome == .reduced)
        #expect(pre.reduced.xl == [1, -2, 1, 0.5])        // the continuous column is left alone
        #expect(pre.reduced.xu == [3, -1, 5, 9.5])
        #expect(pre.reduced.integerColumns == [0, 1, 2])

        // No integer fits between 0.3 and 0.6.
        let empty = denseLP(rows: [[1, 1]], rl: [1], ru: [inf], c: [1, 1], xl: [0.3, 0], xu: [0.6, inf], integer: [0])
        guard case .infeasible = Presolve.run(empty).outcome else {
            Issue.record("an integer column with no integer in its range was accepted")
            return
        }

        // Rounding can fix a column, which is then substituted.
        let fixing = denseLP(rows: [[1, 1]], rl: [4], ru: [inf], c: [1, 1], xl: [1.5, 0], xu: [2.5, inf], integer: [0])
        let fixed = Presolve.run(fixing)
        #expect(fixed.outcome == .solved)
        #expect(fixed.expandPrimal([]) == [2, 2])         // x = 2, then y ≥ 2 from the singleton row
    }

    @Test func aSingletonRowOnAnIntegerColumnIsRoundedOnTheNextPass() {
        // 2x ≥ 3 gives x ≥ 1.5; x is integer, so x ≥ 2.
        let lp = denseLP(rows: [[2, 0], [1, 1]], rl: [3, 0], ru: [inf, 10], c: [1, 1], xl: [0, 0], xu: [inf, inf], integer: [0])
        // The rules of v0.1, named (PRE-09.6): with the default rules P2 relaxes the lower
        // side of the second row and P4 then fixes both columns, so nothing is left to read
        // the rounded bound from. The rounding is the same: x is fixed at 2, y at 0.
        let pre = Presolve.run(lp, options: .init(rules: .v01))
        #expect(pre.outcome == .reduced)
        #expect(pre.reduced.xl == [2, 0] && pre.reduced.m == 1)
        #expect(Presolve.run(lp, mode: .boundsOnly).reduced.xl == [2, 0])
        let byDefault = Presolve.run(lp)
        #expect(byDefault.outcome == .solved && byDefault.expandPrimal([]) == [2, 0])
    }

    @Test func boundsThatCrossByRoundingNoiseDescribeAFixedColumn() {
        // lower = 1 + 1e-9 and upper = 1: within the feasibility tolerance, so the column is
        // fixed (at the midpoint) instead of making the problem infeasible.
        let lp = denseLP(rows: [[1, 1]], rl: [3], ru: [inf], c: [1, 1], xl: [1 + 1e-9, 0], xu: [1, inf])
        let pre = Presolve.run(lp)
        #expect(pre.outcome == .solved)
        let x = pre.expandPrimal([])
        #expect(abs(x[0] - 1) <= 1e-9 && abs(x[1] - 2) <= 1e-9)
        // A real crossing is infeasible.
        let crossed = denseLP(rows: [[1, 1]], rl: [3], ru: [inf], c: [1, 1], xl: [1.5, 0], xu: [1, inf])
        guard case .infeasible(let reason) = Presolve.run(crossed).outcome else {
            Issue.record("crossed bounds were accepted")
            return
        }
        #expect(reason.contains("x1"))
    }

    // MARK: Fixed point

    @Test func theRulesRunToAFixedPoint() {
        // x₀ = 1,  x₀ + x₁ = 3,  x₁ + x₂ = 5,  x₂ + x₃ = 7: each pass fixes one more column.
        let lp = denseLP(
            rows: [[1, 0, 0, 0], [1, 1, 0, 0], [0, 1, 1, 0], [0, 0, 1, 1]], rl: [1, 3, 5, 7], ru: [1, 3, 5, 7],
            c: [1, 1, 1, 1], xl: [0, 0, 0, 0], xu: [inf, inf, inf, inf])
        let pre = Presolve.run(lp)
        #expect(pre.outcome == .solved)
        #expect(pre.removedRows == 4 && pre.removedColumns == 4)
        let x = pre.expandPrimal([])
        #expect(x == [1, 2, 3, 4])
        #expect(pre.reduced.c0 == 10)
        // Aᵀy = c from the last row back: y₃ = 1, y₂ = 0, y₁ = 1, y₀ = 0.
        let y = pre.expandDual([])
        #expect(y == [0, 1, 0, 1])
        #expect(lp.reducedCosts(forDuals: y)[0..<4].allSatisfy { $0 == 0 })
        #expect(dualObjective(lp, y) == 10)
        // Every column is basic and every (equality) logical is fixed.
        let basis = pre.expandBasis(Basis(status: [], basic: []))
        #expect(basis.status == [.basic, .basic, .basic, .basic, .fixed, .fixed, .fixed, .fixed])
        #expect(Set(basis.basic) == [0, 1, 2, 3])
    }

    @Test func aChainLongerThanThePassLimitLeavesAConsistentRemainder() {
        // A chain of 26 links needs more than the 20 passes the rules are given.
        let n = 26
        var rows = [[Double]](repeating: [Double](repeating: 0, count: n), count: n)
        var rhs = [Double](repeating: 0, count: n)
        for i in 0..<n {
            rows[i][i] = 1
            if i > 0 { rows[i][i - 1] = 1 }
            rhs[i] = Double(2 * i + 1)                    // solution x_i = i + 1
        }
        let lp = denseLP(
            rows: rows, rl: rhs, ru: rhs, c: [Double](repeating: 1, count: n),
            xl: [Double](repeating: 0, count: n), xu: [Double](repeating: inf, count: n))
        let pre = Presolve.run(lp)
        #expect(pre.outcome == .reduced)
        #expect(pre.reduced.n > 0 && pre.reduced.n < n)
        #expect(pre.reduced.n + pre.removedColumns == n && pre.reduced.m + pre.removedRows == n)
        // The remainder is still the chain: its solution extends to the original one.
        let truth = (0..<n).map { Double($0 + 1) }
        let x = pre.expandPrimal(pre.reducePrimal(truth))
        #expect(x == truth)
        let violation = pre.reduced.maxViolation(at: pre.reducePrimal(truth))
        #expect(violation.bounds == 0 && violation.rows == 0)
    }

    // MARK: Bounds-only mode

    @Test func boundsOnlyKeepsEveryRowAndColumn() {
        // An integer column with fractional bounds, a singleton row and a fixed column.
        let lp = denseLP(
            rows: [[2, 0, 0], [1, 1, 1]], rl: [3, 2], ru: [inf, inf], c: [1, 1, 1], xl: [0, 0.5, 4],
            xu: [inf, 2.5, 4], integer: [1])
        let pre = Presolve.run(lp, mode: .boundsOnly)
        #expect(pre.outcome == .reduced)
        #expect(pre.reduced.n == 3 && pre.reduced.m == 2)
        #expect(pre.isIdentityMapping && pre.removedRows == 0 && pre.removedColumns == 0)
        #expect(pre.reduced.a == lp.a && pre.reduced.c == lp.c && pre.reduced.c0 == lp.c0)
        // Since PRE-22.5 the rules P2, P3 and P4 change bounds in this mode (M2 of §7.3). The
        // second row, `x0 + x1 + x2 ≥ 2`, reaches 0 + 1 + 4 = 5 at least: it cannot bind and
        // is freed (P2). x1, cost 1, is then held down by no row and is fixed at its lower
        // bound, the rounded 1 (P4). x0 stays: the singleton row `2·x0 ≥ 3` keeps its bounds
        // in this mode and still holds it down. x2 was fixed already.
        #expect(pre.reduced.rl == [3, -inf] && pre.reduced.ru == lp.ru)
        #expect(pre.reduced.xl == [1.5, 1, 4])                              // singleton row, rounding
        #expect(pre.reduced.xu == [inf, 1, 4])
        #expect(pre.statistics.fired(.redundantRows) == 1 && pre.statistics.fired(.dominatedColumns) == 1)
        #expect(pre.statistics.fired(.forcingRows) == 0)
        #expect(pre.expandPrimal([1.5, 1, 4]) == [1.5, 1, 4])
        #expect(pre.columnOrigin == [0, 1, 2] && pre.rowOrigin == [0, 1])

        // Without the three members: what the mode did before M2.
        let m2: Presolve.Options.Rules = [.redundantRows, .forcingRows, .dominatedColumns]
        let before = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: Presolve.Options.Rules.all.subtracting(m2)))
        #expect(before.outcome == .reduced && before.reduced.n == 3 && before.reduced.m == 2)
        #expect(before.isIdentityMapping && before.removedRows == 0 && before.removedColumns == 0)
        #expect(before.reduced.a == lp.a && before.reduced.c == lp.c && before.reduced.c0 == lp.c0)
        #expect(before.reduced.rl == lp.rl && before.reduced.ru == lp.ru)    // rows are untouched
        #expect(before.reduced.xl == [1.5, 1, 4])                            // singleton row, rounding
        #expect(before.reduced.xu == [inf, 2, 4])
        #expect(before.expandPrimal([1.5, 1, 4]) == [1.5, 1, 4])

        let infeasible = denseLP(
            rows: [[1, 0], [1, 1]], rl: [5, 0], ru: [inf, inf], c: [1, 1], xl: [0, 0], xu: [3, inf])
        guard case .infeasible = Presolve.run(infeasible, mode: .boundsOnly).outcome else {
            Issue.record("x >= 5 with x <= 3 was accepted")
            return
        }
    }

    // MARK: Rays

    @Test func aDualRayIsHandedBackToTheRowThatCreatedTheBound() {
        // x ≥ 5 (a singleton row), x + y ≤ 3, x, y ≥ 0: infeasible.
        let lp = denseLP(rows: [[1, 0], [1, 1]], rl: [5, -inf], ru: [inf, 3], c: [0, 0], xl: [0, 0], xu: [inf, inf])
        // The rules of v0.1: with a rule beyond them requested, P1 calls this model infeasible
        // before there is a reduced problem whose ray could be mapped (PRE-06.5).
        let pre = Presolve.run(lp, options: .init(rules: .v01))
        #expect(pre.outcome == .reduced)
        #expect(pre.reduced.m == 1 && pre.reduced.xl == [5, 0])
        // In the reduced problem y' = −1 on x + y ≤ 3 is a Farkas ray: it needs x ≥ 5.
        let ray = pre.expandDual([-1], objective: false)
        #expect(ray == [1, -1])
        // The certificate in the original problem: Σ y·(bound the sign selects) > 0 while
        // Aᵀy uses only bounds that exist.
        let z = lp.a.multiplyTranspose(ray)
        #expect(z == [0, -1])                             // y's coefficient is negative: uses its lower bound 0
        var value = 0.0
        for i in 0..<lp.m { value += ray[i] * (ray[i] > 0 ? lp.rl[i] : lp.ru[i]) }
        for j in 0..<lp.n where z[j] != 0 { value -= z[j] * (z[j] > 0 ? lp.xu[j] : lp.xl[j]) }
        #expect(value == 2)
    }

    // MARK: Consistency on random problems

    @Test func postsolveInvariantsHoldOnRandomProblems() {
        var dominatedColumns = 0
        var duplicateColumns = 0
        var duplicateRows = 0
        for seed in 0..<60 {
            let lp = RandomProblems.everyShape(rows: 3 + seed % 7, columns: 4 + seed % 9, seed: UInt64(seed) &* 31 &+ 5)
            let pre = Presolve.run(lp)
            if case .infeasible = pre.outcome { continue }
            dominatedColumns += pre.statistics.fired(.dominatedColumns)
            duplicateColumns += pre.statistics.fired(.duplicateColumns)
            duplicateRows += pre.statistics.fired(.duplicateRows)
            let reduced = pre.reduced
            #expect(reduced.n == pre.columnOrigin.count && reduced.m == pre.rowOrigin.count, "seed \(seed)")
            #expect(pre.columnOrigin == pre.columnOrigin.sorted() && pre.rowOrigin == pre.rowOrigin.sorted())
            #expect(reduced.integerColumns == reduced.integerColumns.sorted(), "seed \(seed)")
            #expect(reduced.aT == reduced.a.transposed(), "seed \(seed)")

            // A point of the reduced problem expands to a point with the same objective and
            // the same row activities on the kept rows (up to the substituted constants).
            var rng = SeededGenerator(seed: UInt64(seed))
            let point = (0..<reduced.n).map { j -> Double in
                let lo = reduced.xl[j] > -inf ? reduced.xl[j] : -3
                let hi = reduced.xu[j] < inf ? reduced.xu[j] : lo + 6
                return rng.uniform(in: Swift.min(lo, hi)...Swift.max(lo, hi))
            }
            let full = pre.expandPrimal(point)
            #expect(full.count == lp.n)
            #expect(pre.reducePrimal(full) == point, "seed \(seed)")
            let scale = 1 + abs(lp.internalObjective(at: full))
            #expect(abs(lp.internalObjective(at: full) - reduced.internalObjective(at: point)) <= 1e-9 * scale, "seed \(seed)")

            // Any basis of the reduced problem expands to one with exactly m basic columns,
            // and comes back unchanged.
            var status = [BasisStatus](repeating: .atLower, count: reduced.n + reduced.m)
            var basic: [Int32] = []
            for k in 0..<reduced.m {
                // Alternate between logical and structural basics where a structural exists.
                let index = (k % 2 == 0 || k >= reduced.n) ? reduced.n + k : k
                status[index] = .basic
                basic.append(Int32(index))
            }
            for j in 0..<reduced.n where status[j] != .basic {
                status[j] = Basis.nonbasicStatus(lower: reduced.xl[j], upper: reduced.xu[j])
            }
            let basis = Basis(status: status, basic: basic)
            let expanded = pre.expandBasis(basis)
            #expect(expanded.status.count == lp.n + lp.m, "seed \(seed)")
            #expect(basicCount(expanded) == lp.m, "seed \(seed)")
            #expect(expanded.basic.count == lp.m && Set(expanded.basic).count == lp.m, "seed \(seed)")
            #expect(expanded.basic.allSatisfy { expanded.status[Int($0)] == .basic }, "seed \(seed)")
            let back = pre.reduceBasis(expanded)
            #expect(back.status == basis.status, "seed \(seed)")
            #expect(Set(back.basic) == Set(basis.basic), "seed \(seed)")
        }
        // Rule P4 (PRE-09.6) is among the rules these problems meet.
        #expect(dominatedColumns > 0)
        // Rule P8 (PRE-16.6): what it did on these 60 problems is printed, not required.
        print("PRE-16.6, random problems: rule P8 fired \(duplicateColumns) times on 60 problems")
        // Rule P7 (PRE-14.6): the same, printed and not required.
        print("PRE-14.6, random problems: rule P7 fired \(duplicateRows) times on 60 problems")
        // Rule P6 (PRE-11.6) is not: it fires 0 times on these 60 problems. The planted
        // family tests it end to end (`freeSingletonsAreInTheDefaultRules` and the four
        // tests of PRE-11.2 to PRE-11.5 on the 100 instances).
    }

    /// Oracle: problems with a known optimal primal-dual pair (§14.1, oracle 1), decorated
    /// with everything the presolve removes — bounds moved into singleton rows of either sign
    /// and side, fixed columns, an empty row. The reduced problem must keep the pair optimal,
    /// and the postsolved duals must be optimal for the original problem. (With rule P2 on,
    /// one dual of the pair is not a dual of the reduced problem: that of a row active on a
    /// side P2 relaxed. There it is 0, and the pair is optimal with that.)
    @Test func postsolvedDualsAreOptimalOnConstructedProblems() {
        var singletonRows = 0
        var removedColumns = 0
        var dualsOnARelaxedSide = 0
        var dominatedColumns = 0
        var freeSingletons = 0
        var duplicateColumns = 0
        var duplicateRows = 0
        var sharedAnotherWay = 0
        for seed in 0..<120 {
            var rng = SeededGenerator(seed: UInt64(seed) &* 977 &+ 13)
            var options = ConstructedOptions()
            options.density = 0.35
            options.rangeRows = seed % 3 == 0
            options.freeColumns = seed % 4 == 0
            options.degenerate = seed % 5 == 0
            let base = InstanceGenerator.constructedOptimum(
                rows: 4 + seed % 9, columns: 6 + seed % 13, seed: UInt64(seed), options: options)
            let lp = base.lp
            var x = base.primal
            var y = base.dual
            let d = lp.reducedCosts(forDuals: y)

            var entries: [(row: Int, col: Int, value: Double)] = []
            for j in 0..<lp.n {
                for p in lp.a.range(ofColumn: j) { entries.append((Int(lp.a.rowIndex[p]), j, lp.a.values[p])) }
            }
            var c = lp.c
            var xl = lp.xl
            var xu = lp.xu
            var rl = lp.rl
            var ru = lp.ru

            // Move the bound a column rests on into a singleton row; its dual is d / a.
            for j in 0..<lp.n where rng.chance(0.45) {
                let a = (rng.chance(0.5) ? 1.0 : -1.0) * rng.uniform(in: 0.5...3)
                let row = rl.count
                if d[j] > 1e-9, x[j] == xl[j] {
                    // a·x ≥ a·l for a > 0, a·x ≤ a·l for a < 0.
                    rl.append(a > 0 ? a * xl[j] : -inf)
                    ru.append(a > 0 ? inf : a * xl[j])
                    xl[j] = rng.chance(0.5) ? -inf : xl[j] - rng.uniform(in: 0.5...2)
                } else if d[j] < -1e-9, x[j] == xu[j] {
                    rl.append(a > 0 ? -inf : a * xu[j])
                    ru.append(a > 0 ? a * xu[j] : inf)
                    xu[j] = rng.chance(0.5) ? inf : xu[j] + rng.uniform(in: 0.5...2)
                } else {
                    continue
                }
                entries.append((row, j, a))
                y.append(d[j] / a)
                singletonRows += 1
            }
            // A fixed column with entries in a few rows: shift those rows by its contribution.
            if seed % 2 == 0 {
                let column = c.count
                let value = rng.uniform(in: -2...2)
                for i in 0..<lp.m where rng.chance(0.4) {
                    let a = rng.uniform(in: -2...2)
                    entries.append((i, column, a))
                    rl[i] += a * value
                    ru[i] += a * value
                }
                c.append(rng.uniform(in: -3...3))
                xl.append(value)
                xu.append(value)
                x.append(value)
            }
            // An empty row that allows zero.
            rl.append(-1)
            ru.append(2)
            y.append(0)

            let decorated = CompiledLP(
                a: SparseCSC.fromTriplets(rows: rl.count, cols: c.count, entries), c: c, xl: xl, xu: xu, rl: rl, ru: ru)
            // The decoration kept the pair optimal (this checks the test, not the presolve).
            #expect(optimalityViolation(decorated, x: x, y: y) <= 1e-7, "seed \(seed): the decorated pair is not optimal")

            let pre = Presolve.run(decorated)
            if case .infeasible(let reason) = pre.outcome {
                Issue.record("seed \(seed): a feasible problem was declared infeasible: \(reason)")
                continue
            }
            removedColumns += pre.removedColumns
            dominatedColumns += pre.statistics.fired(.dominatedColumns)
            freeSingletons += pre.statistics.fired(.freeColumnSingletons)
            duplicateColumns += pre.statistics.fired(.duplicateColumns)
            duplicateRows += pre.statistics.fired(.duplicateRows)
            #expect(pre.removedRows >= 1, "seed \(seed)")                        // at least the empty row

            // The reduced problem keeps the pair optimal …
            let reducedX = pre.reducePrimal(x)
            var reducedY = pre.rowOrigin.map { y[Int($0)] }
            // A row active on a side P2 relaxed has no such side in the reduced problem: its
            // dual there is 0. The row is tight at its extreme activity, so each of its columns
            // is on the bound that attains it, and moving `a_ij·y_i` into `d_j` pushes each
            // reduced cost further onto the side its bound allows (see
            // `redundantRowsGetAZeroDual`).
            for k in 0..<pre.reduced.m {
                let onARelaxedSide = (reducedY[k] > 0 && pre.reduced.rl[k] == -inf) || (reducedY[k] < 0 && pre.reduced.ru[k] == inf)
                if onARelaxedSide {
                    reducedY[k] = 0
                    dualsOnARelaxedSide += 1
                }
            }
            #expect(optimalityViolation(pre.reduced, x: reducedX, y: reducedY) <= 1e-7, "seed \(seed): reduced problem")
            let objective = decorated.internalObjective(at: x)
            #expect(abs(pre.reduced.internalObjective(at: reducedX) - objective) <= 1e-8 * (1 + abs(objective)), "seed \(seed)")

            // … and the postsolve gives back an optimal pair of the original one.
            let expandedX = pre.expandPrimal(reducedX)
            // The known point comes back, except where nothing holds a column to it: a removed
            // column without a cost whose reduced cost at the known duals is 0. Rule P4 puts
            // such a column on a bound (PRE-09.6), which is another optimal point: the pair
            // is judged just below, and the objective with it. Where rule P6 fired
            // (PRE-11.6) the cost as given need not be 0: P6 moves the cost of a removed
            // equation's singleton onto the other columns of the row, whose working cost
            // is then their reduced cost, which is 0 here and is written as 0 (the repair
            // of 2026-12-12, `Presolve.Options.zeroCost`), and such a column, once it is in
            // no row, goes to a bound; the singleton follows it.
            // Where rule P8 fired (PRE-16.6) a column that is kept can differ as well: the two
            // columns of a merge get the merged value shared in the postsolve's way, not in
            // the known point's, which is another optimal point where their reduced cost at
            // the known duals is 0 (where it is not, both are on the bounds that the merged
            // column's bound is the sum of, and come back there). The steps are not read
            // here: on a seed where P8 fired, any column with reduced cost 0 may differ.
            let keptColumns = Set(pre.columnOrigin)
            let knownD = decorated.reducedCosts(forDuals: y)
            for j in 0..<decorated.n where abs(expandedX[j] - x[j]) > 1e-9 {
                let costless = abs(decorated.c[j]) <= 1e-9 || pre.statistics.fired(.freeColumnSingletons) > 0
                let leftWithNothingHoldingIt = !keptColumns.contains(Int32(j)) && abs(knownD[j]) <= 1e-9 && costless
                let sharedByAMerge = pre.statistics.fired(.duplicateColumns) > 0 && abs(knownD[j]) <= 1e-9
                if !leftWithNothingHoldingIt && sharedByAMerge { sharedAnotherWay += 1 }
                #expect(leftWithNothingHoldingIt || sharedByAMerge, "seed \(seed): primal, column \(j)")
            }
            #expect(
                abs(decorated.internalObjective(at: expandedX) - objective) <= 1e-8 * (1 + abs(objective)),
                "seed \(seed): the objective of the expanded point")
            let expandedY = pre.expandDual(reducedY)
            #expect(optimalityViolation(decorated, x: expandedX, y: expandedY) <= 1e-7, "seed \(seed): postsolved duals")
            #expect(abs(dualObjective(decorated, expandedY) - objective) <= 1e-7 * (1 + abs(objective)), "seed \(seed): dual objective")
        }
        // The decoration really produced what this test is about.
        #expect(singletonRows > 150 && removedColumns > 40)
        #expect(dualsOnARelaxedSide > 0)                  // … and a dual on a side P2 relaxed
        #expect(dominatedColumns > 0)                     // … and columns that P4 fixed (PRE-09.6)
        #expect(freeSingletons > 0)                       // … and singletons that P6 took (PRE-11.6)
        #expect(duplicateColumns > 0 && sharedAnotherWay > 0)   // … and columns that P8 merged or fixed (PRE-16.6)
        print("PRE-16.6, constructed problems: rule P8 fired \(duplicateColumns) times on 120 problems; "
            + "\(sharedAnotherWay) columns with reduced cost 0 came back elsewhere than the known point has them")
        // Rule P7 (PRE-14.6): what it did on these 120 problems is printed, not required.
        print("PRE-14.6, constructed problems: rule P7 fired \(duplicateRows) times on 120 problems")
    }

    @Test func reducedCostsForDuals() {
        // d = c − Aᵀy on the structural columns, y on the logical ones.
        let lp = denseLP(rows: [[1, 2, 0], [0, 1, 3]], rl: [0, 0], ru: [inf, inf], c: [5, 6, 7], xl: [0, 0, 0], xu: [inf, inf, inf])
        #expect(lp.reducedCosts(forDuals: [2, -1]) == [3, 3, 10, 2, -1])
    }

    // MARK: The netlib set, pinned (PRE-01.1)

    /// The reduced problem of each of the 13 netlib instances as the presolve of v0.1 leaves it:
    /// rows, columns and nonzeros of `reduced`, and the lengths of the two origin maps. The
    /// literals were taken from the code before its rules moved into `PresolveWorkspace`; a
    /// move that changes one of them has changed the presolve.
    @Test func theReducedProblemOfTheNetlibSetIsPinned() throws {
        let pinned: [(name: String, rows: Int, columns: Int, nonzeros: Int, columnOrigin: Int, rowOrigin: Int)] = [
            ("afiro", 25, 32, 81, 32, 25),
            ("sc50a", 49, 48, 130, 48, 49),
            ("sc50b", 48, 48, 118, 48, 48),
            ("sc105", 104, 103, 280, 103, 104),
            ("kb2", 43, 41, 286, 41, 43),
            ("adlittle", 53, 96, 374, 96, 53),
            ("blend", 72, 83, 489, 83, 72),
            ("share2b", 93, 79, 691, 79, 93),
            ("stocfor1", 98, 100, 398, 100, 98),
            ("scagr7", 95, 139, 379, 139, 95),
            ("beaconfd", 136, 225, 3058, 225, 136),
            ("israel", 163, 142, 2258, 142, 163),
            ("degen2", 444, 534, 3978, 534, 444),
        ]
        #expect(pinned.map(\.name) == NetlibFixtures.names)
        for expected in pinned {
            let pre = Presolve.run(try NetlibFixtures.load(expected.name), options: .init(rules: .v01))
            #expect(pre.outcome == .reduced, "\(expected.name)")
            #expect(pre.reduced.m == expected.rows, "\(expected.name): rows")
            #expect(pre.reduced.n == expected.columns, "\(expected.name): columns")
            #expect(pre.reduced.a.nnz == expected.nonzeros, "\(expected.name): nonzeros")
            #expect(pre.columnOrigin.count == expected.columnOrigin, "\(expected.name): columnOrigin")
            #expect(pre.rowOrigin.count == expected.rowOrigin, "\(expected.name): rowOrigin")
        }
    }

    /// FNV-1a, 64 bits, over the eight bytes of each word from the lowest up. Not `Hasher`: that
    /// one is seeded per process.
    private static func fnv1a(_ words: [UInt64]) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for word in words {
            for shift in stride(from: 0, to: 64, by: 8) {
                hash ^= (word >> UInt64(shift)) & 0xff
                hash = hash &* 0x0000_0100_0000_01b3
            }
        }
        return hash
    }

    /// The digest of a problem's values: `xl`, `xu`, `rl`, `ru` and `c`, each as its count
    /// followed by the bit patterns of its entries, then the bit pattern of `c0`. Nothing is
    /// normalized: −0.0 and 0.0 are different values here.
    private static func valueDigest(_ lp: CompiledLP) -> UInt64 {
        var words: [UInt64] = []
        for values in [lp.xl, lp.xu, lp.rl, lp.ru, lp.c] {
            words.append(UInt64(values.count))
            for value in values { words.append(value.bitPattern) }
        }
        words.append(lp.c0.bitPattern)
        return fnv1a(words)
    }

    /// What `theReducedProblemOfTheNetlibSetIsPinned` does not see: the bounds, row bounds,
    /// costs and objective constant of the reduced problem, bit for bit, in mode `.full` and in
    /// `.boundsOnly`, the mode branch and bound uses. A rule that still removes what it removed
    /// but no longer tightens what it tightened changes a digest. The literals are those of the
    /// presolve of v0.1 (commit 4f2ca58), before its rules moved into `PresolveWorkspace`.
    @Test func theReducedValuesOfTheNetlibSetArePinned() throws {
        let pinned: [(name: String, full: UInt64, boundsOnly: UInt64)] = [
            ("afiro", 0x65b5_7452_8ae5_17da, 0x4666_e5ff_9114_0811),
            ("sc50a", 0x42ea_faf1_d952_b368, 0xa383_91bf_571d_18d5),
            ("sc50b", 0xc928_df9a_1874_7f26, 0xce49_7a64_4dc4_d786),
            ("sc105", 0xad3e_9e34_adcb_54fb, 0xf191_3429_ec87_a1be),
            ("kb2", 0x06b9_d984_ad71_aebd, 0x06b9_d984_ad71_aebd),
            ("adlittle", 0x9c02_6638_728e_9422, 0xdca6_1a1e_3e4d_a185),
            ("blend", 0xf7f2_9b3b_bbd6_add4, 0x983a_79d9_468d_e625),
            ("share2b", 0x2bcf_1f02_fbee_e910, 0x12f4_a3ad_9089_f700),
            ("stocfor1", 0xcf3e_ebd5_03ab_a58c, 0x4064_2f71_4d4d_e35b),
            ("scagr7", 0xe33c_1e29_ccb3_c7ef, 0x6216_242d_877a_f473),
            ("beaconfd", 0x4a86_c8c4_b909_5f2d, 0xd242_7526_cbad_fab9),
            ("israel", 0x8cd5_1cf3_dfd2_d939, 0x3320_5477_e789_242e),
            ("degen2", 0x7605_2c5c_1f39_da05, 0x7605_2c5c_1f39_da05),
        ]
        #expect(pinned.map(\.name) == NetlibFixtures.names)
        for expected in pinned {
            let lp = try NetlibFixtures.load(expected.name)
            let full = Presolve.run(lp, mode: .full, options: .init(rules: .v01))
            let boundsOnly = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: .v01))
            #expect(full.outcome == .reduced && boundsOnly.outcome == .reduced, "\(expected.name)")
            let fullDigest = Self.valueDigest(full.reduced)
            let boundsOnlyDigest = Self.valueDigest(boundsOnly.reduced)
            #expect(fullDigest == expected.full, "\(expected.name), .full: 0x\(String(fullDigest, radix: 16))")
            #expect(
                boundsOnlyDigest == expected.boundsOnly,
                "\(expected.name), .boundsOnly: 0x\(String(boundsOnlyDigest, radix: 16))")
        }
    }

    // MARK: The workspace (PRE-01.2)

    /// 3 rows × 4 columns with 7 entries: the rows hold 3, 2 and 2 of them, the columns 2, 2, 1
    /// and 2. Before any rule has run the workspace is the problem.
    @Test func aWorkspaceStartsFromTheProblem() {
        let lp = denseLP(
            rows: [[1, 2, 0, 3], [0, 4, 5, 0], [6, 0, 0, 7]], rl: [1, -inf, 2], ru: [inf, 3, 2],
            c: [1, -2, 3, 0], xl: [0, -inf, 1, 2], xu: [inf, 4, 1, 5], c0: 1.5, integer: [3])
        let workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full)
        #expect(workspace.xl == lp.xl && workspace.xu == lp.xu)
        #expect(workspace.rl == lp.rl && workspace.ru == lp.ru)
        #expect(workspace.c == lp.c && workspace.c0 == lp.c0)
        #expect(workspace.rowCount == [3, 2, 2] && workspace.columnCount == [2, 2, 1, 2])
        #expect(workspace.rowActive == [true, true, true] && workspace.columnActive == [true, true, true, true])
        #expect(workspace.rowShift == [0, 0, 0] && workspace.removedValue == [0, 0, 0, 0])
        #expect(workspace.steps.isEmpty && workspace.unboundedColumn == nil && workspace.unboundedDirection == 0)
    }

    // MARK: Options (PRE-02)

    @Test func theRuleSetsAreConsistent() {
        typealias Rules = Presolve.Options.Rules
        let members: [Rules] = [
            .fixedColumns, .singletonRows, .emptyRows, .emptyColumns, .integerRounding,
            .redundantRows, .forcingRows, .dominatedColumns, .slackColumns, .freeColumnSingletons,
            .duplicateRows, .duplicateColumns, .boundTightening, .integerRows,
            .coefficientTightening, .doubletonEquations,
        ]
        #expect(members.count == 16)
        var seen = Rules()
        for member in members {
            #expect(member.rawValue.nonzeroBitCount == 1)
            #expect(seen.isDisjoint(with: member))
            seen.formUnion(member)
        }
        #expect(seen.rawValue.nonzeroBitCount == 16)
        #expect(Rules.all.isSuperset(of: .v01))
        #expect(Rules.v01.rawValue.nonzeroBitCount == 5)
        #expect(Rules.v01 == [.fixedColumns, .singletonRows, .emptyRows, .emptyColumns, .integerRounding])
    }

    @Test func runWithDefaultOptionsEqualsRun() {
        for seed in 0..<20 {
            let lp = RandomProblems.everyShape(rows: 3 + seed % 7, columns: 4 + seed % 9, seed: UInt64(seed) &* 17 &+ 3)
            let plain = Presolve.run(lp)
            let withOptions = Presolve.run(lp, options: .init())
            #expect(plain.reduced.m == withOptions.reduced.m && plain.reduced.n == withOptions.reduced.n, "seed \(seed)")
            #expect(plain.columnOrigin == withOptions.columnOrigin, "seed \(seed)")
            #expect(plain.rowOrigin == withOptions.rowOrigin, "seed \(seed)")
        }
    }

    @Test func statisticsCountTheV01Rules() {
        typealias Rules = Presolve.Options.Rules
        // The rules of v0.1 alone: P2 would take the two rows of the first model (they cannot
        // bind once x is substituted) and the lower side of the second model's range row.
        let v01 = Presolve.Options(rules: .v01)
        // A fixed column.
        let fixed = Presolve.run(denseLP(
            rows: [[1, 1, 1], [1, 2, 3]], rl: [1, 1], ru: [inf, inf], c: [1, 1, 1],
            xl: [2, 0, 0], xu: [2, inf, inf]), options: v01).statistics
        #expect(fixed.fired(.fixedColumns) == 1 && fixed.columnsRemoved == 1)
        #expect(fixed.rowsRemoved == 0 && fixed.boundsTightened == 0)
        #expect(fixed.fired(.singletonRows) + fixed.fired(.emptyRows) + fixed.fired(.emptyColumns) == 0)

        // A singleton row that sets both bounds of its column.
        let singleton = Presolve.run(denseLP(
            rows: [[1, 0], [1, 1]], rl: [1, 0], ru: [3, 5], c: [1, 1],
            xl: [0, 0], xu: [inf, inf]), options: v01).statistics
        #expect(singleton.fired(.singletonRows) == 1 && singleton.rowsRemoved == 1)
        #expect(singleton.boundsTightened == 2 && singleton.columnsRemoved == 0)
        #expect(singleton.fired(.fixedColumns) == 0 && singleton.fired(.emptyRows) == 0)

        // An empty row and an empty column.
        let empties = Presolve.run(denseLP(
            rows: [[0, 0, 0], [1, 1, 0]], rl: [-1, 2], ru: [1, inf], c: [1, 1, 1],
            xl: [0, 0, 0], xu: [inf, inf, inf]), options: v01).statistics
        #expect(empties.fired(.emptyRows) == 1 && empties.fired(.emptyColumns) == 1)
        #expect(empties.rowsRemoved == 1 && empties.columnsRemoved == 1 && empties.boundsTightened == 0)
        #expect(empties.fired(.fixedColumns) == 0 && empties.fired(.singletonRows) == 0)
        #expect(empties.fired([.emptyRows, .emptyColumns]) == 2)
    }

    @Test func noNewRuleMeansNoFlag() throws {
        let problems = [
            denseLP(rows: [[1, 1, 1], [1, 2, 3]], rl: [1, 1], ru: [inf, inf], c: [1, 1, 1], xl: [2, 0, 0], xu: [2, inf, inf]),
            denseLP(rows: [[1, 0], [1, 1]], rl: [1, 0], ru: [3, 5], c: [1, 1], xl: [0, 0], xu: [inf, inf]),
            denseLP(rows: [[0, 0, 0], [1, 1, 0]], rl: [-1, 2], ru: [1, inf], c: [1, 1, 1], xl: [0, 0, 0], xu: [inf, inf, inf]),
        ]
        for lp in problems { #expect(!Presolve.run(lp, options: .init(rules: .v01)).usedRulesBeyondV01) }
        for name in NetlibFixtures.names {
            let pre = Presolve.run(try NetlibFixtures.load(name), options: .init(rules: .v01))
            #expect(!pre.usedRulesBeyondV01, "\(name)")
        }
        #expect(!Presolve.identity(problems[0]).usedRulesBeyondV01)
    }

    @Test func anEmptyRuleSetIsTheIdentity() {
        // A fixed column, a singleton row, an empty row and an empty column: nothing may go.
        let lp = denseLP(
            rows: [[1, 0, 0, 0], [0, 0, 0, 0], [1, 1, 1, 0]], rl: [1, -1, 2], ru: [3, 1, inf],
            c: [1, 1, 1, 1], xl: [0, 2, 0, 0], xu: [inf, 2, inf, inf])
        let pre = Presolve.run(lp, options: .init(rules: []))
        #expect(pre.outcome == .reduced && pre.isIdentityMapping)
        #expect(pre.reduced.m == lp.m && pre.reduced.n == lp.n)
        #expect(pre.reduced.xl == lp.xl && pre.reduced.xu == lp.xu)
        #expect(pre.reduced.rl == lp.rl && pre.reduced.ru == lp.ru && pre.reduced.c == lp.c)
        #expect(pre.statistics == Presolve.Statistics() && !pre.usedRulesBeyondV01)
        // The consistency check of the bounds is not a rule: crossed bounds stay infeasible.
        let crossed = denseLP(rows: [[1, 1]], rl: [0], ru: [1], c: [1, 1], xl: [3, 0], xu: [1, inf])
        guard case .infeasible = Presolve.run(crossed, options: .init(rules: [])).outcome else {
            Issue.record("crossed bounds were accepted with an empty rule set")
            return
        }
    }

    @Test func onePassLeavesAConsistentRemainder() {
        let n = 26
        var rows = [[Double]](repeating: [Double](repeating: 0, count: n), count: n)
        var rhs = [Double](repeating: 0, count: n)
        for i in 0..<n {
            rows[i][i] = 1
            if i > 0 { rows[i][i - 1] = 1 }
            rhs[i] = Double(2 * i + 1)                    // solution x_i = i + 1
        }
        let lp = denseLP(
            rows: rows, rl: rhs, ru: rhs, c: [Double](repeating: 1, count: n),
            xl: [Double](repeating: 0, count: n), xu: [Double](repeating: inf, count: n))
        let pre = Presolve.run(lp, options: .init(maxPasses: 1))
        #expect(pre.outcome == .reduced)
        // One pass: row 0 is a singleton and becomes the bound x0 in [1, 1]; x0 is substituted
        // only in the next pass, so every column is still there.
        #expect(pre.reduced.m == n - 1 && pre.reduced.n == n)
        #expect(pre.statistics.fired(.singletonRows) == 1 && pre.statistics.fired(.fixedColumns) == 0)
        let truth = (0..<n).map { Double($0 + 1) }
        #expect(pre.expandPrimal(pre.reducePrimal(truth)) == truth)
        let violation = pre.reduced.maxViolation(at: pre.reducePrimal(truth))
        #expect(violation.bounds == 0 && violation.rows == 0)
    }

    @Test func aRuleBeyondV01SetsTheFlag() {
        let lp = denseLP(rows: [[1, 1]], rl: [1], ru: [2], c: [1, 1], xl: [0, 0], xu: [1, 1])
        var beyond = PresolveWorkspace(lp, tolerances: .default, mode: .full)
        beyond.record(.emptyRow(row: 0), rule: .redundantRows)
        #expect(beyond.assemble().usedRulesBeyondV01)
        var inside = PresolveWorkspace(lp, tolerances: .default, mode: .full)
        inside.record(.emptyRow(row: 0), rule: .emptyRows)
        #expect(!inside.assemble().usedRulesBeyondV01)
    }

    @Test func integerRoundingIsCountedAsAFiring() {
        let lp = denseLP(
            rows: [[1, 1]], rl: [1], ru: [inf], c: [1, 1], xl: [0.5, 0], xu: [10, 10], integer: [0])
        let stats = Presolve.run(lp).statistics
        #expect(stats.fired(.integerRounding) == 1 && stats.boundsTightened == 1)
    }

    @Test func boundsOnlyCountsFiringsAndRecordsNoStep() {
        let lp = denseLP(
            rows: [[2, 0, 0], [1, 1, 1]], rl: [3, 2], ru: [inf, inf], c: [1, 1, 1], xl: [0, 0.5, 4],
            xu: [inf, 2.5, 4], integer: [1])
        let pre = Presolve.run(lp, mode: .boundsOnly)
        #expect(pre.isIdentityMapping)
        #expect(pre.statistics.fired(.singletonRows) > 0 && pre.statistics.fired(.integerRounding) == 1)
        #expect(pre.statistics.boundsTightened > 0 && pre.statistics.rowsRemoved == 0)
    }

    @Test func anEmptiedRowIsCheckedWithoutTheEmptyRowsRule() {
        let broken = denseLP(rows: [[1, 1]], rl: [5], ru: [5], c: [1, 1], xl: [1, 1], xu: [1, 1])
        for rules in [Presolve.Options.Rules.v01, [.fixedColumns]] {
            guard case .infeasible(let reason) = Presolve.run(broken, options: .init(rules: rules)).outcome else {
                Issue.record("an emptied infeasible row was accepted")
                return
            }
            #expect(reason.contains("no variables left"))
        }
        // A feasible one stays, with rows and no columns, when the rule is off.
        let fine = denseLP(rows: [[1, 1]], rl: [2], ru: [2], c: [1, 1], xl: [1, 1], xu: [1, 1])
        let kept = Presolve.run(fine, options: .init(rules: [.fixedColumns]))
        #expect(kept.outcome == .reduced && kept.reduced.m == 1 && kept.reduced.n == 0)
    }

    @Test func noiseOnAnIntegerColumnIsAFixedColumnWithoutRounding() {
        // x ≤ 3 integer, 0.1 x ≥ 0.1·3 (0.30000000000000004): the implied bound
        // 3.0000000000000004 crosses by noise.
        let lp = denseLP(rows: [[0.1]], rl: [0.1 * 3], ru: [inf], c: [1], xl: [0], xu: [3], integer: [0])
        for rules in [Presolve.Options.Rules.v01, [.singletonRows]] {
            let pre = Presolve.run(lp, options: .init(rules: rules))
            if case .infeasible = pre.outcome { Issue.record("rules \(rules.rawValue) read noise as infeasible") }
        }
    }

    @Test func maxPassesBelowOneRunsNoPass() {
        let lp = denseLP(
            rows: [[1, 0], [1, 1]], rl: [1, 0], ru: [3, 5], c: [1, 1], xl: [0.5, 0], xu: [inf, inf],
            integer: [0])
        let zero = Presolve.run(lp, options: .init(maxPasses: 0))
        let negative = Presolve.run(lp, options: .init(maxPasses: -3))
        #expect(zero.isIdentityMapping && negative.isIdentityMapping)
        #expect(zero.statistics == negative.statistics && zero.reduced.xl == negative.reduced.xl)
        #expect(zero.reduced.xl == [1, 0] && zero.reduced.m == 2)
        #expect(Presolve.run(lp, options: .init(rules: [], maxPasses: 0)).reduced.xl == [0.5, 0])
    }

    // MARK: Redundant rows (PRE-06)

    /// The rules of v0.1 and P2.
    private static let withRedundantRows = Presolve.Options(rules: Presolve.Options.Rules.v01.union(.redundantRows))

    /// The base of the planted instances, built as the generator's own tests build theirs.
    private static func plantingBase(_ seed: UInt64) -> ConstructedInstance {
        var options = ConstructedOptions()
        options.degenerate = seed % 5 == 1
        options.freeColumns = seed % 5 == 2
        options.rangeRows = seed % 5 == 3
        options.maximize = seed % 5 == 4
        return InstanceGenerator.constructedOptimum(
            rows: 8 + Int(seed % 9), columns: 20 + Int(seed % 13), seed: 7_000 + seed, options: options)
    }

    /// Instance `seed` of the 100: six planted rows, redundant ones alone on even seeds and
    /// every kind on odd ones.
    private static func plantedInstance(_ seed: UInt64) -> PlantedInstance {
        InstanceGenerator.planted(
            plantingBase(seed), rows: 6, seed: seed, kinds: seed % 2 == 0 ? [.redundant] : PlantedRowKind.allCases)
    }

    @Test func everyPlantedRedundantRowIsRemoved() {
        var plantedRows = 0
        var firings = 0
        for seed in UInt64(0)..<100 {
            let planted = Self.plantedInstance(seed)
            let pre = Presolve.run(planted.lp, options: Self.withRedundantRows)
            if case .infeasible(let reason) = pre.outcome {
                Issue.record("seed \(seed): a feasible problem was declared infeasible: \(reason)")
                continue
            }
            let kept = Set(pre.rowOrigin)
            for row in planted.plantedRows where row.kind == .redundant {
                plantedRows += 1
                #expect(!kept.contains(Int32(row.index)), "seed \(seed), row \(row.index)")
            }
            firings += pre.statistics.fired(.redundantRows)
            #expect(pre.usedRulesBeyondV01 == (pre.statistics.fired(.redundantRows) > 0), "seed \(seed)")
            #expect(pre.statistics.rowsRemoved == pre.removedRows, "seed \(seed)")
            // Rows are never removed in `.boundsOnly`. Since PRE-22.5 the rule frees them there
            // (M2 of §7.3): every planted redundant row ends with both sides infinite, and no
            // side of any row changes but to its infinity.
            let boundsOnly = Presolve.run(planted.lp, mode: .boundsOnly, options: Self.withRedundantRows)
            #expect(boundsOnly.isIdentityMapping && boundsOnly.reduced.m == planted.lp.m, "seed \(seed)")
            #expect(boundsOnly.statistics.rowsRemoved == 0, "seed \(seed)")
            for row in planted.plantedRows where row.kind == .redundant {
                #expect(
                    boundsOnly.reduced.rl[row.index] == -inf && boundsOnly.reduced.ru[row.index] == inf,
                    "seed \(seed), row \(row.index)")
            }
            #expect(
                (boundsOnly.statistics.fired(.redundantRows) > 0)
                    == (boundsOnly.reduced.rl != planted.lp.rl || boundsOnly.reduced.ru != planted.lp.ru),
                "seed \(seed)")
            for i in 0..<planted.lp.m {
                let lower = boundsOnly.reduced.rl[i], upper = boundsOnly.reduced.ru[i]
                #expect(lower == planted.lp.rl[i] || lower == -inf, "seed \(seed), row \(i)")
                #expect(upper == planted.lp.ru[i] || upper == inf, "seed \(seed), row \(i)")
            }
        }
        #expect(plantedRows >= 400 && firings >= plantedRows * 3 / 4)
    }

    /// P2 judges rows with two or more columns. A redundant row with one column is removed by
    /// the singleton-row rule, as in v0.1, and stays when that rule is off.
    @Test func aRedundantRowWithOneColumnBelongsToTheSingletonRule() {
        // x ≤ 5 can never bind with x in [0, 1]; neither can x + y ≤ 9; x + y ≥ 1 can.
        let lp = denseLP(
            rows: [[1, 0], [1, 1], [1, 1]], rl: [-inf, -inf, 1], ru: [5, 9, inf], c: [1, 2], xl: [0, 0], xu: [1, 1])
        let pre = Presolve.run(lp, options: Self.withRedundantRows)
        #expect(pre.rowOrigin == [2] && pre.reduced.xu == [1, 1])
        #expect(pre.statistics.fired(.redundantRows) == 1 && pre.statistics.fired(.singletonRows) == 1)
        #expect(pre.statistics.rowsRemoved == 2 && pre.statistics.boundsTightened == 0)
        let alone = Presolve.run(lp, options: .init(rules: [.redundantRows]))
        #expect(alone.rowOrigin == [0, 2] && alone.statistics.fired(.redundantRows) == 1)
        // Under the rules of v0.1 the row with two columns stays.
        #expect(Presolve.run(lp, options: .init(rules: .v01)).rowOrigin == [1, 2])
    }

    /// What P2's tolerance does not count: the row's bounds and the magnitude that
    /// substitution moved into them. The row reaches 2 at most and asks for 7: short by 5,
    /// with one large substituted column or with two that cancel. It stays in both.
    @Test func aRowBehindCancellingSubstitutionsIsNotRedundant() {
        // One column: z fixed at 1e8 in `x + y + z ≥ 1e8 + 7`. The model's bound is 1e8, but
        // P2's tolerance is absolute (1e-7): the row stays. P1 gives no verdict (its
        // tolerance counts the 1e8, about 10), so the engine judges the row.
        let single = denseLP(
            rows: [[1, 1, 1]], rl: [1e8 + 7], ru: [inf], c: [1, 1, 1], xl: [0, 0, 1e8], xu: [1, 1, 1e8])
        let keptSingle = Presolve.run(single, options: Self.withRedundantRows)
        #expect(keptSingle.outcome == .reduced && keptSingle.rowOrigin == [0] && keptSingle.columnOrigin == [0, 1])
        #expect(keptSingle.reduced.rl == [7] && keptSingle.reduced.ru == [inf])
        #expect(keptSingle.statistics.fired(.redundantRows) == 0 && !keptSingle.usedRulesBeyondV01)
        // A pair that cancels: z₁ = z₂ = 1 in `x + y + 1e8·z₁ − 1e8·z₂ ≥ 7`. The bound is 7
        // and the row stays a row of the reduced problem: P1 gives no verdict either (its
        // tolerance counts the shift of 2e8), so the engine decides.
        let pair = denseLP(
            rows: [[1, 1, 1e8, -1e8]], rl: [7], ru: [inf], c: [1, 1, 1, 1], xl: [0, 0, 1, 1], xu: [1, 1, 1, 1])
        let kept = Presolve.run(pair, options: Self.withRedundantRows)
        #expect(kept.outcome == .reduced && kept.rowOrigin == [0] && kept.columnOrigin == [0, 1])
        #expect(kept.reduced.rl == [7] && kept.reduced.ru == [inf])
        #expect(kept.statistics.fired(.redundantRows) == 0 && !kept.usedRulesBeyondV01)
    }

    @Test func aRedundantSideIsRelaxed() {
        // 1 ≤ x + y ≤ 5 with x, y in [0, 1]: the row reaches 2 at most and 0 at least.
        let lp = denseLP(rows: [[1, 1]], rl: [1], ru: [5], c: [1, 2], xl: [0, 0], xu: [1, 1])
        let pre = Presolve.run(lp, options: Self.withRedundantRows)
        #expect(pre.outcome == .reduced && pre.rowOrigin == [0] && pre.columnOrigin == [0, 1])
        #expect(pre.reduced.rl == [1] && pre.reduced.ru == [inf])
        #expect(!pre.isIdentityMapping && pre.removedRows == 0 && pre.usedRulesBeyondV01)
        #expect(pre.statistics.fired(.redundantRows) == 1 && pre.statistics.rowsRemoved == 0)
        #expect(pre.statistics.boundsTightened == 0 && pre.statistics.columnsRemoved == 0)
        // Nothing to undo: values, duals and the statuses of an inequality row pass through.
        #expect(pre.expandPrimal([1, 0]) == [1, 0] && pre.reducePrimal([1, 0]) == [1, 0])
        #expect(pre.expandDual([1]) == [1] && pre.expandDual([1], objective: false) == [1])
        let basis = Basis(status: [.basic, .atLower, .atLower], basic: [0])
        #expect(pre.expandBasis(basis) == basis && pre.reduceBasis(basis) == basis)
        // The mirror image loses its lower side; a row with no finite side left is removed
        // in the same pass; in `.boundsOnly` the row stays and loses the same side (since
        // PRE-22.5, M2 of §7.3; before, it kept both sides).
        let mirror = denseLP(rows: [[1, 1]], rl: [-5], ru: [1], c: [-1, -2], xl: [0, 0], xu: [1, 1])
        let mirrored = Presolve.run(mirror, options: Self.withRedundantRows)
        #expect(mirrored.reduced.rl == [-inf] && mirrored.reduced.ru == [1] && mirrored.statistics.rowsRemoved == 0)
        let oneSided = denseLP(rows: [[1, 1]], rl: [-inf], ru: [5], c: [1, 2], xl: [0, 0], xu: [1, 1])
        let gone = Presolve.run(oneSided, options: .init(rules: Self.withRedundantRows.rules, maxPasses: 1))
        #expect(gone.rowOrigin.isEmpty && gone.statistics.fired(.redundantRows) == 1 && gone.statistics.rowsRemoved == 1)
        let boundsOnly = Presolve.run(lp, mode: .boundsOnly, options: Self.withRedundantRows)
        #expect(boundsOnly.isIdentityMapping && boundsOnly.reduced.rl == [1] && boundsOnly.reduced.ru == [inf])
        #expect(boundsOnly.statistics.fired(.redundantRows) == 1 && boundsOnly.statistics.rowsRemoved == 0)
    }

    /// x + y = 2 with x, y in [0, 1] reaches 2 at most: the reduced row is x + y ≥ 2. Its
    /// logical comes back nonbasic at the lower side, which on the equation is `.fixed`.
    @Test func theLogicalOfAnEquationThatLostASideIsFixed() {
        let lp = denseLP(rows: [[1, 1]], rl: [2], ru: [2], c: [1, 2], xl: [0, 0], xu: [1, 1])
        let pre = Presolve.run(lp, options: Self.withRedundantRows)
        #expect(pre.reduced.rl == [2] && pre.reduced.ru == [inf] && pre.statistics.fired(.redundantRows) == 1)
        let reduced = Basis(status: [.basic, .atUpper, .atLower], basic: [0])
        let expanded = pre.expandBasis(reduced)
        #expect(expanded.status == [.basic, .atUpper, .fixed] && expanded.basic == [0])
        #expect(pre.expandBasis(reduced, duals: [2]) == expanded)
        #expect(pre.reduceBasis(expanded) == reduced)
        // A basic logical stays basic, and the dual keeps the sign of the side that was kept.
        let slack = Basis(status: [.atUpper, .atUpper, .basic], basic: [2])
        #expect(pre.expandBasis(slack) == slack && pre.reduceBasis(slack) == slack)
        #expect(pre.expandDual([2]) == [2])
    }

    /// A row that loses a side in one pass and goes in the next: 1 ≤ x + y + z ≤ 5 with
    /// x ≥ 1 as a row. Pass 1 relaxes the upper side (the row reaches 3) and fixes x at 1;
    /// pass 2 substitutes x, and 0 ≤ y + z cannot bind.
    @Test func aRowCanLoseASideAndThenGo() {
        let lp = denseLP(
            rows: [[1, 1, 1], [1, 0, 0]], rl: [1, 1], ru: [5, inf], c: [1, 1, 1], xl: [0, 0, 0], xu: [1, 1, 1])
        let pre = Presolve.run(lp, options: Self.withRedundantRows)
        #expect(pre.outcome == .solved && pre.expandPrimal([]) == [1, 0, 0])
        #expect(pre.statistics.fired(.redundantRows) == 2 && pre.statistics.fired(.singletonRows) == 1)
        #expect(pre.statistics.rowsRemoved == 2 && pre.statistics.columnsRemoved == 3)
        // x is carried by its singleton row, which claims its reduced cost 1; row 0 is slack.
        #expect(pre.expandDual([]) == [0, 1])
        let basis = pre.expandBasis(Basis(status: [], basic: []), duals: [])
        #expect(basis.status == [.basic, .atLower, .atLower, .basic, .atLower] && basicCount(basis) == 2)
        #expect(pre.reduceBasis(basis) == Basis(status: [], basic: []))
    }

    /// The known optimal pair of each planted instance through the presolve and back, with
    /// the helper of `postsolvedDualsAreOptimalOnConstructedProblems`: the reduced problem
    /// keeps the pair optimal, and the expanded duals are feasible and complementary on the
    /// planted problem, with 0 on every planted redundant row.
    ///
    /// One dual does not pass through as it is. A row that is active on a side P2 relaxed
    /// (its extreme activity equals the bound, so every column of it rests on the bound that
    /// attains it) has no such side in the reduced problem: its dual there is 0, and the
    /// reduced costs of its columns, which move the right way, carry it.
    @Test func redundantRowsGetAZeroDual() {
        var firings = 0
        var dualsOnARelaxedSide = 0
        for seed in UInt64(0)..<100 {
            let planted = Self.plantedInstance(seed)
            let lp = planted.lp
            #expect(optimalityViolation(lp, x: planted.primal, y: planted.dual) <= 1e-7, "seed \(seed): the planted pair")
            let pre = Presolve.run(lp, options: Self.withRedundantRows)
            if case .infeasible(let reason) = pre.outcome {
                Issue.record("seed \(seed): a feasible problem was declared infeasible: \(reason)")
                continue
            }
            firings += pre.statistics.fired(.redundantRows)
            let reducedX = pre.reducePrimal(planted.primal)
            var reducedY = pre.rowOrigin.map { planted.dual[Int($0)] }
            for k in 0..<pre.reduced.m {
                let onARelaxedSide = (reducedY[k] > 0 && pre.reduced.rl[k] == -inf) || (reducedY[k] < 0 && pre.reduced.ru[k] == inf)
                if onARelaxedSide {
                    reducedY[k] = 0
                    dualsOnARelaxedSide += 1
                }
            }
            #expect(optimalityViolation(pre.reduced, x: reducedX, y: reducedY) <= 1e-7, "seed \(seed): reduced problem")
            let expandedX = pre.expandPrimal(reducedX)
            #expect(maxAbsDifference(expandedX, planted.primal) <= 1e-9, "seed \(seed): primal")
            let expandedY = pre.expandDual(reducedY)
            #expect(optimalityViolation(lp, x: expandedX, y: expandedY) <= 1e-7, "seed \(seed): postsolved duals")
            for row in planted.plantedRows where row.kind == .redundant {
                #expect(expandedY[row.index] == 0, "seed \(seed), row \(row.index)")
            }
            // A ray takes the same path and gets the same zeros.
            let ray = pre.expandDual(reducedY, objective: false)
            #expect(planted.plantedRows.allSatisfy { $0.kind != .redundant || ray[$0.index] == 0 }, "seed \(seed)")
        }
        #expect(firings >= 400 && dualsOnARelaxedSide > 0)
    }

    /// min 3x + y  s.t.  x ≥ 2,  x + y ≤ 100,  x + y ≥ 5,  x, y in [0, 10]. The second row
    /// cannot bind and goes first; the first becomes the bound x ≥ 2. Reduced optimum (2, 3),
    /// dual 1 on x + y ≥ 5, reduced cost of x = 2: the singleton row claims it, and the
    /// redundant row between them takes nothing, in the duals and in a ray.
    @Test func aRedundantRowTakesNothingFromASingletonRow() {
        let lp = denseLP(
            rows: [[1, 0], [1, 1], [1, 1]], rl: [2, -inf, 5], ru: [inf, 100, inf], c: [3, 1], xl: [0, 0], xu: [10, 10])
        let pre = Presolve.run(lp, options: Self.withRedundantRows)
        #expect(pre.rowOrigin == [2] && pre.reduced.xl == [2, 0] && pre.statistics.fired(.redundantRows) == 1)
        let y = pre.expandDual([1])
        #expect(y == [2, 0, 1])
        #expect(optimalityViolation(lp, x: pre.expandPrimal([2, 3]), y: y) == 0 && dualObjective(lp, y) == 9)
        // As a ray: y' = 1 on x + y ≥ 5 leaves −1 on x, which the bound x ≥ 2 does not carry
        // (a ray would use the upper bound): nothing is handed back, and row 1 stays at 0.
        #expect(pre.expandDual([1], objective: false) == [0, 0, 1])
        #expect(pre.expandDual([-1], objective: false) == [1, 0, -1])
        let basis = pre.expandBasis(Basis(status: [.atLower, .basic, .atLower], basic: [1]), duals: [1])
        #expect(basis.status == [.basic, .basic, .atLower, .basic, .atLower] && basis.basic == [1, 0, 3])
    }

    /// A reduced basis in which as many kept logicals as the reduced problem allows are
    /// nonbasic: its first columns are basic, logicals only where columns run out.
    private static func basisOfColumns(for reduced: CompiledLP) -> Basis {
        var status = [BasisStatus](repeating: .basic, count: reduced.n + reduced.m)
        let structural = Swift.min(reduced.n, reduced.m)
        for j in structural..<reduced.n { status[j] = Basis.nonbasicStatus(lower: reduced.xl[j], upper: reduced.xu[j]) }
        // Rows `0 ..< m − structural` keep a basic logical; the others are nonbasic.
        for i in (reduced.m - structural)..<reduced.m {
            status[reduced.n + i] = Basis.nonbasicStatus(lower: reduced.rl[i], upper: reduced.ru[i])
        }
        let basic = (0..<structural).map { Int32($0) } + (0..<(reduced.m - structural)).map { Int32(reduced.n + $0) }
        return Basis(status: status, basic: basic)
    }

    /// A basis of each reduced problem whose kept logicals are nonbasic wherever that is
    /// possible, expanded with and without duals: m basic columns, and the logical of every
    /// row P2 removed is one of them, while kept logicals come back nonbasic. A planted
    /// redundant row with two or more columns that are not fixed is P2's in the first pass
    /// (it must be gone); with fewer it goes to the singleton-row or the empty-row rule, which
    /// decide its logical.
    @Test func redundantRowsComeBackBasic() {
        var judged = 0
        var nonbasicKeptLogicals = 0
        for seed in UInt64(0)..<100 {
            let planted = Self.plantedInstance(seed)
            let lp = planted.lp
            let pre = Presolve.run(lp, options: Self.withRedundantRows)
            if case .infeasible(let reason) = pre.outcome {
                Issue.record("seed \(seed): a feasible problem was declared infeasible: \(reason)")
                continue
            }
            let kept = Set(pre.rowOrigin)
            let reduced = Self.basisOfColumns(for: pre.reduced)
            #expect(basicCount(reduced) == pre.reduced.m && reduced.basic.count == pre.reduced.m, "seed \(seed)")
            let zeroDuals = [Double](repeating: 0, count: pre.reduced.m)
            for (form, expanded) in [("statuses", pre.expandBasis(reduced)), ("duals", pre.expandBasis(reduced, duals: zeroDuals))] {
                #expect(expanded.status.count == lp.n + lp.m && basicCount(expanded) == lp.m, "seed \(seed), \(form)")
                #expect(expanded.basic.count == lp.m && Set(expanded.basic).count == lp.m, "seed \(seed), \(form)")
                #expect(expanded.basic.allSatisfy { expanded.status[Int($0)] == .basic }, "seed \(seed), \(form)")
                for row in planted.plantedRows where row.kind == .redundant {
                    let open = lp.aT.range(ofColumn: row.index).filter { lp.xl[Int(lp.aT.rowIndex[$0])] < lp.xu[Int(lp.aT.rowIndex[$0])] }
                    guard open.count >= 2 else { continue }
                    judged += 1
                    #expect(!kept.contains(Int32(row.index)), "seed \(seed), row \(row.index) was not removed")
                    #expect(expanded.status[lp.n + row.index] == .basic, "seed \(seed), \(form), row \(row.index)")
                }
                // The logical of a kept row has the status it had, nonbasic where it was (and
                // `.fixed` on an equation that lost a side): "basic" above is not "all basic".
                for (k, origin) in pre.rowOrigin.enumerated() where reduced.status[pre.reduced.n + k] != .basic {
                    nonbasicKeptLogicals += 1
                    #expect(expanded.status[lp.n + Int(origin)] != .basic, "seed \(seed), \(form), kept row \(origin)")
                }
                let back = pre.reduceBasis(expanded)
                #expect(back.status.count == pre.reduced.n + pre.reduced.m, "seed \(seed), \(form)")
                #expect(Array(back.status[pre.reduced.n...]) == Array(reduced.status[pre.reduced.n...]), "seed \(seed), \(form)")
            }
        }
        #expect(judged >= 800 && nonbasicKeptLogicals >= 800)
    }

    // MARK: The tolerance of P2 (review of PRE-06)

    /// `min x + y` s.t. `1 ≤ x + y ≤ 1e9`, x, y in [0, 1]: the optimum is 1. The far side
    /// (1e9) cannot bind and goes; it must not decide about the near side, which binds.
    @Test func aFarSideDoesNotMakeTheNearSideRedundant() {
        let lp = denseLP(rows: [[1, 1]], rl: [1], ru: [1e9], c: [1, 1], xl: [0, 0], xu: [1, 1])
        let pre = Presolve.run(lp, options: Self.withRedundantRows)
        #expect(pre.outcome == .reduced && pre.rowOrigin == [0] && pre.columnOrigin == [0, 1])
        #expect(pre.reduced.rl == [1] && pre.reduced.ru == [inf])
        #expect(pre.statistics.fired(.redundantRows) == 1 && pre.statistics.rowsRemoved == 0)
        // The mirror image, `min −x − y` s.t. `−1e9 ≤ x + y ≤ 1`, keeps its upper side.
        let mirror = denseLP(rows: [[1, 1]], rl: [-1e9], ru: [1], c: [-1, -1], xl: [0, 0], xu: [1, 1])
        let mirrored = Presolve.run(mirror, options: Self.withRedundantRows)
        #expect(mirrored.outcome == .reduced && mirrored.rowOrigin == [0] && mirrored.columnOrigin == [0, 1])
        #expect(mirrored.reduced.rl == [-inf] && mirrored.reduced.ru == [1])
        // The default rules before P8 give the same. (With P8, PRE-16.6, x and y are one column
        // and the row is a bound of it: `duplicateColumnsAreInTheDefaultRules`.)
        #expect(Presolve.run(lp, options: Self.beforeDuplicateColumns).rowOrigin == [0] && Presolve.run(mirror, options: Self.beforeDuplicateColumns).rowOrigin == [0])
    }

    /// `x + y ≥ 1000.00005`, `x − y ≤ 50`, x, y in [500, 600]. The first row reaches 1000 at
    /// least: short by 5e-5, which is small against 1000 and far above the 1e-7 an interior
    /// point allows on a row. It stays, and the engine judges it.
    @Test func aRowShortByLessThanItsMagnitudeAllowsStays() {
        let lp = denseLP(
            rows: [[1, 1], [1, -1]], rl: [1000.00005, -inf], ru: [inf, 50], c: [1, 1], xl: [500, 500], xu: [600, 600])
        let pre = Presolve.run(lp, options: Self.withRedundantRows)
        #expect(pre.outcome == .reduced && pre.rowOrigin == [0, 1] && pre.columnOrigin == [0, 1])
        #expect(pre.reduced.rl == [1000.00005, -inf] && pre.statistics.fired(.redundantRows) == 0)
        #expect(Presolve.run(lp).rowOrigin == [0, 1])
    }

    /// `1e-8·x + 1e-8·y ≥ 1e-8` with x, y in [0, 1] says x + y ≥ 1, as an engine reads it
    /// after scaling the row: it stays. The same row `≥ 0` is implied exactly and goes.
    @Test func aRowOfSmallCoefficientsIsJudgedAtItsOwnScale() {
        let binding = denseLP(rows: [[1e-8, 1e-8]], rl: [1e-8], ru: [inf], c: [1, 1], xl: [0, 0], xu: [1, 1])
        let kept = Presolve.run(binding, options: Self.withRedundantRows)
        #expect(kept.outcome == .reduced && kept.rowOrigin == [0] && kept.statistics.fired(.redundantRows) == 0)
        let implied = denseLP(rows: [[1e-8, 1e-8]], rl: [0], ru: [inf], c: [1, 1], xl: [0, 0], xu: [1, 1])
        let gone = Presolve.run(implied, options: Self.withRedundantRows)
        #expect(gone.rowOrigin.isEmpty && gone.statistics.fired(.redundantRows) == 1)
        // The tolerance itself: feasibility × min(1, largest |a| over the active columns).
        let small = PresolveWorkspace(binding, tolerances: .default, mode: .full, options: Self.withRedundantRows)
        #expect(small.removalTolerance(row: 0) == 1e-7 * 1e-8)
        let mixed = denseLP(rows: [[0.25, -0.5, 300]], rl: [0], ru: [1e9], c: [1, 1, 1], xl: [0, 0, 2], xu: [1, 1, 2])
        var workspace = PresolveWorkspace(mixed, tolerances: .default, mode: .full, options: Self.withRedundantRows)
        #expect(workspace.removalTolerance(row: 0) == 1e-7)           // 300 does not widen it
        #expect(workspace.fixedColumns() == nil)
        #expect(workspace.removalTolerance(row: 0) == 1e-7 * 0.5)     // active columns only
    }

    /// Ten columns in [0, 1] with the coefficient 0.1 and `≤ 1`: the row reaches 1 exactly in
    /// decimals, and a hair more in doubles (0.1 is stored above a tenth). Without a
    /// tolerance the row would stay.
    @Test func aRowImpliedUpToRoundingIsRemoved() {
        let n = 10
        let lp = denseLP(
            rows: [[Double](repeating: 0.1, count: n)], rl: [-inf], ru: [1], c: [Double](repeating: -1, count: n),
            xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 1, count: n))
        var exact = 0.0
        for _ in 0..<n { exact += 0.1 }
        #expect(exact != 1)                                // the plain sum is 0.9999999999999999
        let pre = Presolve.run(lp, options: Self.withRedundantRows)
        #expect(pre.rowOrigin.isEmpty && pre.statistics.fired(.redundantRows) == 1)
        #expect(pre.expandPrimal([]) == [Double](repeating: 1, count: n))
    }

    // MARK: Forcing rows (PRE-07)

    /// The rules of v0.1 and P3, without P2: P3 sees every row whole.
    private static let withForcingRows = Presolve.Options(rules: Presolve.Options.Rules.v01.union(.forcingRows))

    /// A workspace on which no pass has run.
    private static func forcingWorkspace(_ lp: CompiledLP) -> PresolveWorkspace {
        PresolveWorkspace(lp, tolerances: .default, mode: .full, options: withForcingRows)
    }

    @Test func forcingSidesAreRecognised() {
        // x, y in [0, 1]: x + y reaches 0 at least and 2 at most, x − y lies in [−1, 1].
        let lp = denseLP(
            rows: [
                [1, 1],        // 0: x + y ≤ 0: forcing at upper (x = y = 0)
                [1, -1],       // 1: x − y ≥ 1: forcing at lower (x = 1, y = 0)
                [1, 1],        // 2: x + y ≤ 1e-3: slack by 1e-3
                [1, 1],        // 3: x + y ≤ −1: infeasible, P1's verdict
                [1, 1],        // 4: x + y = 2: an equation, forcing at lower
                [1, 1],        // 5: x + y ≤ 5e-8: slack of 5e-8, below τ = 1e-7 and not rounding
                [1, 1],        // 6: x + y ≤ −5e-8: missed by 5e-8, below τ and not rounding
                [1, 1],        // 7: x + y ≤ 2e-7: slack by more than τ
                [1, 1],        // 8: x + y ≤ −2e-7: missed by more than τ: P1's verdict
                [1, 1],        // 9: 3 ≤ x + y ≤ 0: U misses rl by 1 (P1), though L meets ru
                [1, 1],        // 10: 0.5 ≤ x + y ≤ 0: L meets ru, the point misses rl by 0.5
                [1, 1],        // 11: x + y ≤ 5e-324: all magnitudes 0, so no slack at all
            ],
            rl: [-inf, 1, -inf, -inf, 2, -inf, -inf, -inf, -inf, 3, 0.5, -inf],
            ru: [0, inf, 1e-3, -1, 2, 5e-8, -5e-8, 2e-7, -2e-7, 0, 0, .leastNonzeroMagnitude],
            c: [1, 1], xl: [0, 0], xu: [1, 1])
        let workspace = Self.forcingWorkspace(lp)
        let sides = (0..<lp.m).map { workspace.forcingSide(row: $0) }
        // Row 5: a slack is not a tolerance (the columns would lose range the row gives
        // them). Row 6: nor is a miss. It was `.upper` while the missed side was allowed τ;
        // since the review of PRE-08.2 both sides take rounding only (σ = 1e-12·5e-8 here),
        // because the row would come back with a dual and |y|·5e-8 would lie between the two
        // objectives. P1 has no verdict on it (below), so the engine judges the row.
        // Row 10: P1 has no verdict (L is not above ru, U not below rl), and the forced point
        // would miss the other side.
        #expect(sides == [.upper, .lower, nil, nil, .lower, nil, nil, nil, nil, nil, nil, nil])
        let verdicts = (0..<lp.m).map { workspace.activityViolation(row: $0) }
        #expect(verdicts == [nil, nil, nil, .aboveUpper, nil, nil, nil, nil, .aboveUpper, .belowLower, nil, nil])
        // On these rows P1's tolerance and τ are both 1e-7: a row beyond its bound by more is
        // P1's. Where the two differ a row can pass P1 and still not be forcing (below).

        // The review of PRE-06: a tolerance grown by the far bound (1e-7·1e9 = 100) would
        // call this row forcing at its upper side (0 ≥ 50 − 100).
        let far = denseLP(rows: [[1, 1]], rl: [-1e9], ru: [50], c: [1, 1], xl: [0, 0], xu: [100, 100])
        #expect(Self.forcingWorkspace(far).forcingSide(row: 0) == nil)

        // Small coefficients: τ = 1e-7·1e-8. Row 0 says x + y ≤ 1 and has slack; row 1 says
        // x + y ≤ −1 and P1's cheap test lets it through (1e-8 against 1e-7); row 2 is forcing.
        let small = denseLP(
            rows: [[1e-8, 1e-8], [1e-8, 1e-8], [1e-8, 1e-8]], rl: [-inf, -inf, -inf], ru: [1e-8, -1e-8, 0],
            c: [1, 1], xl: [0, 0], xu: [1, 1])
        let smallWorkspace = Self.forcingWorkspace(small)
        #expect((0..<3).map { smallWorkspace.forcingSide(row: $0) } == [nil, nil, .upper])
        #expect((0..<3).allSatisfy { smallWorkspace.activityViolation(row: $0) == nil })

        // `x + y + z ≥ 1e8 + 7` with z fixed at 1e8: short by 5 at x = y = 1. P1 gives no
        // verdict (its tolerance counts the 1e8), and the row is not forcing: the engine judges.
        let shifted = denseLP(
            rows: [[1, 1, 1]], rl: [1e8 + 7], ru: [inf], c: [1, 1, 1], xl: [0, 0, 1e8], xu: [1, 1, 1e8])
        var shiftedWorkspace = Self.forcingWorkspace(shifted)
        #expect(shiftedWorkspace.fixedColumns() == nil && shiftedWorkspace.rl == [7])
        #expect(shiftedWorkspace.activityViolation(row: 0) == nil && shiftedWorkspace.forcingSide(row: 0) == nil)

        // An activity bound that is unknown forces nothing: y has no lower bound, so L = −∞
        // in `x + y ≤ 0`; and neither does a side without a row bound (`x − y ≤ 5`, U = +∞).
        let open = denseLP(rows: [[1, 1], [1, -1]], rl: [-inf, -inf], ru: [0, 5], c: [1, 1], xl: [0, -inf], xu: [1, 1])
        let openWorkspace = Self.forcingWorkspace(open)
        #expect(openWorkspace.forcingSide(row: 0) == nil && openWorkspace.forcingSide(row: 1) == nil)

        // Both sides at once: x = y = 1 as bounds (no pass has substituted them) and
        // x + y = 2. L = U = 2 meets both bounds; the upper side wins. Columns that are only
        // nearly fixed (x, y in [0, 2e-8], x + y = 2e-8) leave a slack on both sides: nil.
        let pinned = denseLP(rows: [[1, 1]], rl: [2], ru: [2], c: [1, 1], xl: [1, 1], xu: [1, 1])
        #expect(Self.forcingWorkspace(pinned).forcingSide(row: 0) == .upper)
        let narrow = denseLP(rows: [[1, 1]], rl: [2e-8], ru: [2e-8], c: [1, 1], xl: [0, 0], xu: [2e-8, 2e-8])
        #expect(Self.forcingWorkspace(narrow).forcingSide(row: 0) == nil)

        // The slack side takes rounding only, σ = 1e-12 × max(|bound|, Σ|a·bound|). x in
        // [1, 3], y in [2, 5]: L = 3. One unit in the last place of slack is rounding
        // (4.4e-16 against 3e-12); 1e-11 is a slack; and the mirror image at lower.
        let rounding = denseLP(
            rows: [[1, 1], [1, 1], [-1, -1], [-1, -1]], rl: [-inf, -inf, (-3.0).nextDown, -3 - 1e-11],
            ru: [(3.0).nextUp, 3 + 1e-11, inf, inf], c: [1, 1], xl: [1, 2], xu: [3, 5])
        let roundingWorkspace = Self.forcingWorkspace(rounding)
        #expect((0..<4).map { roundingWorkspace.forcingSide(row: $0) } == [.upper, nil, .lower, nil])
        // A decimal row: ten columns in [0, 1] with the coefficient 0.1 and `≥ 1`. In doubles
        // the row reaches 1 or a hair more (0.1 is stored above a tenth): forcing at lower.
        let n = 10
        let decimal = denseLP(
            rows: [[Double](repeating: 0.1, count: n)], rl: [1], ru: [inf], c: [Double](repeating: 1, count: n),
            xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 1, count: n))
        #expect(Self.forcingWorkspace(decimal).forcingSide(row: 0) == .lower)
        #expect(Presolve.run(decimal, options: Self.withForcingRows).expandPrimal([]) == [Double](repeating: 1, count: n))
    }

    /// The slack side of the test is not a tolerance (review of PRE-07). A row removed by P2
    /// within τ costs a violation of τ; a forcing row taken with a slack s costs every column
    /// s/|a_ij| of its range, and the column's other rows that much times their coefficient.
    @Test func aRowWithSlackForcesNothing() {
        // Model A. `x + y ≤ 5e-8` and `10x − v ≥ 5e-7`, x, y, v in [0, 1]: feasible at
        // x = 5e-8, y = v = 0. Fixing x = 0 for the first row leaves `−v ≥ 5e-7`: infeasible.
        let a = denseLP(
            rows: [[1, 1, 0], [10, 0, -1]], rl: [-inf, 5e-7], ru: [5e-8, inf], c: [1, 1, 1], xl: [0, 0, 0], xu: [1, 1, 1])
        #expect(a.maxViolation(at: [5e-8, 0, 0]) == (0, 0))
        let keptA = Presolve.run(a, options: Self.withForcingRows)
        #expect(keptA.outcome == .reduced && keptA.rowOrigin == [0, 1] && keptA.statistics.fired(.forcingRows) == 0)
        // Model B. `min −y` s.t. `x + 1e-6·y ≤ 5e-8`, x, y in [0, 1]: the optimum is
        // y = 0.05, objective −0.05. Fixing y = 0 would give 0.
        let b = denseLP(rows: [[1, 1e-6]], rl: [-inf], ru: [5e-8], c: [0, -1], xl: [0, 0], xu: [1, 1])
        let keptB = Presolve.run(b, options: Self.withForcingRows)
        #expect(keptB.outcome == .reduced && keptB.rowOrigin == [0] && keptB.columnOrigin == [0, 1])
        #expect(keptB.statistics.fired(.forcingRows) == 0 && !keptB.usedRulesBeyondV01)
        // Missed by 5e-8 at its best point: not forcing either. (Until the review of
        // PRE-08.2 the missed side was allowed τ and this row was taken, with x = y = 0. The
        // dual that postsolve gives a forcing row makes a miss cost |y|·5e-8 of the
        // objective, so only rounding is free on that side too:
        // `aRowMissedByMoreThanRoundingForcesNothing` has the numbers.)
        let missed = denseLP(rows: [[1, 1]], rl: [-inf], ru: [-5e-8], c: [1, 1], xl: [0, 0], xu: [1, 1])
        let keptMissed = Presolve.run(missed, options: Self.withForcingRows)
        #expect(keptMissed.outcome == .reduced && keptMissed.rowOrigin == [0] && keptMissed.columnOrigin == [0, 1])
        #expect(keptMissed.statistics.fired(.forcingRows) == 0)
    }

    /// Crossed row bounds (review of PRE-07). `0.5 ≤ x + y ≤ 0`, x, y in [0, 1]: L = 0 meets
    /// the upper bound, and P1 has no verdict (L is not above ru, U = 2 not below rl). The
    /// forced point x = y = 0 would miss the lower bound by 0.5: the row stays for the engine.
    @Test func aRowWhoseOtherSideMissesTheForcedPointIsNotForcing() {
        let lp = denseLP(rows: [[1, 1]], rl: [0.5], ru: [0], c: [1, 1], xl: [0, 0], xu: [1, 1])
        let pre = Presolve.run(lp, options: Self.withForcingRows)
        #expect(pre.outcome == .reduced && pre.rowOrigin == [0] && pre.columnOrigin == [0, 1])
        #expect(pre.statistics.fired(.forcingRows) == 0)
        // Crossed by less than τ, both sides hold at the forced point within τ: forcing.
        let within = denseLP(rows: [[1, 1]], rl: [5e-8], ru: [0], c: [1, 1], xl: [0, 0], xu: [1, 1])
        #expect(Presolve.run(within, options: Self.withForcingRows).statistics.fired(.forcingRows) == 1)
        // The mirror image: `2 ≤ x + y ≤ 1.5` is not forcing at lower.
        let mirror = denseLP(rows: [[1, 1]], rl: [2], ru: [1.5], c: [1, 1], xl: [0, 0], xu: [1, 1])
        let mirrored = Presolve.run(mirror, options: Self.withForcingRows)
        #expect(mirrored.outcome == .reduced && mirrored.rowOrigin == [0] && mirrored.statistics.fired(.forcingRows) == 0)
    }

    /// One column in two forcing rows of one pass. x in [1, 2], y in [0, 1], z, w in [0, 3]:
    /// `x + y ≤ 1` is forcing at upper (L = 1) and fixes x = 1, y = 0. `x + z + w ≥ 7` has a
    /// slack of 1 before that (U = 8); with x substituted it is `z + w ≥ 6` over two columns
    /// with U = 6: forcing at lower, in the same pass, and it fixes z = w = 3. x belongs to
    /// the first row's step alone.
    @Test func aSecondForcingRowIsJudgedAfterTheFirstFixedItsColumn() {
        let lp = denseLP(
            rows: [[1, 1, 0, 0], [1, 0, 1, 1]], rl: [-inf, 7], ru: [1, inf], c: [1, 1, 1, 1],
            xl: [1, 0, 0, 0], xu: [2, 1, 3, 3])
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: [.forcingRows]))
        #expect(workspace.forcingSide(row: 0) == .upper && workspace.forcingSide(row: 1) == nil)
        workspace.forcingRows()
        #expect(workspace.rowActive == [false, false] && workspace.columnActive == [false, false, false, false])
        #expect(workspace.rowShift == [0, 1] && workspace.rl[1] == 6 && workspace.c0 == 7 && workspace.changed)
        #expect(workspace.steps.count == 2)
        if workspace.steps.count == 2,
           case .forcingRow(let first, let firstAtUpper, let firstColumns) = workspace.steps[0],
           case .forcingRow(let second, let secondAtUpper, let secondColumns) = workspace.steps[1] {
            #expect(first == 0 && firstAtUpper && firstColumns.map(\.column) == [0, 1])
            #expect(second == 1 && !secondAtUpper && secondColumns.map(\.column) == [2, 3])
            #expect(secondColumns.map(\.value) == [3, 3] && secondColumns.allSatisfy { !$0.atLower })
        } else {
            Issue.record("expected two forcing-row steps")
        }
        let pre = Presolve.run(lp, options: .init(rules: [.forcingRows], maxPasses: 1))
        #expect(pre.outcome == .solved && pre.expandPrimal([]) == [1, 0, 3, 3] && pre.reduced.c0 == 7)
        #expect(pre.statistics.fired(.forcingRows) == 2)
        #expect(pre.statistics.rowsRemoved == 2 && pre.statistics.columnsRemoved == 4)
        let basis = pre.expandBasis(Basis(status: [], basic: []))
        #expect(basis.status == [.atLower, .atLower, .atUpper, .atUpper, .basic, .basic] && basis.basic == [4, 5])
        // The same with x and y unbounded above: the second row's U is unknown (+∞) until x
        // has left the activity with the range it had, and is 6 after.
        let open = denseLP(
            rows: [[1, 1, 0, 0], [1, 0, 1, 1]], rl: [-inf, 7], ru: [1, inf], c: [1, 1, 1, 1],
            xl: [1, 0, 0, 0], xu: [inf, inf, 3, 3])
        let opened = Presolve.run(open, options: .init(rules: [.forcingRows], maxPasses: 1))
        #expect(opened.outcome == .solved && opened.expandPrimal([]) == [1, 0, 3, 3])
        #expect(opened.statistics.fired(.forcingRows) == 2)
        // Two forcing rows that want one column at different bounds: `x + y ≤ 0` takes x to
        // 0, and `x + z ≥ 2` (x, y, z in [0, 1]) is left as `z ≥ 2`. The model is infeasible,
        // and the rules of v0.1 say so in the next pass.
        let clash = denseLP(
            rows: [[1, 1, 0], [1, 0, 1]], rl: [-inf, 2], ru: [0, inf], c: [1, 1, 1], xl: [0, 0, 0], xu: [1, 1, 1])
        if case .infeasible = Presolve.run(clash, options: Self.withForcingRows).outcome {} else {
            Issue.record("two forcing rows that disagree about a column are an infeasible model")
        }
    }

    /// `.forcingRows` is in the default set since PRE-08.6: its row has a dual and a basis.
    @Test func forcingRowsAreInTheDefaultRules() {
        typealias Rules = Presolve.Options.Rules
        // (The set as PRE-14.6 leaves it: P4 joined it in PRE-09.6, P5 in PRE-10.6, P6 in PRE-11.6,
        // P8 in PRE-16.6, and P7, the duplicate rows, in PRE-14.6, which was built after PRE-16.6.)
        // Since PRE-21.6 (2026-12-14) the set also holds M1, bound tightening by activity, which runs in
        // mode `.boundsOnly` only.
        // Since PRE-23.5 (2026-12-22) the set also holds M3, integer rows.
        #expect(Rules.all.contains(.forcingRows) && Rules.all == Rules.v01.union([.redundantRows, .forcingRows, .dominatedColumns, .slackColumns, .freeColumnSingletons, .duplicateRows, .duplicateColumns, .boundTightening, .integerRows]))
        #expect(Presolve.Options().rules == .all)
        // By default the forcing row of `aForcingRowFixesItsColumnsAndGoes` goes.
        let lp = denseLP(
            rows: [[1, 1, 0], [1, 2, 1]], rl: [-inf, 7], ru: [3, inf], c: [1, 10, 100], xl: [1, 2, 0], xu: [3, 5, 10])
        #expect(Presolve.run(lp).statistics.fired(.forcingRows) == 1)
    }

    /// What the activity sum itself has lost counts in E (PRE-08.6). Two rows whose sum
    /// reads 2⁴⁹ exactly, the row bound, with d = 0; the rule alone (`rules`), the activity
    /// built in column order. The sums and allowances were computed with a copy of
    /// `RowActivity.add` and exact rationals (Python `fractions`).
    @Test func theSumsOwnRoundingCountsInTheForcingTest() {
        let alone = Presolve.Options(rules: [.forcingRows])
        // (a) `2⁴⁹·x + 2⁻⁵·y − 2⁻⁶⁰·z − 2⁻⁵·w ≤ 2⁴⁹`, x and y in [1, 2], z in [−5, 1], w in
        // [0, 1]. L = 2⁴⁹ + 2⁻⁵ − 2⁻⁶⁰ − 2⁻⁵ = 2⁴⁹ − 2⁻⁶⁰: a slack of 2⁻⁶⁰, all the room of z
        // (z = 0 with x = y = w = 1 gives 2⁴⁹ + 2⁻⁵ − 0 − 2⁻⁵ = 2⁴⁹ and satisfies the row).
        // The double-double cannot hold 2⁻⁶⁰ beside 2⁴⁹ + 2⁻⁵: the sum reads (2⁴⁹, 0), and
        // the allowance has the 2⁻⁶⁰, to two units in its last place. ρ = 1e-10·2⁻⁶⁰ =
        // 8.7e-29: without the allowance the row is forcing and fixes z at 1.
        let slack = denseLP(
            rows: [[0x1p49, 0x1p-5, -0x1p-60, -0x1p-5]], rl: [-inf], ru: [0x1p49], c: [0, 0, 0, 0],
            xl: [1, 1, -5, 0], xu: [2, 2, 1, 1])
        let slackWorkspace = PresolveWorkspace(slack, tolerances: .default, mode: .full, options: alone)
        #expect(slackWorkspace.activity.minFinite == [0x1p49] && slackWorkspace.activity.minFiniteLow == [0])
        #expect(slackWorkspace.activity.minFiniteError == [0x1.0000000000002p-60] && slackWorkspace.ruRounding == [0])
        #expect(slackWorkspace.forcingBoundRounding(row: 0, atMinimum: true) == 0x1.0000000000002p-60)
        #expect(slackWorkspace.forcingAllowances(row: 0, atMinimum: true).1 == 1e-10 * 0x1p-60)
        #expect(slackWorkspace.forcingSide(row: 0) == nil)
        let kept = Presolve.run(slack, options: alone)
        #expect(kept.outcome == .reduced && kept.statistics.fired(.forcingRows) == 0)
        #expect(kept.rowOrigin == [0] && kept.columnOrigin == [0, 1, 2, 3] && kept.reduced.xl == slack.xl && kept.reduced.xu == slack.xu)

        // (b) `2⁴⁹·x + 2⁻¹⁰(1 + 2⁻⁵²)·y + 2⁻⁵(1 + 2⁻⁵²)·z − (2⁻⁵ + 2⁻¹⁰)·w ≤ 2⁴⁹`, x, y, z in
        // [1, 2], w in [0, 1]. L = 2⁴⁹ + 2⁻⁶² + 2⁻⁵⁷: the row is missed by 7.2e-18 at its
        // best point, which the sum has lost (it reads (2⁴⁹, 0), the allowance is
        // 2⁻⁵⁷(1 + 2⁻⁵) to two units). ρ = 1e-10·2⁻¹⁰(1 + 2⁻⁵²) = 9.8e-14, from y, is far
        // above it: forcing with the allowance as without. A sum is not refused for having
        // rounded.
        let lost = denseLP(
            rows: [[0x1p49, 0x1.0000000000001p-10, 0x1.0000000000001p-5, -(0x1p-5 + 0x1p-10)]], rl: [-inf], ru: [0x1p49],
            c: [0, 0, 0, 0], xl: [1, 1, 1, 0], xu: [2, 2, 2, 1])
        let lostWorkspace = PresolveWorkspace(lost, tolerances: .default, mode: .full, options: alone)
        #expect(lostWorkspace.activity.minFinite == [0x1p49] && lostWorkspace.activity.minFiniteLow == [0])
        #expect(lostWorkspace.activity.minFiniteError == [0x1.0800000000002p-57] && lostWorkspace.ruRounding == [0])
        #expect(lostWorkspace.forcingBoundRounding(row: 0, atMinimum: true) == 0x1.0800000000002p-57)
        #expect(lostWorkspace.forcingAllowances(row: 0, atMinimum: true).1 == 1e-10 * 0x1.0000000000001p-10)
        #expect(lostWorkspace.forcingSide(row: 0) == .upper)
        let forced = Presolve.run(lost, options: alone)
        #expect(forced.outcome == .solved && forced.statistics.fired(.forcingRows) == 1)
        #expect(forced.rowOrigin.isEmpty && forced.columnOrigin.isEmpty && forced.expandPrimal([]) == [1, 1, 1, 1])
    }

    /// The columns of `lp` that are not fixed and sit exactly on a bound at `x`: those a
    /// planted forcing row can use.
    private static func columnsOnABound(_ lp: CompiledLP, at x: [Double]) -> Int {
        (0..<lp.n).filter { lp.xl[$0] < lp.xu[$0] && (x[$0] == lp.xl[$0] || x[$0] == lp.xu[$0]) }.count
    }

    /// The 100 instances of this group: the first 100 planting bases with four or more
    /// columns on a bound, each with as many planted forcing rows, and no other planted row,
    /// as a quarter of those columns allows (six at most). Each carries at least one.
    private static let forcingInstances: [PlantedInstance] = {
        var instances: [PlantedInstance] = []
        var seed: UInt64 = 0
        while instances.count < 100 && seed < 1_000 {
            let base = plantingBase(seed)
            let rows = Swift.min(6, columnsOnABound(base.lp, at: base.primal) / 4)
            if rows >= 1 { instances.append(InstanceGenerator.planted(base, rows: rows, seed: seed, kinds: [.forcing])) }
            seed += 1
        }
        return instances
    }()

    /// The columns with an entry in row `row` of `lp`, ascending.
    private static func columns(ofRow row: Int, in lp: CompiledLP) -> [Int] {
        lp.aT.range(ofColumn: row).map { Int(lp.aT.rowIndex[$0]) }
    }

    @Test func everyPlantedForcingRowIsFound() {
        #expect(Self.forcingInstances.count == 100)
        var plantedRows = 0
        var judgedForcing = 0
        var firings = 0
        for planted in Self.forcingInstances {
            let lp = planted.lp
            let seed = planted.seed
            #expect(!planted.plantedRows.isEmpty && planted.plantedRows.allSatisfy { $0.kind == .forcing }, "seed \(seed)")
            // Before any pass: every planted row is judged forcing, on its finite side.
            let workspace = Self.forcingWorkspace(lp)
            for row in planted.plantedRows {
                plantedRows += 1
                let expected: PresolveWorkspace.RowSide = lp.ru[row.index] < inf ? .upper : .lower
                if workspace.forcingSide(row: row.index) == expected { judgedForcing += 1 }
            }
            let pre = Presolve.run(lp, options: Self.withForcingRows)
            if case .infeasible(let reason) = pre.outcome {
                Issue.record("seed \(seed): a feasible problem was declared infeasible: \(reason)")
                continue
            }
            let keptRows = Set(pre.rowOrigin)
            let keptColumns = Set(pre.columnOrigin)
            for row in planted.plantedRows {
                #expect(!keptRows.contains(Int32(row.index)), "seed \(seed), row \(row.index)")
                for column in Self.columns(ofRow: row.index, in: lp) {
                    #expect(!keptColumns.contains(Int32(column)), "seed \(seed), row \(row.index), column \(column)")
                }
            }
            let fired = pre.statistics.fired(.forcingRows)
            firings += fired
            #expect(fired >= 1 && pre.usedRulesBeyondV01, "seed \(seed)")
            #expect(pre.statistics.rowsRemoved == pre.removedRows, "seed \(seed)")
            #expect(pre.statistics.columnsRemoved == pre.removedColumns, "seed \(seed)")
            // In `.boundsOnly` nothing is removed. Since PRE-22.5 the rule fixes there through
            // the bounds (M2 of §7.3): every column of a planted row ends with equal bounds,
            // and every column either has the bounds the rules of v0.1 leave (a singleton row
            // of the base tightens) or is fixed within them.
            let boundsOnly = Presolve.run(lp, mode: .boundsOnly, options: Self.withForcingRows)
            let v01Only = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: .v01))
            #expect(boundsOnly.isIdentityMapping && boundsOnly.statistics.fired(.forcingRows) >= 1, "seed \(seed)")
            #expect(boundsOnly.statistics.rowsRemoved == 0 && boundsOnly.statistics.columnsRemoved == 0, "seed \(seed)")
            #expect(boundsOnly.reduced.rl == lp.rl && boundsOnly.reduced.ru == lp.ru, "seed \(seed)")
            for row in planted.plantedRows {
                for column in Self.columns(ofRow: row.index, in: lp) {
                    #expect(
                        boundsOnly.reduced.xl[column] == boundsOnly.reduced.xu[column],
                        "seed \(seed), row \(row.index), column \(column)")
                }
            }
            for j in 0..<lp.n {
                let lower = boundsOnly.reduced.xl[j], upper = boundsOnly.reduced.xu[j]
                let same = lower == v01Only.reduced.xl[j] && upper == v01Only.reduced.xu[j]
                let fixedWithin = lower == upper && lower >= v01Only.reduced.xl[j] && upper <= v01Only.reduced.xu[j]
                #expect(same || fixedWithin, "seed \(seed), column \(j)")
            }
        }
        // Nothing passes by judging nothing: every planted row is judged forcing, and the rule
        // fires about once per planted row (a row can lose its columns to an earlier one).
        #expect(plantedRows >= 150 && judgedForcing == plantedRows && firings >= plantedRows * 9 / 10)
    }

    /// The reduction by hand. x in [1, 3], y in [2, 5], z in [0, 10]:
    /// `x + y ≤ 3` is forcing at upper (L = 3): x = 1, y = 2. `x + 2y + z ≥ 7` becomes z ≥ 2.
    @Test func aForcingRowFixesItsColumnsAndGoes() {
        let lp = denseLP(
            rows: [[1, 1, 0], [1, 2, 1]], rl: [-inf, 7], ru: [3, inf], c: [1, 10, 100], xl: [1, 2, 0], xu: [3, 5, 10])
        // The rule alone: the second row stays, with the values of x and y in its bound.
        let alone = Presolve.run(lp, options: .init(rules: [.forcingRows]))
        #expect(alone.outcome == .reduced && alone.rowOrigin == [1] && alone.columnOrigin == [2])
        #expect(alone.reduced.rl == [2] && alone.reduced.ru == [inf] && alone.reduced.c0 == 21)
        #expect(alone.statistics.fired(.forcingRows) == 1 && alone.usedRulesBeyondV01)
        #expect(alone.statistics.rowsRemoved == 1 && alone.statistics.columnsRemoved == 2)
        #expect(alone.statistics.boundsTightened == 0)
        // With the rules of v0.1 the rest goes too: z ≥ 2 is a singleton row, z an empty column.
        let pre = Presolve.run(lp, options: Self.withForcingRows)
        #expect(pre.outcome == .solved && pre.statistics.fired(.forcingRows) == 1)
        #expect(pre.statistics.rowsRemoved == 2 && pre.statistics.columnsRemoved == 3)
        // Forcing at lower with a negative coefficient: `x − y ≥ 1`, x, y in [0, 1], takes
        // x to its upper bound and y to its lower one; `x + y + z ≤ 4` becomes z ≤ 3.
        let lower = denseLP(
            rows: [[1, -1, 0], [1, 1, 1]], rl: [1, -inf], ru: [inf, 4], c: [1, 1, 1], xl: [0, 0, 0], xu: [1, 1, 9])
        let mirrored = Presolve.run(lower, options: .init(rules: [.forcingRows]))
        #expect(mirrored.rowOrigin == [1] && mirrored.columnOrigin == [2])
        #expect(mirrored.reduced.ru == [3] && mirrored.reduced.c0 == 1)
        // Not without the rule, and not the row of the review of PRE-06. In `.boundsOnly`
        // nothing goes: since PRE-22.5 x and y are fixed through their bounds there (M2 of
        // §7.3) and both rows stay as they are (this rule set has no P2 to free the first).
        #expect(Presolve.run(lp, options: .init(rules: .v01)).rowOrigin == [0, 1])
        let boundsOnly = Presolve.run(lp, mode: .boundsOnly, options: Self.withForcingRows)
        #expect(boundsOnly.isIdentityMapping && boundsOnly.reduced.n == 3 && boundsOnly.reduced.m == 2)
        #expect(boundsOnly.reduced.xl == [1, 2, 0] && boundsOnly.reduced.xu == [1, 2, 10])
        #expect(boundsOnly.reduced.rl == lp.rl && boundsOnly.reduced.ru == lp.ru && boundsOnly.reduced.c0 == 0)
        #expect(boundsOnly.statistics.fired(.forcingRows) == 1 && boundsOnly.statistics.boundsTightened == 2)
        #expect(boundsOnly.statistics.rowsRemoved == 0 && boundsOnly.statistics.columnsRemoved == 0)
        let far = denseLP(rows: [[1, 1]], rl: [-1e9], ru: [50], c: [1, 1], xl: [0, 0], xu: [100, 100])
        let kept = Presolve.run(far, options: Self.withForcingRows)
        #expect(kept.rowOrigin == [0] && kept.columnOrigin == [0, 1] && kept.statistics.fired(.forcingRows) == 0)
        #expect(kept.reduced.rl == [-1e9] && kept.reduced.ru == [50])
    }

    /// The known point of each instance, restricted to the reduced problem and expanded
    /// again: feasible for the planted problem with the known objective, every column of a
    /// planted forcing row exactly on the bound the known point has it on. The reduced point
    /// has the same objective in the reduced problem (the forced values are in its constant).
    @Test func forcedColumnsExpandToTheirBounds() {
        var forcedColumns = 0
        for planted in Self.forcingInstances {
            let lp = planted.lp
            let seed = planted.seed
            let pre = Presolve.run(lp, options: Self.withForcingRows)
            if case .infeasible(let reason) = pre.outcome {
                Issue.record("seed \(seed): a feasible problem was declared infeasible: \(reason)")
                continue
            }
            let reducedX = pre.reducePrimal(planted.primal)
            let expanded = pre.expandPrimal(reducedX)
            #expect(expanded.count == lp.n, "seed \(seed)")
            let violation = lp.maxViolation(at: expanded)
            #expect(violation.bounds <= 1e-9 && violation.rows <= 1e-9, "seed \(seed): \(violation)")
            let known = lp.internalObjective(at: planted.primal)
            #expect(abs(lp.internalObjective(at: expanded) - known) <= 1e-9, "seed \(seed): objective")
            #expect(abs(pre.reduced.internalObjective(at: reducedX) - known) <= 1e-9, "seed \(seed): reduced objective")
            #expect(abs(lp.objective(at: expanded) - planted.objective) <= 1e-9, "seed \(seed): the known objective")
            // The columns P3 itself fixes in the first pass, as its steps record them: each
            // has the bound the known point has it on, to the bit, in the step and in the
            // expanded point. (A planted row that lost a column to an earlier forcing row of
            // the base can be left a singleton row; its last column is then the singleton
            // rule's, whose quotient is within rounding of the bound, not on it.)
            var firstPass = Self.forcingWorkspace(lp)
            #expect(firstPass.fixedColumns() == nil, "seed \(seed)")
            firstPass.forcingRows()
            let plantedIndices = Set(planted.plantedRows.map(\.index))
            for step in firstPass.steps {
                guard case .forcingRow(let row, let atUpper, let columns) = step, plantedIndices.contains(row) else { continue }
                #expect(atUpper == (lp.ru[row] < inf) && columns.count >= 2, "seed \(seed), row \(row)")
                for forced in columns {
                    forcedColumns += 1
                    let j = forced.column
                    #expect(forced.value == planted.primal[j] && expanded[j] == planted.primal[j], "seed \(seed), column \(j)")
                    #expect(forced.value == (forced.atLower ? lp.xl[j] : lp.xu[j]), "seed \(seed), column \(j)")
                    #expect(forced.atLower == ((forced.coefficient > 0) == atUpper), "seed \(seed), column \(j)")
                }
            }
        }
        #expect(forcedColumns >= 300)
        // By hand (the model of `aForcingRowFixesItsColumnsAndGoes`): x = 1, y = 2 from the
        // forcing row, z from the reduced problem or, when that is solved, from its cost.
        let lp = denseLP(
            rows: [[1, 1, 0], [1, 2, 1]], rl: [-inf, 7], ru: [3, inf], c: [1, 10, 100], xl: [1, 2, 0], xu: [3, 5, 10])
        let alone = Presolve.run(lp, options: .init(rules: [.forcingRows]))
        #expect(alone.expandPrimal([4]) == [1, 2, 4] && alone.reducePrimal([1, 2, 4]) == [4])
        #expect(Presolve.run(lp, options: Self.withForcingRows).expandPrimal([]) == [1, 2, 2])
        let lower = denseLP(
            rows: [[1, -1, 0], [1, 1, 1]], rl: [1, -inf], ru: [inf, 4], c: [1, 1, 1], xl: [0, 0, 0], xu: [1, 1, 9])
        #expect(Presolve.run(lower, options: .init(rules: [.forcingRows])).expandPrimal([3]) == [1, 0, 3])
    }

    /// The whole run of the presolve on `lp` with the rules of this group, as `Presolve.run`
    /// does it, with the steps it recorded (which a `Presolve` keeps to itself).
    private static func forcingRun(_ lp: CompiledLP) -> (pre: Presolve, steps: [Presolve.Step])? {
        var workspace = forcingWorkspace(lp)
        guard workspace.runPasses(stop: { false }) == nil else { return nil }
        return (workspace.assemble(), workspace.steps)
    }

    /// What the reduced cost of column `column` under `duals` can round by, the measure of
    /// `Presolve.singletonClaim`: (entries + 1) × ulp(1) × (|c_j| + Σ_k |a_kj·y_k|).
    private static func reducedCostRounding(_ lp: CompiledLP, column: Int, duals: [Double]) -> Double {
        var magnitude = abs(lp.c[column])
        for p in lp.a.colStart[column]..<lp.a.colStart[column + 1] {
            magnitude += abs(lp.a.values[p] * duals[Int(lp.a.rowIndex[p])])
        }
        return Double(lp.a.colStart[column + 1] - lp.a.colStart[column] + 1) * Double.ulpOfOne * magnitude
    }

    /// The forced column that attains the dual of the forcing row recorded as
    /// `steps[index]`, its dual, and whether another forced column has the same ratio:
    /// recomputed here from the costs, the coefficients and `duals`, the duals of the whole
    /// run as `expandDual` returns them. When the step is undone the rows that earlier
    /// steps removed have no dual yet (0); every other row has the one it ends with. Of
    /// equal ratios the lowest column attains; the columns are recorded in ascending order.
    private static func attainingColumn(
        ofStep index: Int, in steps: [Presolve.Step], lp: CompiledLP, duals: [Double]
    ) -> (column: Int?, dual: Double, tied: Bool) {
        guard case .forcingRow(let row, let atUpper, let columns) = steps[index] else { return (nil, 0, false) }
        var y = duals
        for step in steps[..<index] {
            switch step {
            case .emptyRow(let removed), .redundantRow(let removed): y[removed] = 0
            case .singletonRow(let removed, _, _, _, _): y[removed] = 0
            case .forcingRow(let removed, _, _): y[removed] = 0
            case .fixedColumn, .emptyColumn, .relaxedRowSide, .dominatedColumn, .slackColumn: break
            // Rule P6: the dual of its row does not depend on the walk and stays as given.
            case .freeColumnSingleton: break
            // Rule P7 (PRE-14.2): no run that asks for this helper names the rule, so no
            // such step reaches it; the case is here because the switch is exhaustive.
            case .duplicateRow: break
            // Rule P8, the merge (PRE-16.2): no run that asks for this helper names the
            // rule; the case is here because the switch is exhaustive.
            case .mergedColumn: break
            // Doubleton equations (MPR-03.5): no run that asks for this helper names the
            // rule; the case is here because the switch is exhaustive.
            case .doubleton: break
            }
        }
        var ratios: [Double] = []
        for forced in columns {
            var d0 = lp.c[forced.column]
            for p in lp.a.colStart[forced.column]..<lp.a.colStart[forced.column + 1] where Int(lp.a.rowIndex[p]) != row {
                d0 -= lp.a.values[p] * y[Int(lp.a.rowIndex[p])]
            }
            ratios.append(d0 / forced.coefficient)
        }
        // min(0, ratios) at upper, max(0, ratios) at lower.
        let dual = ratios.reduce(0) { atUpper ? Swift.min($0, $1) : Swift.max($0, $1) }
        guard dual != 0 else { return (nil, 0, false) }
        let attaining = zip(columns, ratios).filter { $0.1 == dual }.map { $0.0.column }
        return (attaining.min(), dual, attaining.count > 1)
    }

    /// A basis of each reduced problem (kept logicals nonbasic wherever possible), expanded
    /// with and without duals: m basic columns that the product's factorization takes as a
    /// basis; every column a forcing row fixed, in any pass, is at the bound it took or
    /// basic (a singleton row created that bound, or the column attains the row's dual),
    /// never `.fixed`.
    ///
    /// Without duals the logical of every forcing row is basic. With duals (PRE-08.3) it is
    /// basic exactly where `expandDual` gives the row 0; elsewhere it is nonbasic at the
    /// forced side, `.fixed` on an equation, and a forced column is basic in its place. A
    /// forced column that is basic then has no reduced cost left, only the rounding of its
    /// sum: the one that attains the row's dual by construction, one that a singleton row
    /// carries because the row claimed what there was. The column that is basic for the row
    /// is named: the one that attains the dual, recomputed in the test.
    @Test func forcedColumnsAreAtABoundNotFixed() {
        var forcedColumns = 0
        var judged = 0
        var atTheirBound = 0
        var forcingRows = 0
        var exchanged = 0
        var fromABasis = 0
        for planted in Self.forcingInstances {
            let lp = planted.lp
            let seed = planted.seed
            guard let (pre, steps) = Self.forcingRun(lp) else {
                Issue.record("seed \(seed): a feasible problem was not reduced")
                continue
            }
            let reduced = Self.basisOfColumns(for: pre.reduced)
            let zeroDuals = [Double](repeating: 0, count: pre.reduced.m)
            // The duals that the expansion with duals rebuilds on its way: `expandDual` on
            // the same input, and the reduced costs they leave.
            let duals = pre.expandDual(zeroDuals)
            let reducedCosts = lp.reducedCosts(forDuals: duals)
            for (form, expanded) in [("statuses", pre.expandBasis(reduced)), ("duals", pre.expandBasis(reduced, duals: zeroDuals))] {
                #expect(expanded.status.count == lp.n + lp.m && basicCount(expanded) == lp.m, "seed \(seed), \(form)")
                #expect(expanded.basic.count == lp.m && Set(expanded.basic).count == lp.m, "seed \(seed), \(form)")
                #expect(expanded.basic.allSatisfy { expanded.status[Int($0)] == .basic }, "seed \(seed), \(form)")
                // The expansion neither makes a basis nor loses one. The reduced basis of
                // this test is a set of columns picked by their index, and often singular;
                // the one of logicals below is always a basis.
                let wasABasis = isFactorable(reduced, of: pre.reduced)
                if wasABasis { fromABasis += 1 }
                #expect(isFactorable(expanded, of: lp) == wasABasis, "seed \(seed), \(form): \(wasABasis)")
                for (index, step) in steps.enumerated() {
                    guard case .forcingRow(let row, let atUpper, let columns) = step else { continue }
                    let logical = expanded.status[lp.n + row]
                    // The row's dual and the column that attains it, recomputed: the same
                    // dual as `expandDual` gives, to the bit.
                    let attained = Self.attainingColumn(ofStep: index, in: steps, lp: lp, duals: duals)
                    #expect(attained.dual == duals[row], "seed \(seed), row \(row): \(attained.dual), \(duals[row])")
                    if form == "statuses" || duals[row] == 0 {
                        #expect(logical == .basic, "seed \(seed), \(form), row \(row)")
                    } else {
                        // The dual has the sign of the forcing side, the logical is nonbasic
                        // on that side, and the column that attains the dual stands in for
                        // it. (No two columns tie in this family: the test after this one.)
                        exchanged += 1
                        let forcedSide: BasisStatus = lp.rl[row] == lp.ru[row] ? .fixed : (atUpper ? .atUpper : .atLower)
                        #expect(duals[row].isFinite && (atUpper ? duals[row] < 0 : duals[row] > 0), "seed \(seed), row \(row)")
                        #expect(logical == forcedSide, "seed \(seed), row \(row): \(logical)")
                        if let attaining = attained.column {
                            #expect(expanded.status[attaining] == .basic, "seed \(seed), row \(row), column \(attaining)")
                        } else {
                            Issue.record("seed \(seed), row \(row): a dual of \(duals[row]) and no column that attains it")
                        }
                    }
                    for forced in columns {
                        judged += 1
                        let status = expanded.status[forced.column]
                        let atBound: BasisStatus = forced.atLower ? .atLower : .atUpper
                        #expect(status != .fixed && (status == atBound || status == .basic), "seed \(seed), \(form), column \(forced.column): \(status)")
                        if form == "statuses" && status == atBound { atTheirBound += 1 }
                        if form == "duals" && status == .basic {
                            // Twice the measure: where a singleton row claimed, its quotient
                            // rounds once more.
                            let rounding = 2 * Self.reducedCostRounding(lp, column: forced.column, duals: duals)
                            #expect(abs(reducedCosts[forced.column]) <= rounding, "seed \(seed), column \(forced.column): \(reducedCosts[forced.column])")
                        }
                    }
                }
            }
            // From the basis of logicals of the reduced problem, which is one whatever the
            // problem: m basic columns that the product's factorization takes, in both forms.
            let logicals = Basis.allLogical(for: pre.reduced)
            for (form, expanded) in [("statuses", pre.expandBasis(logicals)), ("duals", pre.expandBasis(logicals, duals: zeroDuals))] {
                #expect(basicCount(expanded) == lp.m && expanded.basic.count == lp.m, "seed \(seed), \(form), from the logicals")
                #expect(isFactorable(expanded, of: lp), "seed \(seed), \(form), from the logicals")
            }
            // Counted once per step, not once per form of the expansion.
            for step in steps {
                guard case .forcingRow(_, _, let columns) = step else { continue }
                forcingRows += 1
                forcedColumns += columns.count
                // A column of the planted problem that P3 fixed is not a fixed column.
                #expect(columns.allSatisfy { lp.xl[$0.column] < lp.xu[$0.column] }, "seed \(seed)")
                // Recorded in ascending order (the rule walks the row). `forcingDual` gives
                // a tie to the lowest column whatever the order; this is what the rule does.
                #expect(zip(columns, columns.dropFirst()).allSatisfy { $0.column < $1.column }, "seed \(seed)")
            }
        }
        // `judged` counts each forced column in both forms; the floors are per run. The
        // floor on the bound is that of the statuses form: with duals one column of a row
        // whose dual is not 0 is basic.
        #expect(forcingRows >= 150 && forcedColumns >= 300 && judged == 2 * forcedColumns)
        #expect(atTheirBound >= forcedColumns * 9 / 10)
        // Nothing passes by exchanging nothing: with reduced duals of 0 the costs decide,
        // and many of the rows have a dual.
        #expect(exchanged >= 200)
        // Both sides of "neither makes a basis nor loses one" are there: about half of the
        // 200 expansions start from a basis (both forms of an instance do, or neither).
        #expect(fromABasis >= 60 && fromABasis <= 140)

        // By hand (the model of `aForcingRowFixesItsColumnsAndGoes`): x and y at their lower
        // bounds, the forcing row's logical basic, the kept row's logical as it was.
        let lp = denseLP(
            rows: [[1, 1, 0], [1, 2, 1]], rl: [-inf, 7], ru: [3, inf], c: [1, 10, 100], xl: [1, 2, 0], xu: [3, 5, 10])
        let alone = Presolve.run(lp, options: .init(rules: [.forcingRows]))
        let basis = alone.expandBasis(Basis(status: [.basic, .atLower], basic: [0]))
        #expect(basis.status == [.atLower, .atLower, .basic, .basic, .atLower] && basis.basic == [2, 3])
        // The dual of row 0 (PRE-08.2), by hand. z is basic at the reduced dual 100 of row 1;
        // d⁰ = (1 − 1·100, 10 − 2·100) = (−99, −190) on two lower bounds of a row forcing at
        // upper: ratios (−99, −190), y₀ = −190, d_x = −99 + 190 = 91 ≥ 0 and d_y = 0.
        // c·x = 1 + 20 + 200 = 221 = (−190)·3 + 100·7 + 91·1.
        #expect(alone.expandDual([100]) == [-190, 100])
        #expect(optimalityViolation(lp, x: [1, 2, 2], y: [-190, 100]) == 0 && dualObjective(lp, [-190, 100]) == 221)
        // With that dual (PRE-08.3) y, which attains it, is basic in the place of the row's
        // logical, and the logical is at its upper bound. z, basic in the reduced basis,
        // is listed first.
        let withDuals = alone.expandBasis(Basis(status: [.basic, .atLower], basic: [0]), duals: [100])
        #expect(withDuals.status == [.atLower, .basic, .basic, .atUpper, .atLower] && withDuals.basic == [2, 1])
        #expect(basicCount(withDuals) == lp.m)
        // Forcing at lower: `x − y ≥ 1` takes x to its upper bound and y to its lower one.
        let lower = denseLP(
            rows: [[1, -1, 0], [1, 1, 1]], rl: [1, -inf], ru: [inf, 4], c: [1, 1, 1], xl: [0, 0, 0], xu: [1, 1, 9])
        let mirrored = Presolve.run(lower, options: .init(rules: [.forcingRows]))
        #expect(mirrored.expandBasis(Basis(status: [.atLower, .basic], basic: [1])).status == [.atUpper, .atLower, .atLower, .basic, .basic])
    }

    /// Ties, on the planted family (review of PRE-08.3). Its own costs give no two forced
    /// columns the same ratio (none of the 250 rows that have a dual, when this was
    /// written), so each instance is taken again with the cost of every forced column set
    /// to its coefficient in the row that forces it, with the sign turned for a row forcing
    /// at upper. The ratio c_j / a_ij is then −1 at upper and 1 at lower, exactly, for
    /// every column of the row whose other rows have no dual when the row is undone, and
    /// those columns tie. (The costs do not enter the reduction: the forcing rows and their
    /// columns are the same, which is checked.) Of the columns that attain a dual together
    /// the lowest is basic, by the recomputation of `attainingColumn`, and the basis has m
    /// columns that the product's factorization takes.
    @Test func ofTiedColumnsInAPlantedRowTheLowestIsBasic() {
        var forcingRows = 0
        var exchanged = 0
        var ties = 0
        for planted in Self.forcingInstances {
            let seed = planted.seed
            guard let (_, plantedSteps) = Self.forcingRun(planted.lp) else {
                Issue.record("seed \(seed): a feasible problem was not reduced")
                continue
            }
            var costs = planted.lp.c
            for step in plantedSteps {
                guard case .forcingRow(_, let atUpper, let columns) = step else { continue }
                for forced in columns { costs[forced.column] = atUpper ? -forced.coefficient : forced.coefficient }
            }
            let lp = CompiledLP(
                a: planted.lp.a, c: costs, c0: planted.lp.c0, sense: planted.lp.sense, xl: planted.lp.xl, xu: planted.lp.xu,
                rl: planted.lp.rl, ru: planted.lp.ru, integerColumns: planted.lp.integerColumns, names: planted.lp.names)
            guard let (pre, steps) = Self.forcingRun(lp) else {
                Issue.record("seed \(seed): the same problem with other costs was not reduced")
                continue
            }
            // The same forcing rows with the same columns.
            func forcing(_ steps: [Presolve.Step]) -> [[Int]] {
                steps.compactMap { step -> [Int]? in
                    guard case .forcingRow(let row, _, let columns) = step else { return nil }
                    return [row] + columns.map(\.column)
                }
            }
            #expect(forcing(steps) == forcing(plantedSteps), "seed \(seed)")
            let zeroDuals = [Double](repeating: 0, count: pre.reduced.m)
            let duals = pre.expandDual(zeroDuals)
            let expanded = pre.expandBasis(Basis.allLogical(for: pre.reduced), duals: zeroDuals)
            #expect(basicCount(expanded) == lp.m && expanded.basic.count == lp.m, "seed \(seed)")
            #expect(isFactorable(expanded, of: lp), "seed \(seed)")
            for (index, step) in steps.enumerated() {
                guard case .forcingRow(let row, let atUpper, _) = step else { continue }
                forcingRows += 1
                let attained = Self.attainingColumn(ofStep: index, in: steps, lp: lp, duals: duals)
                #expect(attained.dual == duals[row], "seed \(seed), row \(row): \(attained.dual), \(duals[row])")
                guard let attaining = attained.column else {
                    #expect(duals[row] == 0 && expanded.status[lp.n + row] == .basic, "seed \(seed), row \(row)")
                    continue
                }
                exchanged += 1
                if attained.tied { ties += 1 }
                let forcedSide: BasisStatus = lp.rl[row] == lp.ru[row] ? .fixed : (atUpper ? .atUpper : .atLower)
                #expect(expanded.status[lp.n + row] == forcedSide, "seed \(seed), row \(row)")
                #expect(expanded.status[attaining] == .basic, "seed \(seed), row \(row), column \(attaining)")
            }
        }
        // Nothing passes for want of ties.
        #expect(forcingRows >= 150 && exchanged >= 300 && ties >= 200)
    }

    /// Without duals (PRE-08.4), on the 100 planted instances: `expandBasis(_:)` keeps the
    /// logical of every forcing row basic and its forced columns nonbasic on the bounds
    /// they took, from two reduced bases each (the logicals; columns first). Nothing says
    /// there whether a row binds, so nothing is exchanged. The result has m basic columns
    /// and is a basis whenever the reduced one is. It is a hint: where the row's dual is
    /// not 0 the logical is basic with that reduced cost, and the engine that starts from
    /// the basis repairs it (§7.6).
    ///
    /// A forced column is basic all the same where a singleton row, removed before, made
    /// the bound it took: the original problem has no such bound, and the logical of that
    /// row (of several, the last) is the nonbasic one, on the side that bounds the column.
    @Test func withoutDualsTheForcingLogicalIsBasic() {
        #expect(Self.forcingInstances.count == 100)
        var forcingRows = 0
        var forcedColumns = 0
        var atTheirBound = 0
        var carried = 0
        var binding = 0
        for planted in Self.forcingInstances {
            let lp = planted.lp
            let seed = planted.seed
            guard let (pre, steps) = Self.forcingRun(lp) else {
                Issue.record("seed \(seed): a feasible problem was not reduced")
                continue
            }
            let duals = pre.expandDual([Double](repeating: 0, count: pre.reduced.m))
            let reducedBases = [("logicals", Basis.allLogical(for: pre.reduced)), ("columns", Self.basisOfColumns(for: pre.reduced))]
            for (name, reduced) in reducedBases {
                let expanded = pre.expandBasis(reduced)
                // m basic columns, each listed once.
                #expect(expanded.status.count == lp.n + lp.m && basicCount(expanded) == lp.m, "seed \(seed), \(name)")
                #expect(expanded.basic.count == lp.m && Set(expanded.basic).count == lp.m, "seed \(seed), \(name)")
                #expect(expanded.basic.allSatisfy { expanded.status[Int($0)] == .basic }, "seed \(seed), \(name)")
                // A basis whenever the reduced one is; the logicals always are one.
                let wasABasis = isFactorable(reduced, of: pre.reduced)
                #expect(wasABasis || name != "logicals", "seed \(seed)")
                #expect(isFactorable(expanded, of: lp) == wasABasis, "seed \(seed), \(name): \(wasABasis)")
                // No dual is read: duals of the wrong length are ignored, and give this basis.
                let tooMany = [Double](repeating: 1, count: pre.reduced.m + 1)
                #expect(pre.expandBasis(reduced, duals: tooMany) == expanded, "seed \(seed), \(name)")
                for (index, step) in steps.enumerated() {
                    guard case .forcingRow(let row, _, let columns) = step else { continue }
                    #expect(expanded.status[lp.n + row] == .basic, "seed \(seed), \(name), row \(row)")
                    if name == "logicals" {
                        forcingRows += 1
                        if duals[row] != 0 { binding += 1 }
                    }
                    for forced in columns {
                        let status = expanded.status[forced.column]
                        // The last singleton row, removed before this one, that made the
                        // bound the column took.
                        let maker = steps[..<index].last { earlier in
                            guard case .singletonRow(_, let column, _, let tightenedLower, let tightenedUpper) = earlier else { return false }
                            return column == forced.column && (forced.atLower ? tightenedLower : tightenedUpper)
                        }
                        if case .singletonRow(let makerRow, _, let coefficient, _, _)? = maker {
                            // On its lower side where a·x ≥ rl bounds the column from the
                            // side it is on, on its upper side otherwise; `.fixed` on an equation.
                            let side: BasisStatus = (coefficient > 0) == forced.atLower ? .atLower : .atUpper
                            let logical: BasisStatus = lp.rl[makerRow] == lp.ru[makerRow] ? .fixed : side
                            #expect(status == .basic, "seed \(seed), \(name), column \(forced.column): \(status)")
                            #expect(expanded.status[lp.n + makerRow] == logical, "seed \(seed), \(name), row \(makerRow)")
                            if name == "logicals" { carried += 1 }
                        } else {
                            let atBound: BasisStatus = forced.atLower ? .atLower : .atUpper
                            #expect(status == atBound, "seed \(seed), \(name), column \(forced.column): \(status)")
                            if name == "logicals" { atTheirBound += 1 }
                        }
                        if name == "logicals" { forcedColumns += 1 }
                    }
                }
            }
        }
        // Counted once per instance (from the logicals). Nothing passes by judging nothing:
        // most forced columns are on their bound, some are carried by a singleton row, and
        // most rows bind (reduced duals of 0: the costs decide), where the form with duals
        // exchanges and this one does not.
        #expect(forcingRows >= 150 && forcedColumns >= 300 && atTheirBound >= forcedColumns * 9 / 10)
        #expect(atTheirBound + carried == forcedColumns)
        #expect(carried >= 1 && binding >= 200)

        // By hand. `x₁ − 2x₂ ≤ −4`, x₁ in [0, 3], x₂ in [0, 2], min 3x₁ + x₂ (the row of
        // `aNonzeroForcingDualExchangesTheBasis`): forcing at upper, x₁ = 0 on its lower
        // bound and x₂ = 2 on its upper one, and the dual is −½. Without duals the logical
        // is basic: one basic column for the one row, the matrix (−1), the point (0, 2),
        // and a reduced cost of −½ on a basic column, which is what the engine repairs.
        let alone = Presolve.Options(rules: [.forcingRows])
        let none = Basis(status: [], basic: [])
        let lp = denseLP(rows: [[1, -2]], rl: [-inf], ru: [-4], c: [3, 1], xl: [0, 0], xu: [3, 2])
        let pre = Presolve.run(lp, options: alone)
        let hint = pre.expandBasis(none)
        #expect(hint.status == [.atLower, .atUpper, .basic] && hint.basic == [2] && basicCount(hint) == lp.m)
        #expect(isFactorable(hint, of: lp) && pre.expandPrimal([]) == [0, 2])
        #expect(lp.reducedCosts(forDuals: pre.expandDual([]))[2] == -0.5)
        // With the duals the same row exchanges: x₂ basic, the logical at its upper bound.
        #expect(pre.expandBasis(none, duals: []).status == [.atLower, .basic, .atUpper])
        // A singleton row that made the bound: `x ≥ 1` and `x + y ≤ 3`, x in [0, 5], y in
        // [2, 5], min −x + y. The forcing row fixes x = 1, y = 2. Without duals x is basic
        // for the singleton row, whose logical is at its lower bound, and the forcing row
        // keeps its own: columns x and l₀, | 1 −1 ; 1 0 | = 1. With duals (y₀ = −1, attained
        // by x) it is the other way round: x for the forcing row, l₁ basic.
        let onBound = denseLP(rows: [[1, 1], [1, 0]], rl: [-inf, 1], ru: [3, inf], c: [-1, 1], xl: [0, 2], xu: [5, 5])
        let run = Presolve.run(onBound, options: Self.withForcingRows)
        #expect(Self.stepNames(onBound) == ["singleton row 1", "forcing row 0"])
        let carriedHint = run.expandBasis(none)
        #expect(carriedHint.status == [.basic, .atLower, .basic, .atLower] && carriedHint.basic == [0, 2])
        #expect(basicCount(carriedHint) == onBound.m && isFactorable(carriedHint, of: onBound))
        #expect(run.expandBasis(none, duals: []).status == [.basic, .atLower, .atUpper, .basic])
    }

    /// The known optimal pair of each of the 100 planted instances through the presolve with
    /// P3 and back (PRE-08.5), with the helper of
    /// `postsolvedDualsAreOptimalOnConstructedProblems` and its limit: the reduced problem
    /// keeps the pair optimal; the expanded duals are feasible and complementary on the
    /// planted problem (the helper takes the smaller of a gap and a dual, not their
    /// product); the dual objective equals c·x to 1e-9 × (1 + |c·x|); and the basis expanded
    /// with those duals has m basic columns.
    ///
    /// The planted pair gives every planted row the dual 0, and that is what the reduced
    /// problem is handed for the rows it keeps: the duals of the forcing rows are made by
    /// the postsolve alone, from the costs and the duals of the other rows.
    @Test func forcingRowsPostsolveToAnOptimalPair() {
        #expect(Self.forcingInstances.count == 100)
        var forcingRows = 0
        var rowsWithADual = 0
        var instancesWithADual = 0
        var largestGap = 0.0
        var largestViolation = 0.0
        var singularBases = 0
        for planted in Self.forcingInstances {
            let lp = planted.lp
            let seed = planted.seed
            #expect(optimalityViolation(lp, x: planted.primal, y: planted.dual) <= 1e-7, "seed \(seed): the planted pair")
            guard let (pre, steps) = Self.forcingRun(lp) else {
                Issue.record("seed \(seed): a feasible problem was not reduced")
                continue
            }
            let reducedX = pre.reducePrimal(planted.primal)
            let reducedY = pre.rowOrigin.map { planted.dual[Int($0)] }
            #expect(optimalityViolation(pre.reduced, x: reducedX, y: reducedY) <= 1e-7, "seed \(seed): reduced problem")
            // The point need not be the planted one: it is judged by the helper, with the
            // duals, and by its objective.
            let x = pre.expandPrimal(reducedX)

            // Feasible and complementary.
            let y = pre.expandDual(reducedY)
            let violation = optimalityViolation(lp, x: x, y: y)
            #expect(violation <= 1e-7, "seed \(seed): postsolved duals, \(violation)")
            largestViolation = Swift.max(largestViolation, violation)

            // The two objectives, of the minimization form and without its constant.
            var primalObjective = 0.0
            for j in 0..<lp.n { primalObjective += lp.c[j] * x[j] }
            let gap = abs(dualObjective(lp, y) - primalObjective)
            #expect(gap <= 1e-9 * (1 + abs(primalObjective)), "seed \(seed): \(dualObjective(lp, y)) against \(primalObjective)")
            largestGap = Swift.max(largestGap, gap / (1 + abs(primalObjective)))

            // m basic columns, each listed once, from either reduced basis; a basis of the
            // planted problem exactly when the reduced one is a basis (that of the first
            // columns is singular on about half of the instances), and always from the
            // logicals.
            let reducedBases = [("logicals", Basis.allLogical(for: pre.reduced)), ("columns", Self.basisOfColumns(for: pre.reduced))]
            for (name, reduced) in reducedBases {
                let expanded = pre.expandBasis(reduced, duals: reducedY)
                #expect(expanded.status.count == lp.n + lp.m && basicCount(expanded) == lp.m, "seed \(seed), \(name)")
                #expect(expanded.basic.count == lp.m && Set(expanded.basic).count == lp.m, "seed \(seed), \(name)")
                #expect(expanded.basic.allSatisfy { expanded.status[Int($0)] == .basic }, "seed \(seed), \(name)")
                let wasABasis = isFactorable(reduced, of: pre.reduced)
                #expect(wasABasis || name != "logicals", "seed \(seed)")
                #expect(isFactorable(expanded, of: lp) == wasABasis, "seed \(seed), \(name): \(wasABasis)")
                if !wasABasis { singularBases += 1 }
            }

            var withADual = 0
            for step in steps {
                guard case .forcingRow(let row, _, _) = step else { continue }
                forcingRows += 1
                if y[row] != 0 { withADual += 1 }
            }
            rowsWithADual += withADual
            if withADual > 0 { instancesWithADual += 1 }
        }
        // Nothing passes by judging nothing (measured: 359 forcing rows, 70 of them with a
        // dual that is not 0, on 36 instances; 49 reduced bases of the first columns are
        // singular; the largest gap 7.8e-15 of 1 + |c·x|, the largest violation 1.4e-14).
        #expect(forcingRows >= 300 && rowsWithADual >= 50 && instancesWithADual >= 25)
        #expect(singularBases >= 30 && singularBases <= 70)
        #expect(largestGap <= 1e-12 && largestViolation <= 1e-12)
    }

    /// A forced column on a bound that a singleton row created. x in [0, 5], y in [2, 5]:
    /// pass 1 turns `x ≥ 1` into a bound; in pass 2 `x + y ≤ 3` is forcing (L = 3) and fixes
    /// x = 1, y = 2. The original problem has no bound of x at 1: x is basic there and the
    /// singleton row's logical is the nonbasic one, while y is at its own lower bound.
    @Test func aForcedColumnOnASingletonRowsBoundIsBasic() {
        let lp = denseLP(rows: [[1, 1], [1, 0]], rl: [-inf, 1], ru: [3, inf], c: [1, 1], xl: [0, 2], xu: [5, 5])
        let pre = Presolve.run(lp, options: Self.withForcingRows)
        #expect(pre.outcome == .solved && pre.expandPrimal([]) == [1, 2])
        #expect(pre.statistics.fired(.forcingRows) == 1 && pre.statistics.fired(.singletonRows) == 1)
        #expect(pre.statistics.rowsRemoved == 2 && pre.statistics.columnsRemoved == 2 && pre.statistics.boundsTightened == 1)
        let basis = pre.expandBasis(Basis(status: [], basic: []))
        #expect(basis.status == [.basic, .atLower, .basic, .atLower] && basicCount(basis) == 2)
        // With duals: the forcing row's dual is 0 (d⁰ = c = (1, 1) on two lower bounds of a
        // row forcing at upper: both ratios are on the right side), so the singleton row
        // claims the whole reduced cost of x, 1, and carries the column.
        #expect(pre.expandBasis(Basis(status: [], basic: []), duals: []) == basis)
        #expect(pre.expandDual([]) == [0, 1])
        #expect(pre.reduceBasis(basis) == Basis(status: [], basic: []))
    }

    /// The known point of each instance, reduced and expanded: it returns to 1e-12, the
    /// forced columns with it. One kind of column is not the forcing rule's to return, and
    /// is judged apart: a column without a cost that loses all its rows once the forced
    /// columns are substituted is an empty column, and rule 4 of v0.1 puts it on a bound
    /// wherever the known point has it (another optimal point: `forcedColumnsExpandToTheirBounds`
    /// checks feasibility and the objective). Such a column must come back within its bounds.
    ///
    /// A basis goes the same way: the statuses of the forced columns and of the forcing rows
    /// are dropped, those of the kept rows come back as they were.
    @Test func aPointReducesAndExpandsBackThroughAForcingRow() {
        var wholePoints = 0
        var costFreeEmptyColumns = 0
        var forcedColumns = 0
        for planted in Self.forcingInstances {
            let lp = planted.lp
            let seed = planted.seed
            guard let (pre, steps) = Self.forcingRun(lp) else {
                Issue.record("seed \(seed): a feasible problem was not reduced")
                continue
            }
            let reducedX = pre.reducePrimal(planted.primal)
            #expect(reducedX == pre.columnOrigin.map { planted.primal[Int($0)] }, "seed \(seed)")
            let back = pre.expandPrimal(reducedX)
            var costFree = Set<Int>()
            for step in steps {
                switch step {
                case .emptyColumn(let column, _, _) where lp.c[column] == 0:
                    costFree.insert(column)
                case .forcingRow(_, _, let columns):
                    forcedColumns += columns.count
                    for forced in columns {
                        #expect(abs(back[forced.column] - planted.primal[forced.column]) <= 1e-12, "seed \(seed), column \(forced.column)")
                        #expect(!pre.columnOrigin.contains(Int32(forced.column)), "seed \(seed), column \(forced.column)")
                    }
                default:
                    break
                }
            }
            for j in 0..<lp.n where !costFree.contains(j) {
                #expect(abs(back[j] - planted.primal[j]) <= 1e-12, "seed \(seed), column \(j)")
            }
            var moved = 0
            for j in costFree {
                #expect(lp.xl[j] <= back[j] && back[j] <= lp.xu[j], "seed \(seed), column \(j)")
                if abs(back[j] - planted.primal[j]) > 1e-12 { moved += 1 }
            }
            costFreeEmptyColumns += moved
            if moved == 0 {
                wholePoints += 1
                #expect(maxAbsDifference(back, planted.primal) <= 1e-12, "seed \(seed)")
            }

            // The basis: expanded, then reduced again.
            let reduced = Self.basisOfColumns(for: pre.reduced)
            let zeroDuals = [Double](repeating: 0, count: pre.reduced.m)
            for (form, expanded) in [("statuses", pre.expandBasis(reduced)), ("duals", pre.expandBasis(reduced, duals: zeroDuals))] {
                let again = pre.reduceBasis(expanded)
                #expect(again.status.count == pre.reduced.n + pre.reduced.m, "seed \(seed), \(form)")
                #expect(Array(again.status[pre.reduced.n...]) == Array(reduced.status[pre.reduced.n...]), "seed \(seed), \(form)")
                #expect(again.basic.allSatisfy { again.status[Int($0)] == .basic }, "seed \(seed), \(form)")
            }
        }
        // The whole point returns on nearly every instance; the columns judged apart are few.
        #expect(wholePoints >= 90 && costFreeEmptyColumns <= 20 && forcedColumns >= 300)

        // By hand (the model of `aForcingRowFixesItsColumnsAndGoes`).
        let lp = denseLP(
            rows: [[1, 1, 0], [1, 2, 1]], rl: [-inf, 7], ru: [3, inf], c: [1, 10, 100], xl: [1, 2, 0], xu: [3, 5, 10])
        let alone = Presolve.run(lp, options: .init(rules: [.forcingRows]))
        #expect(alone.reducePrimal([1, 2, 4]) == [4] && alone.expandPrimal(alone.reducePrimal([1, 2, 4])) == [1, 2, 4])
        let kept = Basis(status: [.basic, .atLower], basic: [0])
        #expect(alone.reduceBasis(alone.expandBasis(kept)) == kept)
        // A basis of the original problem that has a forced column basic and the forcing
        // row's logical nonbasic (what PRE-08's exchange gives): both are dropped.
        let exchanged = Basis(status: [.basic, .atLower, .basic, .atUpper, .atLower], basic: [0, 2])
        #expect(alone.reduceBasis(exchanged) == kept)
        // A basis of the wrong size is no hint at all.
        #expect(alone.reduceBasis(Basis(status: [.basic], basic: [0])) == .allLogical(for: alone.reduced))
    }

    /// With P2 on as well. The equation `x + y = 2`, x, y in [0, 1], reaches 2 at most: P2
    /// relaxes its upper side, and what is left, `x + y ≥ 2`, is forcing at lower in the same
    /// pass. Without P2 the rule sees the equation whole and does the same.
    @Test func aForcingEquationLosesItsOtherSideToP2First() {
        let both = Presolve.Options(rules: Presolve.Options.Rules.v01.union([.redundantRows, .forcingRows]))
        let lp = denseLP(rows: [[1, 1]], rl: [2], ru: [2], c: [1, 2], xl: [0, 0], xu: [1, 1])
        for (options, relaxed) in [(both, 1), (Self.withForcingRows, 0)] {
            let pre = Presolve.run(lp, options: options)
            #expect(pre.outcome == .solved && pre.expandPrimal([]) == [1, 1], "relaxed \(relaxed)")
            #expect(pre.statistics.fired(.forcingRows) == 1 && pre.statistics.fired(.redundantRows) == relaxed)
            #expect(pre.statistics.rowsRemoved == 1 && pre.statistics.columnsRemoved == 2)
            let basis = pre.expandBasis(Basis(status: [], basic: []))
            #expect(basis.status == [.atUpper, .atUpper, .basic] && basis.basic == [2], "relaxed \(relaxed)")
            // The dual (PRE-08.2), by hand: d⁰ = c = (1, 2) on two upper bounds of a row
            // forcing at lower: ratios (1, 2), y = max(0, 1, 2) = 2 and d = (−1, 0).
            // c·x = 1 + 2 = 3 = 2·2 + (−1)·1.
            #expect(pre.expandDual([]) == [2] && pre.reduceBasis(basis) == Basis(status: [], basic: []))
            #expect(optimalityViolation(lp, x: [1, 1], y: [2]) == 0 && dualObjective(lp, [2]) == 3)
            // With that dual (PRE-08.3) the second column, which attains it, is basic and the
            // logical is nonbasic: `.fixed`, the row is an equation. With P2 on, the step of
            // the relaxed side is undone after the forcing row's and finds it so; with P2
            // off there is no such step and the forcing row's writes it.
            let exchanged = pre.expandBasis(Basis(status: [], basic: []), duals: [])
            #expect(exchanged.status == [.atUpper, .basic, .fixed] && exchanged.basic == [1], "relaxed \(relaxed)")
            #expect(pre.reduceBasis(exchanged) == Basis(status: [], basic: []))
        }
        // A row whose columns are fixed (and not substituted: `.fixedColumns` is off) meets
        // both of its bounds. Alone, P3 takes the upper side: the columns are recorded at the
        // bounds that attain L. With P2 on the row is redundant on both sides, goes whole,
        // and never reaches P3.
        let pinned = denseLP(rows: [[1, 1]], rl: [2], ru: [2], c: [-1, -1], xl: [1, 1], xu: [1, 1])
        let forced = Presolve.run(pinned, options: .init(rules: [.forcingRows]))
        #expect(forced.outcome == .solved && forced.statistics.fired(.forcingRows) == 1 && forced.expandPrimal([]) == [1, 1])
        #expect(forced.expandBasis(Basis(status: [], basic: [])).status == [.atLower, .atLower, .basic])
        // With duals: c = (−1, −1) on two lower bounds of a row taken at upper, ratios
        // (−1, −1), y = −1 from the first column of the tie; the logical of an equation.
        #expect(forced.expandDual([]) == [-1])
        #expect(forced.expandBasis(Basis(status: [], basic: []), duals: []).status == [.basic, .atLower, .fixed])
        let redundant = Presolve.run(pinned, options: .init(rules: [.redundantRows, .forcingRows]))
        #expect(redundant.statistics.fired(.forcingRows) == 0 && redundant.statistics.fired(.redundantRows) == 1)
        #expect(redundant.rowOrigin.isEmpty && redundant.columnOrigin == [0, 1])
        // Columns that are only nearly fixed leave a slack on both sides, and P3 leaves the row.
        let narrow = denseLP(rows: [[1, 1]], rl: [2e-8], ru: [2e-8], c: [-1, -1], xl: [0, 0], xu: [2e-8, 2e-8])
        #expect(Presolve.run(narrow, options: Self.withForcingRows).statistics.fired(.forcingRows) == 0)
        #expect(Presolve.run(narrow, options: both).statistics.fired(.redundantRows) == 1)
    }

    /// An entry stored as 0 says nothing about its column: `x + y + 0·z ≤ 0` forces x and y
    /// and leaves z, which only loses the row.
    @Test func aStoredZeroForcesNothing() {
        let a = SparseCSC(rows: 1, cols: 3, colStart: [0, 1, 2, 3], rowIndex: [0, 0, 0], values: [1, 1, 0])
        let lp = CompiledLP(a: a, c: [1, 1, -1], xl: [0, 0, 0], xu: [1, 1, 1], rl: [-inf], ru: [0])
        let alone = Presolve.run(lp, options: .init(rules: [.forcingRows]))
        #expect(alone.outcome == .reduced && alone.rowOrigin.isEmpty && alone.columnOrigin == [2])
        #expect(alone.statistics.rowsRemoved == 1 && alone.statistics.columnsRemoved == 2)
        #expect(alone.expandPrimal([0.5]) == [0, 0, 0.5])
        #expect(alone.expandBasis(Basis(status: [.atUpper], basic: [])).status == [.atLower, .atLower, .atUpper, .basic])
        // With the rules of v0.1, z is an empty column and goes where its cost sends it.
        let pre = Presolve.run(lp, options: Self.withForcingRows)
        #expect(pre.outcome == .solved && pre.expandPrimal([]) == [0, 0, 1])
        #expect(pre.statistics.rowsRemoved == 1 && pre.statistics.columnsRemoved == 3)
    }

    // MARK: The test of P3: rounding and nothing else, on both sides (review of PRE-08.2)

    /// A slack within σ that is a range of a column. `min −w` s.t. `x + a·w ≤ 1000 + 9e-10`,
    /// x in [1000, 2000], w in [0, 1]: L = 1000, and the slack 9e-10 is within
    /// σ = 1e-12·1000. It is also the range 9e-10/a of w: 9e-4 for a = 1e-6 (optimum −9e-4)
    /// and all of [0, 1] for a = 1e-10 (optimum −1), where fixing w = 0 gives 0. ρ is
    /// 1e-10·a·max(1, 0): the row is not forcing, and w keeps what the row leaves it.
    @Test func aSlackThatIsARangeOfAColumnForcesNothing() {
        for (a, reach) in [(1e-6, 8e-4), (1e-10, 1.0)] {
            let lp = denseLP(rows: [[1, a]], rl: [-inf], ru: [1000 + 9e-10], c: [0, -1], xl: [1000, 0], xu: [2000, 1])
            #expect(Self.forcingWorkspace(lp).forcingSide(row: 0) == nil, "a = \(a)")
            let pre = Presolve.run(lp, options: Self.withForcingRows)
            #expect(pre.outcome == .reduced && pre.rowOrigin == [0] && pre.columnOrigin == [0, 1], "a = \(a)")
            #expect(pre.statistics.fired(.forcingRows) == 0 && !pre.usedRulesBeyondV01, "a = \(a)")
            // Nothing was removed, so w still goes where the row lets it: a feasible point
            // that the fixing at w = 0 would have cut off, with a better objective than 0.
            #expect(lp.maxViolation(at: [1000, reach]) == (0, 0), "a = \(a)")
            #expect(lp.internalObjective(at: [1000, reach]) == -reach, "a = \(a)")
        }
    }

    /// The missed side takes rounding only as well. `x + y ≤ −5e-8`, x, y in [0, 1], is
    /// missed by 5e-8 at its best point, within the feasibility tolerance. Forced, it would
    /// come back with the dual of §7.2: with c = (−1, 2), d⁰ = c, ratios (−1, 2), y = −1 and
    /// d = (0, 3). The dual objective of that pair is (−1)·(−5e-8) = 5e-8, above the
    /// objective 0 of the point (0, 0) it comes with: |y|·(the miss) lies between the two,
    /// and a smaller coefficient makes |y| as large as it likes. So the row stays, and the
    /// engine judges it.
    @Test func aRowMissedByMoreThanRoundingForcesNothing() {
        let missed = denseLP(rows: [[1, 1]], rl: [-inf], ru: [-5e-8], c: [-1, 2], xl: [0, 0], xu: [1, 1])
        #expect(Self.forcingWorkspace(missed).forcingSide(row: 0) == nil)
        let kept = Presolve.run(missed, options: Self.withForcingRows)
        #expect(kept.outcome == .reduced && kept.rowOrigin == [0] && kept.columnOrigin == [0, 1])
        #expect(kept.statistics.fired(.forcingRows) == 0)
        #expect(missed.internalObjective(at: [0, 0]) == 0 && dualObjective(missed, [-1]) == 5e-8)

        // A miss of rounding size is forcing. `0.1x + 0.2y ≤ 0.3`, x, y in [1, 5]: the
        // doubles 0.1 and 0.2 sum to 2.8e-17 more than the double 0.3 (exactly halfway
        // between two doubles: the high part of L is 0.30000000000000004 and its low part
        // takes half a unit back). σ = 1e-12·0.3 and ρ = 1e-10·0.1 both let it through.
        let rounded = denseLP(rows: [[0.1, 0.2]], rl: [-inf], ru: [0.3], c: [1, 1], xl: [1, 1], xu: [5, 5])
        let workspace = Self.forcingWorkspace(rounded)
        #expect(workspace.minActivity(row: 0) == 0.1 + 0.2 && workspace.minActivity(row: 0) > 0.3)
        #expect(workspace.forcingSide(row: 0) == .upper)
        #expect(Presolve.run(rounded, options: Self.withForcingRows).expandPrimal([]) == [1, 1])
    }

    /// A slack that the high part of the activity hides. `x + 1e-14·w ≤ 1000`, x in
    /// [1000, 2000], w in [−1, 1], `min −w`: L = 1000 − 1e-14, which as a double is 1000
    /// (half a unit in the last place of 1000 is 5.7e-14) and meets the bound exactly. But
    /// the row leaves w the range [−1, 0]: the optimum is w = 0 with the objective 0, and
    /// fixing w at −1 gives 1. With the low part of the sum, d = −1e-14 against
    /// ρ = 1e-10·1e-14: not forcing.
    @Test func aSlackHiddenInTheLowPartOfTheActivityForcesNothing() {
        let lp = denseLP(rows: [[1, 1e-14]], rl: [-inf], ru: [1000], c: [0, -1], xl: [1000, -1], xu: [2000, 1])
        let workspace = Self.forcingWorkspace(lp)
        #expect(workspace.minActivity(row: 0) == 1000)                 // the high part alone meets the bound
        #expect(workspace.forcingSide(row: 0) == nil)
        let pre = Presolve.run(lp, options: Self.withForcingRows)
        #expect(pre.outcome == .reduced && pre.rowOrigin == [0] && pre.columnOrigin == [0, 1])
        #expect(pre.statistics.fired(.forcingRows) == 0)
        #expect(lp.maxViolation(at: [1000, 0]) == (0, 0) && lp.internalObjective(at: [1000, 0]) == 0)
        #expect(lp.internalObjective(at: [1000, -1]) == 1)
        // The mirror image: `−x − 1e-14·w ≥ −1000` has U = −1000 + 1e-14.
        let mirror = denseLP(rows: [[-1, -1e-14]], rl: [-1000], ru: [inf], c: [0, -1], xl: [1000, -1], xu: [2000, 1])
        let mirrored = Self.forcingWorkspace(mirror)
        #expect(mirrored.maxActivity(row: 0) == -1000 && mirrored.forcingSide(row: 0) == nil)
    }

    /// The activity bound is a sum of exact products: a product that a double rounds enters
    /// with what the double rounds away (review of the fix pass). `min −w` s.t.
    /// `0.1·x + 1e-12·w ≤ 0.30000000000000004`, x in [3, 10], w in [0, 1]. The bound is the
    /// double nearest to 0.1·3 in doubles, and so is the high part of L. But 3 times the
    /// double 0.1 is 0.30000000000000001665…, 2⁻⁵⁵ = 2.8e-17 below it (exact rational
    /// arithmetic): the row has that slack, and w may reach 2.8e-5. ρ = 1e-10·1e-12, so the
    /// row is not forcing. With rounded products L would meet the bound exactly.
    @Test func anInexactProductEntersTheActivityWithItsRemainder() {
        let lp = denseLP(rows: [[0.1, 1e-12]], rl: [-inf], ru: [0.1 * 3], c: [0, -1], xl: [3, 0], xu: [10, 1])
        let workspace = Self.forcingWorkspace(lp)
        #expect(lp.ru == [0.30000000000000004] && workspace.minActivity(row: 0) == 0.30000000000000004)
        #expect(workspace.forcingSide(row: 0) == nil)
        let pre = Presolve.run(lp, options: Self.withForcingRows)
        #expect(pre.outcome == .reduced && pre.rowOrigin == [0] && pre.columnOrigin == [0, 1])
        #expect(pre.statistics.fired(.forcingRows) == 0)
        // The mirror image has U = −0.3000000000000000166… above the bound −0.30000000000000004.
        let mirror = denseLP(rows: [[-0.1, -1e-12]], rl: [-(0.1 * 3)], ru: [inf], c: [0, -1], xl: [3, 0], xu: [10, 1])
        #expect(Self.forcingWorkspace(mirror).forcingSide(row: 0) == nil)
    }

    /// The low part of the activity enters d with its sign (review of the fix pass).
    /// `0.1x + 0.2y + 5e-7·w ≤ 0.3`, x, y in [1, 5], w in [0, 1]. In exact rational
    /// arithmetic on the doubles: L = 0.1 + 0.2 = 0.30000000000000001665…, and the double 0.3
    /// is 0.29999999999999998889…, so the row is missed by d = 2⁻⁵⁵ = 2.8e-17. The high part
    /// of L is the double 0.30000000000000004, 2⁻⁵⁴ above the bound, and its low part is
    /// −2⁻⁵⁵. ρ = 1e-10·5e-7 = 5e-17 lies between d and what the wrong sign would give,
    /// 2⁻⁵⁴ + 2⁻⁵⁵ = 8.3e-17: forcing. The mirror image tests the sign at the lower side.
    @Test func theLowPartOfTheActivityEntersWithItsSign() {
        let lp = denseLP(
            rows: [[0.1, 0.2, 5e-7]], rl: [-inf], ru: [0.3], c: [1, 1, 1], xl: [1, 1, 0], xu: [5, 5, 1])
        let workspace = Self.forcingWorkspace(lp)
        #expect(workspace.minActivity(row: 0) - 0.3 == 0x1p-54)       // the high part alone: above ρ
        #expect(workspace.forcingSide(row: 0) == .upper)
        let mirror = denseLP(
            rows: [[-0.1, -0.2, -5e-7]], rl: [-0.3], ru: [inf], c: [1, 1, 1], xl: [1, 1, 0], xu: [5, 5, 1])
        let mirrored = Self.forcingWorkspace(mirror)
        #expect(-0.3 - mirrored.maxActivity(row: 0) == 0x1p-54)
        #expect(mirrored.forcingSide(row: 0) == .lower)
    }

    /// The distance and the rounding of the bound are judged together: the true distance
    /// can be their sum (review of the fix pass). `z + 0.1x + 0.2y + 3.5e-7·w ≤ 0.3` with z
    /// fixed at 2⁻⁵⁶, x, y in [1, 5], w in [0, 1]. The row is missed by 2⁻⁵⁵ against the
    /// stored bound, as in the test before. The bound itself is 0.3 − 2⁻⁵⁶, which is not a
    /// double (a quarter of a unit in the last place of 0.3) and is stored as 0.3 again:
    /// E = 2⁻⁵⁶ = 1.4e-17. The true miss is 2⁻⁵⁵ + 2⁻⁵⁶ = 4.2e-17, and ρ = 1e-10·3.5e-7 =
    /// 3.5e-17 is above each of the two and below their sum: not forcing.
    @Test func theDistanceAndTheRoundingOfTheBoundAreJudgedTogether() {
        let lp = denseLP(
            rows: [[1, 0.1, 0.2, 3.5e-7]], rl: [-inf], ru: [0.3], c: [0, 1, 1, 1],
            xl: [0x1p-56, 1, 1, 0], xu: [0x1p-56, 5, 5, 1])
        var workspace = Self.forcingWorkspace(lp)
        #expect(workspace.fixedColumns() == nil && workspace.ru == [0.3] && workspace.ruRounding == [0x1p-56])
        #expect(workspace.minActivity(row: 0) - 0.3 == 0x1p-54)       // as before: d = 2⁻⁵⁵ with the low part
        #expect(workspace.forcingSide(row: 0) == nil)
        // Without the substituted column the same row is forcing: d = 2⁻⁵⁵ alone is below ρ.
        let alone = denseLP(
            rows: [[0.1, 0.2, 3.5e-7]], rl: [-inf], ru: [0.3], c: [1, 1, 1], xl: [1, 1, 0], xu: [5, 5, 1])
        #expect(Self.forcingWorkspace(alone).forcingSide(row: 0) == .upper)
    }

    /// A singleton row whose bound substitution has rounded derives a column bound that is
    /// widened by that rounding (review of the fix pass). `0.7·z + 1e-12·x ≥ 2.0999999999999996`
    /// with z fixed at 3, and `x + y ≤ 0`, x in [−1, 1], y in [0, 1], `min −y`. The bound is
    /// the double nearest to 0.7·3 in doubles, and the first row is left as `1e-12·x ≥ 0`.
    /// But 3 times the double 0.7 is 2⁻⁵² = 2.2e-16 more than that double (exact rational
    /// arithmetic): the row really is `1e-12·x ≥ −2.2e-16`, x ≥ −2.2e-4. With x ≥ 0 the
    /// second row would be forcing (x = y = 0), though x = −1e-5, y = 1e-5 is feasible and
    /// better.
    ///
    /// The widening is gated (§7.2 P3): only a rounding that is a range of the column by
    /// P3's own measure, E > 1e-10·|a|·max(1, |quotient|), widens. Below it the bound is the
    /// plain quotient, and an equation still fixes its column: the second half of the test.
    @Test func aSingletonRowWidensItsColumnBoundByTheRoundingOfTheRowBound() {
        let lp = denseLP(
            rows: [[0.7, 1e-12, 0], [0, 1, 1]], rl: [0.7 * 3, -inf], ru: [inf, 0], c: [0, 0, -1],
            xl: [3, -1, 0], xu: [3, 1, 1])
        #expect(lp.rl[0] == 2.0999999999999996)
        var workspace = Self.forcingWorkspace(lp)
        #expect(workspace.fixedColumns() == nil && workspace.rl[0] == 0 && workspace.rlRounding[0] == 0x1p-52)
        #expect(lp.maxViolation(at: [3, -1e-5, 1e-5]) == (0, 0) && lp.internalObjective(at: [3, -1e-5, 1e-5]) == -1e-5)
        // The bound that the true row gives is −2⁻⁵²/1e-12; the derived one is not inside it,
        // and not far outside (two roundings outward).
        let trueBound = -0x1p-52 / 1e-12
        workspace.singletonRows()
        #expect(workspace.xl[1] <= trueBound && workspace.xl[1] >= trueBound * (1 + 1e-12) && workspace.xu[1] == 1)
        #expect(workspace.forcingSide(row: 1) == nil)
        let pre = Presolve.run(lp, options: Self.withForcingRows)
        #expect(pre.outcome == .reduced && pre.rowOrigin == [1] && pre.columnOrigin == [1, 2])
        #expect(pre.statistics.fired(.forcingRows) == 0)

        // Each side and each sign of the coefficient, on the same numbers: the bound left
        // is 0 with the rounding 2⁻⁵², and the derived column bound lies outside 0 by
        // 2⁻⁵²/1e-12 or a little more.
        //
        //     0.7z + 1e-12·x ≥ p:  x ≥ −2.2e-4        0.7z + 1e-12·x ≤ p:  x ≤ +2.2e-4
        //     0.7z − 1e-12·x ≥ p:  x ≤ +2.2e-4        0.7z − 1e-12·x ≤ p:  x ≥ −2.2e-4
        for (coefficient, atLowerSide, lowerBound) in [(1e-12, true, true), (1e-12, false, false), (-1e-12, true, false), (-1e-12, false, true)] {
            let p = 0.7 * 3
            let row = denseLP(
                rows: [[0.7, coefficient]], rl: [atLowerSide ? p : -inf], ru: [atLowerSide ? inf : p], c: [0, 0],
                xl: [3, -1], xu: [3, 1])
            var side = Self.forcingWorkspace(row)
            #expect(side.fixedColumns() == nil, "\(coefficient), \(atLowerSide)")
            side.singletonRows()
            if lowerBound {
                #expect(side.xl[1] <= trueBound && side.xl[1] >= trueBound * (1 + 1e-12) && side.xu[1] == 1, "\(coefficient), \(atLowerSide)")
            } else {
                #expect(side.xu[1] >= -trueBound && side.xu[1] <= -trueBound * (1 + 1e-12) && side.xl[1] == -1, "\(coefficient), \(atLowerSide)")
            }
        }

        // The gate, from both sides. An equation `0.1·z + a·x = b` with z fixed at 3: the
        // product 0.1·3 is the double 0.30000000000000004, and 3 times the double 0.1 is
        // 2⁻⁵⁵ = 2.8e-17 below it (exact rational arithmetic), so each side of the row is
        // left with the rounding number E = 2⁻⁵⁵ whenever the subtraction is exact. It is
        // in all four cases: b = 0.30000000000000004 leaves 0, and the double 1.3 less that
        // product is 1 exactly (the two doubles have the same digits after the first).
        //
        //     a        b       left   quotient   gate 1e-10·a·max(1, |q|)    E = 2.8e-17
        //     1        1.3     1      1          1e-10                       below: x = 1
        //     3e-7     fl(.3)  0      0          3e-17                       below: x = 0
        //     2.78e-7  fl(.3)  0      0          2⁻⁵⁵                        equal: x = 0
        //     2.5e-7   fl(.3)  0      0          2.5e-17                     above: widened
        //     2.5e-7   1.3     1      4e6        1e-10                       below: x = 4e6
        //
        // The third line is the edge: 2.7755575615628914e-7 is the double whose product
        // with the double 1e-10 rounds to 2⁻⁵⁵ exactly (and the double below it gives less).
        // E equal to the gate is not above it.
        //
        // Below the gate the column is fixed at the plain quotient, and the run returns that
        // value. (Widened whatever E is, the two bounds of an equation differ and the column
        // is a range of four ulps.) The true values are 1 + 2⁻⁵⁵, 2⁻⁵⁵/3e-7 = 9.3e-11 and
        // 4e6·(1 + 2⁻⁵⁵): each within 1e-10·max(1, |q|).
        let product = 0.1 * 3
        #expect(product == 0.30000000000000004 && 1.3 - product == 1 && 1.0 / 2.5e-7 == 4_000_000)
        let edge = 2.7755575615628914e-07
        #expect(PresolveWorkspace.forcingRangeRatio * edge == 0x1p-55)
        #expect(PresolveWorkspace.forcingRangeRatio * edge.nextDown < 0x1p-55)
        let fixedCases: [(a: Double, b: Double, left: Double, value: Double)] = [
            (1, 1.3, 1, 1), (3e-7, product, 0, 0), (edge, product, 0, 0), (2.5e-7, 1.3, 1, 4_000_000),
        ]
        for (a, b, left, value) in fixedCases {
            let equation = denseLP(rows: [[0.1, a]], rl: [b], ru: [b], c: [0, 1], xl: [3, -1e7], xu: [3, 1e7])
            var gated = Self.forcingWorkspace(equation)
            #expect(gated.fixedColumns() == nil && gated.rl == [left] && gated.ru == [left], "a = \(a), b = \(b)")
            #expect(gated.rlRounding == [0x1p-55] && gated.ruRounding == [0x1p-55], "a = \(a), b = \(b)")
            gated.singletonRows()
            #expect(gated.xl[1] == value && gated.xu[1] == value, "a = \(a), b = \(b)")
            let solved = Presolve.run(equation, options: .init(rules: .v01))
            #expect(solved.outcome == .solved && solved.expandPrimal([]) == [3, value], "a = \(a), b = \(b)")
        }
        // Just above the gate: both sides of the equation are widened, each rounded
        // outward. E/a = 2⁻⁵⁵/2.5e-7 = 1.11e-10, where the true x is; the bounds lie strictly
        // outside ∓E/a as doubles (so not inside the true bound) and within two roundings.
        let above = denseLP(rows: [[0.1, 2.5e-7]], rl: [product], ru: [product], c: [0, 1], xl: [3, -1e7], xu: [3, 1e7])
        var widened = Self.forcingWorkspace(above)
        #expect(widened.fixedColumns() == nil && widened.rl == [0] && widened.ru == [0])
        #expect(widened.rlRounding == [0x1p-55] && widened.ruRounding == [0x1p-55])
        widened.singletonRows()
        let range = 0x1p-55 / 2.5e-7
        #expect(widened.xl[1] < -range && widened.xl[1] >= -range * (1 + 1e-12))
        #expect(widened.xu[1] > range && widened.xu[1] <= range * (1 + 1e-12))
        // In the whole run x is not a fixed column. With its row gone it is an empty one,
        // and its cost 1 sends it to the lower bound it now has, not to 0.
        let ranged = Presolve.run(above, options: .init(rules: .v01))
        #expect(ranged.outcome == .solved && ranged.expandPrimal([]) == [3, widened.xl[1]])
        // The same coefficient turned round: the sides change places, the bounds do not.
        let turned = denseLP(rows: [[0.1, -2.5e-7]], rl: [product], ru: [product], c: [0, 1], xl: [3, -1e7], xu: [3, 1e7])
        var mirrored = Self.forcingWorkspace(turned)
        #expect(mirrored.fixedColumns() == nil)
        mirrored.singletonRows()
        #expect(mirrored.xl[1] == widened.xl[1] && mirrored.xu[1] == widened.xu[1])
        // One double below the edge of the table the gate is below E: a range again, of
        // E/a = 1e-10 on each side of 0.
        let below = denseLP(rows: [[0.1, edge.nextDown]], rl: [product], ru: [product], c: [0, 1], xl: [3, -1e7], xu: [3, 1e7])
        var belowEdge = Self.forcingWorkspace(below)
        #expect(belowEdge.fixedColumns() == nil && belowEdge.rlRounding == [0x1p-55] && belowEdge.ruRounding == [0x1p-55])
        belowEdge.singletonRows()
        #expect(belowEdge.xl[1] < -1e-10 && belowEdge.xl[1] > -1.001e-10 && belowEdge.xu[1] > 1e-10 && belowEdge.xu[1] < 1.001e-10)

        // With nothing rounded the quotient is the plain one: `2z + 4x ≥ 7` with z fixed at 3
        // is `4x ≥ 1`, x ≥ 0.25.
        let exact = denseLP(rows: [[2, 4]], rl: [7], ru: [inf], c: [0, 0], xl: [3, -1], xu: [3, 1])
        var exactWorkspace = Self.forcingWorkspace(exact)
        #expect(exactWorkspace.fixedColumns() == nil && exactWorkspace.rlRounding == [0])
        exactWorkspace.singletonRows()
        #expect(exactWorkspace.xl[1] == 0.25 && exactWorkspace.xu[1] == 1)
    }

    /// The edges of the gate of a singleton row (review of PRE-08.3), on the function that
    /// has the arithmetic: `singletonBound(b, rounding: E, side:, coefficient: a)` is what
    /// the side b of a row, known to within E, says about the one column left in the row.
    /// By hand: the ratio is the double 1e-10, and its products with powers of two are exact.
    @Test func theGateOfASingletonRowHoldsAtItsEdges() {
        let ratio = PresolveWorkspace.forcingRangeRatio
        func bound(_ b: Double, _ rounding: Double, _ side: PresolveWorkspace.RowSide, _ a: Double) -> Double {
            PresolveWorkspace.singletonBound(b, rounding: rounding, side: side, coefficient: a)
        }
        #expect(ratio == 1e-10)
        // E equal to the gate is not above it: the plain quotient. b = 0 over a = ±1 has
        // the gate 1e-10·(1·max(1, 0)) = 1e-10; b = 8 over a = ±4 (quotient ±2) has
        // 1e-10·(4·2) = 8e-10.
        for side in [PresolveWorkspace.RowSide.lower, .upper] {
            #expect(bound(0, ratio, side, 1) == 0 && bound(0, ratio, side, -1) == 0, "\(side)")
            #expect(bound(8, 8 * ratio, side, 4) == 2 && bound(8, 8 * ratio, side, -4) == -2, "\(side)")
        }
        // One unit in the last place of E more, and the side is widened, outward: beyond
        // E/|a| from the plain quotient (strictly, as doubles), and not far beyond.
        let above = ratio.nextUp
        #expect(bound(0, above, .lower, 1) < -ratio && bound(0, above, .lower, 1) > -1.001e-10)
        #expect(bound(0, above, .upper, 1) > ratio && bound(0, above, .upper, 1) < 1.001e-10)
        // b = 8 over a = 4: E/|a| = 2e-10 on either side of 2. Over −4 the sides change
        // places: the lower side of the row bounds the column from above.
        let more = (8 * ratio).nextUp
        #expect(bound(8, more, .lower, 4) < 2 - 2e-10 && bound(8, more, .lower, 4) > 2 - 2.001e-10)
        #expect(bound(8, more, .upper, 4) > 2 + 2e-10 && bound(8, more, .upper, 4) < 2 + 2.001e-10)
        #expect(bound(8, more, .lower, -4) > -2 + 2e-10 && bound(8, more, .lower, -4) < -2 + 2.001e-10)
        #expect(bound(8, more, .upper, -4) < -2 - 2e-10 && bound(8, more, .upper, -4) > -2 - 2.001e-10)

        // Both outward roundings are needed. Here b − E is just above 1 and rounds 0.46 of
        // its last place inward, which is 0.93 of the last place of the quotient, just below
        // 1; then the quotient rounds inward as well. By exact rational arithmetic (Python
        // `fractions`) the true bound (b − E)/a lies between the double 0.9999996421685325
        // and the next one, 0.9999996421685327. With the difference not rounded outward the
        // result is that next one: inside the true bound.
        let b = 1.0000001190719527
        let known = 1.3978976785462329e-09
        let a = 1.0000004755056926
        #expect(known > ratio * (a * (b / a)))
        #expect(bound(b, known, .lower, a) <= 0.9999996421685325 && bound(b, known, .lower, a) > 0.999999642168532)
        #expect(bound(-b, known, .upper, a) >= -0.9999996421685325 && bound(-b, known, .upper, a) < -0.999999642168532)
        // That triple pins the rounding of the difference only: there the quotient may be
        // left as it rounds. This one pins the quotient's (review of PRE-08.4). Exactly
        // (Python `fractions`), (b − E)/a lies strictly between the consecutive doubles
        // 1.2732065067792095 and 1.2732065067792098, and the quotient of the difference
        // rounded outward rounds to the upper of the two: inside the true bound, unless it
        // is rounded outward as well. The gate is 1e-10·(a·(b/a)) = 1.0000000005e-10.
        let b2 = 1.0000000005253213
        let known2 = 8.019090366319243e-10
        let a2 = 0.7854185431812477
        #expect(known2 > ratio * (a2 * (b2 / a2)) && (1.2732065067792095).nextUp == 1.2732065067792098)
        #expect(bound(b2, known2, .lower, a2) <= 1.2732065067792095 && bound(b2, known2, .lower, a2) > 1.273206506779209)
        #expect(bound(-b2, known2, .upper, a2) >= -1.2732065067792095 && bound(-b2, known2, .upper, a2) < -1.273206506779209)

        // The order of the gate's product (review of PRE-08.4): the ratio times
        // (|a|·max(1, |quotient|)), a number of the row's size. a = 2.96e-314 is subnormal
        // (a multiple of 4.94e-324, the least double); b = a·1e300 = 2.96e-14, and b/a is
        // 1e300 exactly. 1e-10·a = 2.96e-324 lies between 0 and the least double and
        // rounds to that, 1.67 times too large: taken first it made the gate
        // 4.94e-324·1e300 = 4.94e-24, and E = 4e-24, which is above the gate
        // 1e-10·2.96e-14 = 2.96e-24 of §7.2, got the plain quotient. Widened, the side moves
        // by E/b = 1.35e-10 of itself, outward on each side and for each sign. (Exactly,
        // (b ∓ E)/a = 9.99999999864865e299 and 1.0000000001351352e300.)
        let below = 2.96e-314
        let scaled = below * 1e300
        let within = 4e-24
        #expect(scaled == 2.9600000000511884e-14 && scaled / below == 1e300 && ratio * below == .leastNonzeroMagnitude)
        #expect(ratio * below * 1e300 == 4.940656458412466e-24 && ratio * (below * 1e300) == 2.9600000000511884e-24)
        #expect(bound(scaled, within, .lower, below) < 1e300 * (1 - 1.3e-10) && bound(scaled, within, .lower, below) > 1e300 * (1 - 1.4e-10))
        #expect(bound(scaled, within, .upper, below) > 1e300 * (1 + 1.3e-10) && bound(scaled, within, .upper, below) < 1e300 * (1 + 1.4e-10))
        #expect(bound(scaled, within, .lower, -below) > -1e300 * (1 - 1.3e-10) && bound(scaled, within, .lower, -below) < -1e300 * (1 - 1.4e-10))
        #expect(bound(scaled, within, .upper, -below) < -1e300 * (1 + 1.3e-10) && bound(scaled, within, .upper, -below) > -1e300 * (1 + 1.4e-10))
        // An E at that gate is not above it.
        #expect(bound(scaled, ratio * scaled, .lower, below) == 1e300 && bound(scaled, ratio * scaled, .upper, below) == 1e300)

        // E = +∞, "not known", beside a finite side: no bound from that side, whichever way
        // the coefficient turns it. (`substitute` leaves no such pair: where it sets +∞ the
        // side is not finite either. The function does not rely on that.)
        #expect(bound(1, .infinity, .lower, 2) == -.infinity && bound(1, .infinity, .upper, 2) == .infinity)
        #expect(bound(1, .infinity, .lower, -2) == .infinity && bound(1, .infinity, .upper, -2) == -.infinity)
        // A side at its infinity has nothing to widen, whatever its number is.
        #expect(bound(-.infinity, .infinity, .lower, 2) == -.infinity && bound(.infinity, .infinity, .upper, 2) == .infinity)
        #expect(bound(-.infinity, 0x1p-55, .lower, -2) == .infinity && bound(.infinity, 0x1p-55, .upper, -2) == -.infinity)

        // A quotient that overflows (review of PRE-08.3). b = 1e-5 over a = 1e-320 is +∞:
        // no double satisfies the row. The gate as a product is ∞ there, which no E is
        // above (and with 1e-10·1e-320 = 0 first it was 0·∞, a NaN that every E is "above":
        // widened, the +∞ was rounded outward to the finite 1.8e308). The measure stands for
        // 1e-10·|b| = 1e-15, and E = 2⁻⁵⁵ = 2.8e-17 is below it: the plain quotient, on each
        // side and for each sign.
        let subnormal = 1e-320
        #expect(ratio * subnormal == 0 && 1e-5 / subnormal == .infinity && subnormal * (1e-5 / subnormal) == .infinity)
        #expect(bound(1e-5, 0x1p-55, .lower, subnormal) == .infinity && bound(-1e-5, 0x1p-55, .upper, subnormal) == -.infinity)
        #expect(bound(1e-5, 0x1p-55, .lower, -subnormal) == -.infinity && bound(-1e-5, 0x1p-55, .upper, -subnormal) == .infinity)
        // The same for a quotient that overflows over a coefficient that is not subnormal:
        // b = 1e300 over 1e-10, with the measure 1e-10·1e300 = 1e290 far above E = 1.
        #expect(bound(1e300, 1, .lower, 1e-10) == .infinity && bound(-1e300, 1, .upper, 1e-10) == -.infinity)
        // An E that is a range of such a side widens it like any other. b = 1/8 known to
        // within 1/4: the row may say a·x ≥ −1/8, which every x in reach satisfies. No bound.
        #expect(bound(0.125, 0.25, .lower, subnormal) == -.infinity && bound(-0.125, 0.25, .upper, subnormal) == .infinity)
        // b = 1 known to within 1/4: a·x ≥ 3/4 at least, x ≥ 7.5e319. No double says that;
        // rounded outward, the bound is the largest finite one, which is true.
        #expect(bound(1, 0.25, .lower, subnormal) == .greatestFiniteMagnitude)
        #expect(bound(-1, 0.25, .upper, subnormal) == -.greatestFiniteMagnitude)

        // Through the rule. `0.1·z + 1e-320·x ≥ 1.3` with z fixed at 3 leaves 1 with
        // E = 2⁻⁵⁵ (the product 0.1·3 of the test before); `−0.1·z + 1e-320·x ≤ −1.3` leaves
        // −1. The side that is not there gives its own infinity.
        let lowerRow = denseLP(rows: [[0.1, subnormal]], rl: [1.3], ru: [inf], c: [0, 0], xl: [3, -1], xu: [3, 1])
        var lower = Self.forcingWorkspace(lowerRow)
        #expect(lower.fixedColumns() == nil && lower.rl == [1] && lower.rlRounding == [0x1p-55])
        #expect(lower.singletonBounds(row: 0, coefficient: subnormal) == (.infinity, .infinity))
        let upperRow = denseLP(rows: [[-0.1, subnormal]], rl: [-inf], ru: [-1.3], c: [0, 0], xl: [3, -1], xu: [3, 1])
        var upper = Self.forcingWorkspace(upperRow)
        #expect(upper.fixedColumns() == nil && upper.ru == [-1] && upper.ruRounding == [0x1p-55])
        #expect(upper.singletonBounds(row: 0, coefficient: subnormal) == (-.infinity, -.infinity))
    }

    /// A row bound that substitution has rounded. `3z + x + 1e-18·w ≤ 0.30000000000000004`
    /// with z fixed at 0.1, x and w in [0, 1], `min −w`. In doubles 3·0.1 is
    /// 0.30000000000000004 too, so the stored bound becomes 0 and L = 0 meets it exactly.
    /// But the product was rounded up: the doubles say 3·0.1 = 0.3000000000000000167, the
    /// row really is `x + 1e-18·w ≤ 2.8e-17`, and w can go all the way to 1. The workspace
    /// has kept what the product rounded away: in exact rational arithmetic (Python's
    /// `fractions`) 3 times the double 0.1, less the double 0.30000000000000004, is −2⁻⁵⁵,
    /// and the difference of the two equal doubles is exact. E = 2⁻⁵⁵ = 2.8e-17 is far above
    /// ρ = 1e-10·1e-18: the test cannot see at the size it judges, and the row is not forcing.
    @Test func aBoundRoundedBySubstitutionForcesNothingBelowItsRounding() {
        let lp = denseLP(
            rows: [[3, 1, 1e-18]], rl: [-inf], ru: [0.1 + 0.2], c: [0, 0, -1], xl: [0.1, 0, 0], xu: [0.1, 1, 1])
        var workspace = Self.forcingWorkspace(lp)
        #expect(workspace.fixedColumns() == nil && workspace.ru == [0] && workspace.rowShift == [0.1 + 0.2])
        #expect(workspace.minActivity(row: 0) == 0)                    // L meets the stored bound exactly
        #expect(workspace.ruRounding == [0x1p-55] && workspace.rlRounding == [0])   // rl is −∞: nothing to round
        #expect(workspace.forcingBoundRounding(row: 0, atMinimum: true) == 0x1p-55)
        #expect(workspace.forcingSide(row: 0) == nil)
        workspace.forcingRows()
        #expect(workspace.rowActive == [true] && workspace.columnActive == [false, true, true])

        // The same shape in small integers: `3z + x + w ≤ 6` with z fixed at 2 is
        // `x + w ≤ 0`. Nothing is rounded, E = 0: forcing.
        let exact = denseLP(rows: [[3, 1, 1]], rl: [-inf], ru: [6], c: [0, 0, -1], xl: [2, 0, 0], xu: [2, 1, 1])
        var exactWorkspace = Self.forcingWorkspace(exact)
        #expect(exactWorkspace.fixedColumns() == nil && exactWorkspace.ru == [0] && exactWorkspace.rowShift == [6])
        #expect(exactWorkspace.ruRounding == [0] && exactWorkspace.forcingSide(row: 0) == .upper)

        // The rounding of the difference, with an exact product. `z + x + 1e-18·w ≤ 1` with z
        // fixed at −2⁻⁶⁰, x in [1, 2], w in [0, 1], `min −w`: the row is
        // `x + 1e-18·w ≤ 1 + 2⁻⁶⁰`, and w can reach 2⁻⁶⁰/1e-18 = 0.87 with x = 1. But
        // 1 + 2⁻⁶⁰ is not a double: the stored bound is 1, which L = 1 meets exactly. What
        // the difference rounded away is 2⁻⁶⁰ = 8.7e-19, again far above ρ = 1e-28.
        let difference = denseLP(
            rows: [[1, 1, 1e-18]], rl: [-inf], ru: [1], c: [0, 0, -1], xl: [-0x1p-60, 1, 0], xu: [-0x1p-60, 2, 1])
        var differenceWorkspace = Self.forcingWorkspace(difference)
        #expect(differenceWorkspace.fixedColumns() == nil && differenceWorkspace.ru == [1])
        #expect(differenceWorkspace.minActivity(row: 0) == 1 && differenceWorkspace.ruRounding == [0x1p-60])
        #expect(differenceWorkspace.forcingSide(row: 0) == nil)
        #expect(difference.maxViolation(at: [-0x1p-60, 1, 0.5]) == (0, 0))
    }

    /// A knapsack row of large integers whose capacity is used up. `300000·z + x + y ≤ 300000`
    /// with z fixed at 1, x and y in [0, 1]: the product 300000·1 and the difference
    /// 300000 − 300000 are exact, the row is `x + y ≤ 0`, and nothing was rounded: E = 0 and
    /// the row is forcing, with ρ = 1e-10·1. (A worst-case E, substitutions × ulp(1) ×
    /// magnitude, is 2·2.2e-16·6e5 = 2.7e-10 here and refused the row.) The same with three
    /// substituted columns of 1e7 each.
    @Test func aKnapsackRowOfLargeIntegersIsForcingAfterSubstitution() {
        let one = denseLP(
            rows: [[300_000, 1, 1]], rl: [-inf], ru: [300_000], c: [1, -1, -1], xl: [1, 0, 0], xu: [1, 1, 1])
        var workspace = Self.forcingWorkspace(one)
        #expect(workspace.fixedColumns() == nil && workspace.ru == [0] && workspace.rowShift == [300_000])
        #expect(workspace.forcingBoundRounding(row: 0, atMinimum: true) == 0)
        #expect(workspace.forcingSide(row: 0) == .upper)
        let pre = Presolve.run(one, options: Self.withForcingRows)
        #expect(pre.outcome == .solved && pre.statistics.fired(.forcingRows) == 1 && pre.expandPrimal([]) == [1, 0, 0])

        let three = denseLP(
            rows: [[1e7, 1e7, 1e7, 1, 1]], rl: [-inf], ru: [3e7], c: [1, 1, 1, -1, -1],
            xl: [1, 1, 1, 0, 0], xu: [1, 1, 1, 1, 1])
        var threeWorkspace = Self.forcingWorkspace(three)
        #expect(threeWorkspace.fixedColumns() == nil && threeWorkspace.ru == [0] && threeWorkspace.rowShift == [3e7])
        #expect(threeWorkspace.forcingBoundRounding(row: 0, atMinimum: true) == 0)
        #expect(threeWorkspace.forcingSide(row: 0) == .upper)
        let solved = Presolve.run(three, options: Self.withForcingRows)
        #expect(
            solved.outcome == .solved && solved.statistics.fired(.forcingRows) == 1
                && solved.expandPrimal([]) == [1, 1, 1, 0, 0])
    }

    /// `substitute(row:coefficient:value:)`, the one place where a fixed column's product
    /// leaves the bounds of a row: what it does to the bounds, to `rowShift` and to the
    /// count, and what it keeps of the rounding, one case for each branch. The expected
    /// remainders are from exact rational arithmetic on the doubles (Python's `fractions`),
    /// not from the method.
    @Test func aSubstitutedEntryLeavesItsRoundingInTheRowBounds() {
        // Six rows over nine columns of ones (the method does not read the matrix: it is
        // given the coefficient), so that every row can lose nine entries.
        let n = 9
        let huge = 1.7e308
        let lp = denseLP(
            rows: [[Double]](repeating: [Double](repeating: 1, count: n), count: 6),
            rl: [2, -inf, 1, 0, -3, -huge], ru: [10, 10, 1, 0.5, 3, huge],
            c: [Double](repeating: 0, count: n), xl: [Double](repeating: 0, count: n),
            xu: [Double](repeating: 1, count: n))
        var workspace = Self.forcingWorkspace(lp)
        // A workspace starts with nothing rounded.
        #expect(workspace.rlRounding == [0, 0, 0, 0, 0, 0] && workspace.ruRounding == [0, 0, 0, 0, 0, 0])

        // Row 0, `2 ≤ … ≤ 10`, the entry 3 at the value 2: dyadic data, both sides finite.
        workspace.substitute(row: 0, coefficient: 3, value: 2)
        #expect(workspace.rl[0] == -4 && workspace.ru[0] == 4 && workspace.rowShift[0] == 6 && workspace.rowCount[0] == 8)
        #expect(workspace.rlRounding[0] == 0 && workspace.ruRounding[0] == 0)

        // Row 1, `… ≤ 10` with no lower side, the entry 0.1 at the value 3: a product and a
        // difference that both round.
        //
        //     the double 0.1 times 3 is 0.30000000000000001665…, p = 0.30000000000000004: off by 2⁻⁵⁵
        //     10 − p is 9.69999999999999995559…, stored as the double 9.7 = 9.69999999999999928945…: off by 3·2⁻⁵²
        //
        // 2⁻⁵⁵ enters exactly; the sum with 3·2⁻⁵² = 24·2⁻⁵⁵ is 25·2⁻⁵⁵, rounded up. The
        // side at −∞ stays and has nothing rounded.
        workspace.substitute(row: 1, coefficient: 0.1, value: 3)
        #expect(workspace.rl[1] == -inf && workspace.rlRounding[1] == 0)
        #expect(workspace.ru[1] == 9.7 && workspace.ruRounding[1] == (25 * 0x1p-55).nextUp)
        #expect(workspace.rowShift[1] == 0.30000000000000004 && workspace.rowCount[1] == 8)
        // An exact entry after it adds nothing: the doubles 9.7 and 9.2 differ by ½ exactly.
        workspace.substitute(row: 1, coefficient: 1, value: 0.5)
        #expect(workspace.ru[1] == 9.2 && workspace.ruRounding[1] == (25 * 0x1p-55).nextUp && workspace.rowCount[1] == 7)

        // Row 2, the equation `… = 1`, the entry 1 at the value 2⁻⁶⁰, twice: the products
        // are exact, and 1 − 2⁻⁶⁰ lies between the doubles 1 − 2⁻⁵³ and 1, nearer to 1.
        // Each difference is off by 2⁻⁶⁰, on both sides; the second sum, 2⁻⁵⁹, is rounded up.
        workspace.substitute(row: 2, coefficient: 1, value: 0x1p-60)
        #expect(workspace.rl[2] == 1 && workspace.ru[2] == 1)
        #expect(workspace.rlRounding[2] == 0x1p-60 && workspace.ruRounding[2] == 0x1p-60)
        workspace.substitute(row: 2, coefficient: 1, value: 0x1p-60)
        #expect(workspace.rl[2] == 1 && workspace.ru[2] == 1 && workspace.rowShift[2] == 0x1p-59)
        #expect(workspace.rlRounding[2] == (0x1p-59).nextUp && workspace.ruRounding[2] == (0x1p-59).nextUp)

        // Row 3, `0 ≤ … ≤ 0.5`, the entry 0.1 at the value 3: the product is off by 2⁻⁵⁵ as
        // in row 1, and both differences are exact (0 − p; ½ − p, of two doubles within a
        // factor 2 of each other).
        workspace.substitute(row: 3, coefficient: 0.1, value: 3)
        #expect(workspace.rl[3] == -0.30000000000000004 && workspace.ru[3] == 0.19999999999999996)
        #expect(workspace.rlRounding[3] == 0x1p-55 && workspace.ruRounding[3] == 0x1p-55)

        // Per row and per side: every number is where its substitution was, and rows 4 and 5
        // were not touched.
        #expect(workspace.rlRounding == [0, 0, (0x1p-59).nextUp, 0x1p-55, 0, 0])
        #expect(workspace.ruRounding == [0, (25 * 0x1p-55).nextUp, (0x1p-59).nextUp, 0x1p-55, 0, 0])
        #expect(workspace.rowCount == [8, 7, 7, 8, 9, 9] && workspace.rowShift[4] == 0 && workspace.rl[4] == -3)

        // What is not finite never puts a NaN into the two arrays.
        //
        // A product that overflows (1e400): the bounds get what the arithmetic gives, and
        // both numbers are +∞ and stay there.
        workspace.substitute(row: 4, coefficient: 1e200, value: 1e200)
        #expect(workspace.rl[4] == -inf && workspace.ru[4] == -inf)
        #expect(workspace.rlRounding[4] == inf && workspace.ruRounding[4] == inf)
        workspace.substitute(row: 4, coefficient: 0.1, value: 3)
        #expect(workspace.rlRounding[4] == inf && workspace.ruRounding[4] == inf)
        // A difference that overflows, on its side only: −1.7e308 − 1e308 is below every
        // double; 1.7e308 − 1e308 is exact (two doubles within a factor 2).
        workspace.substitute(row: 5, coefficient: 1, value: 1e308)
        #expect(workspace.rl[5] == -inf && workspace.rlRounding[5] == inf)
        #expect(workspace.ru[5] == huge - 1e308 && workspace.ruRounding[5] == 0)
        // 0·∞ is not a number: nor are the bounds then, and the two numbers say "not known".
        workspace.substitute(row: 3, coefficient: 0, value: inf)
        #expect(workspace.rl[3].isNaN && workspace.ru[3].isNaN)
        #expect(workspace.rlRounding[3] == inf && workspace.ruRounding[3] == inf)
        #expect(workspace.rlRounding.allSatisfy { !$0.isNaN } && workspace.ruRounding.allSatisfy { !$0.isNaN })

        // A product that underflows: 1e-200·1e-200 is 1e-400, below every double. p = 0 and
        // the bounds do not move; the remainder FMA returns is 0 too, and the least positive
        // double stands for it. A coefficient or a value of 0 is an exact 0: nothing.
        var small = Self.forcingWorkspace(lp)
        small.substitute(row: 0, coefficient: 1e-200, value: 1e-200)
        #expect(small.rl[0] == 2 && small.ru[0] == 10 && small.rowShift[0] == 0 && small.rowCount[0] == 8)
        #expect(small.rlRounding[0] == .leastNonzeroMagnitude && small.ruRounding[0] == .leastNonzeroMagnitude)
        small.substitute(row: 3, coefficient: 0, value: 5)
        small.substitute(row: 3, coefficient: 5, value: 0)
        #expect(small.rl[3] == 0 && small.ru[3] == 0.5 && small.rlRounding[3] == 0 && small.ruRounding[3] == 0)
        #expect(small.rowCount[3] == 7)

        // The bounds, `rowShift` and the count are, bit for bit, what the two rules computed
        // inline before the method existed (`rl −= a·v`, `ru −= a·v`, `rowShift += |a·v|`,
        // one entry less), whatever the entry.
        let entries: [(coefficient: Double, value: Double)] = [
            (3, 2), (0.1, 3), (1, 0x1p-60), (-7.3, 0.41), (1e8, -1e8), (0, 5), (1e-200, 1e-200), (1e200, 1e200), (0.1, 3),
        ]
        for row in 0..<lp.m {
            var fresh = Self.forcingWorkspace(lp)
            var lower = lp.rl[row]
            var upper = lp.ru[row]
            var shift = 0.0
            for (k, entry) in entries.enumerated() {
                fresh.substitute(row: row, coefficient: entry.coefficient, value: entry.value)
                let product = entry.coefficient * entry.value
                lower -= product
                upper -= product
                shift += abs(product)
                #expect(fresh.rl[row].bitPattern == lower.bitPattern && fresh.ru[row].bitPattern == upper.bitPattern, "row \(row), entry \(k)")
                #expect(fresh.rowShift[row] == shift && fresh.rowCount[row] == n - 1 - k, "row \(row), entry \(k)")
                #expect(!fresh.rlRounding[row].isNaN && !fresh.ruRounding[row].isNaN, "row \(row), entry \(k)")
            }
        }
    }

    /// A row that is forcing exactly is forcing at any scale, and one unit in the last place
    /// is not rounding where it is a range of a column. `1e-8·x + 1e8·y ≤ 3e8`, x in [0, 1],
    /// y in [3, 4]: L = 0 + 3e8, d = 0, nothing was substituted. With the bound one unit in
    /// the last place higher the slack is 6e-8: within σ = 1e-12·3e8, and six times the
    /// whole range of x (6e-8 / 1e-8); ρ = 1e-10·1e-8.
    @Test func anExactlyForcingRowIsForcingAtAnyScale() {
        let lp = denseLP(rows: [[1e-8, 1e8]], rl: [-inf], ru: [3e8], c: [1, 1], xl: [0, 3], xu: [1, 4])
        #expect(Self.forcingWorkspace(lp).forcingSide(row: 0) == .upper)
        let pre = Presolve.run(lp, options: .init(rules: [.forcingRows]))
        #expect(pre.outcome == .solved && pre.expandPrimal([]) == [0, 3])
        let mirror = denseLP(rows: [[-1e-8, -1e8]], rl: [-3e8], ru: [inf], c: [1, 1], xl: [0, 3], xu: [1, 4])
        #expect(Self.forcingWorkspace(mirror).forcingSide(row: 0) == .lower)

        let slack = denseLP(rows: [[1e-8, 1e8]], rl: [-inf], ru: [(3e8).nextUp], c: [1, 1], xl: [0, 3], xu: [1, 4])
        #expect(Self.forcingWorkspace(slack).forcingSide(row: 0) == nil)
        #expect(slack.maxViolation(at: [1, 3]) == (0, 0))              // x = 1 is feasible: 1e-8 ≤ 6e-8
    }

    // MARK: Forcing rows: duals and basis (PRE-08)

    /// d⁰_j, the reduced cost of a forced column before the forcing row has a dual.
    ///
    ///     row 0:   2x − 3y +  z ≤ −6        x in [0, 4], y in [0, 2], z in [0, 3]
    ///     row 1:   4x      − 5z ≥  0        min 7x − 2y + 3z
    ///
    /// Row 0 takes −6 at least (x = 0, y = 2, z = 0): it is forcing at upper, and the rule
    /// alone removes it with all three columns. Row 1 stays, without a column and tight at
    /// its lower side; say its dual in the reduced problem is ½ (≥ 0, as on a lower side).
    /// When the forcing step is undone the walk holds y = (0, ½).
    ///
    /// Every expected number is worked out by hand from the entries above with
    /// d⁰_j = c_j − Σ_{k≠i} a_kj·y_k; none is the output of the function. All of them are
    /// multiples of ½, the arithmetic is exact, and `==` is the comparison.
    ///
    ///     without row 0, y₁ = ½:      x: 7 − 4·½ = 5         y: −2 (no other row)       z: 3 − (−5)·½ = 5.5
    ///     without row 1, y₀ = −10:    x: 7 − 2·(−10) = 27    y: −2 − (−3)·(−10) = −32   z: 3 − 1·(−10) = 13
    ///     the whole d at (−10, ½):    x: 7 + 20 − 2 = 25     y: −2 − 30 = −32           z: 3 + 10 + 2.5 = 15.5
    ///     a ray (no cost), y₁ = ½:    x: −4·½ = −2           y: 0                       z: −(−5)·½ = 2.5
    @Test func theReducedCostBeforeTheRowHasADual() {
        let lp = denseLP(
            rows: [[2, -3, 1], [4, 0, -5]], rl: [-inf, 0], ru: [-6, inf], c: [7, -2, 3], xl: [0, 0, 0], xu: [4, 2, 3])
        let pre = Presolve.run(lp, options: .init(rules: [.forcingRows]))
        // The situation described: row 0 went with the three columns, row 1 stays.
        #expect(pre.outcome == .reduced && pre.rowOrigin == [1] && pre.columnOrigin.isEmpty)
        #expect(pre.statistics.fired(.forcingRows) == 1 && pre.expandPrimal([]) == [0, 2, 0])

        func withoutRow(_ row: Int, _ y: [Double], objective: Bool = true) -> [Double] {
            (0..<3).map { pre.reducedCostWithoutRow(column: $0, row: row, y: y, objective: objective) }
        }
        // The walk's vector when the step of row 0 is undone: row 1 has its dual, row 0 has 0.
        let soFar: [Double] = [0, 0.5]
        #expect(withoutRow(0, soFar) == [5, -2, 5.5])
        // Row 0's own entry is not read: a dual there changes nothing …
        let withADual: [Double] = [-10, 0.5]
        #expect(withoutRow(0, withADual) == [5, -2, 5.5])
        // … though the function is not blind to that entry: leaving out row 1 instead, it
        // reads y₀ alone, with the sign of each coefficient. (y is not in row 1: its d⁰
        // without row 1 is its whole reduced cost.)
        #expect(withoutRow(1, withADual) == [27, -32, 13])
        // d_j = d⁰_j − a_ij·y_i, in the convention of `reducedCosts(forDuals:)`.
        let d = lp.reducedCosts(forDuals: withADual)
        #expect(Array(d[0..<3]) == [25, -32, 15.5])
        let rowZero: [Double] = [2, -3, 1]
        let rowOne: [Double] = [4, 0, -5]
        for j in 0..<3 {
            #expect(withoutRow(0, withADual)[j] - rowZero[j] * withADual[0] == d[j], "column \(j)")
            #expect(withoutRow(1, withADual)[j] - rowOne[j] * withADual[1] == d[j], "column \(j)")
        }
        // A dual ray has no cost.
        #expect(withoutRow(0, soFar, objective: false) == [-2, 0, 2.5])

        // Stored zeros (`denseLP` drops them, the memberwise matrix keeps them), and an entry
        // of `y` that must not be read holding something no product survives:
        //
        //     row 0:   0·u + 3·v        c = (7, −2)
        //     row 1:   4·u + 0·v
        //
        //     without row 0, y = (NaN, ½):    u: 7 − 4·½ = 5        v: −2 − 0·½ = −2
        //     without row 1, y = (−10, NaN):  u: 7 − 0·(−10) = 7    v: −2 − 3·(−10) = 28
        //
        // A stored zero in the row left out is skipped like any entry of that row (read, it
        // would give 0·NaN); one in another row contributes 0.
        let stored = SparseCSC(rows: 2, cols: 2, colStart: [0, 2, 4], rowIndex: [0, 1, 0, 1], values: [0, 4, 3, 0])
        let zeros = Presolve.identity(CompiledLP(a: stored, c: [7, -2], xl: [0, 0], xu: [1, 1], rl: [-inf, -inf], ru: [inf, inf]))
        #expect((0..<2).map { zeros.reducedCostWithoutRow(column: $0, row: 0, y: [.nan, 0.5]) } == [5, -2])
        #expect((0..<2).map { zeros.reducedCostWithoutRow(column: $0, row: 1, y: [-10, .nan]) } == [7, 28])
        // The same on the first model: whatever row 0 holds.
        #expect(withoutRow(0, [.nan, 0.5]) == [5, -2, 5.5])
    }

    /// The forcing-row steps of a whole run with the rules of v0.1 and P3, as recorded.
    private static func forcingSteps(_ lp: CompiledLP) -> [(row: Int, atUpper: Bool, columns: [Presolve.ForcedColumn])] {
        guard let (_, steps) = forcingRun(lp) else { return [] }
        var found: [(row: Int, atUpper: Bool, columns: [Presolve.ForcedColumn])] = []
        for step in steps {
            if case .forcingRow(let row, let atUpper, let columns) = step { found.append((row, atUpper, columns)) }
        }
        return found
    }

    /// The steps of a whole run with the rules of v0.1 and P3, in the order they were
    /// recorded (the postsolve undoes them from the last to the first), each by its kind and
    /// its row or column.
    private static func stepNames(_ lp: CompiledLP) -> [String] {
        guard let (_, steps) = forcingRun(lp) else { return [] }
        return steps.map { step in
            switch step {
            case .fixedColumn(let column, _): return "fixed column \(column)"
            case .emptyColumn(let column, _, _): return "empty column \(column)"
            case .emptyRow(let row): return "empty row \(row)"
            case .singletonRow(let row, _, _, _, _): return "singleton row \(row)"
            case .forcingRow(let row, _, _): return "forcing row \(row)"
            case .dominatedColumn(let column, _, _): return "dominated column \(column)"
            default: return "another step"
            }
        }
    }

    /// The dual of a forcing row (§7.2 P3) on a row with three forced columns, by hand.
    ///
    ///     row 0:   2x₁ − x₂ + 4x₃      ≤ −1      x₁ in [1, 5], x₂ in [0, 3], x₃ in [0, 2]
    ///     row 1:    x₁ + x₂ +  x₃ + x₄ ≥  6      x₄ in [0, 10]
    ///
    /// Row 0 takes −1 at least (x₁ = 1, x₂ = 3, x₃ = 0): forcing at upper, x₁ and x₃ on
    /// their lower bounds and x₂ on its upper one. Row 1 becomes x₄ ≥ 2; with the cost 3 on
    /// x₄ the reduced optimum is x₄ = 2 with the dual 3 (x₄ basic: 3 − 1·3 = 0).
    ///
    /// For the forced columns d⁰_j = c_j − 1·3 (their entry in row 1 is 1); then the ratios
    /// d⁰_j / a_0j, y₀ = min(0, ratios) and d_j = d⁰_j − a_0j·y₀. By hand, in integers:
    ///
    ///     c = (5, 8, −9, 3):   d⁰ = (2, 5, −12)   ratios (1, −5, −3)   y₀ = −5, attained by x₂ (a < 0)
    ///                          d = (2 + 10, 5 − 5, −12 + 20) = (12, 0, 8)
    ///                          c·x = 5 + 24 + 0 + 6 = 35 = (−5)·(−1) + 3·6 + 12·1
    ///     c = (5, 2, 3, 3):    d⁰ = (2, −1, 0)    ratios (1, 1, 0)     y₀ = 0: every column is on its side
    ///                          c·x = 5 + 6 + 0 + 6 = 17 = 3·6 + 2·1 + (−1)·3
    ///
    /// The mirrored row `−2x₁ + x₂ − 4x₃ ≥ 1` takes 1 at most, at the same point: forcing at
    /// lower, with y₀ = max(0, ratios).
    ///
    ///     c = (5, 4, −9, 3):   d⁰ = (2, 1, −12)   ratios (−1, 1, 3)    y₀ = 3, attained by x₃ (a < 0)
    ///                          d = (2 + 6, 1 − 3, −12 + 12) = (8, −2, 0)
    ///                          c·x = 5 + 12 + 0 + 6 = 23 = 3·1 + 3·6 + 8·1 + (−2)·3
    ///     c = (5, 2, 3, 3):    d⁰ = (2, −1, 0)    ratios (−1, −1, −0)  y₀ = 0
    @Test func theForcingDualLeavesEveryReducedCostOnItsSide() {
        func model(_ forcing: [Double], rl: Double, ru: Double, c: [Double]) -> CompiledLP {
            denseLP(rows: [forcing, [1, 1, 1, 1]], rl: [rl, 6], ru: [ru, inf], c: c, xl: [1, 0, 0, 0], xu: [5, 3, 2, 10])
        }
        let upper: [Double] = [2, -1, 4, 0]
        let lower: [Double] = [-2, 1, -4, 0]
        // The model and its side; then, by hand: y₀, the column that attains it, the
        // reduced costs of the three forced columns, c·x.
        let cases: [(lp: CompiledLP, atUpper: Bool, dual: Double, attaining: Int?, d: [Double], objective: Double)] = [
            (model(upper, rl: -inf, ru: -1, c: [5, 8, -9, 3]), true, -5, 1, [12, 0, 8], 35),
            (model(upper, rl: -inf, ru: -1, c: [5, 2, 3, 3]), true, 0, nil, [2, -1, 0], 17),
            (model(lower, rl: 1, ru: inf, c: [5, 4, -9, 3]), false, 3, 2, [8, -2, 0], 23),
            (model(lower, rl: 1, ru: inf, c: [5, 2, 3, 3]), false, 0, nil, [2, -1, 0], 17),
        ]
        let point: [Double] = [1, 3, 0, 2]
        for (k, expected) in cases.enumerated() {
            let lp = expected.lp
            let pre = Presolve.run(lp, options: .init(rules: [.forcingRows]))
            #expect(pre.outcome == .reduced && pre.rowOrigin == [1] && pre.columnOrigin == [3], "case \(k)")
            #expect(pre.reduced.rl == [2] && pre.expandPrimal([2]) == point, "case \(k)")
            #expect(lp.internalObjective(at: point) == expected.objective, "case \(k)")

            let y = pre.expandDual([3])
            #expect(y == [expected.dual, 3], "case \(k)")                // the hand value: integers, so exact
            let d = lp.reducedCosts(forDuals: y)
            // The row's check: x₁ and x₃ are on their lower bounds, x₂ is on its upper one.
            #expect(d[0] >= -1e-9 && d[1] <= 1e-9 && d[2] >= -1e-9, "case \(k)")
            #expect(Array(d[0..<4]) == expected.d + [0], "case \(k)")
            #expect(optimalityViolation(lp, x: point, y: y) == 0, "case \(k)")
            #expect(dualObjective(lp, y) == expected.objective, "case \(k)")
            // Where the formula gives a dual, 0 in its place is not optimal: the test sees it.
            if expected.dual != 0 { #expect(optimalityViolation(lp, x: point, y: [0, 3]) >= 2, "case \(k)") }

            // The function itself, on the step as the rule recorded it.
            let recorded = Self.forcingSteps(lp)
            #expect(recorded.count == 1 && recorded.first?.row == 0 && recorded.first?.atUpper == expected.atUpper, "case \(k)")
            let columns = recorded.first?.columns ?? []
            #expect(columns.map(\.column) == [0, 1, 2] && columns.map(\.atLower) == [true, false, true], "case \(k)")
            let result = pre.forcingDual(row: 0, atUpper: expected.atUpper, columns: columns, y: [0, 3])
            #expect(result.dual == expected.dual && result.attaining == expected.attaining, "case \(k)")

            // The same model with the rules of v0.1 beside P3 (review of PRE-08.2). Row 1 is
            // then the singleton row x₄ ≥ 2: removed after the forcing row, so undone before
            // it, and x₄ goes as an empty column. There are no reduced duals at all: the 3
            // of row 1 is restored in the walk (the reduced cost 3 of x₄ on the bound the row
            // made), and the forcing row has to read it there. The hand values above stand:
            // they were computed with y₁ = 3. Read from the vector as it came in, with 0 in
            // row 1, d⁰ would be c = (5, 8, −9): ratios (2.5, −8, −2.25) and y₀ = −8 in the
            // first case; (5, 4, −9) over (−2, 1, −4), ratios (−2.5, 4, 2.25) and y₀ = 4, in
            // the third.
            let whole = Presolve.run(lp, options: Self.withForcingRows)
            #expect(Self.stepNames(lp) == ["forcing row 0", "singleton row 1", "empty column 3"], "case \(k)")
            #expect(whole.outcome == .solved && whole.expandPrimal([]) == point, "case \(k)")
            #expect(whole.expandDual([]) == [expected.dual, 3], "case \(k)")
        }
    }

    /// The forcing dual is computed from the duals as the walk has restored them when the
    /// row's step is undone (review of PRE-08.2): a forcing row removed later, and a
    /// singleton row removed earlier, which is undone after the forcing row and reads its
    /// dual. All numbers by hand, in halves: `==`.
    @Test func aForcingDualReadsTheDualsRestoredInTheWalk() {
        // Two forcing rows in a chain, all four columns in [0, 1]:
        //
        //     row 0:   x₁ + x₂           ≤ 0        min −5x₁ + x₂ − 2x₃ + 3x₄
        //     row 1:   x₁      + x₃ + x₄ ≤ 0
        //
        // Row 0 fixes x₁ = x₂ = 0; row 1 is then `x₃ + x₄ ≤ 0` and fixes the other two.
        // Undone from the last:
        //
        //     row 1:   d⁰ = (−2, 3) for (x₃, x₄), ratios (−2, 3), y₁ = min(0, −2, 3) = −2
        //     row 0:   d⁰ = (−5 − 1·(−2), 1) = (−3, 1) for (x₁, x₂), ratios (−3, 1), y₀ = −3
        //     d = (−5 + 3 + 2, 1 + 3, −2 + 2, 3 + 2) = (0, 4, 0, 5): every column on its lower bound
        //
        // With the zeros the vector came in with, row 0 would see d⁰ = (−5, 1) and take −5:
        // dual feasible as well (d = (2, 6, 0, 5)), and no column of row 0 left with d = 0.
        let chain = denseLP(
            rows: [[1, 1, 0, 0], [1, 0, 1, 1]], rl: [-inf, -inf], ru: [0, 0], c: [-5, 1, -2, 3],
            xl: [0, 0, 0, 0], xu: [1, 1, 1, 1])
        let chained = Presolve.run(chain, options: Self.withForcingRows)
        #expect(Self.stepNames(chain) == ["forcing row 0", "forcing row 1"])
        #expect(chained.outcome == .solved && chained.expandPrimal([]) == [0, 0, 0, 0])
        let chainDuals = chained.expandDual([])
        #expect(chainDuals == [-3, -2])
        #expect(Array(chain.reducedCosts(forDuals: chainDuals)[0..<4]) == [0, 4, 0, 5])
        #expect(optimalityViolation(chain, x: [0, 0, 0, 0], y: chainDuals) == 0 && dualObjective(chain, chainDuals) == 0)

        // A singleton row before the forcing row and a kept row beside it:
        //
        //     row 0:   2x₁                ≤ 6      x₁ in [0, 10]: the row makes the upper bound 3
        //     row 1:    x₁ + x₂           ≥ 5      x₂ in [0, 2]: forcing at lower once x₁ ≤ 3
        //     row 2:         x₂ + x₃ + x₄ ≥ 4      x₃, x₄ in [0, 5]: kept, as x₃ + x₄ ≥ 2
        //     min −x₁ + 3x₂ + x₃ + 2x₄
        //
        // The reduced problem `min x₃ + 2x₄` over `x₃ + x₄ ≥ 2` has the optimum (2, 0) with
        // the dual 1 (x₃ basic, 1 − 1 = 0; x₄ on its lower bound, 2 − 1 = 1). Undone from
        // the last, with y = (0, 0, 1) to start from:
        //
        //     row 1:   x₁ = 3 and x₂ = 2, both on upper bounds. d⁰ = (−1, 3 − 1·1) = (−1, 2),
        //              ratios (−1, 2), y₁ = max(0, −1, 2) = 2, attained by x₂
        //     row 0:   made the bound x₁ is on. d_x₁ = −1 − 1·2 = −3 < 0 there: y₀ = −3/2
        //     d = (−1 + 3 − 2, 3 − 2 − 1, 1 − 1, 2 − 1) = (0, 0, 0, 1)
        //     c·x = −3 + 6 + 2 + 0 = 5 = (−3/2)·6 + 2·5 + 1·4 + 1·0
        let lp = denseLP(
            rows: [[2, 0, 0, 0], [1, 1, 0, 0], [0, 1, 1, 1]], rl: [-inf, 5, 4], ru: [6, inf, inf],
            c: [-1, 3, 1, 2], xl: [0, 0, 0, 0], xu: [10, 2, 5, 5])
        let pre = Presolve.run(lp, options: Self.withForcingRows)
        #expect(Self.stepNames(lp) == ["singleton row 0", "forcing row 1"])
        #expect(pre.outcome == .reduced && pre.rowOrigin == [2] && pre.columnOrigin == [2, 3] && pre.reduced.rl == [2])
        let point = pre.expandPrimal([2, 0])
        #expect(point == [3, 2, 2, 0] && lp.internalObjective(at: point) == 5)
        let y = pre.expandDual([1])
        #expect(y == [-1.5, 2, 1])
        #expect(Array(lp.reducedCosts(forDuals: y)[0..<4]) == [0, 0, 0, 1])
        #expect(optimalityViolation(lp, x: point, y: y) == 0 && dualObjective(lp, y) == 5)
    }

    /// The column that attains a forcing row's dual has the reduced cost 0, and a singleton
    /// row of that column undone later must not take the rounding of `a·(d⁰/a)` for its own
    /// dual (review of PRE-08.2).
    ///
    ///     row 0:   1e-10·x     ≤ 5      x in [0, 1e12]: the row makes the upper bound 5e10
    ///     row 1:             y ≥ 2      y in [0, 5]: the row makes the lower bound 2
    ///     row 2:   49x + y     ≤ 2      forcing at upper once y ≥ 2: x = 0, y = 2
    ///     min −x + y
    ///
    /// By hand: the forcing row has d⁰ = c = (−1, 1), ratios (−1/49, 1) and the dual −1/49,
    /// attained by x. Row 1 made the bound y is on and claims d_y = 1 + 1/49 = 50/49. Row 0
    /// made the other bound of x, the one x is not on: the row has a slack of 5 and its
    /// dual is 0. Both objectives are 2 = (50/49)·2 + (−1/49)·2.
    ///
    /// In doubles 49·fl(1/49) is 0.9999999999999999: the reduced cost of x, recomputed with
    /// the forcing row's dual in place, is −1.1e-16, on the side of the bound row 0 made.
    /// Before the fix row 0 took it, over its coefficient: a dual of −1.1e-6 on a row with
    /// slack, and 5.5e-6 of dual objective.
    @Test func aSingletonRowClaimsNothingOnTheColumnThatAttainedAForcingDual() {
        let lp = denseLP(
            rows: [[1e-10, 0], [0, 1], [49, 1]], rl: [-inf, 2, -inf], ru: [5, inf, 2], c: [-1, 1],
            xl: [0, 0], xu: [1e12, 5])
        let pre = Presolve.run(lp, options: Self.withForcingRows)
        #expect(Self.stepNames(lp) == ["singleton row 0", "singleton row 1", "forcing row 2"])
        #expect(pre.outcome == .solved && pre.expandPrimal([]) == [0, 2])
        // The arithmetic the case rests on: the recomputed reduced cost is not 0.
        #expect(-1 + 49 * (1.0 / 49) < 0)
        let y = pre.expandDual([])
        // What a sum and a quotient of numbers near 1 round by, a few times over.
        let rounding = 8 * Double.ulpOfOne
        #expect(y[0] == 0)                                             // exactly: nothing is claimed
        #expect(abs(y[1] - 50.0 / 49) <= rounding && y[2] == -1.0 / 49)
        #expect(optimalityViolation(lp, x: [0, 2], y: y) == 0)
        #expect(abs(dualObjective(lp, y) - 2) <= rounding && lp.internalObjective(at: [0, 2]) == 2)
        // A column that did not attain the dual is claimed on as before: row 1 above, on y.
    }

    /// A column that ties the forcing dual has the reduced cost 0 as the attaining one has,
    /// and a singleton row of it undone later gets nothing (review of the fix pass).
    ///
    ///     row 0:   1e-10·w         ≤ 1e-4     w in [0, 1e12]: the row makes the upper bound 1e6
    ///     row 1:                 y ≥ 2        y in [0, 5]: the row makes the lower bound 2
    ///     row 2:   49x + 49w + y   ≤ 2        x in [0, 1]: forcing at upper once y ≥ 2: x = w = 0, y = 2
    ///     min −x − w + y
    ///
    /// By hand: the forcing row has d⁰ = c = (−1, −1, 1), ratios (−1/49, −1/49, 1) and the
    /// dual −1/49, attained by x and tied by w: d_x = d_w = 0. Row 1 made the bound y is on
    /// and claims d_y = 1 + 1/49 = 50/49. Row 0 made the other bound of w and has a slack of
    /// 1e-4: its dual is 0. Both objectives are 2.
    ///
    /// In doubles the reduced cost of w, recomputed, is −1 + 49·fl(1/49) = −1.1e-16, on the
    /// side of the bound row 0 made; over the coefficient 1e-10 it was a dual of −1.1e-6.
    /// The sum has the magnitudes 1 + 0 + 1 and two entries: its rounding is at most
    /// 3·ulp(1)·2 = 1.3e-15, and a reduced cost below that is not claimed.
    @Test func aColumnThatTiesAForcingDualGivesASingletonRowNothing() {
        let lp = denseLP(
            rows: [[0, 1e-10, 0], [0, 0, 1], [49, 49, 1]], rl: [-inf, 2, -inf], ru: [1e-4, inf, 2], c: [-1, -1, 1],
            xl: [0, 0, 0], xu: [1, 1e12, 5])
        let pre = Presolve.run(lp, options: Self.withForcingRows)
        #expect(Self.stepNames(lp) == ["singleton row 0", "singleton row 1", "forcing row 2"])
        #expect(pre.outcome == .solved && pre.expandPrimal([]) == [0, 0, 2])
        let y = pre.expandDual([])
        // What a sum and a quotient of numbers near 1 round by, a few times over.
        let rounding = 8 * Double.ulpOfOne
        #expect(y[0] == 0)                                             // exactly: nothing is claimed
        #expect(abs(y[1] - 50.0 / 49) <= rounding && y[2] == -1.0 / 49)
        #expect(optimalityViolation(lp, x: [0, 0, 2], y: y) == 0)
        #expect(abs(dualObjective(lp, y) - 2) <= rounding && lp.internalObjective(at: [0, 0, 2]) == 2)
    }

    /// A singleton row claims a reduced cost, not the rounding of one: the rule holds
    /// without any forcing row, for a column that is basic in the reduced problem (review of
    /// the fix pass).
    ///
    ///     row 0:   1e-10·x        ≤ 5      x in [0, 1e12]: the row makes the upper bound 5e10
    ///     row 1:   0.1·x + z      ≥ 1      z in [0, 5]
    ///     min 0.3x + 4z
    ///
    /// The reduced problem keeps row 1 and has the optimum x = 10, z = 0 with the dual 3
    /// (x basic: 0.3 − 0.1·3 = 0; z on its lower bound with 4 − 3 = 1). Row 0 has a slack
    /// of 5 − 1e-9 there: its dual is 0. In doubles 0.3 − fl(0.1·3) is −2⁻⁵⁴ = −5.6e-17, on
    /// the side of the bound row 0 made; over 1e-10 it was a dual of −5.6e-7. The rounding
    /// of the sum is at most 3·ulp(1)·(0.3 + 0 + 0.3) = 4e-16.
    @Test func aSingletonRowClaimsNoRoundingOfAReducedCost() {
        let lp = denseLP(
            rows: [[1e-10, 0], [0.1, 1]], rl: [-inf, 1], ru: [5, inf], c: [0.3, 4], xl: [0, 0], xu: [1e12, 5])
        let pre = Presolve.run(lp, options: .init(rules: .v01))
        #expect(pre.outcome == .reduced && pre.rowOrigin == [1] && pre.columnOrigin == [0, 1])
        #expect(0.3 - 0.1 * 3 == -0x1p-54)                             // the arithmetic the case rests on
        let y = pre.expandDual([3])
        #expect(y == [0, 3])
        #expect(optimalityViolation(lp, x: [10, 0], y: y) == 0)
        #expect(abs(dualObjective(lp, y) - 3) <= 8 * Double.ulpOfOne && lp.internalObjective(at: [10, 0]) == 3)

        // The basis with duals follows the same rule. x in [10, 1e12] with the row
        // `2⁻³³·x ≤ 10·2⁻³³` is fixed at 10 by the row and substituted; `0.1x + z + u ≥ 2`
        // stays as `z + u ≥ 1` with the costs (4, 3): u = 1 basic, dual 3. The reduced cost
        // of x is the same −2⁻⁵⁴. Claimed, it made x basic and the logical of row 0 nonbasic
        // with a dual of −2⁻⁵⁴·2³³; not claimed, x rests on its own lower bound and the
        // logical is basic, which is what the dual 0 of `expandDual` says.
        let fixed = denseLP(
            rows: [[0x1p-33, 0, 0], [0.1, 1, 1]], rl: [-inf, 2], ru: [10 * 0x1p-33, inf], c: [0.3, 4, 3],
            xl: [10, 0, 0], xu: [1e12, 5, 5])
        let reduced = Presolve.run(fixed, options: .init(rules: .v01))
        #expect(reduced.outcome == .reduced && reduced.rowOrigin == [1] && reduced.columnOrigin == [1, 2])
        #expect(reduced.expandPrimal([0, 1]) == [10, 0, 1])
        #expect(reduced.expandDual([3]) == [0, 3])
        let basis = reduced.expandBasis(Basis(status: [.atLower, .basic, .atLower], basic: [1]), duals: [3])
        #expect(basis.status == [.atLower, .atLower, .basic, .basic, .atLower])
        #expect(basicCount(basis) == fixed.m)

        // A reduced cost that is the cost alone is claimed however small it is: `2x ≥ 4`
        // alone, x in [0, 10], with the cost 1e-20. x goes to the bound the row made, 2, and
        // the row gets 1e-20 / 2. (The rounding of that sum is 2·ulp(1)·1e-20.)
        let tiny = denseLP(rows: [[2]], rl: [4], ru: [inf], c: [1e-20], xl: [0], xu: [10])
        let solved = Presolve.run(tiny, options: .init(rules: .v01))
        #expect(solved.outcome == .solved && solved.expandPrimal([]) == [2])
        #expect(solved.expandDual([]) == [5e-21])
        // Not so a small difference of large terms, exact or not: the rule cannot tell it
        // from rounding (review of PRE-08.3). c = 1 and one entry with a·y = 1 − 2⁻⁵²: the
        // reduced cost is 2⁻⁵², exactly, and the threshold 2·ulp(1)·(1 + 1 − 2⁻⁵²) = 8.9e-16.
        // Nothing is claimed, on either bound. With no dual in the row the cost 1 is.
        let one = Presolve.identity(denseLP(rows: [[1]], rl: [-inf], ru: [inf], c: [1], xl: [0], xu: [1]))
        let small = one.singletonClaim(column: 0, tightenedLower: true, tightenedUpper: true, y: [1 - 0x1p-52])
        #expect(small.reducedCost == 0x1p-52 && !small.lower && !small.upper)
        let whole = one.singletonClaim(column: 0, tightenedLower: true, tightenedUpper: true, y: [0])
        #expect(whole.reducedCost == 1 && whole.lower && !whole.upper)
    }

    /// A forcing dual that is not a finite number is handed on as it is (review of
    /// PRE-08.2): a NaN among the duals it reads makes it NaN, whatever the other columns
    /// say, and a ratio beyond the doubles makes it infinite where that side binds.
    @Test func aForcingDualThatIsNotFiniteStaysVisible() {
        func forced(_ column: Int, _ coefficient: Double) -> Presolve.ForcedColumn {
            Presolve.ForcedColumn(column: column, coefficient: coefficient, value: 0, atLower: true)
        }
        // `x + y ≤ 0` forces x = y = 0 (both in [0, 1]); `x + z ≥ −5` stays, with z alone.
        // c = (4, −5, 6). With the dual y₁ on the kept row, d⁰ = (4 − y₁, −5) and the ratios
        // are the same numbers (both coefficients are 1).
        let lp = denseLP(
            rows: [[1, 1, 0], [1, 0, 1]], rl: [-inf, -5], ru: [0, inf], c: [4, -5, 6], xl: [0, 0, 0], xu: [1, 1, 1])
        let pre = Presolve.run(lp, options: .init(rules: [.forcingRows]))
        #expect(pre.outcome == .reduced && pre.rowOrigin == [1] && pre.columnOrigin == [2])
        // Finite, for comparison: y₁ = 1 gives the ratios (3, −5) and y₀ = −5.
        #expect(pre.expandDual([1]) == [-5, 1])

        // A NaN: the ratio of x is NaN. The dual is NaN and no column attains it, though
        // the ratio −5 of the other column is there to be taken, before or after.
        let columns = [forced(0, 1), forced(1, 1)]
        for order in [columns, [columns[1], columns[0]]] {
            let result = pre.forcingDual(row: 0, atUpper: true, columns: order, y: [0, .nan])
            #expect(result.dual.isNaN && result.attaining == nil, "first column \(order[0].column)")
        }
        let garbage = pre.expandDual([.nan])
        #expect(garbage.count == 2 && garbage[0].isNaN && garbage[1].isNaN)

        // An infinite ratio is compared like any other. y₁ = +∞ gives x the ratio −∞, on the
        // side that binds at upper: the dual is −∞, attained by x. y₁ = −∞ gives +∞, which
        // bounds nothing there: y₀ = −5 from the other column.
        #expect(pre.expandDual([.infinity]) == [-.infinity, .infinity])
        let binding = pre.forcingDual(row: 0, atUpper: true, columns: columns, y: [0, .infinity])
        #expect(binding.dual == -.infinity && binding.attaining == 0)
        #expect(pre.expandDual([-.infinity]) == [-5, -.infinity])
        // At lower the sides are the other way round: +∞ binds, with max(0, +∞, −5).
        let mirrored = pre.forcingDual(row: 0, atUpper: false, columns: columns, y: [0, -.infinity])
        #expect(mirrored.dual == .infinity && mirrored.attaining == 0)

        // A quotient that overflows. `1e-310·x + y ≤ 0` with x, y in [0, 1] is forcing
        // exactly. With c = (−1, 1) the ratio of x is −1/1e-310 = −1e310, below every
        // double: the dual is −∞. With c = (1, 1) it is +1e310, which does not bind: 0.
        let tiny = denseLP(rows: [[1e-310, 1]], rl: [-inf], ru: [0], c: [-1, 1], xl: [0, 0], xu: [1, 1])
        let small = Presolve.run(tiny, options: .init(rules: [.forcingRows]))
        #expect(small.outcome == .solved && small.expandPrimal([]) == [0, 0])
        #expect(small.expandDual([]) == [-.infinity])
        let other = denseLP(rows: [[1e-310, 1]], rl: [-inf], ru: [0], c: [1, 1], xl: [0, 0], xu: [1, 1])
        #expect(Presolve.run(other, options: .init(rules: [.forcingRows])).expandDual([]) == [0])
    }

    /// A forced column on a bound that a singleton row made, now with duals. The forcing row
    /// is undone first, with 0 still in the singleton row's place, and the singleton row
    /// then finds the forcing row's dual in the reduced cost of its column.
    @Test func aSingletonRowUndoneAfterAForcingRowReadsItsDual() {
        // The model of `aForcedColumnOnASingletonRowsBoundIsBasic` with the cost (−1, 1):
        // x in [0, 5], y in [2, 5]; `x ≥ 1` becomes a bound in pass 1 and `x + y ≤ 3` is
        // forcing in pass 2 (L = 1 + 2): x = 1, y = 2, both on lower bounds.
        //
        //     forcing row:    d⁰ = (−1, 1), ratios (−1, 1), y₀ = min(0, −1, 1) = −1
        //     singleton row:  d_x = −1 − 1·(−1) = 0: nothing to claim, y₁ = 0
        //     d = (0, 2);  c·x = −1 + 2 = 1 = (−1)·3 + 2·2
        let lp = denseLP(rows: [[1, 1], [1, 0]], rl: [-inf, 1], ru: [3, inf], c: [-1, 1], xl: [0, 2], xu: [5, 5])
        let pre = Presolve.run(lp, options: Self.withForcingRows)
        #expect(pre.outcome == .solved && pre.expandPrimal([]) == [1, 2])
        let y = pre.expandDual([])
        #expect(y == [-1, 0])
        #expect(Array(lp.reducedCosts(forDuals: y)[0..<2]) == [0, 2])
        #expect(optimalityViolation(lp, x: [1, 2], y: y) == 0 && dualObjective(lp, y) == 1)
        // With 0 on the forcing row (PRE-07's placeholder) the duals were (0, 0): d_x = −1
        // on a column that is not on its upper bound, off by min(5 − 1, 1) = 1.
        #expect(optimalityViolation(lp, x: [1, 2], y: [0, 0]) == 1)

        // The other column on the singleton row's bound: `y ≥ 2` is the row, x in [1, 5].
        //
        //     forcing row:    d⁰ = (−1, 1) and y₀ = −1 as before (x attains it)
        //     singleton row:  d_y = 1 − 1·(−1) = 2 > 0 on the bound it made: y₁ = 2 / 1 = 2
        //     d = (0, 0);  c·x = 1 = (−1)·3 + 2·2
        //
        // With 0 on the forcing row the singleton row claimed 1 and x was left with −1.
        let other = denseLP(rows: [[1, 1], [0, 1]], rl: [-inf, 2], ru: [3, inf], c: [-1, 1], xl: [1, 0], xu: [5, 5])
        let second = Presolve.run(other, options: Self.withForcingRows)
        #expect(second.outcome == .solved && second.expandPrimal([]) == [1, 2])
        let z = second.expandDual([])
        #expect(z == [-1, 2])
        #expect(Array(other.reducedCosts(forDuals: z)[0..<2]) == [0, 0])
        #expect(optimalityViolation(other, x: [1, 2], y: z) == 0 && dualObjective(other, z) == 1)
        #expect(optimalityViolation(other, x: [1, 2], y: [0, 1]) == 1)
    }

    /// The basis exchange of a forcing row (§7.2 P3; PRE-08.3). Where the row's dual is not
    /// 0 its logical has that reduced cost and cannot be basic: the forced column that
    /// attains the dual, whose reduced cost is 0, is basic in its place, and the logical is
    /// nonbasic at the forced bound. All numbers by hand, in halves: `==`.
    ///
    ///     x₁ − 2x₂ ≤ −4      x₁ in [0, 3], x₂ in [0, 2]      min 3x₁ + x₂
    ///
    /// The row takes −4 at least, at x₁ = 0 and x₂ = 2: forcing at upper, x₁ on its lower
    /// bound and x₂ on its upper one. d⁰ = c = (3, 1), ratios (3/1, 1/(−2)) = (3, −½):
    /// y = min(0, 3, −½) = −½, attained by x₂. d = (3 + ½, 1 − 1) = (3½, 0), and
    /// c·x = 2 = (−½)·(−4) + 3½·0. So x₂ is basic, the logical is at its upper bound (its
    /// reduced cost −½ is that of a row active above), and the one row has one basic column.
    @Test func aNonzeroForcingDualExchangesTheBasis() {
        let alone = Presolve.Options(rules: [.forcingRows])
        let none = Basis(status: [], basic: [])
        let lp = denseLP(rows: [[1, -2]], rl: [-inf], ru: [-4], c: [3, 1], xl: [0, 0], xu: [3, 2])
        let pre = Presolve.run(lp, options: alone)
        #expect(pre.outcome == .solved && pre.expandPrimal([]) == [0, 2] && pre.expandDual([]) == [-0.5])
        #expect(lp.reducedCosts(forDuals: [-0.5]) == [3.5, 0, -0.5])
        #expect(optimalityViolation(lp, x: [0, 2], y: [-0.5]) == 0 && dualObjective(lp, [-0.5]) == 2)
        let basis = pre.expandBasis(none, duals: [])
        #expect(basis.status == [.atLower, .basic, .atUpper] && basis.basic == [1] && basicCount(basis) == lp.m)
        #expect(pre.reduceBasis(basis) == none)
        // Without duals nothing says that the row binds: the logical is basic.
        #expect(pre.expandBasis(none).status == [.atLower, .atUpper, .basic])

        // The mirror image, `−x₁ + 2x₂ ≥ 4`: forcing at lower at the same point. Ratios
        // (3/(−1), 1/2) = (−3, ½), y = max(0, −3, ½) = ½, attained by x₂ again; the logical
        // is at its lower bound.
        let mirror = denseLP(rows: [[-1, 2]], rl: [4], ru: [inf], c: [3, 1], xl: [0, 0], xu: [3, 2])
        let mirrored = Presolve.run(mirror, options: alone)
        #expect(mirrored.expandPrimal([]) == [0, 2] && mirrored.expandDual([]) == [0.5])
        let lowerBasis = mirrored.expandBasis(none, duals: [])
        #expect(lowerBasis.status == [.atLower, .basic, .atLower] && lowerBasis.basic == [1] && basicCount(lowerBasis) == mirror.m)

        // A dual of 0: with the cost (3, −1) the ratios are (3, ½), nothing lies beyond 0
        // and every column is on its side. The logical stays basic, with duals as without.
        let onItsSide = denseLP(rows: [[1, -2]], rl: [-inf], ru: [-4], c: [3, -1], xl: [0, 0], xu: [3, 2])
        let unbound = Presolve.run(onItsSide, options: alone)
        #expect(unbound.expandDual([]) == [0])
        let zeroBasis = unbound.expandBasis(none, duals: [])
        #expect(zeroBasis.status == [.atLower, .atUpper, .basic] && zeroBasis.basic == [2] && basicCount(zeroBasis) == onItsSide.m)
        #expect(zeroBasis == unbound.expandBasis(none))

        // A tie goes to the lowest column: `2x + 4y ≤ 0`, x, y in [0, 1], c = (−1, −2).
        // Ratios (−½, −½): y = −½, d = (−1 + 1, −2 + 2) = (0, 0), and x is the basic one.
        let tie = denseLP(rows: [[2, 4]], rl: [-inf], ru: [0], c: [-1, -2], xl: [0, 0], xu: [1, 1])
        let tied = Presolve.run(tie, options: alone)
        #expect(tied.expandDual([]) == [-0.5] && tie.reducedCosts(forDuals: [-0.5]) == [0, 0, -0.5])
        let tieBasis = tied.expandBasis(none, duals: [])
        #expect(tieBasis.status == [.basic, .atLower, .atUpper] && tieBasis.basic == [0] && basicCount(tieBasis) == tie.m)

        // A kept row beside the forcing one, and duals that are not finite. The model of
        // `aForcingRowFixesItsColumnsAndGoes` keeps `x + 2y + z ≥ 7` as z ≥ 2 with z basic.
        // With the reduced dual 100: d⁰ = (1 − 100, 10 − 200) = (−99, −190), y₀ = −190,
        // attained by y, which is basic; the logical is at its upper bound.
        let beside = denseLP(
            rows: [[1, 1, 0], [1, 2, 1]], rl: [-inf, 7], ru: [3, inf], c: [1, 10, 100], xl: [1, 2, 0], xu: [3, 5, 10])
        let reduced = Presolve.run(beside, options: alone)
        let reducedBasis = Basis(status: [.basic, .atLower], basic: [0])
        let statuses = reduced.expandBasis(reducedBasis)
        #expect(statuses.status == [.atLower, .atLower, .basic, .basic, .atLower] && statuses.basic == [2, 3])
        let finite = reduced.expandBasis(reducedBasis, duals: [100])
        #expect(finite.status == [.atLower, .basic, .basic, .atUpper, .atLower] && finite.basic == [2, 1])
        #expect(basicCount(finite) == beside.m)
        // A hint whose list and statuses disagree (review of PRE-08.4): two basic statuses
        // on the 1×1 reduced problem, one column listed. The walk reads the statuses: both
        // stay basic and the forcing row brings one more, 3 basic columns for 2 rows,
        // handed through as it is. (No trap in a debug build: the count is asked only where
        // the statuses of the hint have `reduced.m` basic columns.)
        let twoBasic = Basis(status: [.basic, .basic], basic: [0])
        let overfull = reduced.expandBasis(twoBasic)
        #expect(overfull.status == [.atLower, .atLower, .basic, .basic, .basic] && overfull.basic == [2, 3, 4])
        let overfullWithDuals = reduced.expandBasis(twoBasic, duals: [100])
        #expect(overfullWithDuals.status == [.atLower, .basic, .basic, .atUpper, .basic] && overfullWithDuals.basic == [2, 1, 4])
        // No basic status and one column listed: the listed column is not basic and is left
        // out; the forcing row's logical is the one basic column.
        let noneBasic = reduced.expandBasis(Basis(status: [.atLower, .atLower], basic: [0]))
        #expect(noneBasic.status == [.atLower, .atLower, .atLower, .basic, .atLower] && noneBasic.basic == [3])
        // One basic status and an empty list: the statuses have `reduced.m` basic columns
        // and the walk makes m of them, listed in index order.
        let unlisted = reduced.expandBasis(Basis(status: [.basic, .atLower], basic: []))
        #expect(unlisted.status == statuses.status && unlisted.basic == [2, 3] && basicCount(unlisted) == beside.m)
        // A NaN among the duals: the row's dual is NaN and no column attains it.
        #expect(reduced.expandDual([.nan])[0].isNaN)
        #expect(reduced.expandBasis(reducedBasis, duals: [.nan]) == statuses)
        // An infinite dual on the kept row: d⁰ = (1 − ∞, 10 − ∞), both ratios are −∞ and so
        // is the row's dual, "attained" by x. Nothing is exchanged on it.
        #expect(reduced.expandDual([.infinity])[0] == -.infinity)
        #expect(reduced.expandBasis(reducedBasis, duals: [.infinity]) == statuses)
        // A ratio that overflows: `1e-310·x + y ≤ 0`, x, y in [0, 1], c = (−1, 1), has the
        // dual −1/1e-310 = −∞ from x. The dual is not representable: nothing is exchanged.
        let tiny = denseLP(rows: [[1e-310, 1]], rl: [-inf], ru: [0], c: [-1, 1], xl: [0, 0], xu: [1, 1])
        let small = Presolve.run(tiny, options: alone)
        #expect(small.expandDual([]) == [-.infinity])
        let overflowed = small.expandBasis(none, duals: [])
        #expect(overflowed.status == [.atLower, .atLower, .basic] && basicCount(overflowed) == tiny.m)

        // An equation. `x + y = 0`, x, y in [0, 1], c = (−1, −2): forcing at upper (L = 0),
        // ratios (−1, −2), y = −2 attained by the second column, d = (1, 0). The nonbasic
        // logical of an equation is `.fixed`. With P2 on, the row's lower side is relaxed
        // first and the step of that is undone after this one; with P2 off there is no such
        // step, and the forcing row's writes `.fixed` itself.
        let equation = denseLP(rows: [[1, 1]], rl: [0], ru: [0], c: [-1, -2], xl: [0, 0], xu: [1, 1])
        let both = Presolve.Options(rules: Presolve.Options.Rules.v01.union([.redundantRows, .forcingRows]))
        for (options, relaxed) in [(both, 1), (Self.withForcingRows, 0), (alone, 0)] {
            let run = Presolve.run(equation, options: options)
            #expect(run.outcome == .solved && run.expandPrimal([]) == [0, 0] && run.expandDual([]) == [-2], "relaxed \(relaxed)")
            #expect(run.statistics.fired(.redundantRows) == relaxed && run.statistics.fired(.forcingRows) == 1)
            let fixed = run.expandBasis(none, duals: [])
            #expect(fixed.status == [.atLower, .basic, .fixed] && fixed.basic == [1] && basicCount(fixed) == equation.m, "relaxed \(relaxed)")
        }

        // Both sides hold: x and y fixed at 1 (and not substituted: only P3 runs) in
        // `2 − 2⁻⁵² ≤ x + y ≤ 2`. L = U = 2 meets the upper bound exactly and the lower one
        // within rounding (alone, that side is forcing too); the upper side is taken.
        // c = (−1, −1): ratios (−1, −1), y = −1 from the first column, and the logical is
        // at its upper bound.
        let pinched = denseLP(rows: [[1, 1]], rl: [2 - 0x1p-52], ru: [2], c: [-1, -1], xl: [1, 1], xu: [1, 1])
        let lowerAlone = denseLP(rows: [[1, 1]], rl: [2 - 0x1p-52], ru: [inf], c: [-1, -1], xl: [1, 1], xu: [1, 1])
        #expect(PresolveWorkspace(pinched, tolerances: .default, mode: .full, options: alone).forcingSide(row: 0) == .upper)
        #expect(PresolveWorkspace(lowerAlone, tolerances: .default, mode: .full, options: alone).forcingSide(row: 0) == .lower)
        let upperSide = Presolve.run(pinched, options: alone)
        #expect(upperSide.expandPrimal([]) == [1, 1] && upperSide.expandDual([]) == [-1])
        let pinchedBasis = upperSide.expandBasis(none, duals: [])
        #expect(pinchedBasis.status == [.basic, .atLower, .atUpper] && basicCount(pinchedBasis) == pinched.m)

        // A singleton row of the column that attains the dual, undone after the exchange.
        // The model of `aSingletonRowUndoneAfterAForcingRowReadsItsDual`: `x ≥ 1` made the
        // bound x was forced onto, and y₀ = −1 is attained by x (d = (0, 2)). x is basic by
        // the exchange; the singleton row finds it so and leaves it, claims nothing of a
        // reduced cost that is 0, and keeps its own logical basic. Duals (−1, 0).
        let onBound = denseLP(rows: [[1, 1], [1, 0]], rl: [-inf, 1], ru: [3, inf], c: [-1, 1], xl: [0, 2], xu: [5, 5])
        let first = Presolve.run(onBound, options: Self.withForcingRows)
        #expect(first.expandDual([]) == [-1, 0])
        let firstBasis = first.expandBasis(none, duals: [])
        #expect(firstBasis.status == [.basic, .atLower, .atUpper, .basic] && firstBasis.basic == [0, 3])
        #expect(basicCount(firstBasis) == onBound.m)
        // The other column on a singleton row's bound (`y ≥ 2`; x in [1, 5]): x attains
        // y₀ = −1 and is basic by the exchange, and the singleton row claims d_y = 2 and
        // carries y: two rows, two basic columns, both logicals nonbasic. Duals (−1, 2).
        let other = denseLP(rows: [[1, 1], [0, 1]], rl: [-inf, 2], ru: [3, inf], c: [-1, 1], xl: [1, 0], xu: [5, 5])
        let second = Presolve.run(other, options: Self.withForcingRows)
        #expect(second.expandDual([]) == [-1, 2])
        let secondBasis = second.expandBasis(none, duals: [])
        #expect(secondBasis.status == [.basic, .basic, .atUpper, .atLower] && secondBasis.basic == [0, 1])
        #expect(basicCount(secondBasis) == other.m)
        // The same where the arithmetic leaves rounding on the attaining column
        // (`aSingletonRowClaimsNothingOnTheColumnThatAttainedAForcingDual`: the reduced cost
        // of x is −1 + 49·fl(1/49) = −1.1e-16, and `1e-10·x ≤ 5` made the other bound of x).
        // x is basic by the exchange and stays; row 0 keeps its logical; row 1 claims on y
        // and carries it. Three rows, three basic columns.
        let rounded = denseLP(
            rows: [[1e-10, 0], [0, 1], [49, 1]], rl: [-inf, 2, -inf], ru: [5, inf, 2], c: [-1, 1],
            xl: [0, 0], xu: [1e12, 5])
        let third = Presolve.run(rounded, options: Self.withForcingRows)
        let thirdBasis = third.expandBasis(none, duals: [])
        #expect(thirdBasis.status == [.basic, .basic, .basic, .atLower, .atUpper] && thirdBasis.basic == [0, 1, 2])
        #expect(basicCount(thirdBasis) == rounded.m)
        // A column that ties the dual (`aColumnThatTiesAForcingDualGivesASingletonRowNothing`):
        // x attains it and is basic, w stays on its own lower bound, and the row that made
        // the other bound of w keeps its logical.
        let tieModel = denseLP(
            rows: [[0, 1e-10, 0], [0, 0, 1], [49, 49, 1]], rl: [-inf, 2, -inf], ru: [1e-4, inf, 2], c: [-1, -1, 1],
            xl: [0, 0, 0], xu: [1, 1e12, 5])
        let fourth = Presolve.run(tieModel, options: Self.withForcingRows)
        let fourthBasis = fourth.expandBasis(none, duals: [])
        #expect(fourthBasis.status == [.basic, .atLower, .basic, .basic, .atLower, .atUpper] && fourthBasis.basic == [0, 2, 3])
        #expect(basicCount(fourthBasis) == tieModel.m)

        // The dual goes on in the walk's vector, to the steps undone after the row's: the
        // basis reads the same duals as `expandDual`.
        //
        //     row 0:   x          ≥ 5      x in [0, 5]: the row fixes x at its upper bound
        //     row 1:   x + u + v  ≤ 5      u, v in [0, 1]      min −x − 3u + v
        //
        // Pass 1 takes row 0 (x in [5, 5]); pass 2 substitutes x, and `u + v ≤ 0` is forcing.
        // Undone from the last: row 1 has d⁰ = (−3, 1) for (u, v), y₁ = −3, attained by u.
        // Then x, fixed. Then row 0, which made the lower bound of x: d_x = −1 − 1·(−3) = 2
        // > 0, so the row claims it, y₀ = 2, and carries x. d = (−1 − 2 + 3, 0, 1 + 3) =
        // (0, 0, 4), and c·x = −5 = 2·5 + (−3)·5. With 0 for row 1 in the vector, d_x would
        // be −1: no claim, x nonbasic on its upper bound and the logical of row 0 basic,
        // against the dual 2 that `expandDual` gives that row.
        let carried = denseLP(
            rows: [[1, 0, 0], [1, 1, 1]], rl: [5, -inf], ru: [inf, 5], c: [-1, -3, 1], xl: [0, 0, 0], xu: [5, 1, 1])
        let fifth = Presolve.run(carried, options: Self.withForcingRows)
        #expect(Self.stepNames(carried) == ["singleton row 0", "fixed column 0", "forcing row 1"])
        #expect(fifth.outcome == .solved && fifth.expandPrimal([]) == [5, 0, 0] && fifth.expandDual([]) == [2, -3])
        #expect(carried.reducedCosts(forDuals: [2, -3]) == [0, 0, 4, 2, -3])
        #expect(optimalityViolation(carried, x: [5, 0, 0], y: [2, -3]) == 0 && dualObjective(carried, [2, -3]) == -5)
        let fifthBasis = fifth.expandBasis(none, duals: [])
        #expect(fifthBasis.status == [.basic, .basic, .atLower, .atLower, .atUpper] && fifthBasis.basic == [0, 1])
        #expect(basicCount(fifthBasis) == carried.m)

        // Every one of these is a basis: the product's factorization takes its columns
        // (review of PRE-08.3). The determinants by hand, a logical being the column −e_i:
        //
        //     one row: the pivot itself, −2, 2, 2 (the tie), 1 (the equation), 1 (both
        //         sides), or the logical, −1
        //     beside, with duals       z, y        | 0 1 ; 1 2 |              = −1
        //     beside, statuses         z, l₀       | 0 −1 ; 1 0 |             =  1
        //     onBound                  x, l₁       | 1 0 ; 1 −1 |             = −1
        //     other                    x, y        | 1 1 ; 0 1 |              =  1
        //     rounded                  x, y, l₀    | 1e-10 0 −1 ; 0 1 0 ; 49 1 0 |  = 49
        //     tieModel                 x, y, l₀    | 0 0 −1 ; 0 1 0 ; 49 1 0 |      = 49
        //     carried                  x, u        | 1 0 ; 1 1 |              =  1
        let bases: [(Basis, CompiledLP)] = [
            (basis, lp), (pre.expandBasis(none), lp), (lowerBasis, mirror), (zeroBasis, onItsSide), (tieBasis, tie),
            (statuses, beside), (finite, beside), (overflowed, tiny), (pinchedBasis, pinched),
            (firstBasis, onBound), (secondBasis, other), (thirdBasis, rounded), (fourthBasis, tieModel),
            (fifthBasis, carried),
        ]
        for (index, (expanded, model)) in bases.enumerated() {
            #expect(isFactorable(expanded, of: model), "basis \(index)")
        }
        for options in [both, Self.withForcingRows, alone] {
            #expect(isFactorable(Presolve.run(equation, options: options).expandBasis(none, duals: []), of: equation))
        }
    }

    /// A row that is forcing within rounding and not exactly, exchanged (review of
    /// PRE-08.3). The point and the basis then say two things, and both are pinned.
    ///
    ///     x + y ≤ 2 − 2⁻⁵²      x, y in [1, 5]      min −x − 2y
    ///
    /// The row takes 2 at least, 2⁻⁵² more than its bound: d = 2⁻⁵², with σ = 1e-12·2 and
    /// ρ = 1e-10·1 both above it. Forcing at upper, x = y = 1 on their lower bounds.
    /// d⁰ = c = (−1, −2), ratios (−1, −2): the dual is −2, attained by y, and d = (1, 0).
    ///
    /// `expandPrimal` returns the forced point (1, 1): on every bound, and over the row's
    /// bound by d. The basis has y basic and the row's logical at its upper bound, and its
    /// own solution puts the row on its bound: x = 1, y = (2 − 2⁻⁵²) − 1 = 1 − 2⁻⁵², which
    /// is b_y − d/a, below the bound of y by d/|a|. The rule accepts a d of up to
    /// 1e-10·|a_ij|·max(1, |b_j|) for every column of the row (ρ), so the column the
    /// exchange makes basic can be outside its bound by 1e-10·max(1, |b_j|): the row's
    /// miss, moved into that column. It is the basis's point that the duals belong to:
    /// (−2)·(2 − 2⁻⁵²) + 1·1 = −3 + 2⁻⁵¹ is its objective, |y|·d above the −3 of the forced
    /// point.
    @Test func aRowForcingWithinRoundingMovesItsMissIntoTheBasicColumn() {
        let lp = denseLP(rows: [[1, 1]], rl: [-inf], ru: [2 - 0x1p-52], c: [-1, -2], xl: [1, 1], xu: [5, 5])
        let alone = Presolve.Options(rules: [.forcingRows])
        let none = Basis(status: [], basic: [])
        #expect(PresolveWorkspace(lp, tolerances: .default, mode: .full, options: alone).forcingSide(row: 0) == .upper)
        let pre = Presolve.run(lp, options: alone)
        #expect(pre.outcome == .solved && pre.expandPrimal([]) == [1, 1] && pre.expandDual([]) == [-2])
        #expect(lp.reducedCosts(forDuals: [-2]) == [1, 0, -2])
        let basis = pre.expandBasis(none, duals: [])
        #expect(basis.status == [.atLower, .basic, .atUpper] && basis.basic == [1] && basicCount(basis) == lp.m)
        #expect(isFactorable(basis, of: lp))                           // the matrix (1)
        #expect(pre.expandBasis(none).status == [.atLower, .atLower, .basic])
        // The point of `expandPrimal`: on its bounds, over the row by d = 2⁻⁵².
        #expect(lp.maxViolation(at: [1, 1]) == (0, 0x1p-52) && lp.internalObjective(at: [1, 1]) == -3)
        // The basis's own solution, by hand: x nonbasic at 1 and the row on its bound, so
        // y = (ru − 1·x) / 1. Below the bound of y by d/a = 2⁻⁵², and on the row.
        let y = (lp.ru[0] - 1 * 1) / 1
        #expect(y == 1 - 0x1p-52 && lp.maxViolation(at: [1, y]) == (0x1p-52, 0))
        #expect(lp.internalObjective(at: [1, y]) == -3 + 0x1p-51 && dualObjective(lp, [-2]) == -3 + 0x1p-51)
    }

    /// The dual of a forcing row that was removed later enters the ratios of one removed
    /// earlier, in the basis as in the duals (review of PRE-08.3).
    ///
    ///     row 0:    x + s          ≤  3      x in [1, 3], s in [2, 5]
    ///     row 1:       −s + u + v  ≤ −2      u, v in [0, 1]
    ///     min −x + 1.5s − 3u + v
    ///
    /// Row 0 takes 3 at least: forcing at upper, x = 1 and s = 2 on their lower bounds.
    /// With s = 2 in its bound, row 1 is `u + v ≤ 0`: forcing too, u = v = 0. (Whole, it
    /// takes −5 at least and is not.)
    ///
    /// Undone from the last. Row 1: d⁰ = (−3, 1) for (u, v) and the ratios are the same:
    /// y₁ = −3, attained by u. Row 0: d⁰_x = −1, and d⁰_s = 1.5 − (−1)·(−3) = −1.5 with the
    /// dual of row 1 in it; ratios (−1, −1.5): y₀ = −1.5, attained by s. Then
    ///
    ///     d = (−1 + 1.5,  1.5 + 1.5 − 3,  −3 + 3,  1 + 3) = (0.5, 0, 0, 4)
    ///     c·x = −1 + 3 = 2 = (−1.5)·3 + (−3)·(−2) + 0.5·1
    ///
    /// So s and u are basic and both logicals are at their upper bounds. Without the dual
    /// of row 1 in the vector, d⁰_s is 1.5, the ratios are (−1, 1.5), the dual −1 and x the
    /// basic column: the wrong one, with d_s = 1.5 + 1 − 3 = −0.5 on a lower bound.
    ///
    /// The basis matrix, the columns s and u over the rows 0 and 1, is | 1 0 ; −1 1 | with
    /// the determinant 1. In the order of the walk (u with row 1, then s with row 0) it is
    /// triangular: s has an entry in row 1, u has none in row 0.
    @Test func aLaterForcingDualEntersTheRatiosOfAnEarlierForcingRow() {
        let lp = denseLP(
            rows: [[1, 1, 0, 0], [0, -1, 1, 1]], rl: [-inf, -inf], ru: [3, -2], c: [-1, 1.5, -3, 1],
            xl: [1, 2, 0, 0], xu: [3, 5, 1, 1])
        let none = Basis(status: [], basic: [])
        #expect(Self.stepNames(lp) == ["forcing row 0", "forcing row 1"])
        let steps = Self.forcingSteps(lp)
        #expect(steps.map(\.row) == [0, 1] && steps.map { $0.columns.map(\.column) } == [[0, 1], [2, 3]])
        #expect(steps.allSatisfy { $0.atUpper && $0.columns.allSatisfy(\.atLower) })
        let pre = Presolve.run(lp, options: Self.withForcingRows)
        #expect(pre.outcome == .solved && pre.expandPrimal([]) == [1, 2, 0, 0] && pre.expandDual([]) == [-1.5, -3])
        #expect(lp.reducedCosts(forDuals: [-1.5, -3]) == [0.5, 0, 0, 4, -1.5, -3])
        #expect(optimalityViolation(lp, x: [1, 2, 0, 0], y: [-1.5, -3]) == 0 && dualObjective(lp, [-1.5, -3]) == 2)
        #expect(lp.internalObjective(at: [1, 2, 0, 0]) == 2)
        let basis = pre.expandBasis(none, duals: [])
        #expect(basis.status == [.atLower, .basic, .basic, .atLower, .atUpper, .atUpper] && basis.basic == [1, 2])
        #expect(basicCount(basis) == lp.m && isFactorable(basis, of: lp))
        // Without duals both logicals are basic and every column is on its bound.
        let statuses = pre.expandBasis(none)
        #expect(statuses.status == [.atLower, .atLower, .atLower, .atLower, .basic, .basic] && statuses.basic == [4, 5])
        #expect(isFactorable(statuses, of: lp))
    }

    /// What the minimum of the forcing dual runs over, and which column attains it.
    @Test func theForcingDualSkipsWhatCannotAttainIt() {
        let alone = Presolve.Options(rules: [.forcingRows])
        func forced(_ column: Int, _ coefficient: Double) -> Presolve.ForcedColumn {
            Presolve.ForcedColumn(column: column, coefficient: coefficient, value: 0, atLower: true)
        }
        // A tie: `2x + y ≤ 0`, x, y in [0, 1], c = (−2, −1). d⁰ = c, ratios (−2/2, −1/1) =
        // (−1, −1): y₀ = −1, the lower column attains it, and d = (−2 + 2, −1 + 1) = (0, 0).
        let tie = denseLP(rows: [[2, 1]], rl: [-inf], ru: [0], c: [-2, -1], xl: [0, 0], xu: [1, 1])
        let tied = Presolve.run(tie, options: alone)
        #expect(tied.outcome == .solved && tied.expandPrimal([]) == [0, 0] && tied.expandDual([]) == [-1])
        #expect(Self.forcingSteps(tie).first?.columns == [forced(0, 2), forced(1, 1)])
        let attained = tied.forcingDual(row: 0, atUpper: true, columns: [forced(0, 2), forced(1, 1)], y: [0])
        #expect(attained.dual == -1 && attained.attaining == 0)
        // The lowest column, not the first listed: the same columns the other way round.
        let turned = tied.forcingDual(row: 0, atUpper: true, columns: [forced(1, 1), forced(0, 2)], y: [0])
        #expect(turned.dual == -1 && turned.attaining == 0)

        // A dual of exactly 0 has no attaining column, though a ratio equals it (review of
        // PRE-08.4): `x + y ≤ 2`, x, y in [1, 5], c = (0, 1). Forcing at upper (the least
        // activity is 1 + 1 = 2). d⁰ = c, ratios (0/1, 1/1) = (0, 1): y₀ = min(0, 0, 1) = 0,
        // the 0 the minimum starts from and not the ratio of x. Nothing is exchanged: both
        // columns at their lower bounds and the logical basic, as without duals.
        let flat = denseLP(rows: [[1, 1]], rl: [-inf], ru: [2], c: [0, 1], xl: [1, 1], xu: [5, 5])
        let level = Presolve.run(flat, options: alone)
        #expect(level.outcome == .solved && level.expandPrimal([]) == [1, 1] && level.expandDual([]) == [0])
        let levelColumns = Self.forcingSteps(flat).first?.columns ?? []
        #expect(levelColumns.map(\.column) == [0, 1] && levelColumns.allSatisfy { $0.atLower && $0.coefficient == 1 })
        let unattained = level.forcingDual(row: 0, atUpper: true, columns: levelColumns, y: [0])
        #expect(unattained.dual == 0 && unattained.attaining == nil)
        let noBasis = Basis(status: [], basic: [])
        let levelBasis = level.expandBasis(noBasis, duals: [])
        #expect(levelBasis.status == [.atLower, .atLower, .basic] && levelBasis.basic == [2])
        #expect(levelBasis == level.expandBasis(noBasis))

        // A stored zero in the row is not a forced column: `x + y + 0·z ≤ 0`, c = (−2, 1, −1).
        // d⁰ = (−2, 1), ratios (−2, 1): y₀ = −2 and d = (0, 3, −1). (The "ratio" of z, −1/0,
        // would make it −∞.)
        let a = SparseCSC(rows: 1, cols: 3, colStart: [0, 1, 2, 3], rowIndex: [0, 0, 0], values: [1, 1, 0])
        let zero = CompiledLP(a: a, c: [-2, 1, -1], xl: [0, 0, 0], xu: [1, 1, 1], rl: [-inf], ru: [0])
        let kept = Presolve.run(zero, options: alone)
        #expect(kept.columnOrigin == [2] && kept.expandDual([]) == [-2])
        #expect(Array(zero.reducedCosts(forDuals: [-2])[0..<3]) == [0, 3, -1])
        #expect(Self.forcingSteps(zero).first?.columns == [forced(0, 1), forced(1, 1)])
        // Handed a coefficient 0 all the same (the rule records none), the function leaves
        // it out; alone, it leaves nothing to run over.
        let withZero = kept.forcingDual(row: 0, atUpper: true, columns: [forced(0, 1), forced(1, 1), forced(2, 0)], y: [0])
        #expect(withZero.dual == -2 && withZero.attaining == 0)
        let onlyZero = kept.forcingDual(row: 0, atUpper: true, columns: [forced(2, 0)], y: [0])
        #expect(onlyZero.dual == 0 && onlyZero.attaining == nil)
        // No column at all: the minimum over nothing is 0, on either side.
        for atUpper in [true, false] {
            let none = kept.forcingDual(row: 0, atUpper: atUpper, columns: [], y: [0])
            #expect(none.dual == 0 && none.attaining == nil, "at upper: \(atUpper)")
        }

        // A row of stored zeros has two entries and is P3's: `0·x + 0·y ≤ 0` is forcing and
        // fixes nothing. Its dual is 0 whatever the costs are, and so is its entry of a ray.
        let nothing = CompiledLP(
            a: SparseCSC(rows: 1, cols: 2, colStart: [0, 1, 2], rowIndex: [0, 0], values: [0, 0]),
            c: [-1, 1], xl: [0, 0], xu: [1, 1], rl: [-inf], ru: [0])
        let emptied = Presolve.run(nothing, options: alone)
        #expect(emptied.statistics.fired(.forcingRows) == 1 && emptied.rowOrigin.isEmpty && emptied.columnOrigin == [0, 1])
        #expect(emptied.expandDual([]) == [0] && emptied.expandDual([], objective: false) == [0])
        #expect(Self.forcingSteps(nothing).first?.columns == [])
    }

    /// A dual ray through a forcing row. `x + y ≤ 0` forces x = y = 0 (x in [0, 5], y in
    /// [0, 1]) and leaves `x + z ≥ 3` as z ≥ 3 with z in [0, 1]: infeasible. In the reduced
    /// problem the multiplier 1 on that row proves it: 1·3 − 1·1 = 2 > 0, the row's lower
    /// bound against the upper bound of z.
    ///
    /// By hand, with the costs left out: d⁰_x = −1·1 = −1 and d⁰_y = 0, ratios (−1, 0),
    /// y₀ = min(0, −1, 0) = −1. The ray (−1, 1) has Aᵀy = (0, −1, 1): it leans on ru₀ = 0,
    /// on rl₁ = 3, on the lower bound 0 of y and on the upper bound 1 of z, and proves
    /// 0 + 3 − 0 − 1 = 2, the value it had. With 0 on the forcing row, (0, 1) has
    /// Aᵀy = (1, 0, 1) and leans on the upper bound 5 of x, which the reduced problem never
    /// used: 3 − 5 − 1 = −3, no proof.
    @Test func aDualRayIsMappedThroughAForcingRow() {
        let lp = denseLP(
            rows: [[1, 1, 0], [1, 0, 1]], rl: [-inf, 3], ru: [0, inf], c: [4, 5, 6], xl: [0, 0, 0], xu: [5, 1, 1])
        let pre = Presolve.run(lp, options: .init(rules: [.forcingRows]))
        #expect(pre.outcome == .reduced && pre.rowOrigin == [1] && pre.columnOrigin == [2])
        #expect(pre.reduced.rl == [3] && pre.reduced.xu == [1])
        #expect(pre.reduced.farkasCheck([1]).certifies && pre.reduced.farkasCheck([1]).value == 2)
        let ray = pre.expandDual([1], objective: false)
        #expect(ray == [-1, 1])
        #expect(lp.farkasCheck(ray).certifies && lp.farkasCheck(ray).value == 2)
        #expect(!lp.farkasCheck([0, 1]).certifies && lp.farkasCheck([0, 1]).value == -3)
        // The costs are no part of a ray. As duals, c = (4, 5, 6) gives d⁰ = (4 − 1, 5) =
        // (3, 5), both ratios on the right side, and y₀ = 0.
        #expect(pre.expandDual([1]) == [0, 1])
    }

    // MARK: Dominated columns (PRE-09)

    /// The rules of v0.1 and P4.
    private static let withDominatedColumns = Presolve.Options(
        rules: Presolve.Options.Rules.v01.union(.dominatedColumns))

    /// P4 alone: whatever leaves the problem, P4 took.
    private static let onlyDominatedColumns = Presolve.Options(rules: [.dominatedColumns])

    /// A workspace with `options` on which no pass has run.
    private static func dominatedWorkspace(
        _ lp: CompiledLP, options: Presolve.Options = withDominatedColumns, mode: Presolve.Mode = .full
    ) -> PresolveWorkspace {
        PresolveWorkspace(lp, tolerances: .default, mode: mode, options: options)
    }

    /// PRE-09.1. Four rows, one of each kind of bounds, and three columns that between them
    /// have every sign in every kind of row; one entry is a stored zero.
    ///
    ///            x0   x1   x2      rl    ru
    ///     r0      1    5   −9      −∞     4     (≤)
    ///     r1      2   −6   10       1    +∞     (≥)
    ///     r2      3   −7    0*     −2     3     (range; 0* is stored)
    ///     r3      4    8  −11      −∞    +∞     (free)
    ///
    /// Lowering x_j can violate a row where a > 0 and rl is finite or a < 0 and ru is finite
    /// (a down-lock); raising it where a > 0 and ru is finite or a < 0 and rl is finite.
    ///
    ///     x0 (+,+,+,+):   down r1, r2 = 2      up r0, r2 = 2
    ///     x1 (+,−,−,+):   down r2 = 1          up r0, r1, r2 = 3
    ///     x2 (−,+,0,−):   down r0, r1 = 2      up none = 0     (the stored zero locks nothing)
    @Test func locksMatchHandCounts() {
        let a = SparseCSC(
            rows: 4, cols: 3, colStart: [0, 4, 8, 12], rowIndex: [0, 1, 2, 3, 0, 1, 2, 3, 0, 1, 2, 3],
            values: [1, 2, 3, 4, 5, -6, -7, 8, -9, 10, 0, -11])
        let lp = CompiledLP(
            a: a, c: [0, 0, 0], xl: [0, 0, 0], xu: [inf, inf, inf], rl: [-inf, 1, -2, -inf], ru: [4, inf, 3, inf])
        var workspace = Self.dominatedWorkspace(lp)
        #expect((0..<3).map { workspace.downLocks(column: $0) } == [2, 1, 2])
        #expect((0..<3).map { workspace.upLocks(column: $0) } == [2, 3, 0])

        // A removed row is not counted. Without r2: x0 down r1, up r0; x1 down none, up r0, r1;
        // x2 as before (its entry there was the stored zero).
        workspace.rowActive[2] = false
        for j in 0..<3 { workspace.columnCount[j] -= 1 }
        #expect((0..<3).map { workspace.downLocks(column: $0) } == [1, 0, 2])
        #expect((0..<3).map { workspace.upLocks(column: $0) } == [1, 2, 0])

        // The working row bounds are the ones read: r1 with its lower side relaxed is a free
        // row. x0 down none, up r0; x1 down none, up r0; x2 down r0, up none.
        workspace.relax(row: 1, side: .lower)
        #expect((0..<3).map { workspace.downLocks(column: $0) } == [0, 0, 1])
        #expect((0..<3).map { workspace.upLocks(column: $0) } == [1, 1, 0])

        // A removed column is in no row of the working problem: nothing locks it.
        workspace.deactivate(column: 0)
        #expect(workspace.downLocks(column: 0) == 0 && workspace.upLocks(column: 0) == 0)
        #expect(workspace.downLocks(column: 2) == 1 && workspace.upLocks(column: 1) == 1)
    }

    /// Instance `seed` of the 100 with planted dominated columns: the planting base with four
    /// columns of kind `.dominated` appended (cost ≥ 0, lower bound 0, no down-lock; value 0
    /// at the known point).
    private static func dominatedInstance(_ seed: UInt64) -> PlantedInstance {
        InstanceGenerator.planted(plantingBase(seed), columns: 4, seed: seed, kinds: [.dominated])
    }

    /// PRE-09.2. Every planted dominated column is removed at value 0, its lower bound: by P4
    /// alone (no other rule is on), beside the rules of v0.1, and beside P2 and P3 too.
    /// With P4 alone every removed column is one firing of P4 and no row goes.
    @Test func plantedDominatedColumnsAreFixed() {
        var plantedColumns = 0
        let everyRule = Presolve.Options(rules: Presolve.Options.Rules.all.union(.dominatedColumns))
        for seed in UInt64(0)..<100 {
            let planted = Self.dominatedInstance(seed)
            let lp = planted.lp
            plantedColumns += planted.plantedColumns.filter { $0.kind == .dominated }.count
            for (name, options) in [("P4", Self.onlyDominatedColumns), ("v01+P4", Self.withDominatedColumns), ("all+P4", everyRule)] {
                let pre = Presolve.run(lp, options: options)
                if case .infeasible(let reason) = pre.outcome {
                    Issue.record("seed \(seed), \(name): a feasible problem was declared infeasible: \(reason)")
                    continue
                }
                let kept = Set(pre.columnOrigin)
                // Every kept column at 1: a removed column's value is the presolve's.
                let x = pre.expandPrimal([Double](repeating: 1, count: pre.reduced.n))
                for column in planted.plantedColumns where column.kind == .dominated {
                    #expect(!kept.contains(Int32(column.index)), "seed \(seed), \(name), column \(column.index)")
                    #expect(x[column.index] == 0, "seed \(seed), \(name), column \(column.index)")
                }
                #expect(pre.statistics.columnsRemoved == pre.removedColumns, "seed \(seed), \(name)")
                #expect(pre.usedRulesBeyondV01, "seed \(seed), \(name)")
                if options == Self.onlyDominatedColumns {
                    #expect(pre.statistics.fired(.dominatedColumns) == pre.removedColumns && pre.removedRows == 0, "seed \(seed)")
                    #expect(pre.removedColumns >= 4, "seed \(seed)")
                }
            }
        }
        #expect(plantedColumns == 400)
    }

    /// The upper-bound case, which the planted family does not have, and what the fixing
    /// moves into the other rows.
    ///
    ///     min −2x + y + z    r0: x + y + z ≥ 4     r1: −2x + y ≤ 7     x in [−1, 3], y, z in [0, 10]
    ///
    /// x: cost −2 ≤ 0; raising it can violate neither row (r0: a > 0 and ru = +∞; r1: a < 0
    /// and rl = −∞): fixed at xu = 3. Then r0 reads y + z ≥ 4 − 1·3 = 1 and r1 reads
    /// y ≤ 7 − (−2)·3 = 13; c0 = −2·3 = −6. y and z cost 1 ≥ 0 and are locked downwards by
    /// r0 (a > 0, rl finite): they stay, in pass 2 as in pass 1.
    @Test func aDominatedColumnGoesToItsUpperBound() {
        let lp = denseLP(
            rows: [[1, 1, 1], [-2, 1, 0]], rl: [4, -inf], ru: [inf, 7], c: [-2, 1, 1], xl: [-1, 0, 0], xu: [3, 10, 10])
        let pre = Presolve.run(lp, options: Self.onlyDominatedColumns)
        #expect(pre.outcome == .reduced && pre.columnOrigin == [1, 2] && pre.rowOrigin == [0, 1])
        #expect(pre.reduced.rl == [1, -inf] && pre.reduced.ru == [inf, 13] && pre.reduced.c0 == -6)
        #expect(pre.reduced.c == [1, 1] && pre.reduced.xl == [0, 0] && pre.reduced.xu == [10, 10])
        #expect(pre.statistics.fired(.dominatedColumns) == 1 && pre.statistics.columnsRemoved == 1)
        #expect(pre.statistics.rowsRemoved == 0 && pre.statistics.boundsTightened == 0 && pre.usedRulesBeyondV01)
        #expect(pre.expandPrimal([7, 8]) == [3, 7, 8] && pre.reducePrimal([3, 7, 8]) == [7, 8])
        // The objective of a point is the same on both sides: −2·3 + 7 + 8 = 9 = −6 + 15.
        #expect(lp.internalObjective(at: [3, 7, 8]) == 9)
        if pre.reduced.n == 2 { #expect(pre.reduced.internalObjective(at: [7, 8]) == 9) }

        // The rule off: the column stays (v0.1 has nothing to say about this model).
        let off = Presolve.run(lp, options: .init(rules: .v01))
        #expect(off.isIdentityMapping && off.statistics.fired(.dominatedColumns) == 0)
        // Mode `.boundsOnly`: since PRE-22.5 the rule fixes x through its bounds there (M2 of
        // §7.3) and keeps the column; the rows keep their bounds and c0 stays 0.
        let boundsOnly = Presolve.run(lp, mode: .boundsOnly, options: Self.onlyDominatedColumns)
        #expect(boundsOnly.isIdentityMapping && boundsOnly.statistics.fired(.dominatedColumns) == 1)
        #expect(boundsOnly.reduced.xl == [3, 0, 0] && boundsOnly.reduced.xu == [3, 10, 10] && boundsOnly.usedRulesBeyondV01)
        #expect(boundsOnly.reduced.rl == lp.rl && boundsOnly.reduced.ru == lp.ru && boundsOnly.reduced.c0 == 0)
        #expect(boundsOnly.statistics.columnsRemoved == 0 && boundsOnly.statistics.boundsTightened == 1)
    }

    /// A column without a cost. `w + y ≤ 10`, w in [2, +∞), y in [0, 20] with cost −1 (locked
    /// upwards by the row, so y stays): w has cost 0 ≥ 0 and no down-lock (a > 0, rl = −∞)
    /// and goes to its lower bound 2; the row reads y ≤ 10 − 2 = 8. The up-lock of w (ru
    /// finite) keeps it from the upper case, which has no finite bound anyway.
    @Test func aCostlessColumnWithAFiniteLowerBoundIsFixedThere() {
        let lp = denseLP(rows: [[1, 1]], rl: [-inf], ru: [10], c: [0, -1], xl: [2, 0], xu: [inf, 20])
        let pre = Presolve.run(lp, options: Self.onlyDominatedColumns)
        #expect(pre.columnOrigin == [1] && pre.reduced.ru == [8] && pre.reduced.rl == [-inf] && pre.reduced.c0 == 0)
        #expect(pre.expandPrimal([5]) == [2, 5] && pre.statistics.fired(.dominatedColumns) == 1)
        // A cost of −0.0 is ≥ 0 and ≤ 0 like 0: the lower-bound case is asked first.
        let negativeZero = denseLP(rows: [[1, 1]], rl: [-inf], ru: [10], c: [-0.0, -1], xl: [2, 0], xu: [inf, 20])
        #expect(Presolve.run(negativeZero, options: Self.onlyDominatedColumns).expandPrimal([5]) == [2, 5])
    }

    /// Cost 0 and neither lock: v is in one row, free on both sides, beside y (cost 1, lower
    /// bound 0: fixed at 0, it has no lock either). Either bound of v keeps an optimum
    /// (`both_bounds_keep_optimum`); the lower one is asked first. With no lower bound the
    /// upper one is taken; with neither the rule does not apply and the column stays.
    @Test func aCostlessColumnWithoutLocksTakesItsLowerBoundFirst() {
        func run(_ lower: Double, _ upper: Double) -> Presolve {
            let lp = denseLP(rows: [[1, 1]], rl: [-inf], ru: [inf], c: [0, 1], xl: [lower, 0], xu: [upper, 9])
            return Presolve.run(lp, options: Self.onlyDominatedColumns)
        }
        let both = run(1, 4)
        #expect(both.columnOrigin == [] && both.expandPrimal([]) == [1, 0])
        let upperOnly = run(-inf, 4)
        #expect(upperOnly.columnOrigin == [] && upperOnly.expandPrimal([]) == [4, 0])
        let neither = run(-inf, inf)
        #expect(neither.columnOrigin == [0] && neither.expandPrimal([7]) == [7, 0])
        #expect(neither.unboundedColumn == nil && neither.statistics.fired(.dominatedColumns) == 1)
    }

    /// A column in an equation is locked both ways and is left alone, whatever its cost:
    /// `x + y = 5`, costs (1, 0), both in [0, 10]. Nothing fires.
    @Test func aColumnInAnEquationIsLeftAlone() {
        let lp = denseLP(rows: [[1, 1]], rl: [5], ru: [5], c: [1, 0], xl: [0, 0], xu: [10, 10])
        let pre = Presolve.run(lp, options: Self.onlyDominatedColumns)
        #expect(pre.isIdentityMapping && pre.statistics.fired(.dominatedColumns) == 0 && !pre.usedRulesBeyondV01)
        #expect(pre.reduced.rl == [5] && pre.reduced.ru == [5])
    }

    /// The proof's S8 (`postsolve_counterexample`): "nothing to repair" needs the column's own
    /// bounds to be consistent. In a pass the singleton rows run just before P4 and can make
    /// them cross; `normalizeBounds` judges that at the start of the next pass, over the
    /// active columns, and a column P4 removed in between would never be judged.
    ///
    ///     min x    r0: x ≥ 2    r1: x ≤ 1    r2: x + y ≤ 10    x, y in [0, 5]
    ///
    /// No x satisfies r0 and r1: infeasible. After the singleton rows x has the bounds
    /// [2, 1], cost 1 ≥ 0 and no down-lock (r2: a > 0, rl = −∞): without a look at the
    /// bounds P4 fixes it at 2 and the problem comes out feasible (y in [0, 5], y ≤ 8).
    @Test func aDominatedColumnWithCrossedBoundsIsInfeasible() {
        let lp = denseLP(
            rows: [[1, 0], [1, 0], [1, 1]], rl: [2, -inf, -inf], ru: [inf, 1, 10], c: [1, 0], xl: [0, 0], xu: [5, 5])
        for options in [Self.withDominatedColumns, Presolve.Options(rules: Presolve.Options.Rules.all.union(.dominatedColumns))] {
            let pre = Presolve.run(lp, options: options)
            guard case .infeasible = pre.outcome else {
                Issue.record("an infeasible problem came out as \(pre.outcome), x = \(pre.expandPrimal([Double](repeating: 0, count: pre.reduced.n)))")
                continue
            }
        }
        // The mirror: cost −1, no up-lock (r2 is x + y ≥ −10: a > 0, ru = +∞).
        let mirror = denseLP(
            rows: [[1, 0], [1, 0], [1, 1]], rl: [2, -inf, -10], ru: [inf, 1, inf], c: [-1, 0], xl: [0, 0], xu: [5, 5])
        if case .infeasible = Presolve.run(mirror, options: Self.withDominatedColumns).outcome {} else {
            Issue.record("the mirror came out feasible")
        }
    }

    /// PRE-09.3. A column whose cost pushes it towards an infinite bound that no row guards
    /// improves forever (`improves_forever_unbounded`): it is recorded, as rule 4 records an
    /// empty column, and it stays in the problem: the engine then finds the reduced problem
    /// unbounded or infeasible.
    ///
    ///     min x − y    x + y ≤ 10    x in (−∞, 5], y in [0, 3]
    ///
    /// x: cost 1 > 0, no down-lock (a > 0, rl = −∞), no lower bound: the ray is −1 on x.
    /// y: cost −1, locked upwards by the row: stays. No step, no firing, no flag, one pass.
    @Test func aDominatedColumnThatImprovesForeverIsRecorded() {
        let down = denseLP(rows: [[1, 1]], rl: [-inf], ru: [10], c: [1, -1], xl: [-inf, 0], xu: [5, 3])
        for options in [Self.onlyDominatedColumns, Self.withDominatedColumns] {
            let pre = Presolve.run(down, options: options)
            #expect(pre.unboundedColumn == 0 && pre.unboundedDirection == -1)
            #expect(pre.outcome == .reduced && pre.columnOrigin == [0, 1] && pre.rowOrigin == [0])
            #expect(pre.isIdentityMapping && pre.statistics == Presolve.Statistics() && !pre.usedRulesBeyondV01)
            #expect(pre.reduced.xl == down.xl && pre.reduced.xu == down.xu && pre.reduced.ru == [10])
        }
        // The mirror: min −x − y, −x + y ≤ 10 (a < 0, rl = −∞: no up-lock), x in [0, +∞).
        let up = denseLP(rows: [[-1, 1]], rl: [-inf], ru: [10], c: [-1, -1], xl: [0, 0], xu: [inf, 3])
        let raised = Presolve.run(up, options: Self.onlyDominatedColumns)
        #expect(raised.unboundedColumn == 0 && raised.unboundedDirection == 1)
        #expect(raised.isIdentityMapping && raised.columnOrigin == [0, 1] && raised.statistics.fired(.dominatedColumns) == 0)

        // The record changes nothing, so it must not ask for another pass: one pass, no step.
        var workspace = Self.dominatedWorkspace(down, options: Self.onlyDominatedColumns)
        var asked = 0
        let halt = workspace.runPasses(stop: {
            asked += 1
            return false
        })
        #expect(halt == nil && asked == 1 && workspace.steps.isEmpty && !workspace.changed)
        #expect(workspace.unboundedColumn == 0 && workspace.columnActive == [true, true])

        // Rule off: nothing is recorded. Mode `.boundsOnly`: since PRE-22.5 the rule runs there
        // (M2 of §7.3) and records the column as mode `.full` does; nothing fires.
        #expect(Presolve.run(down, options: .init(rules: .v01)).unboundedColumn == nil)
        let boundsOnly = Presolve.run(down, mode: .boundsOnly, options: Self.onlyDominatedColumns)
        #expect(boundsOnly.unboundedColumn == 0 && boundsOnly.unboundedDirection == -1)
        #expect(boundsOnly.isIdentityMapping && boundsOnly.statistics == Presolve.Statistics())
        #expect(boundsOnly.reduced.xl == down.xl && boundsOnly.reduced.xu == down.xu)
    }

    /// The first column recorded wins, whichever rule recorded it.
    ///
    ///     min x + 0·y − z    x + y − z ≤ 10    x in (−∞, 5], y in [0, 3], z in [0, +∞)
    ///
    /// x improves forever downwards (as above) and z upwards (cost −1, a < 0 and rl = −∞: no
    /// up-lock, no upper bound). x is met first: column 0, direction −1. On a workspace where
    /// a column was recorded before (as rule 4 records an empty one), P4 leaves that record.
    @Test func aSecondImprovingColumnDoesNotReplaceTheFirst() {
        let lp = denseLP(rows: [[1, 1, -1]], rl: [-inf], ru: [10], c: [1, 0, -1], xl: [-inf, 0, 0], xu: [5, 3, inf])
        let pre = Presolve.run(lp, options: Self.onlyDominatedColumns)
        #expect(pre.unboundedColumn == 0 && pre.unboundedDirection == -1 && pre.columnOrigin == [0, 2])
        var workspace = Self.dominatedWorkspace(lp, options: Self.onlyDominatedColumns)
        workspace.unboundedColumn = 2
        workspace.unboundedDirection = 1
        #expect(workspace.dominatedColumns() == nil)
        #expect(workspace.unboundedColumn == 2 && workspace.unboundedDirection == 1)
    }

    /// With no cost the rule does not apply to an infinite bound (§7.2): w in (−∞, +∞) with
    /// cost 0 in `w + y ≤ 10` has no down-lock and no lower bound. It is left alone and not
    /// recorded; so is the mirror (no up-lock, no upper bound, in `−w + y ≤ 10`).
    @Test func aCostlessUnboundedColumnIsLeftAlone() {
        for sign in [1.0, -1.0] {
            let lp = denseLP(rows: [[sign, 1]], rl: [-inf], ru: [10], c: [0, -1], xl: [-inf, 0], xu: [inf, 3])
            let pre = Presolve.run(lp, options: Self.onlyDominatedColumns)
            #expect(pre.unboundedColumn == nil && pre.isIdentityMapping && pre.columnOrigin == [0, 1], "sign \(sign)")
            #expect(pre.statistics == Presolve.Statistics() && !pre.usedRulesBeyondV01, "sign \(sign)")
        }
    }

    /// The whole run of the presolve on `lp` with `options`, with the steps it recorded.
    private static func dominatedRun(
        _ lp: CompiledLP, options: Presolve.Options
    ) -> (pre: Presolve, steps: [Presolve.Step])? {
        var workspace = dominatedWorkspace(lp, options: options)
        guard workspace.runPasses(stop: { false }) == nil else { return nil }
        return (workspace.assemble(), workspace.steps)
    }

    /// PRE-09.4. The known optimal pair of each of the 100 instances with planted dominated
    /// columns through the presolve and back, with P4 alone, beside v0.1 and beside P2 and
    /// P3. Nothing is added to the duals for a dominated column, and nothing needs to be
    /// (`postsolve_nothing_to_repair`): under the expanded duals the reduced cost of every
    /// column P4 fixed has the sign of the bound it took, to 1e-9; the pair is optimal by
    /// the helper of `postsolvedDualsAreOptimalOnConstructedProblems`; the basis expanded
    /// with those duals has m basic columns, each fixed column nonbasic on its bound unless
    /// a singleton row made that bound (then basic).
    ///
    /// The point: the planted columns come back at 0, their known value. A column of the
    /// base that P4 fixed can come back elsewhere than the known point has it only where its
    /// reduced cost is 0 (another optimal point): then the objective is the same.
    @Test func dominatedColumnsNeedNoDualRepair() {
        var fixedColumns = 0
        var plantedFixed = 0
        // (The default rules before P8, PRE-16.6: a column P8 merged comes back with the sum of
        // the two, not with the known value of one, and this test is of P4.)
        let everyRule = Presolve.Options(rules: Presolve.Options.Rules.all.subtracting(.duplicateColumns).union(.dominatedColumns))
        for seed in UInt64(0)..<100 {
            let planted = Self.dominatedInstance(seed)
            let lp = planted.lp
            #expect(optimalityViolation(lp, x: planted.primal, y: planted.dual) <= 1e-7, "seed \(seed): the planted pair")
            let plantedIndices = Set(planted.plantedColumns.map(\.index))
            let knownD = lp.reducedCosts(forDuals: planted.dual)
            for (name, options) in [("P4", Self.onlyDominatedColumns), ("v01+P4", Self.withDominatedColumns), ("all+P4", everyRule)] {
                let label = "seed \(seed), \(name)"
                guard let (pre, steps) = Self.dominatedRun(lp, options: options) else {
                    Issue.record("\(label): a feasible problem was not reduced")
                    continue
                }
                let reducedX = pre.reducePrimal(planted.primal)
                #expect(reducedX == pre.columnOrigin.map { planted.primal[Int($0)] }, "\(label)")
                var reducedY = pre.rowOrigin.map { planted.dual[Int($0)] }
                // As in `postsolvedDualsAreOptimalOnConstructedProblems`: a dual on a side P2 relaxed.
                for k in 0..<pre.reduced.m {
                    let onARelaxedSide = (reducedY[k] > 0 && pre.reduced.rl[k] == -inf) || (reducedY[k] < 0 && pre.reduced.ru[k] == inf)
                    if onARelaxedSide { reducedY[k] = 0 }
                }
                let x = pre.expandPrimal(reducedX)
                let y = pre.expandDual(reducedY)
                if options == Self.onlyDominatedColumns {
                    // No row left the problem and nothing is added: the duals are the known ones.
                    #expect(y == planted.dual, "\(label)")
                }
                #expect(optimalityViolation(lp, x: x, y: y) <= 1e-7, "\(label): the postsolved pair")
                let objective = lp.internalObjective(at: planted.primal)
                #expect(abs(lp.internalObjective(at: x) - objective) <= 1e-9 * (1 + abs(objective)), "\(label): objective")
                let d = lp.reducedCosts(forDuals: y)
                let basis = pre.expandBasis(Self.basisOfColumns(for: pre.reduced), duals: reducedY)
                #expect(basicCount(basis) == lp.m && basis.basic.count == lp.m, "\(label)")
                for step in steps {
                    guard case .dominatedColumn(let column, let value, let atUpper) = step else { continue }
                    fixedColumns += 1
                    #expect(x[column] == value, "\(label), column \(column)")
                    #expect(atUpper ? d[column] <= 1e-9 : d[column] >= -1e-9, "\(label), column \(column): d = \(d[column])")
                    let onItsBound: BasisStatus = lp.xl[column] == lp.xu[column] ? .fixed : (atUpper ? .atUpper : .atLower)
                    if options == Self.onlyDominatedColumns {
                        // No singleton row was removed: the bound is the column's own.
                        #expect(basis.status[column] == onItsBound, "\(label), column \(column)")
                        #expect(value == (atUpper ? lp.xu[column] : lp.xl[column]), "\(label), column \(column)")
                    } else {
                        #expect(basis.status[column] == onItsBound || basis.status[column] == .basic, "\(label), column \(column)")
                    }
                    if plantedIndices.contains(column) {
                        plantedFixed += 1
                        #expect(!atUpper && value == 0 && planted.primal[column] == 0, "\(label), column \(column)")
                    } else if x[column] != planted.primal[column] {
                        // Elsewhere than the known point: only with a reduced cost of 0 there.
                        #expect(abs(knownD[column]) <= 1e-9, "\(label), column \(column)")
                    }
                }
                // A basis of the planted problem goes down and comes back with the same statuses
                // on what was kept.
                let back = pre.reduceBasis(basis)
                #expect(back.status.count == pre.reduced.n + pre.reduced.m, "\(label)")
            }
        }
        // Every planted column was P4's in the run with P4 alone (400), and the base has more.
        #expect(plantedFixed >= 400 && fixedColumns >= plantedFixed)
    }

    /// A dominated column on a bound that a singleton row made (the step order of the
    /// header of `PresolveRules+DominatedColumns.swift`).
    ///
    ///     min x − y    r0: x ≥ 2    r1: x + y ≤ 10    x in [0, 5], y in [0, 3]
    ///
    /// Pass 1: r0 becomes the bound x ≥ 2; x (cost 1, no down-lock in r1) is fixed at 2 and
    /// r1 reads y ≤ 8. Pass 2: r1 is a singleton row that tightens nothing (3 < 8); y
    /// (cost −1, no row left) is fixed at its upper bound 3. Solved: (2, 3), value −1.
    ///
    /// The original problem has no bound of x at 2: it is r0's. r1 has slack (5 < 10): dual
    /// 0. So d_x = 1 − y₀ must be 0 with x basic: y₀ = 1 = d_x / a, and r0's logical is
    /// nonbasic at its lower bound. d_y = −1 on y's own upper bound. Dual objective:
    /// 1·2 + (−1)·3 = −1.
    @Test func aDominatedColumnOnASingletonRowsBoundIsBasic() {
        let lp = denseLP(rows: [[1, 0], [1, 1]], rl: [2, -inf], ru: [inf, 10], c: [1, -1], xl: [0, 0], xu: [5, 3])
        let pre = Presolve.run(lp, options: Self.withDominatedColumns)
        #expect(pre.outcome == .solved && pre.expandPrimal([]) == [2, 3])
        #expect(pre.statistics.fired(.dominatedColumns) == 2 && pre.statistics.fired(.singletonRows) == 2)
        #expect(pre.statistics.rowsRemoved == 2 && pre.statistics.columnsRemoved == 2 && pre.statistics.boundsTightened == 1)
        let none = Basis(status: [], basic: [])
        // Without duals: x is basic, r0's logical nonbasic at lower, y at upper, r1's logical basic.
        let basis = pre.expandBasis(none)
        #expect(basis.status == [.basic, .atUpper, .atLower, .basic] && basis.basic == [0, 3])
        #expect(basicCount(basis) == 2 && isFactorable(basis, of: lp))
        // With duals: the same basis, and the row has the column's reduced cost.
        #expect(pre.expandBasis(none, duals: []) == basis)
        let y = pre.expandDual([])
        #expect(y == [1, 0])
        #expect(Array(lp.reducedCosts(forDuals: y)[0..<2]) == [0, -1])
        #expect(optimalityViolation(lp, x: [2, 3], y: y) == 0 && dualObjective(lp, y) == -1)
        #expect(pre.reduceBasis(basis) == none && pre.reducePrimal([2, 3]) == [])

        // The mirror, on an upper bound that a row with a negative coefficient made.
        //
        //     min −x + y    r0: −x ≥ −4    r1: x + y ≥ 1    x in [0, 9], y in [0, 3]
        //
        // Pass 1: x ≤ 4; x (cost −1, no up-lock: r1 has a > 0 and ru = +∞) is fixed at 4;
        // r1 reads y ≥ −3. Pass 2: r1 goes (tightens nothing), y (cost 1) is fixed at 0.
        // r1 has slack (4 > 1): dual 0. d_x = −1 − (−1)·y₀ = 0 gives y₀ = −1 / −1 = 1 ≥ 0 on a
        // ≥ row; its logical is at the row's lower bound −4. Dual objective 1·(−4) = −4.
        let mirror = denseLP(rows: [[-1, 0], [1, 1]], rl: [-4, 1], ru: [inf, inf], c: [-1, 1], xl: [0, 0], xu: [9, 3])
        let second = Presolve.run(mirror, options: Self.withDominatedColumns)
        #expect(second.outcome == .solved && second.expandPrimal([]) == [4, 0])
        let mirrored = second.expandBasis(none)
        #expect(mirrored.status == [.basic, .atLower, .atLower, .basic] && isFactorable(mirrored, of: mirror))
        #expect(second.expandBasis(none, duals: []) == mirrored)
        let z = second.expandDual([])
        #expect(z == [1, 0])
        #expect(optimalityViolation(mirror, x: [4, 0], y: z) == 0 && dualObjective(mirror, z) == -4)
    }

    /// The status of a dominated column, on both sides, where the bound is the column's own.
    ///
    /// The model of `aDominatedColumnGoesToItsUpperBound`: x at its upper bound 3. The reduced
    /// problem `min y + z, y + z ≥ 1, y ≤ 13` has the optimal basis y basic at 1, z at 0, r0
    /// at its lower bound with the dual 1 (d_y = 1 − 1 = 0), r1 basic. Expanded: x `.atUpper`
    /// with d_x = −2 − 1·1 − (−2)·0 = −3 ≤ 0; value −6 + 1 = −5 = 1·4 + (−3)·3.
    @Test func aDominatedColumnIsNonbasicAtTheBoundItTook() {
        let lp = denseLP(
            rows: [[1, 1, 1], [-2, 1, 0]], rl: [4, -inf], ru: [inf, 7], c: [-2, 1, 1], xl: [-1, 0, 0], xu: [3, 10, 10])
        let pre = Presolve.run(lp, options: Self.onlyDominatedColumns)
        let reducedBasis = Basis(status: [.basic, .atLower, .atLower, .basic], basic: [0, 3])
        for basis in [pre.expandBasis(reducedBasis), pre.expandBasis(reducedBasis, duals: [1, 0])] {
            #expect(basis.status == [.atUpper, .basic, .atLower, .atLower, .basic] && basis.basic == [1, 4])
            #expect(isFactorable(basis, of: lp) && pre.reduceBasis(basis) == reducedBasis)
        }
        let y = pre.expandDual([1, 0])
        #expect(y == [1, 0] && pre.expandDual([1, 0], objective: false) == [1, 0])
        #expect(Array(lp.reducedCosts(forDuals: y)[0..<3]) == [-3, 0, 0])
        #expect(optimalityViolation(lp, x: pre.expandPrimal([1, 0]), y: y) == 0 && dualObjective(lp, y) == -5)

        // The lower side: w in [2, +∞) of `aCostlessColumnWithAFiniteLowerBoundIsFixedThere`.
        let lower = denseLP(rows: [[1, 1]], rl: [-inf], ru: [10], c: [0, -1], xl: [2, 0], xu: [inf, 20])
        let atLower = Presolve.run(lower, options: Self.onlyDominatedColumns)
        let kept = Basis(status: [.basic, .atUpper], basic: [0])
        #expect(atLower.expandBasis(kept).status == [.atLower, .basic, .atUpper])

        // A column the original problem fixes (2 ≤ w ≤ 2; rule 1 is off here) is `.fixed`.
        let fixed = denseLP(rows: [[1, 1]], rl: [-inf], ru: [10], c: [0, -1], xl: [2, 0], xu: [2, 20])
        let asFixed = Presolve.run(fixed, options: Self.onlyDominatedColumns)
        #expect(asFixed.columnOrigin == [1] && asFixed.expandBasis(kept).status == [.fixed, .basic, .atUpper])
    }

    /// PRE-09.6. P4 is MILP-safe (§7.2): an integer column is fixed like any other, at a
    /// bound that is whole. The default rules round the bounds of an integer column inward
    /// (rule 6) before the column is taken (`ceil_lower_keeps_mfeasible`,
    /// `ceil_optimum_with_lower`: ⌈l⌉ is the right value, a fractional l is not).
    ///
    ///     min x − y    x + y ≤ 8    x integer, y in [0, 3]
    ///
    /// The row is not redundant for the bounds used below (x + y reaches 10), so the column
    /// is P4's and not rule 4's. x (cost 1, no down-lock) goes to its lower bound; then the
    /// row is a singleton that tightens nothing (y ≤ 8 − x ≥ 3) and y (cost −1) goes to 3.
    @Test func aDominatedIntegerColumnIsFixedAtAnInteger() {
        func run(_ lower: Double, _ upper: Double, cost: Double = 1, rows: [[Double]] = [[1, 1]], rl: [Double] = [-inf], ru: [Double] = [8]) -> Presolve {
            let lp = denseLP(rows: rows, rl: rl, ru: ru, c: [cost, -1], xl: [lower, 0], xu: [upper, 3], integer: [0])
            return Presolve.run(lp)
        }
        // A whole bound: x in [3, 7] is fixed at 3.
        let whole = run(3, 7)
        #expect(whole.outcome == .solved && whole.expandPrimal([]) == [3, 3])
        #expect(whole.statistics.fired(.dominatedColumns) == 2 && whole.statistics.fired(.integerRounding) == 0)
        // A fractional stored bound: x in [0.5, 7.5] is [1, 7] for an integer; fixed at ⌈0.5⌉ = 1.
        let fractional = run(0.5, 7.5)
        #expect(fractional.outcome == .solved && fractional.expandPrimal([]) == [1, 3])
        #expect(fractional.statistics.fired(.integerRounding) == 1 && fractional.statistics.boundsTightened == 2)
        // The upper side: with cost −1 and the row `x + y ≥ 2` (no up-lock; not redundant:
        // x + y can be 1), ⌊7.5⌋ = 7; the row then reads y ≥ −5.
        let upper = run(0.5, 7.5, cost: -1, rl: [2], ru: [inf])
        #expect(upper.outcome == .solved && upper.expandPrimal([]) == [7, 3])
        // A fractional bound that a singleton row makes in the same pass, just before P4:
        // `2x ≥ 3` gives x ≥ 1.5 on x in [0, 7]. The rule rounds before it takes the column
        // (its own call of `normalizeBounds`): ⌈1.5⌉ = 2, not 1.5.
        let made = run(0, 7, rows: [[2, 0], [1, 1]], rl: [3, -inf], ru: [inf, 8])
        #expect(made.outcome == .solved && made.expandPrimal([]) == [2, 3])
        // No whole value between the bounds: x in [0.25, 0.75] is infeasible for an integer.
        #expect({ if case .infeasible = run(0.25, 0.75).outcome { return true } else { return false } }())
    }

    /// PRE-09.6: P4 is among the default rules.
    @Test func dominatedColumnsAreInTheDefaultRules() {
        #expect(Presolve.Options.Rules.all.contains(.dominatedColumns) && Presolve.Options().rules == .all)
        #expect(!Presolve.Options.Rules.v01.contains(.dominatedColumns))
    }

    // MARK: Slack column singletons (PRE-10)

    /// P5 alone: whatever leaves the problem, P5 took.
    private static let onlySlackColumns = Presolve.Options(rules: [.slackColumns])
    /// The rules of v0.1 and P5.
    private static let withSlackColumns = Presolve.Options(rules: Presolve.Options.Rules.v01.union(.slackColumns))
    /// The default rules and P5 (the union says so whether or not `.all` holds it).
    private static let allAndSlackColumns = Presolve.Options(rules: Presolve.Options.Rules.all.union(.slackColumns))

    /// A workspace with `options` on which no pass has run.
    private static func slackWorkspace(
        _ lp: CompiledLP, options: Presolve.Options = onlySlackColumns, mode: Presolve.Mode = .full
    ) -> PresolveWorkspace {
        PresolveWorkspace(lp, tolerances: .default, mode: mode, options: options)
    }

    /// Instance `seed` of the 100 with planted slacks: the planting base with four columns of
    /// kind `.slack` appended (coefficient −1 in a row that becomes `= 0`, cost 0, the bounds
    /// the row had; fewer than four where the base has no room: the list says how many).
    private static func slackInstance(_ seed: UInt64) -> PlantedInstance {
        InstanceGenerator.planted(plantingBase(seed), columns: 4, seed: seed, kinds: [.slack])
    }

    /// PRE-10.1. A slack is a continuous active column with working cost 0 and exactly one
    /// entry that is not 0 in an active row; that entry is finite.
    ///
    ///            x0   x1   x2   x3   x4   x5   x6   x7
    ///     r0     −1    1    1    1    .    .    .    .
    ///     r1      .    .    .    1    2    .    .    .
    ///     r2      .    .    .    .   0*   0*    3    3        (0*: a stored zero)
    ///     cost    0    0    1    0  −0.0   0   NaN   0
    ///             .   int   .    .    .    .    .   fixed at 4
    ///
    /// x0: one entry, no cost: a slack. x1: integer (the proof's T7): not. x2: a cost: not.
    /// x3: two rows: not. x4: one entry that is not 0 (the stored zero in r2 is no entry) and
    /// a cost of −0.0, which is 0: a slack. x5: a stored zero alone is no entry: not. x6: a
    /// NaN cost is not 0: not. x7: a slack whose bounds are equal is a slack.
    @Test func slackSingletonsAreRecognised() {
        let a = SparseCSC(
            rows: 3, cols: 8, colStart: [0, 1, 2, 3, 5, 7, 8, 9, 10], rowIndex: [0, 0, 0, 0, 1, 1, 2, 2, 2, 2],
            values: [-1, 1, 1, 1, 1, 2, 0, 0, 3, 3])
        let lp = CompiledLP(
            a: a, c: [0, 0, 1, 0, -0.0, 0, .nan, 0], xl: [0, 0, 0, 0, 0, 0, 0, 4], xu: [10, 10, 10, 10, 10, 10, 10, 4],
            rl: [0, 0, 0], ru: [5, 5, 5], integerColumns: [1])
        var workspace = Self.slackWorkspace(lp)
        #expect((0..<8).map { workspace.isSlackSingleton(column: $0) } == [true, false, false, false, true, false, false, true])
        // The entry the rule will use: the row and the coefficient.
        #expect(workspace.slackEntry(column: 0).map { [Double($0.row), $0.coefficient] } == [0, -1])
        #expect(workspace.slackEntry(column: 4).map { [Double($0.row), $0.coefficient] } == [1, 2])
        #expect(workspace.slackEntry(column: 7).map { [Double($0.row), $0.coefficient] } == [2, 3])
        #expect(workspace.slackEntry(column: 3) == nil && workspace.slackEntry(column: 5) == nil)

        // An entry in a removed row does not count. Without r1: x3 is left with r0 alone and
        // is a slack; x4 is left with its stored zero and is none.
        workspace.rowActive[1] = false
        workspace.columnCount[3] -= 1
        workspace.columnCount[4] -= 1
        #expect((0..<8).map { workspace.isSlackSingleton(column: $0) } == [true, false, false, true, false, false, false, true])
        #expect(workspace.slackEntry(column: 3).map { [Double($0.row), $0.coefficient] } == [0, 1])

        // The working costs are the ones read (P6 will change them).
        workspace.c[0] = 1
        workspace.c[2] = 0
        #expect(!workspace.isSlackSingleton(column: 0) && workspace.isSlackSingleton(column: 2))
        // A column that is not active is no slack.
        workspace.deactivate(column: 7)
        #expect(!workspace.isSlackSingleton(column: 7))

        // An entry that is not finite is no entry a row can be widened by: not a slack.
        for bad in [Double.infinity, -Double.infinity, Double.nan] {
            let one = SparseCSC(rows: 1, cols: 2, colStart: [0, 1, 2], rowIndex: [0, 0], values: [bad, 1])
            let odd = CompiledLP(a: one, c: [0, 1], xl: [0, 0], xu: [1, 1], rl: [0], ru: [5])
            #expect(!Self.slackWorkspace(odd).isSlackSingleton(column: 0), "entry \(bad)")
        }

        // The planted family: every planted slack is one, in its row, with the coefficient −1.
        var plantedSlacks = 0
        for seed in UInt64(0)..<100 {
            let planted = Self.slackInstance(seed)
            let fresh = Self.slackWorkspace(planted.lp)
            for column in planted.plantedColumns where column.kind == .slack {
                plantedSlacks += 1
                #expect(fresh.isSlackSingleton(column: column.index), "seed \(seed), column \(column.index)")
                let entry = fresh.slackEntry(column: column.index)
                #expect(entry?.row == column.row && entry?.coefficient == -1, "seed \(seed), column \(column.index)")
            }
        }
        #expect(plantedSlacks >= 100)
    }

    /// The whole run of the presolve on `lp` with `options`, with the steps it recorded and
    /// the workspace it ended in; `nil` where the run ended infeasible.
    private static func slackRun(
        _ lp: CompiledLP, options: Presolve.Options = onlySlackColumns
    ) -> (pre: Presolve, steps: [Presolve.Step], workspace: PresolveWorkspace)? {
        var workspace = slackWorkspace(lp, options: options)
        guard workspace.runPasses(stop: { false }) == nil else { return nil }
        return (workspace.assemble(), workspace.steps, workspace)
    }

    /// The `.slackColumn` steps among `steps`, each as its seven numbers.
    private static func slackSteps(_ steps: [Presolve.Step]) -> [[Double]] {
        steps.compactMap { step in
            guard case .slackColumn(let column, let row, let a, let lower, let upper, let rowLower, let rowUpper) = step
            else { return nil }
            return [Double(column), Double(row), a, lower, upper, rowLower, rowUpper]
        }
    }

    private static func isInfeasible(_ pre: Presolve) -> Bool {
        if case .infeasible = pre.outcome { return true }
        return false
    }

    /// PRE-10.2. On the 100 planted instances every `.slack` column is removed, those with an
    /// infinite bound too: by P5 alone, beside the rules of v0.1, and beside the default rules.
    /// With P5 alone every removed column is one firing of P5, no row goes, and no slack is
    /// left behind (no guard of the rule declines a column of the family).
    @Test func plantedSlacksAreRemoved() {
        var plantedSlacks = 0
        var withAnInfiniteBound = 0
        for seed in UInt64(0)..<100 {
            let planted = Self.slackInstance(seed)
            let lp = planted.lp
            let slacks = planted.plantedColumns.filter { $0.kind == .slack }
            plantedSlacks += slacks.count
            withAnInfiniteBound += slacks.filter { lp.xl[$0.index] == -inf || lp.xu[$0.index] == inf }.count
            for (name, options) in [("P5", Self.onlySlackColumns), ("v01+P5", Self.withSlackColumns), ("all+P5", Self.allAndSlackColumns)] {
                guard let (pre, steps, workspace) = Self.slackRun(lp, options: options) else {
                    Issue.record("seed \(seed), \(name): a feasible problem was declared infeasible")
                    continue
                }
                let kept = Set(pre.columnOrigin)
                for column in slacks {
                    #expect(!kept.contains(Int32(column.index)), "seed \(seed), \(name), column \(column.index)")
                }
                #expect(pre.statistics.columnsRemoved == pre.removedColumns, "seed \(seed), \(name)")
                #expect(pre.usedRulesBeyondV01, "seed \(seed), \(name)")
                #expect(Self.slackSteps(steps).count == pre.statistics.fired(.slackColumns), "seed \(seed), \(name)")
                if options == Self.onlySlackColumns {
                    #expect(pre.statistics.fired(.slackColumns) == pre.removedColumns && pre.removedRows == 0, "seed \(seed)")
                    #expect(pre.removedColumns >= slacks.count, "seed \(seed)")
                    // Every planted slack was P5's, in its planted row, with the coefficient −1
                    // and the bounds of the problem (nothing else ran).
                    let taken = Self.slackSteps(steps)
                    for column in slacks {
                        let j = column.index
                        let expected: [Double] = [Double(j), Double(column.row ?? -1), -1, lp.xl[j], lp.xu[j]]
                        #expect(taken.contains { Array($0[0..<5]) == expected }, "seed \(seed), column \(j)")
                    }
                    // Nothing the rule calls a slack is left.
                    #expect(!(0..<lp.n).contains { workspace.isSlackSingleton(column: $0) }, "seed \(seed)")
                    // No bound of the reduced problem is a NaN.
                    #expect(!pre.reduced.rl.contains { $0.isNaN } && !pre.reduced.ru.contains { $0.isNaN }, "seed \(seed)")
                }
            }
        }
        #expect(plantedSlacks >= 100 && withAnInfiniteBound > 0)
    }

    /// The widening by hand, both signs of the coefficient.
    ///
    ///     min x + y    r0: 3 ≤ x + y + a·s ≤ 8    x, y in [0, 10], s in [1, 4] with no cost
    ///
    /// a = 2:  rl ← 3 − 2·4 = −5,  ru ← 8 − 2·1 = 6.
    /// a = −2: rl ← 3 − (−2)·1 = 5, ru ← 8 − (−2)·4 = 16.
    /// The step has the column's and the row's bounds as they were. The row keeps two
    /// columns; its activity is that of x and y alone (0 to 20). Exact data: nothing is
    /// rounded. What moved into each side is that side's own product (fix cycle of PRE-10,
    /// defect A; this test pinned one number for both sides, `rowShift == [8]`, before):
    /// a = 2: |2·4| = 8 into the lower side, |2·1| = 2 into the upper side; a = −2:
    /// |−2·1| = 2 into the lower side, |−2·4| = 8 into the upper side. Nothing was
    /// substituted, so `rowShift` is 0.
    @Test func aSlackIsRemovedAndItsRowWidened() {
        for (a, lower, upper, movedLower, movedUpper) in [(2.0, -5.0, 6.0, 8.0, 2.0), (-2.0, 5.0, 16.0, 2.0, 8.0)] {
            let lp = denseLP(rows: [[1, 1, a]], rl: [3], ru: [8], c: [1, 1, 0], xl: [0, 0, 1], xu: [10, 10, 4])
            guard let (pre, steps, workspace) = Self.slackRun(lp) else {
                Issue.record("a = \(a): infeasible")
                continue
            }
            #expect(pre.outcome == .reduced && pre.columnOrigin == [0, 1] && pre.rowOrigin == [0], "a = \(a)")
            #expect(pre.reduced.rl == [lower] && pre.reduced.ru == [upper] && pre.reduced.c0 == 0, "a = \(a)")
            #expect(pre.reduced.c == [1, 1] && pre.reduced.xl == [0, 0] && pre.reduced.xu == [10, 10], "a = \(a)")
            #expect(pre.statistics.fired(.slackColumns) == 1 && pre.statistics.columnsRemoved == 1, "a = \(a)")
            #expect(pre.statistics.rowsRemoved == 0 && pre.statistics.boundsTightened == 0 && pre.usedRulesBeyondV01, "a = \(a)")
            #expect(Self.slackSteps(steps) == [[2, 0, a, 1, 4, 3, 8]] && steps.count == 1, "a = \(a)")
            #expect(workspace.columnActive == [true, true, false] && workspace.rowCount == [2], "a = \(a)")
            #expect(workspace.rlRounding == [0] && workspace.ruRounding == [0], "a = \(a)")
            #expect(
                workspace.rowShift == [0] && workspace.rlWidening == [movedLower] && workspace.ruWidening == [movedUpper],
                "a = \(a): \(workspace.rowShift) \(workspace.rlWidening) \(workspace.ruWidening)")
            #expect(workspace.shift(row: 0, side: .lower) == movedLower && workspace.shift(row: 0, side: .upper) == movedUpper)
            #expect(workspace.minActivity(row: 0) == 0 && workspace.maxActivity(row: 0) == 20, "a = \(a)")
            #expect(pre.reducePrimal([7, 8, 9]) == [7, 8], "a = \(a)")

            // The rule off: the column stays (v0.1 has nothing to say about this model).
            let off = Presolve.run(lp, options: .init(rules: .v01))
            #expect(off.isIdentityMapping && off.statistics.fired(.slackColumns) == 0, "a = \(a)")
            // Mode `.boundsOnly`: the rule removes, so it does nothing there.
            let boundsOnly = Presolve.run(lp, mode: .boundsOnly, options: Self.onlySlackColumns)
            #expect(boundsOnly.isIdentityMapping && boundsOnly.statistics.fired(.slackColumns) == 0 && !boundsOnly.usedRulesBeyondV01)
            #expect(boundsOnly.reduced.rl == lp.rl && boundsOnly.reduced.ru == lp.ru && boundsOnly.reduced.xl == lp.xl)
        }
        // A slack whose bounds are equal (rule 1 is off): the widening is the substitution.
        // s = 4, a = 2: both sides lose 8: [3 − 8, 8 − 8] = [−5, 0].
        let fixed = denseLP(rows: [[1, 1, 2]], rl: [3], ru: [8], c: [1, 1, 0], xl: [0, 0, 4], xu: [10, 10, 4])
        let asFixed = Presolve.run(fixed, options: Self.onlySlackColumns)
        #expect(asFixed.columnOrigin == [0, 1] && asFixed.reduced.rl == [-5] && asFixed.reduced.ru == [0])
        // A column of the same shape with a cost is no slack and stays.
        let costly = denseLP(rows: [[1, 1, 2]], rl: [3], ru: [8], c: [1, 1, 1], xl: [0, 0, 1], xu: [10, 10, 4])
        #expect(Presolve.run(costly, options: Self.onlySlackColumns).isIdentityMapping)
    }

    /// Each pattern of infinite bounds: an infinite bound of the slack makes the side of the
    /// row it supplies infinite, and no NaN comes of it.
    ///
    ///     3 ≤ x + y + a·s ≤ 8
    ///
    ///     a = 2:   s in [1, +∞): rl ← 3 − 2·(+∞) = −∞, ru ← 8 − 2 = 6
    ///              s in (−∞, 4]: rl ← 3 − 8 = −5,     ru ← 8 − 2·(−∞) = +∞
    ///              s free:       (−∞, +∞)
    ///     a = −2:  s in [1, +∞): rl ← 3 + 2 = 5,      ru ← 8 + 2·(+∞) = +∞
    ///              s in (−∞, 4]: rl ← 3 + 2·(−∞) = −∞, ru ← 8 + 8 = 16
    ///              s free:       (−∞, +∞)
    ///
    /// A side of the row that is infinite before stays there (`−∞ − 2·(+∞)` is −∞, and no
    /// arithmetic is done on it): `x + y + 2s ≤ 8` with s in [1, +∞) gives (−∞, 6], and with
    /// s in (−∞, 4] the free row.
    @Test func aSlackWithAnInfiniteBoundOpensItsRow() {
        let cases: [(a: Double, xl: Double, xu: Double, rl: Double, ru: Double, lower: Double, upper: Double)] = [
            (2, 1, inf, 3, 8, -inf, 6), (2, -inf, 4, 3, 8, -5, inf), (2, -inf, inf, 3, 8, -inf, inf),
            (-2, 1, inf, 3, 8, 5, inf), (-2, -inf, 4, 3, 8, -inf, 16), (-2, -inf, inf, 3, 8, -inf, inf),
            (2, 1, inf, -inf, 8, -inf, 6), (2, -inf, 4, -inf, 8, -inf, inf), (-2, 1, inf, 3, inf, 5, inf),
        ]
        for (index, test) in cases.enumerated() {
            let lp = denseLP(
                rows: [[1, 1, test.a]], rl: [test.rl], ru: [test.ru], c: [1, 1, 0], xl: [0, 0, test.xl], xu: [10, 10, test.xu])
            guard let (pre, steps, workspace) = Self.slackRun(lp) else {
                Issue.record("case \(index): infeasible")
                continue
            }
            #expect(pre.columnOrigin == [0, 1] && pre.rowOrigin == [0], "case \(index)")
            #expect(pre.reduced.rl == [test.lower] && pre.reduced.ru == [test.upper], "case \(index): \(pre.reduced.rl) \(pre.reduced.ru)")
            #expect(Self.slackSteps(steps) == [[2, 0, test.a, test.xl, test.xu, test.rl, test.ru]], "case \(index)")
            // A side that became infinite is infinite exactly: nothing rounded is left in it.
            #expect(workspace.rlRounding == [0] && workspace.ruRounding == [0], "case \(index)")
            // A side that is or becomes infinite keeps nothing of what was moved; nothing was substituted.
            #expect(workspace.rowShift == [0] && workspace.rowCount == [2], "case \(index)")
            #expect(workspace.rlWidening[0].isFinite && workspace.ruWidening[0].isFinite, "case \(index)")
            #expect(test.lower.isFinite || workspace.rlWidening == [0], "case \(index)")
            #expect(test.upper.isFinite || workspace.ruWidening == [0], "case \(index)")
        }
    }

    /// The proof's T1 is false without consistent bounds (`project_crossed_column`): a slack
    /// whose own bounds cross, widened into its row, hides an infeasible problem. The rule
    /// judges the bounds of a column before it takes it, as P4 does.
    ///
    ///     min x    r0: s ≥ 2    r1: s ≤ 1    r2: x + s ≤ 10    x in [0, 5], s in [0, 5], no cost on s
    ///
    /// No s satisfies r0 and r1. After the singleton rows of the first pass s has the bounds
    /// [2, 1] and is in r2 alone: widened without a look, r2 reads x ≤ 10 − 2 = 8 and the
    /// problem comes out feasible.
    @Test func aSlackWithCrossedBoundsIsInfeasible() {
        // The rule itself, on a workspace whose slack has crossed bounds: a reason.
        let one = denseLP(rows: [[1, 1]], rl: [-inf], ru: [10], c: [1, 0], xl: [0, 0], xu: [5, 5])
        var workspace = Self.slackWorkspace(one)
        workspace.setBounds(column: 1, lower: 2, upper: 1)
        let reason = workspace.slackColumns()
        #expect(reason != nil && workspace.columnActive == [true, true] && workspace.steps.isEmpty, "\(reason ?? "no reason")")

        let lp = denseLP(
            rows: [[0, 1], [0, 1], [1, 1]], rl: [2, -inf, -inf], ru: [inf, 1, 10], c: [1, 0], xl: [0, 0], xu: [5, 5])
        for options in [Self.withSlackColumns, Self.allAndSlackColumns] {
            #expect(Self.isInfeasible(Presolve.run(lp, options: options)))
        }
        // Bounds that cross by rounding noise are one value, as everywhere (`normalizeBounds`):
        // 2 and 2 − 2⁻⁵¹ collapse to their midpoint and the slack is taken with it.
        var noisy = Self.slackWorkspace(one)
        noisy.setBounds(column: 1, lower: 2, upper: 2 - 0x1p-51)
        #expect(noisy.slackColumns() == nil && noisy.columnActive == [true, false])
        #expect(Self.slackSteps(noisy.steps).first.map { $0[3] == $0[4] } == true)
    }

    /// `project_crossed_row`: a row whose own bounds cross, widened by a slack, hides an
    /// infeasible problem.
    ///
    ///     5 ≤ x + y + s ≤ 3    x, y in [0, 10], s in [0, 10] with no cost
    ///
    /// Widened: 5 − 10 = −5 ≤ x + y ≤ 3 − 0 = 3, which x = y = 0 satisfies. Nothing in the
    /// presolve judges `rl > ru` on a row with two or more columns (P1's test passes: the
    /// activity runs from 0 to 30); the engines judge it on the problem they are handed
    /// (`firstCrossedBound`). So the rule judges it before it widens, by the package's one
    /// definition of crossed (`CompiledLP.boundsCross`).
    @Test func aSlackInARowWithCrossedBoundsIsInfeasible() {
        let lp = denseLP(rows: [[1, 1, 1]], rl: [5], ru: [3], c: [1, 1, 0], xl: [0, 0, 0], xu: [10, 10, 10])
        #expect(lp.firstCrossedBound()?.isRow == true)
        // Without the rule the row is handed on as it is, for the engine to judge.
        let without = Presolve.run(lp, options: .init(rules: .v01))
        #expect(without.outcome == .reduced && without.reduced.firstCrossedBound()?.isRow == true)
        for options in [Self.onlySlackColumns, Self.withSlackColumns, Self.allAndSlackColumns] {
            #expect(Self.isInfeasible(Presolve.run(lp, options: options)))
        }
        // The mirror with a negative entry and a half-open slack: 5 ≤ x + y − s ≤ 3, s ≥ 0
        // would widen to 5 ≤ x + y.
        let mirror = denseLP(rows: [[1, 1, -1]], rl: [5], ru: [3], c: [1, 1, 0], xl: [0, 0, 0], xu: [10, 10, inf])
        #expect(Self.isInfeasible(Presolve.run(mirror, options: Self.onlySlackColumns)))
        // Row bounds that cross by less than the engines call crossed (5 + 2⁻⁴⁰ above 5: the
        // engines read an equation) are not judged and not widened: the column stays.
        let noisy = denseLP(rows: [[1, 1, 1]], rl: [5 + 0x1p-40], ru: [5], c: [1, 1, 0], xl: [0, 0, 0], xu: [10, 10, 10])
        #expect(noisy.firstCrossedBound() == nil)
        let kept = Presolve.run(noisy, options: Self.onlySlackColumns)
        #expect(kept.isIdentityMapping && kept.statistics.fired(.slackColumns) == 0)
    }

    /// The proof's T7 (`integer_slack_counterexample`): an integer slack is left alone.
    /// `x = 1/2` as `2s = 1` beside y: s integer in [0, 1] stays, whatever the other rules.
    @Test func anIntegerSlackIsLeftAlone() {
        let lp = denseLP(rows: [[1, 2]], rl: [1], ru: [1], c: [1, 0], xl: [0, 0], xu: [5, 1], integer: [1])
        let pre = Presolve.run(lp, options: Self.onlySlackColumns)
        #expect(pre.isIdentityMapping && pre.statistics.fired(.slackColumns) == 0 && !pre.usedRulesBeyondV01)
        // The same column continuous is taken: 1 − 2·1 = −1 ≤ y ≤ 1 − 0 = 1.
        let continuous = denseLP(rows: [[1, 2]], rl: [1], ru: [1], c: [1, 0], xl: [0, 0], xu: [5, 1])
        let taken = Presolve.run(continuous, options: Self.onlySlackColumns)
        #expect(taken.columnOrigin == [0] && taken.reduced.rl == [-1] && taken.reduced.ru == [1])
    }

    /// The widening is arithmetic on a row bound, and its rounding is accounted as
    /// `substitute` accounts its own (item 1 of what a later rule must keep: P3's E).
    ///
    ///     1 ≤ x + y + a·s ≤ 2    a = the double 0.1,    s in [1, 3]
    ///
    /// By `fractions.Fraction` (python3 -I; a = 0.1, exact rationals of the doubles):
    ///
    ///     p = fl(a·3) = 0x1.3333333333334p-2,  a·3 − p = −2⁻⁵⁵;   fl(1 − p) = 0x1.6666666666666p-1, exact
    ///     q = fl(a·1) = a, exact;   fl(2 − q) = 0x1.e666666666666p+0,  (2 − q) − fl(2 − q) = 1.5·2⁻⁵⁴
    ///
    /// so the lower side carries 2⁻⁵⁵ (the product's) and the upper side 1.5·2⁻⁵⁴ (the
    /// difference's). Each side is, bit for bit, what `substitute` leaves on that side for
    /// the same product: the lower side as for s = 3, the upper side as for s = 1.
    @Test func theRoundingOfAWideningIsAccounted() {
        let a = 0.1
        let lp = denseLP(rows: [[1, 1, a]], rl: [1], ru: [2], c: [1, 1, 0], xl: [0, 0, 1], xu: [10, 10, 3])
        var workspace = Self.slackWorkspace(lp)
        #expect(workspace.slackColumns() == nil)
        #expect(workspace.rl == [0x1.6666666666666p-1] && workspace.ru == [0x1.e666666666666p+0])
        #expect(workspace.rlRounding == [0x1p-55] && workspace.ruRounding == [0x1.8p-54])
        // Each side keeps the magnitude of its own product: p on the lower side, q = a on the upper.
        #expect(workspace.rowCount == [2] && workspace.rowShift == [0])
        #expect(workspace.rlWidening == [0x1.3333333333334p-2] && workspace.ruWidening == [a])
        var atUpper = Self.slackWorkspace(lp)
        atUpper.substitute(row: 0, coefficient: a, value: 3)
        var atLower = Self.slackWorkspace(lp)
        atLower.substitute(row: 0, coefficient: a, value: 1)
        #expect(workspace.rl == atUpper.rl && workspace.rlRounding == atUpper.rlRounding)
        #expect(workspace.ru == atLower.ru && workspace.ruRounding == atLower.ruRounding)
        // The negative entry takes the other bound for each side: rl loses a·xl, ru a·xu.
        // −a·1 and −a·3 are the negated products; 1 + 0.1 and 2 + fl(0.3) as `substitute` has them.
        let negative = denseLP(rows: [[1, 1, -a]], rl: [1], ru: [2], c: [1, 1, 0], xl: [0, 0, 1], xu: [10, 10, 3])
        var mirrored = Self.slackWorkspace(negative)
        #expect(mirrored.slackColumns() == nil)
        var low = Self.slackWorkspace(negative)
        low.substitute(row: 0, coefficient: -a, value: 1)
        var high = Self.slackWorkspace(negative)
        high.substitute(row: 0, coefficient: -a, value: 3)
        #expect(mirrored.rl == low.rl && mirrored.rlRounding == low.rlRounding)
        #expect(mirrored.ru == high.ru && mirrored.ruRounding == high.ruRounding)
        // `widen` by itself, on a side that is infinite and on an infinite bound: no NaN, and
        // the numbers of the sides that are infinite are 0.
        var open = Self.slackWorkspace(denseLP(rows: [[1, 1, a]], rl: [-inf], ru: [2], c: [1, 1, 0], xl: [0, 0, -inf], xu: [10, 10, 3]))
        open.widen(row: 0, coefficient: a, lower: -inf, upper: 3)
        #expect(open.rl == [-inf] && open.ru == [inf] && open.rlRounding == [0] && open.ruRounding == [0] && open.rowShift == [0])
        #expect(open.rlWidening == [0] && open.ruWidening == [0])
    }

    /// A stored zero of the slack in another row is no entry of that row, and the row's
    /// count loses it with the column (a row counted too long is missed by the singleton and
    /// the empty-row rules).
    ///
    ///            x    s        r0: 1 ≤ x + s ≤ 4,  r1: x + 0*·s ≤ 9;  s in [0, 2]
    ///     r0     1    1        s leaves: r0 reads 1 − 2 = −1 ≤ x ≤ 4 − 0 = 4; r1 is untouched
    ///     r1     1    0*       and counts one column.
    @Test func aStoredZeroOfASlackLeavesItsRowWithTheColumn() {
        let a = SparseCSC(rows: 2, cols: 2, colStart: [0, 2, 4], rowIndex: [0, 1, 0, 1], values: [1, 1, 1, 0])
        let lp = CompiledLP(a: a, c: [1, 0], xl: [0, 0], xu: [10, 2], rl: [1, -inf], ru: [4, 9])
        var workspace = Self.slackWorkspace(lp)
        #expect(workspace.rowCount == [2, 2])
        #expect(workspace.slackColumns() == nil)
        #expect(workspace.rowCount == [1, 1] && workspace.rl == [-1, -inf] && workspace.ru == [4, 9])
        // r0 lost 1·2 on its lower side and 1·0 on its upper side; r1 lost nothing.
        #expect(workspace.rowShift == [0, 0] && workspace.rlWidening == [2, 0] && workspace.ruWidening == [0, 0])
        #expect(workspace.ruRounding == [0, 0] && !workspace.columnActive[1])
    }

    /// Fix cycle of PRE-10, defect A. A slack with equal bounds, xl = xu = v, moves the same
    /// product a·v into both sides of its row, so the widening leaves the row exactly as
    /// the fixed-column rule does, which substitutes the column at v: the same bounds, the
    /// same rounding numbers, the same count, and on each side the same size for a verdict,
    /// |fl(a·v)| (`substitute` adds it to `rowShift`, the widening to each side's own
    /// number), so the same tolerance of the empty-row check and of P1's verdict. Of the
    /// empty-row check (as revised 2026-12-12, §4.3) both numbers are the same: the relative
    /// one, 1e-7·(1 + |fl(a·v)|), and the one of rounding, which reads the same size and
    /// the same accounted rounding.
    ///
    ///     1 ≤ x + y + a·s ≤ 2,   x, y in [0, 10],   s fixed at v
    ///
    /// Entries and values large and small, exact and rounded, both signs, a product that
    /// underflows. The reference workspace is a row that no widening touched: it reads
    /// `rowShift` itself on both sides.
    @Test func aFixedSlackLeavesItsRowAsTheFixedColumnRuleDoes() {
        let entries: [Double] = [1, -1, 0.1, -3e7, 1e-9, 2.5e10, -0x1p-600]
        let values: [Double] = [0, 1, -2, 0.1, 1e10, -3e-8, 0x1p-500]
        for a in entries {
            for v in values {
                let lp = denseLP(rows: [[1, 1, a]], rl: [1], ru: [2], c: [1, 1, 0], xl: [0, 0, v], xu: [10, 10, v])
                var widened = Self.slackWorkspace(lp)
                #expect(widened.slackColumns() == nil && !widened.columnActive[2], "a \(a), v \(v)")
                var fixed = Self.slackWorkspace(lp, options: .init(rules: [.fixedColumns]))
                #expect(fixed.fixedColumns() == nil && !fixed.columnActive[2], "a \(a), v \(v)")
                let moved = abs(a * v)
                #expect(fixed.rowShift == [moved] && widened.rowShift == [0], "a \(a), v \(v): \(widened.rowShift)")
                #expect(
                    widened.rl[0].bitPattern == fixed.rl[0].bitPattern && widened.ru[0].bitPattern == fixed.ru[0].bitPattern,
                    "a \(a), v \(v): [\(widened.rl[0]), \(widened.ru[0])] against [\(fixed.rl[0]), \(fixed.ru[0])]")
                #expect(widened.rlRounding == fixed.rlRounding && widened.ruRounding == fixed.ruRounding, "a \(a), v \(v)")
                #expect(widened.rowCount == fixed.rowCount && widened.rowCount == [2], "a \(a), v \(v)")
                for side in [PresolveWorkspace.RowSide.lower, .upper] {
                    #expect(
                        fixed.shift(row: 0, side: side) == moved && widened.shift(row: 0, side: side) == moved,
                        "a \(a), v \(v), \(side): \(widened.shift(row: 0, side: side)) against \(moved)")
                    #expect(fixed.relativeEmptyRowTolerance(row: 0, side: side) == 1e-7 * (1 + moved), "a \(a), v \(v), \(side)")
                    #expect(
                        widened.roundingEmptyRowTolerance(row: 0, side: side) == fixed.roundingEmptyRowTolerance(row: 0, side: side),
                        "a \(a), v \(v), \(side)")
                    #expect(
                        widened.emptyRowTolerance(row: 0, side: side) == fixed.emptyRowTolerance(row: 0, side: side),
                        "a \(a), v \(v), \(side)")
                }
                for atMinimum in [true, false] {
                    #expect(
                        widened.activityVerdictTolerance(row: 0, atMinimum: atMinimum)
                            == fixed.activityVerdictTolerance(row: 0, atMinimum: atMinimum), "a \(a), v \(v), \(atMinimum)")
                }
            }
        }
    }

    /// Fix cycle of PRE-10, defect A, the other direction: the repair refuses no healthy
    /// case. A side that a widening moved by 1e10 is judged at 1e10, with the same verdict
    /// as when the column is fixed at the bound that supplies that side and substituted.
    ///
    ///     lower side:  1e10 + 100 + δ ≤ x + a·s ≤ 3e10,    a·s in [0, 1e10],    then x = 100
    ///     upper side:  −3e10 ≤ x + a·s ≤ −1e10 − 100 − δ,   a·s in [−1e10, 0],   then x = −100
    ///
    /// Lower side: the widening takes 1e10 off rl (a = 1: s at its upper bound 1e10; a = −1:
    /// s at its lower bound −1e10) and 0 off ru: rl = 100 + δ, ru = 3e10, exact (δ is a
    /// multiple of 2⁻¹⁹, the unit in the last place of 1e10, and every number is under 2⁵³
    /// of those). x leaves at 100: rl = δ. The empty row asks δ ≤ 0 and misses by δ. What
    /// moved into the lower side is 1e10 + 100, between 2³³ and 2³⁴: its rounding floor is
    /// 4·2⁻¹⁹ = 2⁻¹⁷ = 7.6e-6, nothing was rounded, so the tolerance of the side is 2⁻¹⁷
    /// (the empty-row check as revised 2026-12-12, §4.3): δ = 2⁻¹⁸ passes and δ = 2⁻¹⁶ does
    /// not. Into the upper side moved the 100 of x alone: judged at that size the tolerance
    /// would be 1e-7 (4·ulp(100) = 5.7e-14 is below it) and δ = 2⁻¹⁸ = 3.8e-6 would be
    /// refused, so the test still tells the two sizes apart. Upper side: the mirror image,
    /// ru = −δ. With s fixed at the supplying bound the fixed-column rule leaves the same
    /// judged bound and `rowShift` = 1e10 + 100: the same verdicts.
    ///
    /// Before the revision the tolerance was 1e-7·(1 + 100 + 1e10) = 1000.0000101 and the
    /// two misses of this test were 500 and 2000. A miss of 500 beside 1e10 is refused now
    /// (finding G1 of the closing review of group PRE-10).
    @Test func aSideMovedByAWideningIsJudgedAtWhatMovedIntoIt() {
        let cases: [(a: Double, lower: Double, upper: Double, supplying: Double, lowerSide: Bool)] = [
            (1, 0, 1e10, 1e10, true), (-1, -1e10, 0, -1e10, true), (1, -1e10, 0, -1e10, false), (-1, 0, 1e10, 1e10, false),
        ]
        for (index, test) in cases.enumerated() {
            for (miss, refused) in [(0x1p-18, false), (0x1p-16, true)] {
                let rl = test.lowerSide ? 1e10 + 100 + miss : -3e10
                let ru = test.lowerSide ? 3e10 : -1e10 - 100 - miss
                let value: Double = test.lowerSide ? 100 : -100
                // x leaves at `value`, as a fixed column would; whether the empty row is refused.
                func emptied(_ workspace: inout PresolveWorkspace) -> Bool {
                    workspace.setBounds(column: 0, lower: value, upper: value)
                    workspace.substitute(row: 0, coefficient: 1, value: value)
                    workspace.deactivate(column: 0)
                    return workspace.emptyRowViolation(0) != nil
                }
                let lp = denseLP(
                    rows: [[1, test.a]], rl: [rl], ru: [ru], c: [1, 0], xl: [-1000, test.lower], xu: [1000, test.upper])
                var widened = Self.slackWorkspace(lp)
                #expect(widened.slackColumns() == nil && !widened.columnActive[1], "case \(index), miss \(miss)")
                let widenedRefused = emptied(&widened)
                #expect((test.lowerSide ? widened.rl : widened.ru) == [test.lowerSide ? miss : -miss], "case \(index), miss \(miss)")
                #expect(
                    widened.shift(row: 0, side: test.lowerSide ? .lower : .upper) == 1e10 + 100,
                    "case \(index), miss \(miss): \(widened.rowShift) \(widened.rlWidening) \(widened.ruWidening)")
                #expect(
                    widened.shift(row: 0, side: test.lowerSide ? .upper : .lower) == 100,
                    "case \(index), miss \(miss): \(widened.rowShift) \(widened.rlWidening) \(widened.ruWidening)")
                let fixedLP = denseLP(
                    rows: [[1, test.a]], rl: [rl], ru: [ru], c: [1, 0], xl: [-1000, test.supplying], xu: [1000, test.supplying])
                var fixed = Self.slackWorkspace(fixedLP, options: .init(rules: [.fixedColumns]))
                #expect(fixed.fixedColumns() == nil && !fixed.columnActive[1], "case \(index), miss \(miss)")
                let fixedRefused = emptied(&fixed)
                #expect(fixed.rowShift == [1e10 + 100], "case \(index), miss \(miss)")
                #expect((test.lowerSide ? fixed.rl : fixed.ru) == [test.lowerSide ? miss : -miss], "case \(index), miss \(miss)")
                #expect(
                    widenedRefused == refused && fixedRefused == refused,
                    "case \(index), miss \(miss): widened \(widenedRefused), fixed \(fixedRefused)")
            }
        }
    }

    /// Fix cycle of PRE-10, defect A, the second reader: P1's verdict tolerance reads the
    /// side its test is on (`L_i > ru + τ` the upper side, `U_i < rl − τ` the lower side).
    ///
    ///     5e9 ≤ x + y + s ≤ 5e9,   x, y in [0, 10],   s in [0, 1e10]
    ///
    /// The widening takes 1·1e10 off the lower side and 1·0 off the upper side: the row is
    /// [−5e9, 5e9]. The bounds' magnitudes, as given and as stored, are all 5e9, so the
    /// first term of the verdict's tolerance is 1e-7·5e9 on both sides. What moved: 1e10
    /// into the lower side, 0 into the upper side. The summed contributions: 10 + 10 at the
    /// maximum, 0 at the minimum. So τ is the largest of 1e-7·5e9, 1e-7·1e10 and 1e-7·20
    /// for the lower side, which is 1e-7·1e10, and the largest of 1e-7·5e9, 0 and 0 for the
    /// upper side, which is 1e-7·5e9: half of the lower side's.
    @Test func theVerdictOfP1ReadsWhatMovedIntoTheSideItJudges() {
        let lp = denseLP(rows: [[1, 1, 1]], rl: [5e9], ru: [5e9], c: [1, 1, 0], xl: [0, 0, 0], xu: [10, 10, 1e10])
        var workspace = Self.slackWorkspace(lp)
        #expect(workspace.slackColumns() == nil)
        #expect(workspace.rl == [-5e9] && workspace.ru == [5e9])
        #expect(workspace.activityVerdictTolerance(row: 0, atMinimum: false) == 1e-7 * 1e10)
        #expect(workspace.activityVerdictTolerance(row: 0, atMinimum: true) == 1e-7 * 5e9)
    }

    /// Fix cycle of PRE-10, defect B. The direction a removed slack takes in a ray
    /// (`slackRay` in `SlackColumns.lean`): 0 where the direction ρ of its row over the
    /// other columns keeps the row's own recession (a finite rl asks 0 ≤ ρ, a finite ru
    /// asks ρ ≤ 0), else −ρ/a, which puts the row's direction at ρ + a·(−ρ/a) = 0
    /// (`slack_ray_row_zero`). By hand, for a = 2 and a = −2:
    ///
    ///     row as it was    ρ = −3     ρ = 0     ρ = 3
    ///     [1, 5]           3/a        0         −3/a
    ///     [1, +∞)          3/a        0         0
    ///     (−∞, 5]          0          0         −3/a
    ///     (−∞, +∞)         0          0         0
    @Test func aSlackTakesTheDirectionItsRowAsksOfIt() {
        for a in [2.0, -2.0] {
            let table: [(rl: Double, ru: Double, expected: [Double])] = [
                (1, 5, [3 / a, 0, -3 / a]), (1, inf, [3 / a, 0, 0]), (-inf, 5, [0, 0, -3 / a]), (-inf, inf, [0, 0, 0]),
            ]
            for row in table {
                for (k, rho) in [-3.0, 0.0, 3.0].enumerated() {
                    let t = Presolve.slackRay(activity: rho, coefficient: a, rowLower: row.rl, rowUpper: row.ru)
                    #expect(t == row.expected[k], "a \(a), row [\(row.rl), \(row.ru)], ρ \(rho): \(t)")
                    // What the proof says of the value: the row's direction with the slack keeps
                    // the row's recession (`slack_ray_good`).
                    let direction = rho + a * t
                    #expect((!row.rl.isFinite || direction >= 0) && (!row.ru.isFinite || direction <= 0), "a \(a), ρ \(rho)")
                }
            }
        }
    }

    /// Fix cycle of PRE-10, defect B: a ray of the reduced problem comes back with its
    /// slacks moving (`slack_ray_recession`). P5 alone, by hand.
    ///
    /// One slack: `min −x + y`, `x − y − s = 0`, x, y, s ≥ 0 (y has a cost, so s is the
    /// only slack). The rule leaves `x − y ≥ 0` (rl ← 0 + 1·0, ru ← 0 + 1·∞). The direction
    /// (2, 1) of the reduced problem has ρ = 2 − 1 = 1, and the row as given has ru = 0: s
    /// takes −1/(−1) = 1, and (2, 1, 1) keeps the equation, with the slope −2 + 1 = −1. The
    /// direction (1, 1) has ρ = 0: s stays. With s left at 0, (2, 1, 0) moves the row by 1
    /// against ru = 0; `rayCheck` measures on the ray scaled by its largest entry, 2: 1/2.
    ///
    /// Two slacks of one row: `x − s − 2t = 0`, s in [0, 4], t ≥ 0. s is taken first: the
    /// row is `0 ≤ x − 2t ≤ 4`; then t: `x ≥ 0`. Back, for the direction (1) of x: t is
    /// undone first, with the row as it was then, [0, 4], and ρ = 1 over x alone: 1 ≤ 0
    /// fails, so t takes −1/(−2) = 1/2. Then s, with the row [0, 0] and ρ = 1 − 2·(1/2) = 0
    /// over x and t: s stays, as a column with two bounds must. (1, 0, 1/2) keeps the
    /// equation: 1 − 0 − 1 = 0.
    @Test func aRayOfTheReducedProblemMovesTheSlacksOfItsRows() {
        let one = denseLP(rows: [[1, -1, -1]], rl: [0], ru: [0], c: [-1, 1, 0], xl: [0, 0, 0], xu: [inf, inf, inf])
        let pre = Presolve.run(one, options: Self.onlySlackColumns)
        #expect(pre.columnOrigin == [0, 1] && pre.reduced.rl == [0] && pre.reduced.ru == [inf])
        #expect(pre.expandPrimalRay([2, 1]) == [2, 1, 1])
        #expect(pre.expandPrimalRay([1, 1]) == [1, 1, 0])
        #expect(one.rayCheck([2, 1, 1]) == nil && one.rayCheck([2, 1, 0]) == 0.5)
        #expect(pre.unboundedColumnRay() == nil)                                  // P5 alone records no improving column

        let two = denseLP(rows: [[1, -1, -2]], rl: [0], ru: [0], c: [-1, 0, 0], xl: [0, 0, 0], xu: [inf, 4, inf])
        let both = Presolve.run(two, options: Self.onlySlackColumns)
        #expect(both.columnOrigin == [0] && both.reduced.rl == [0] && both.reduced.ru == [inf])
        #expect(both.expandPrimalRay([1]) == [1, 0, 0.5])
        #expect(both.expandPrimalRay([0]) == [0, 0, 0])
        #expect(two.rayCheck([1, 0, 0.5]) == nil)
    }

    /// Fix cycle of PRE-10, defect B, on the model it was found on and its neighbours, by
    /// hand. In each, `min −x` with x ≥ 0 improves forever and the one row holds x and a
    /// slack; with every rule on, the slack is taken, the row goes, and x is recorded as
    /// the improving column. The ray of the problem as given:
    ///
    ///     x − s = 0,  s ≥ 0:        (1, 1).   ρ = 1, ru = 0 is finite: s takes −1/(−1).
    ///     x − 2s = 0, s ≥ 0:        (1, 1/2). s takes −1/(−2).
    ///     x + s = 0,  s ≤ 0:        (1, −1).  s takes −1/1, and may fall forever.
    ///     −3 ≤ x − s ≤ 3, s ≥ 0:    (1, 1).   ρ = 1 and ru = 3 is finite.
    ///     x − s ≥ 0,  s ≥ 0:        (1, 0).   ρ = 1 ≥ 0 and there is no upper bound: s stays.
    ///
    /// In the first four the column alone, (1, 0), is no ray: the row moves by 1 against a
    /// finite upper bound.
    @Test func theRayOfAnImprovingColumnMovesTheSlacksOfItsRows() {
        let models: [(a: Double, rl: Double, ru: Double, sl: Double, su: Double, ray: [Double], alone: Bool)] = [
            (-1, 0, 0, 0, inf, [1, 1], false), (-2, 0, 0, 0, inf, [1, 0.5], false), (1, 0, 0, -inf, 0, [1, -1], false),
            (-1, -3, 3, 0, inf, [1, 1], false), (-1, 0, inf, 0, inf, [1, 0], true),
        ]
        for (index, model) in models.enumerated() {
            let lp = denseLP(rows: [[1, model.a]], rl: [model.rl], ru: [model.ru], c: [-1, 0], xl: [0, model.sl], xu: [inf, model.su])
            #expect(lp.rayCheck(model.ray) == nil, "model \(index)")
            #expect((lp.rayCheck([1, 0]) == nil) == model.alone, "model \(index)")
            let pre = Presolve.run(lp, options: Self.allAndSlackColumns)
            #expect(pre.unboundedColumn == 0 && pre.unboundedDirection == 1, "model \(index): \(pre.outcome)")
            #expect(pre.unboundedColumnRay() == model.ray, "model \(index): \(String(describing: pre.unboundedColumnRay()))")
        }
        // No column recorded, no ray: a model with an optimum.
        let bounded = denseLP(rows: [[1, -1]], rl: [0], ru: [0], c: [1, 0], xl: [0, 0], xu: [inf, inf])
        #expect(Presolve.run(bounded, options: Self.allAndSlackColumns).unboundedColumnRay() == nil)
    }

    /// PRE-10.3. The known point of each of the 100 instances with planted slacks through the
    /// presolve and back, with P5 alone, beside v0.1 and beside the default rules: the
    /// expanded point is feasible (`maxViolation` ≤ 1e-9 on bounds and rows) and has the
    /// known objective to 1e-9; every slack the rule took is inside its bounds exactly, and
    /// inside the working bounds its step carries.
    @Test func slacksExpandToAFeasiblePoint() {
        var slacks = 0
        for seed in UInt64(0)..<100 {
            let planted = Self.slackInstance(seed)
            let lp = planted.lp
            let objective = lp.internalObjective(at: planted.primal)
            for (name, options) in [("P5", Self.onlySlackColumns), ("v01+P5", Self.withSlackColumns), ("all+P5", Self.allAndSlackColumns)] {
                let label = "seed \(seed), \(name)"
                guard let (pre, steps, _) = Self.slackRun(lp, options: options) else {
                    Issue.record("\(label): a feasible problem was not reduced")
                    continue
                }
                let x = pre.expandPrimal(pre.reducePrimal(planted.primal))
                let violation = lp.maxViolation(at: x)
                #expect(violation.bounds <= 1e-9 && violation.rows <= 1e-9, "\(label): \(violation)")
                #expect(abs(lp.internalObjective(at: x) - objective) <= 1e-9 * (1 + abs(objective)), "\(label): objective")
                for step in Self.slackSteps(steps) {
                    slacks += 1
                    let j = Int(step[0])
                    #expect(lp.xl[j] <= x[j] && x[j] <= lp.xu[j], "\(label), column \(j): \(x[j])")
                    #expect(step[3] <= x[j] && x[j] <= step[4], "\(label), column \(j): \(x[j])")
                }
            }
        }
        #expect(slacks >= 300)
    }

    /// The four stages of the value rule by hand (`slack_value_good`), on the rule's own
    /// function and through `expandPrimal`.
    ///
    ///     3 ≤ x + y + 2s ≤ 8,  s in [1, 4]:  widened −5 ≤ r ≤ 6 with r = x + y
    ///
    ///     r = −5 (the widened lower bound, supplied by xu):  s = 4;      −5 + 8 = 3
    ///     r = 6  (the widened upper bound, supplied by xl):  s = 1;       6 + 2 = 8
    ///     r = 2:   xl keeps the row (2 + 2 = 4):             s = 1
    ///     r = −3:  xl does not (−1 < 3), xu does (5):        s = 4
    ///     r = 0.5: xl gives 2.5 < 3, xu gives 8.5 > 8:       s = (3 − 0.5)/2 = 1.25;  0.5 + 2.5 = 3
    ///
    ///     3 ≤ x + y − 2s ≤ 8,  s in [1, 4]:  widened 5 ≤ r ≤ 16
    ///
    ///     r = 5 (lower, supplied by xl):  s = 1;   r = 16 (upper, supplied by xu):  s = 4
    ///     r = 9:    xl keeps the row (7):                    s = 1
    ///     r = 10.5: xl gives 8.5 > 8, xu gives 2.5 < 3:      s = (3 − 10.5)/(−2) = 3.75;  10.5 − 7.5 = 3
    ///
    /// No lower side: x + y + 2s ≤ 8, s ≤ 4 (no lower bound): no widened bound is finite;
    /// r = 3: xu gives 11 > 8; s = (8 − 3)/2 = 2.5. Nothing finite at all: s = 0.
    @Test func aSlackTakesAValueByTheFourStages() {
        func value(_ r: Double, _ a: Double, _ xl: Double = 1, _ xu: Double = 4, _ rl: Double = 3, _ ru: Double = 8) -> Double {
            Presolve.slackValue(activity: r, coefficient: a, lower: xl, upper: xu, rowLower: rl, rowUpper: ru)
        }
        #expect(value(-5, 2) == 4 && value(6, 2) == 1)
        #expect(value(2, 2) == 1 && value(-3, 2) == 4)
        #expect(value(0.5, 2) == 1.25)
        #expect(value(5, -2) == 1 && value(16, -2) == 4)
        #expect(value(9, -2) == 1 && value(10.5, -2) == 3.75)
        #expect(value(3, 2, -inf, 4, -inf, 8) == 2.5)
        #expect(value(3, 2, -inf, inf, -inf, inf) == 0 && value(-7, -2, -inf, inf, -inf, inf) == 0)
        // A free row and a slack with a bound: the bound (the lower one first).
        #expect(value(3, 2, 1, 4, -inf, inf) == 1 && value(3, 2, -inf, 4, -inf, inf) == 4)
        // A reduced point beyond a widened bound (an engine's tolerance): the supplying bound,
        // never a value outside the column's bounds.
        #expect(value(-5.5, 2) == 4 && value(6.5, 2) == 1)

        // Through `expandPrimal`, with x and y in [−10, 10], each half of r.
        for (a, points) in [(2.0, [(-5.0, 4.0), (6, 1), (2, 1), (-3, 4), (0.5, 1.25)]), (-2.0, [(5, 1), (16, 4), (9, 1), (10.5, 3.75)])] {
            let lp = denseLP(rows: [[1, 1, a]], rl: [3], ru: [8], c: [1, 1, 0], xl: [-10, -10, 1], xu: [10, 10, 4])
            let pre = Presolve.run(lp, options: Self.onlySlackColumns)
            for (r, s) in points {
                let x = pre.expandPrimal([r / 2, r / 2])
                #expect(x == [r / 2, r / 2, s], "a = \(a), r = \(r): \(x)")
                #expect(lp.maxViolation(at: x).rows == 0 && lp.maxViolation(at: x).bounds == 0, "a = \(a), r = \(r)")
            }
        }
    }

    /// r is the row without the slack over the columns the row had when the rule ran: a
    /// column fixed before is in the row's working bounds, not in r, and a second slack of
    /// the same row finds the first one's range there.
    ///
    ///     x + z + s + t = 10,   z fixed at 2,  s in [0, 3],  t in [0, 4],  x in [0, 20]
    ///
    /// Rule 1 takes z: x + s + t = 8. P5 takes s (column 2): 5 ≤ x + t ≤ 8, then t
    /// (column 3): 1 ≤ x ≤ 8, which the singleton rule makes a bound of x in the next pass.
    /// (Rule 4 is left out: it would send x, then in no row, to its lower bound.)
    /// Back from x = 6: t sees r = 6 in 5 ≤ r + t ≤ 8: its lower bound 0 keeps the row;
    /// s sees r = 6 + 0 in 8 ≤ r + s ≤ 8: neither 0 nor 3 does; s = (8 − 6)/1 = 2.
    /// Back from x = 1 (the widened lower bound of t's step, supplied by its upper bound):
    /// t = 4; s sees r = 5: the lower bound 8 − 3 of its own widened row: s = 3.
    @Test func aSlackReadsItsRowAsItWasWhenItWasTaken() {
        let lp = denseLP(rows: [[1, 1, 1, 1]], rl: [10], ru: [10], c: [1, 0, 0, 0], xl: [0, 2, 0, 0], xu: [20, 2, 3, 4])
        let rules: Presolve.Options.Rules = [.fixedColumns, .singletonRows, .emptyRows, .slackColumns]
        guard let (pre, steps, _) = Self.slackRun(lp, options: .init(rules: rules)) else {
            Issue.record("infeasible")
            return
        }
        #expect(Self.slackSteps(steps) == [[2, 0, 1, 0, 3, 8, 8], [3, 0, 1, 0, 4, 5, 8]])
        #expect(pre.columnOrigin == [0] && pre.reduced.xl == [1] && pre.reduced.xu == [8] && pre.reduced.m == 0)
        #expect(pre.expandPrimal([6]) == [6, 2, 2, 0])
        #expect(pre.expandPrimal([1]) == [1, 2, 3, 4])
        #expect(pre.expandPrimal([8]) == [8, 2, 0, 0])
        for x in [1.0, 6, 8] { #expect(lp.maxViolation(at: pre.expandPrimal([x])).rows == 0) }
    }

    /// A reduced point that misses its row by rounding still gives a value inside the
    /// column's bounds, and the row is met as well as a double allows.
    ///
    ///     x + a·s = 1,  a = the double 0.1,  s in [1, 3]
    ///
    /// widened (`theRoundingOfAWideningIsAccounted` has the arithmetic): wl = fl(1 − fl(0.1·3))
    /// = 0x1.6666666666666p-1, wu = fl(1 − 0.1) = 0x1.ccccccccccccdp-1. One unit in the last
    /// place below wl the quotient (1 − r)/a is above 3: the value must be 3, the supplying
    /// bound. Over a few units in the last place on both sides of both widened bounds the
    /// value stays in [1, 3] and the row is missed by no more than the point missed the
    /// widened row plus four units in the last place of 1.
    @Test func aSlackStaysInItsBoundsWhenThePointMissesByRounding() {
        let a = 0.1
        let wl = 0x1.6666666666666p-1
        let wu = 0x1.ccccccccccccdp-1
        func value(_ r: Double) -> Double {
            Presolve.slackValue(activity: r, coefficient: a, lower: 1, upper: 3, rowLower: 1, rowUpper: 1)
        }
        #expect(value(wl) == 3 && value(wl.nextDown) == 3 && value(wu) == 1 && value(wu.nextUp) == 1)
        // The plain quotient is outside the bounds there: the reason for the rule's order.
        #expect((1 - wl.nextDown) / a > 3)
        for steps in -4...4 {
            for edge in [wl, wu] {
                var r = edge
                for _ in 0..<abs(steps) { r = steps < 0 ? r.nextDown : r.nextUp }
                let s = value(r)
                #expect(1 <= s && s <= 3, "r = \(r): \(s)")
                let missedBefore = Swift.max(0, wl - r, r - wu)
                #expect(abs(r + a * s - 1) <= missedBefore + 4 * Double.ulpOfOne, "r = \(r): \(r + a * s - 1)")
            }
        }
        // Inside the widened row the value is a quotient, inside the bounds.
        #expect(value(0.8) > 1 && value(0.8) < 3 && abs(0.8 + a * value(0.8) - 1) <= Double.ulpOfOne)
    }

    /// The known duals of `planted` on the rows `pre` kept, with a dual on a side that P2
    /// relaxed set to 0 (as in `postsolvedDualsAreOptimalOnConstructedProblems`).
    private static func reducedKnownDuals(_ planted: PlantedInstance, _ pre: Presolve) -> [Double] {
        var reducedY = pre.rowOrigin.map { planted.dual[Int($0)] }
        for k in 0..<pre.reduced.m {
            let onARelaxedSide = (reducedY[k] > 0 && pre.reduced.rl[k] == -inf) || (reducedY[k] < 0 && pre.reduced.ru[k] == inf)
            if onARelaxedSide { reducedY[k] = 0 }
        }
        return reducedY
    }

    /// PRE-10.4. The known optimal pair of each of the 100 instances with planted slacks
    /// through the presolve and back (P5 alone, beside v0.1, beside the default rules). The
    /// dual of a slack's row is not touched and no other dual moves for the slack
    /// (`slack_postsolve_kkt`): the dual of every kept row comes back as it went in, with P5
    /// alone the whole vector; the pair is optimal by the helper of
    /// `postsolvedDualsAreOptimalOnConstructedProblems`; and for every slack the rule took,
    /// d_j is −a·y_i (its only entry, no cost) and has the sign of where x_j is, to 1e-9: a
    /// d_j above 1e-9 with x_j on its lower bound, one below −1e-9 with x_j on its upper
    /// bound, the product |d_j| × distance at most 1e-9.
    @Test func slackColumnsKeepTheRowDual() {
        var slacks = 0
        var withADual = 0
        for seed in UInt64(0)..<100 {
            let planted = Self.slackInstance(seed)
            let lp = planted.lp
            #expect(optimalityViolation(lp, x: planted.primal, y: planted.dual) <= 1e-7, "seed \(seed): the planted pair")
            for (name, options) in [("P5", Self.onlySlackColumns), ("v01+P5", Self.withSlackColumns), ("all+P5", Self.allAndSlackColumns)] {
                let label = "seed \(seed), \(name)"
                guard let (pre, steps, _) = Self.slackRun(lp, options: options) else {
                    Issue.record("\(label): a feasible problem was not reduced")
                    continue
                }
                let reducedY = Self.reducedKnownDuals(planted, pre)
                let x = pre.expandPrimal(pre.reducePrimal(planted.primal))
                let y = pre.expandDual(reducedY)
                if options == Self.onlySlackColumns {
                    // No row left the problem and nothing is added: the duals are the known ones.
                    #expect(y == planted.dual, "\(label)")
                }
                for (k, origin) in pre.rowOrigin.enumerated() {
                    #expect(y[Int(origin)] == reducedY[k], "\(label), row \(origin)")
                }
                #expect(optimalityViolation(lp, x: x, y: y) <= 1e-7, "\(label): the postsolved pair")
                let d = lp.reducedCosts(forDuals: y)
                for step in Self.slackSteps(steps) {
                    slacks += 1
                    let j = Int(step[0])
                    let i = Int(step[1])
                    // Read again on 2026-12-24 (finding C of the closing review of PRE-15, repaired):
                    // the product was asked of every slack. On seed 29, beside the default rules, P5
                    // now takes column 0 as well, which was recorded as improving forever before. It
                    // has a cost, −1.8, that rule P6 pays back but for the rounding of its numbers,
                    // and its reduced cost is that rounding: one unit in the last place of the cost.
                    if seed == 29, options == Self.allAndSlackColumns, j == 0 {
                        #expect(lp.c[j] < -1.8 && abs(d[j] + step[2] * y[i]) <= lp.c[j].ulp, "\(label), column \(j): \(d[j])")
                    } else {
                        #expect(d[j] == -(step[2] * y[i]), "\(label), column \(j)")
                    }
                    if d[j] > 1e-9 {
                        withADual += 1
                        #expect(d[j] * (x[j] - lp.xl[j]) <= 1e-9, "\(label), column \(j): d = \(d[j]), x = \(x[j])")
                    } else if d[j] < -1e-9 {
                        withADual += 1
                        #expect(-d[j] * (lp.xu[j] - x[j]) <= 1e-9, "\(label), column \(j): d = \(d[j]), x = \(x[j])")
                    }
                }
            }
        }
        #expect(slacks >= 300 && withADual >= 100)
    }

    /// A slack whose row has a dual that is not 0, both signs of the entry and of the dual.
    ///
    ///     min ±x    3 ≤ x + a·s ≤ 8    x in [−20, 20], s in [1, 4] with no cost
    ///
    /// a = 1: the widened row is 3 − 4 = −1 ≤ x ≤ 8 − 1 = 7.
    ///   min x:  x = −1 on the widened lower bound, y = 1 (d_x = 1 − y = 0). Back: s = 4 (the
    ///           bound that supplied it), the row at 3; d_s = −1·1 = −1 on s's upper bound.
    ///           Dual objective 1·3 + (−1)·4 = −1 = x.
    ///   min −x: x = 7, y = −1. Back: s = 1, the row at 8; d_s = 1 on s's lower bound.
    ///           Dual objective (−1)·8 + 1·1 = −7 = −x.
    /// a = −1: the widened row is 3 + 1 = 4 ≤ x ≤ 8 + 4 = 12.
    ///   min x:  x = 4, y = 1. Back: s = 1, the row at 3; d_s = −(−1)·1 = 1 on the lower bound.
    ///           Dual objective 1·3 + 1·1 = 4.
    ///   min −x: x = 12, y = −1. Back: s = 4, the row at 8; d_s = −(−1)·(−1) = −1 on the upper
    ///           bound. Dual objective (−1)·8 + (−1)·4 = −12.
    @Test func aSlackKeepsTheDualOfItsRow() {
        let cases: [(a: Double, cost: Double, x: Double, y: Double, s: Double, d: Double)] = [
            (1, 1, -1, 1, 4, -1), (1, -1, 7, -1, 1, 1), (-1, 1, 4, 1, 1, 1), (-1, -1, 12, -1, 4, -1),
        ]
        for test in cases {
            let label = "a = \(test.a), cost \(test.cost)"
            let lp = denseLP(rows: [[1, test.a]], rl: [3], ru: [8], c: [test.cost, 0], xl: [-20, 1], xu: [20, 4])
            let pre = Presolve.run(lp, options: Self.onlySlackColumns)
            #expect(pre.columnOrigin == [0] && pre.rowOrigin == [0], "\(label)")
            let x = pre.expandPrimal([test.x])
            let y = pre.expandDual([test.y])
            #expect(x == [test.x, test.s] && y == [test.y], "\(label): \(x) \(y)")
            #expect(Array(lp.reducedCosts(forDuals: y)[0..<2]) == [0, test.d], "\(label)")
            #expect(optimalityViolation(lp, x: x, y: y) == 0, "\(label)")
            #expect(dualObjective(lp, y) == test.cost * test.x && lp.internalObjective(at: x) == test.cost * test.x, "\(label)")
            // A ray takes the same path: the entry of the row is handed through.
            #expect(pre.expandDual([test.y], objective: false) == [test.y], "\(label)")
        }
    }

    /// The statuses of the point `x` of `lp`, as a basis where the point is a vertex: a
    /// column strictly between its bounds is basic, one on a bound nonbasic there; a row's
    /// logical is nonbasic where the row sits on a bound (to 1e-9), basic otherwise. Where
    /// that gives fewer than m basic entries (a degenerate vertex), logicals of rows on a
    /// bound, then columns on a bound, are made basic until there are m. Where it gives more
    /// (the point is not a vertex): `nil`, or with `demote` the surplus columns, from the
    /// last one down, are called `.atLower` (statuses that are no longer the point's for
    /// those columns: for a run in which nothing reads a kept column's status).
    private static func vertexBasis(of lp: CompiledLP, at x: [Double], demote: Bool = false) -> Basis? {
        let activity = lp.rowActivity(x)
        var status: [BasisStatus] = []
        for j in 0..<lp.n {
            if lp.xl[j] == lp.xu[j] {
                status.append(.fixed)
            } else if x[j] == lp.xl[j] {
                status.append(.atLower)
            } else if x[j] == lp.xu[j] {
                status.append(.atUpper)
            } else {
                status.append(.basic)
            }
        }
        for i in 0..<lp.m {
            let onLower = lp.rl[i].isFinite && abs(activity[i] - lp.rl[i]) <= 1e-9 * (1 + abs(lp.rl[i]))
            let onUpper = lp.ru[i].isFinite && abs(activity[i] - lp.ru[i]) <= 1e-9 * (1 + abs(lp.ru[i]))
            if onLower && lp.rl[i] == lp.ru[i] {
                status.append(.fixed)
            } else if onLower {
                status.append(.atLower)
            } else if onUpper {
                status.append(.atUpper)
            } else {
                status.append(.basic)
            }
        }
        var count = status.filter { $0 == .basic }.count
        if count > lp.m {
            guard demote else { return nil }
            for index in (0..<lp.n).reversed() where count > lp.m && status[index] == .basic {
                status[index] = .atLower
                count -= 1
            }
            guard count == lp.m else { return nil }
        }
        for index in (lp.n..<(lp.n + lp.m)) where count < lp.m && status[index] != .basic {
            status[index] = .basic
            count += 1
        }
        for index in 0..<lp.n where count < lp.m && status[index] != .basic {
            status[index] = .basic
            count += 1
        }
        return Basis(status: status, basic: status.indices.filter { status[$0] == .basic }.map { Int32($0) })
    }

    /// PRE-10.5. On the 100 instances with planted slacks (P5 alone, beside v0.1, beside the
    /// default rules) the basis of the known point of the reduced problem comes back with m
    /// basic columns, in every form of `expandBasis`; and in the forms that are given the
    /// point the statuses agree with the values `expandPrimal` gives: a slack that is
    /// nonbasic is on that bound of its step (to 1e-9: in case (α) the value can be the
    /// bound less a rounding), a `.fixed` one has equal bounds, a `.free` one has none and is
    /// 0; the logical of its row, where nonbasic, has the row on that bound of the problem.
    /// With P5 alone the expanded basis reduces to the basis it came from.
    ///
    /// The reduced basis is made from the known point (`vertexBasis`). Where the known point
    /// is not a vertex of the reduced problem (more columns strictly inside their bounds
    /// than rows) there is no such basis: with P5 alone the surplus columns are called
    /// nonbasic (the postsolve of P5 reads the logical of the slack's row and no kept
    /// column), so all 100 instances are judged there; beside other rules, whose steps read
    /// column statuses, such a run is left out and counted.
    @Test func slackColumnsPostsolveTheBasis() {
        var checkedAlone = 0
        var checked = 0
        var slacks = 0
        var basicSlacks = 0
        var notAVertex = 0
        for seed in UInt64(0)..<100 {
            let planted = Self.slackInstance(seed)
            let lp = planted.lp
            for (name, options) in [("P5", Self.onlySlackColumns), ("v01+P5", Self.withSlackColumns), ("all+P5", Self.allAndSlackColumns)] {
                let label = "seed \(seed), \(name)"
                guard let (pre, steps, _) = Self.slackRun(lp, options: options) else {
                    Issue.record("\(label): a feasible problem was not reduced")
                    continue
                }
                let reducedX = pre.reducePrimal(planted.primal)
                let alone = options == Self.onlySlackColumns
                guard let reducedBasis = Self.vertexBasis(of: pre.reduced, at: reducedX, demote: alone) else {
                    notAVertex += 1
                    continue
                }
                checked += 1
                if alone { checkedAlone += 1 }
                let reducedY = Self.reducedKnownDuals(planted, pre)
                let x = pre.expandPrimal(reducedX)
                let activity = lp.rowActivity(x)
                for basis in [pre.expandBasis(reducedBasis), pre.expandBasis(reducedBasis, duals: reducedY)] {
                    #expect(basicCount(basis) == lp.m && basis.basic.count == lp.m, "\(label): without the point")
                }
                for basis in [pre.expandBasis(reducedBasis, primal: reducedX), pre.expandBasis(reducedBasis, duals: reducedY, primal: reducedX)] {
                    #expect(basicCount(basis) == lp.m && basis.basic.count == lp.m, "\(label)")
                    for step in Self.slackSteps(steps) {
                        slacks += 1
                        let j = Int(step[0])
                        let i = Int(step[1])
                        switch basis.status[j] {
                        case .atLower: #expect(abs(x[j] - step[3]) <= 1e-9 * (1 + abs(step[3])), "\(label), column \(j): \(x[j]) at lower \(step[3])")
                        case .atUpper: #expect(abs(x[j] - step[4]) <= 1e-9 * (1 + abs(step[4])), "\(label), column \(j): \(x[j]) at upper \(step[4])")
                        case .fixed: #expect(step[3] == step[4] && x[j] == step[3], "\(label), column \(j)")
                        case .free: #expect(step[3] == -inf && step[4] == inf && x[j] == 0, "\(label), column \(j)")
                        case .basic:
                            basicSlacks += 1
                            #expect(step[3] <= x[j] && x[j] <= step[4], "\(label), column \(j)")
                        }
                        switch basis.status[lp.n + i] {
                        case .atLower: #expect(abs(activity[i] - lp.rl[i]) <= 1e-9 * (1 + abs(lp.rl[i])), "\(label), row \(i)")
                        case .atUpper: #expect(abs(activity[i] - lp.ru[i]) <= 1e-9 * (1 + abs(lp.ru[i])), "\(label), row \(i)")
                        case .fixed: #expect(lp.rl[i] == lp.ru[i] && abs(activity[i] - lp.rl[i]) <= 1e-9 * (1 + abs(lp.rl[i])), "\(label), row \(i)")
                        case .basic, .free: break
                        }
                    }
                    if options == Self.onlySlackColumns {
                        #expect(pre.reduceBasis(basis).status == reducedBasis.status, "\(label): reduce after expand")
                    }
                }
            }
        }
        #expect(checkedAlone == 100 && checked > 100 && slacks >= 300 && basicSlacks > 0, "checked \(checked), alone \(checkedAlone), not a vertex \(notAVertex), slacks \(slacks), basic \(basicSlacks)")
        #expect(checked + notAVertex == 300)
    }

    /// The three cases of §7.2 by hand, with and without duals, with and without the point.
    ///
    ///     3 ≤ x + s ≤ 8,  s in [1, 4]:  widened −1 ≤ x ≤ 7.  Columns x, s; then the logical.
    ///
    /// (α) min x, x in [−20, 20]: x = −1 basic, the widened row at its lower bound (y = 1).
    ///     Back: s at the bound that supplied it, its upper bound 4; the row at 3, its lower
    ///     bound. The other side, min −x: x = 7, s at its lower bound 1, the row at 8.
    /// (β) min x, x in [0, 20]: x = 0 on its own bound, the logical basic. r = 0: s = 1 gives
    ///     1 < 3, s = 4 gives 4: s is nonbasic at its upper bound and the logical stays basic
    ///     (the row at 4, strictly inside). Without the point the form cannot know r and
    ///     says the lower bound: a hint.
    /// (γ) 3 ≤ x + 2s ≤ 8, x in [0.5, 20], min x: x = 0.5, the logical basic. s = 1 gives
    ///     2.5 < 3 and s = 4 gives 8.5 > 8: s = (3 − 0.5)/2 = 1.25 is basic and the logical
    ///     nonbasic at the row's lower bound. Without the point: the hint of (β).
    ///     An equation, x + s = 5, x in [2, 20] (widened 1 ≤ x ≤ 4): x = 2, s = 3 basic, the
    ///     logical `.fixed`: every form knows, for no bound of s keeps an equation.
    @Test func aSlackComesBackByTheThreeCases() {
        func forms(_ pre: Presolve, _ basis: Basis, x: [Double], y: [Double]) -> (withPoint: [Basis], without: [Basis]) {
            ([pre.expandBasis(basis, primal: x), pre.expandBasis(basis, duals: y, primal: x)],
             [pre.expandBasis(basis), pre.expandBasis(basis, duals: y)])
        }
        // (α), both sides.
        for (cost, x, y, reducedLogical, slack, logical) in [
            (1.0, -1.0, 1.0, BasisStatus.atLower, BasisStatus.atUpper, BasisStatus.atLower),
            (-1.0, 7.0, -1.0, BasisStatus.atUpper, BasisStatus.atLower, BasisStatus.atUpper),
        ] {
            let lp = denseLP(rows: [[1, 1]], rl: [3], ru: [8], c: [cost, 0], xl: [-20, 1], xu: [20, 4])
            let pre = Presolve.run(lp, options: Self.onlySlackColumns)
            let reduced = Basis(status: [.basic, reducedLogical], basic: [0])
            let all = forms(pre, reduced, x: [x], y: [y])
            for basis in all.withPoint + all.without {
                #expect(basis.status == [.basic, slack, logical] && basis.basic == [0], "cost \(cost): \(basis.status)")
                #expect(isFactorable(basis, of: lp) && pre.reduceBasis(basis) == reduced, "cost \(cost)")
            }
            #expect(pre.expandPrimal([x]) == [x, slack == .atUpper ? 4 : 1], "cost \(cost)")
        }
        // (β).
        let beta = denseLP(rows: [[1, 1]], rl: [3], ru: [8], c: [1, 0], xl: [0, 1], xu: [20, 4])
        let betaPre = Presolve.run(beta, options: Self.onlySlackColumns)
        let betaReduced = Basis(status: [.atLower, .basic], basic: [1])
        let betaForms = forms(betaPre, betaReduced, x: [0], y: [0])
        #expect(betaPre.expandPrimal([0]) == [0, 4])
        for basis in betaForms.withPoint {
            #expect(basis.status == [.atLower, .atUpper, .basic] && basis.basic == [2] && isFactorable(basis, of: beta))
            #expect(betaPre.reduceBasis(basis) == betaReduced)
        }
        for basis in betaForms.without {
            #expect(basis.status == [.atLower, .atLower, .basic] && basis.basic == [2] && betaPre.reduceBasis(basis) == betaReduced)
        }
        // (γ) on a range.
        let gamma = denseLP(rows: [[1, 2]], rl: [3], ru: [8], c: [1, 0], xl: [0.5, 1], xu: [20, 4])
        let gammaPre = Presolve.run(gamma, options: Self.onlySlackColumns)
        let gammaForms = forms(gammaPre, betaReduced, x: [0.5], y: [0])
        #expect(gammaPre.expandPrimal([0.5]) == [0.5, 1.25])
        for basis in gammaForms.withPoint {
            #expect(basis.status == [.atLower, .basic, .atLower] && basis.basic == [1] && isFactorable(basis, of: gamma))
            #expect(gammaPre.reduceBasis(basis) == betaReduced)
        }
        for basis in gammaForms.without { #expect(basis.status == [.atLower, .atLower, .basic] && basicCount(basis) == 1) }
        // (γ) on an equation: every form.
        let equation = denseLP(rows: [[1, 1]], rl: [5], ru: [5], c: [1, 0], xl: [2, 1], xu: [20, 4])
        let equationPre = Presolve.run(equation, options: Self.onlySlackColumns)
        #expect(equationPre.reduced.rl == [1] && equationPre.reduced.ru == [4] && equationPre.expandPrimal([2]) == [2, 3])
        let equationForms = forms(equationPre, betaReduced, x: [2], y: [0])
        for basis in equationForms.withPoint + equationForms.without {
            #expect(basis.status == [.atLower, .basic, .fixed] && basis.basic == [1] && isFactorable(basis, of: equation))
            #expect(equationPre.reduceBasis(basis) == betaReduced)
        }
        // (α) on the equation: min x with x in [−20, 20]: x = 1 on the widened lower bound,
        // s = 4 at its upper bound, the logical `.fixed` (the matching bound of an equation).
        let wide = denseLP(rows: [[1, 1]], rl: [5], ru: [5], c: [1, 0], xl: [-20, 1], xu: [20, 4])
        let widePre = Presolve.run(wide, options: Self.onlySlackColumns)
        let onLower = Basis(status: [.basic, .atLower], basic: [0])
        for basis in [widePre.expandBasis(onLower), widePre.expandBasis(onLower, duals: [1], primal: [1])] {
            #expect(basis.status == [.basic, .atUpper, .fixed] && widePre.reduceBasis(basis) == onLower)
        }
        // A slack with equal bounds is `.fixed` and the logical keeps its status.
        let fixed = denseLP(rows: [[1, 1]], rl: [3], ru: [8], c: [1, 0], xl: [0, 4], xu: [20, 4])
        let fixedPre = Presolve.run(fixed, options: Self.onlySlackColumns)
        #expect(fixedPre.expandBasis(betaReduced).status == [.atLower, .fixed, .basic])
        #expect(fixedPre.expandBasis(onLower, primal: [-1]).status == [.basic, .fixed, .atLower])
        // A free slack in a row with a bound must be basic: x + s ≥ 3, s free: the widened
        // row is free and stays (P2 is off); its logical is basic, or nonbasic and `.free`.
        let free = denseLP(rows: [[1, 1]], rl: [3], ru: [inf], c: [1, 0], xl: [0, -inf], xu: [20, inf])
        let freePre = Presolve.run(free, options: Self.onlySlackColumns)
        #expect(freePre.reduced.rl == [-inf] && freePre.reduced.ru == [inf] && freePre.expandPrimal([0]) == [0, 3])
        for basis in [freePre.expandBasis(betaReduced), freePre.expandBasis(betaReduced, primal: [0])] {
            #expect(basis.status == [.atLower, .basic, .atLower] && isFactorable(basis, of: free))
        }
        // The reduced logical nonbasic and free: handed through, the slack nonbasic (`.free`),
        // the count kept (0 basic for one row, as the hint had it).
        let nonbasicFree = Basis(status: [.basic, .free], basic: [0])
        #expect(freePre.expandBasis(nonbasicFree).status == [.basic, .free, .free])
    }

    /// The slack on a bound that a singleton row made (the proof's T8: the postsolve is for
    /// the bounds the problem has when P5 runs; the singleton row's own step, undone after
    /// P5's, sees the column as it sees a fixed, a forced or a dominated one on such a bound).
    ///
    ///     min x    r0: s ≤ 3    r1: 3 ≤ x + s ≤ 8    x in [−20, 20], s in [1, 10], no cost on s
    ///
    /// Pass 1: r0 becomes the bound s ≤ 3; s is in r1 alone: taken, r1 reads 3 − 3 = 0 ≤ x ≤
    /// 8 − 1 = 7. Pass 2: r1 is a singleton row, x in [0, 7]; x (cost 1, no row) goes to 0.
    /// Solved: x = 0, and back s = 3 (r = 0 is the widened lower bound, supplied by s ≤ 3).
    ///
    /// The problem has no bound of s at 3: it is r0's. Optimal duals: r1 at its lower bound
    /// carries x (d_x = 1 − y₁ = 0: y₁ = 1), and d_s = −y₀ − y₁ = 0 gives y₀ = −1 ≤ 0 on a
    /// ≤ row. x and s are basic, r0's logical at its upper bound, r1's at its lower bound.
    /// Dual objective (−1)·3 + 1·3 = 0 = x.
    @Test func aSlackOnASingletonRowsBoundIsBasic() {
        let lp = denseLP(rows: [[0, 1], [1, 1]], rl: [-inf, 3], ru: [3, 8], c: [1, 0], xl: [-20, 1], xu: [20, 10])
        guard let (pre, steps, _) = Self.slackRun(lp, options: Self.withSlackColumns) else {
            Issue.record("infeasible")
            return
        }
        #expect(Self.slackSteps(steps) == [[1, 1, 1, 1, 3, 3, 8]] && pre.outcome == .solved)
        #expect(pre.expandPrimal([]) == [0, 3])
        let none = Basis(status: [], basic: [])
        let expected: [BasisStatus] = [.basic, .basic, .atUpper, .atLower]
        for basis in [pre.expandBasis(none), pre.expandBasis(none, duals: []), pre.expandBasis(none, primal: []), pre.expandBasis(none, duals: [], primal: [])] {
            #expect(basis.status == expected && basis.basic == [0, 1], "\(basis.status)")
            #expect(isFactorable(basis, of: lp) && pre.reduceBasis(basis) == none)
        }
        let y = pre.expandDual([])
        #expect(y == [-1, 1] && Array(lp.reducedCosts(forDuals: y)[0..<2]) == [0, 0])
        #expect(optimalityViolation(lp, x: [0, 3], y: y) == 0 && dualObjective(lp, y) == 0)
    }

    /// PRE-10.6: P5 is among the default rules.
    @Test func slackColumnsAreInTheDefaultRules() {
        #expect(Presolve.Options.Rules.all.contains(.slackColumns) && Presolve.Options().rules == .all)
        #expect(!Presolve.Options.Rules.v01.contains(.slackColumns))
        // By default the slack of `aSlackIsRemovedAndItsRowWidened` goes.
        let lp = denseLP(rows: [[1, 1, 2]], rl: [3], ru: [8], c: [1, 1, 0], xl: [0, 0, 1], xu: [10, 10, 4])
        #expect(Presolve.run(lp).statistics.fired(.slackColumns) == 1)
    }

    /// PRE-10.6. A row that the widening leaves without bounds is removed by P2, with the
    /// dual 0 (the proof's T6, `free_widened_dual_zero`), and the slack takes the value of
    /// `free_widened_value`: stage 1 is skipped, then a bound that keeps the row, else the
    /// quotient.
    ///
    ///     min x + y    r0: x + y + s ≥ 3    x, y in [0, 10], s free, no cost
    ///
    /// Pass 1: P4 leaves s (no cost and no finite bound), x and y (the row locks them). P5
    /// takes s: 3 − 1·(+∞) = −∞, the upper side was +∞: the row is free. Pass 2: P2 removes
    /// it (dual 0, logical basic); x and y, in no row now, go to 0 (P4). Solved.
    /// Back: r = 0; no widened bound is finite, s has no bound: s = (3 − 0)/1 = 3, the row at
    /// its lower bound. s is free and must be basic; the logical is nonbasic at the row's
    /// lower bound; one basic column for one row. d_s = −1·0 = 0, d_x = d_y = 1 at lower
    /// bounds: optimal, value 0.
    @Test func aRowFreedByItsSlackIsRemoved() {
        let lp = denseLP(rows: [[1, 1, 1]], rl: [3], ru: [inf], c: [1, 1, 0], xl: [0, 0, -inf], xu: [10, 10, inf])
        // (The rules before P8, here and below: with P8, PRE-16.6, x and y are merged first, the
        // answer is the same and the row leaves as a bound of the merged column, not by P2.)
        let pre = Presolve.run(lp, options: Self.beforeDuplicateColumns)
        #expect(pre.outcome == .solved && pre.statistics.fired(.slackColumns) == 1 && pre.statistics.fired(.redundantRows) == 1)
        #expect(pre.statistics.rowsRemoved == 1 && pre.statistics.columnsRemoved == 3)
        // (Without the rule among the defaults the model is not solved: nothing below applies.)
        guard pre.outcome == .solved else { return }
        let x = pre.expandPrimal([])
        let y = pre.expandDual([])
        #expect(x == [0, 0, 3] && y == [0])
        #expect(optimalityViolation(lp, x: x, y: y) == 0 && lp.internalObjective(at: x) == 0)
        let none = Basis(status: [], basic: [])
        for basis in [pre.expandBasis(none), pre.expandBasis(none, duals: []), pre.expandBasis(none, duals: [], primal: [])] {
            #expect(basis.status == [.atLower, .atLower, .basic, .atLower] && basis.basic == [2], "\(basis.status)")
            #expect(isFactorable(basis, of: lp) && pre.reduceBasis(basis) == none)
        }
        // The steps: the slack, then the row by P2.
        if let (_, steps, _) = Self.slackRun(lp, options: Self.beforeDuplicateColumns) {
            #expect(Self.slackSteps(steps) == [[2, 0, 1, -inf, inf, 3, inf]])
            #expect(steps.contains { if case .redundantRow(let row) = $0 { return row == 0 } else { return false } })
        } else {
            Issue.record("infeasible")
        }

        // A slack with a bound in such a row: s ≥ 1. The row is freed all the same (its
        // lower side lost s's missing upper bound). Back: s = 1 gives 1 < 3; s = 3.
        let bounded = denseLP(rows: [[1, 1, 1]], rl: [3], ru: [inf], c: [1, 1, 0], xl: [0, 0, 1], xu: [10, 10, inf])
        let second = Presolve.run(bounded, options: Self.beforeDuplicateColumns)
        #expect(second.outcome == .solved && second.statistics.fired(.redundantRows) == 1)
        #expect(second.expandPrimal([]) == [0, 0, 3] && second.expandDual([]) == [0])
        // The row itself without bounds (`free_row_value`): the slack goes to its lower bound.
        let freeRow = denseLP(rows: [[1, 1, 1]], rl: [-inf], ru: [inf], c: [1, 1, 0], xl: [0, 0, 1], xu: [10, 10, 4])
        let third = Presolve.run(freeRow, options: Self.onlySlackColumns)
        #expect(third.expandPrimal([5, 5]) == [5, 5, 1] && third.expandDual([0]) == [0])

        // With P2 off the freed row is not P2's: here x and y leave it (P4) and it goes as an
        // empty row, with the dual 0 as well; the point is the same.
        let withoutP2 = Presolve.run(lp, options: .init(rules: Presolve.Options.Rules.all.subtracting(.redundantRows)))
        #expect(withoutP2.outcome == .solved && withoutP2.statistics.fired(.redundantRows) == 0)
        #expect(withoutP2.expandPrimal([]) == [0, 0, 3] && withoutP2.expandDual([]) == [0])
        // With P5 alone the freed row stays in the reduced problem, without bounds; whatever
        // dual the engine gives it comes back unchanged, and the slack is basic.
        let alone = Presolve.run(lp, options: Self.onlySlackColumns)
        #expect(alone.reduced.rl == [-inf] && alone.reduced.ru == [inf] && alone.expandPrimal([0, 0]) == [0, 0, 3])
        #expect(alone.expandDual([0]) == [0])
        #expect(alone.expandBasis(Basis(status: [.atLower, .atLower, .basic], basic: [2])).status == [.atLower, .atLower, .basic, .atLower])
    }

    // MARK: Free column singletons (PRE-11)

    /// P6 alone: whatever leaves the problem, P6 took.
    private static let onlyFreeSingletons = Presolve.Options(rules: [.freeColumnSingletons])
    /// The rules of v0.1 and P6.
    private static let withFreeSingletons = Presolve.Options(rules: Presolve.Options.Rules.v01.union(.freeColumnSingletons))
    /// The default rules and P6 (the union says so whether or not `.all` holds it).
    private static let allAndFreeSingletons = Presolve.Options(rules: Presolve.Options.Rules.all.union(.freeColumnSingletons))

    /// A workspace with `options` on which no pass has run.
    private static func freeWorkspace(
        _ lp: CompiledLP, options: Presolve.Options = onlyFreeSingletons, mode: Presolve.Mode = .full
    ) -> PresolveWorkspace {
        PresolveWorkspace(lp, tolerances: .default, mode: mode, options: options)
    }

    // MARK: PRE-12.3

    /// Instance `seed` of the 100 of PRE-12: the planting base with four columns of the kinds
    /// `.impliedFreeSingleton` (a free singleton's row and costs, and bounds at or beyond the
    /// range the row leaves the column) and `.boundedSingleton` (one bound 0.003125 or more
    /// inside that range).
    private static func impliedInstance(_ seed: UInt64) -> PlantedInstance {
        InstanceGenerator.planted(
            plantingBase(seed), columns: 4, seed: seed, kinds: [.impliedFreeSingleton, .boundedSingleton])
    }

    /// PRE-12.3. On the 100 planted instances every `.impliedFreeSingleton` is removed with
    /// its row and every `.boundedSingleton` is kept.
    ///
    /// The rule sets. P6 alone is the test of the rule: there the working bounds are the
    /// bounds as given, "kept" is the column and its row in the reduced problem, no firing
    /// takes a bounded singleton and every implied free singleton is one firing. Beside the
    /// rules of v0.1 and beside the default rules the implied free singletons are removed
    /// all the same. A bounded singleton is not judged there: another rule can tighten or
    /// fix another column of its row first, and the bound that cut the range of the problem
    /// as given is then implied by the working bounds and P6 takes the column, rightly; or
    /// the row loses its other columns and becomes a singleton row, which fixes the column.
    /// The reduced objective at the known point is the known objective (`objective_preserved`
    /// of `FreeColumnSingletons.lean`, which reads no bound of the column).
    @Test func impliedFreeSingletonsAreRemoved() {
        var implied = 0
        var bounded = 0
        for seed in UInt64(0)..<100 {
            let planted = Self.impliedInstance(seed)
            let lp = planted.lp
            let known = lp.internalObjective(at: planted.primal)
            for (name, options) in [("P6", Self.onlyFreeSingletons), ("v01+P6", Self.withFreeSingletons), ("all", Presolve.Options())] {
                let label = "seed \(seed), \(name)"
                guard let (pre, steps, _) = Self.freeRun(lp, options: options) else {
                    Issue.record("\(label): a feasible problem was declared infeasible")
                    continue
                }
                let keptColumns = Set(pre.columnOrigin)
                let keptRows = Set(pre.rowOrigin)
                let taken = Set(Self.freeSteps(steps).map { Int($0[0]) })
                for column in planted.plantedColumns {
                    let j = column.index
                    let i = column.row ?? -1
                    switch column.kind {
                    case .impliedFreeSingleton:
                        if options == Self.onlyFreeSingletons { implied += 1 }
                        #expect(!keptColumns.contains(Int32(j)) && !keptRows.contains(Int32(i)), "\(label), column \(j)")
                        if options == Self.onlyFreeSingletons { #expect(taken.contains(j), "\(label), column \(j)") }
                    case .boundedSingleton:
                        if options == Self.onlyFreeSingletons { bounded += 1 }
                        if options == Self.onlyFreeSingletons {
                            #expect(!taken.contains(j), "\(label), column \(j): a bounded singleton taken by P6")
                            #expect(keptColumns.contains(Int32(j)) && keptRows.contains(Int32(i)), "\(label), column \(j)")
                        }
                    default:
                        Issue.record("\(label): kind \(column.kind)")
                    }
                }
                let reducedObjective = pre.reduced.internalObjective(at: pre.reducePrimal(planted.primal))
                #expect(abs(reducedObjective - known) <= 1e-9 * (1 + abs(known)), "\(label): \(reducedObjective) for \(known)")
            }
        }
        // Both kinds are there to be judged: four columns an instance, each kind once at least
        // where the base can carry it.
        #expect(implied >= 100 && bounded >= 100 && implied + bounded == 400, "\(implied) implied, \(bounded) bounded")
    }

    /// PRE-12.3 by hand: `min t + y`, `2t + y = 10` (row 0), `0 ≤ y ≤ 3` (row 1, which keeps
    /// y from being a singleton itself), y in [1, 2].
    ///
    /// Row 0 leaves t the range [(10 − 2)/2, (10 − 1)/2] = [4, 4.5].
    /// - t in [4, 4.5]: implied free. P6 takes t with row 0: q = c_t / a = 1/2, the cost of
    ///   y becomes 1 − (1/2)·1 = 1/2 and the constant 0 + (1/2)·10 = 5. The reduced problem
    ///   `min y/2 + 5` over [1, 2] has y = 1 and the objective 5.5. Back: t = (10 − 1)/2 = 4.5,
    ///   at its upper bound and inside it (y = 2 gives t = 4, the lower one); the dual of row
    ///   0 is 1/2, and the objective t + y is 5.5. The reduced costs are 1 − 2·(1/2) = 0 for
    ///   t and 1 − 1/2 = 1/2 ≥ 0 for y at its lower bound.
    /// - t in [4, 4.4]: the upper bound cuts 0.1 into the range. Not taken (with the bound
    ///   dropped the optimum would put t at 4.5, outside it); the same for [4.1, 4.5].
    /// - t in [4, ∞): the row bounds the open end too, so the column is implied free.
    /// - t an integer column in [4, 4.5]: not taken (continuous columns only).
    /// - `10 ≤ 2t + y ≤ 11`, t in [4, 5]: a range row, not taken.
    @Test func anImpliedFreeSingletonIsTakenAndABoundedOneIsNot() throws {
        func problem(_ lower: Double, _ upper: Double, ru: Double = 10, integer: [Int32] = []) -> CompiledLP {
            denseLP(
                rows: [[2, 1], [0, 1]], rl: [10, 0], ru: [ru, 3], c: [1, 1], xl: [lower, 1], xu: [upper, 2],
                integer: integer)
        }
        let impliedFree = Self.freeWorkspace(problem(4, 4.5))
        #expect(impliedFree.isFreeSingleton(column: 0))
        #expect(impliedFree.freeSingletonEntry(column: 0).map { [Double($0.row), $0.coefficient] } == [0, 2])
        #expect(!impliedFree.isFreeSingleton(column: 1))
        #expect(Self.freeWorkspace(problem(4, inf)).isFreeSingleton(column: 0))
        #expect(Self.freeWorkspace(problem(-inf, inf)).isFreeSingleton(column: 0))
        #expect(!Self.freeWorkspace(problem(4, 4.4)).isFreeSingleton(column: 0))
        #expect(!Self.freeWorkspace(problem(4.1, 4.5)).isFreeSingleton(column: 0))
        #expect(!Self.freeWorkspace(problem(4, 4.5, integer: [0])).isFreeSingleton(column: 0))
        #expect(!Self.freeWorkspace(problem(4, 5, ru: 11)).isFreeSingleton(column: 0))

        let (pre, steps, _) = try #require(Self.freeRun(problem(4, 4.5)))
        #expect(Self.freeSteps(steps) == [[0, 0, 2, 1, 10]])
        #expect(pre.columnOrigin == [1] && pre.rowOrigin == [1])
        #expect(pre.reduced.c == [0.5] && pre.reduced.c0 == 5)
        #expect(pre.reduced.xl == [1] && pre.reduced.xu == [2])
        #expect(pre.expandPrimal([1]) == [4.5, 1])
        #expect(pre.expandPrimal([2]) == [4, 2])
        #expect(pre.expandDual([0]) == [0.5, 0])

        let (kept, keptSteps, _) = try #require(Self.freeRun(problem(4, 4.4)))
        #expect(keptSteps.isEmpty && kept.columnOrigin == [0, 1] && kept.rowOrigin == [0, 1])
        #expect(kept.reduced.xl == [4, 1] && kept.reduced.xu == [4.4, 2])
    }

    /// PRE-12.3: two singletons of one row, each with bounds. `min t + y`, `2t + y = 10`,
    /// y in [1, 2], and nothing else.
    ///
    /// - t in [4, 4.5]: the row leaves t [4, 4.5] over y's bounds and leaves y
    ///   [10 − 9, 10 − 8] = [1, 2] over t's: each is implied by the other. The rule takes the
    ///   first, t, with the row; y stays with its bounds, in no row, and they are what
    ///   keeps t in its range: `min y/2 + 5` over [1, 2].
    /// - t in [4, 4.4]: t's upper bound cuts its range, so t is not taken. Over t's bounds
    ///   the row leaves y [10 − 8.8, 10 − 8] = [1.2, 2], inside [1, 2]: y is implied free and
    ///   is taken, with q = c_y / 1 = 1: the cost of t becomes 1 − 1·2 = −1 and the constant
    ///   10. `min 10 − t` over [4, 4.4] has t = 4.4, and y comes back as 10 − 2·4.4 = 1.2,
    ///   inside its bounds; the objective is 5.6, which is the optimum of the problem as
    ///   given (y = 10 − 2t, so the objective is 10 − t and t ≤ 4.4).
    @Test func twoSingletonsOfOneRowImpliedByEachOther() throws {
        func problem(_ upper: Double) -> CompiledLP {
            denseLP(rows: [[2, 1]], rl: [10], ru: [10], c: [1, 1], xl: [4, 1], xu: [upper, 2])
        }
        let both = Self.freeWorkspace(problem(4.5))
        #expect(both.isFreeSingleton(column: 0) && both.isFreeSingleton(column: 1))
        let (pre, steps, _) = try #require(Self.freeRun(problem(4.5)))
        #expect(Self.freeSteps(steps) == [[0, 0, 2, 1, 10]])
        #expect(pre.columnOrigin == [1] && pre.rowOrigin.isEmpty)
        #expect(pre.reduced.c == [0.5] && pre.reduced.c0 == 5 && pre.reduced.xl == [1] && pre.reduced.xu == [2])
        #expect(pre.expandPrimal([1]) == [4.5, 1])

        let one = Self.freeWorkspace(problem(4.4))
        #expect(!one.isFreeSingleton(column: 0) && one.isFreeSingleton(column: 1))
        let (second, secondSteps, _) = try #require(Self.freeRun(problem(4.4)))
        #expect(Self.freeSteps(secondSteps) == [[1, 0, 1, 1, 10]])
        #expect(second.columnOrigin == [0] && second.rowOrigin.isEmpty)
        #expect(second.reduced.c == [-1] && second.reduced.c0 == 10)
        #expect(second.reduced.xl == [4] && second.reduced.xu == [4.4])
        let back = second.expandPrimal([4.4])
        #expect(back.count == 2 && back[0] == 4.4 && abs(back[1] - 1.2) <= 1e-12 && back[1] >= 1 && back[1] <= 2)
    }

    // MARK: PRE-12.4

    /// PRE-12.4. The invariants of the postsolve on the implied-free family: the 100
    /// instances of `impliedFreeSingletonsAreRemoved` (`impliedInstance`: four planted columns
    /// of the kinds `.impliedFreeSingleton` and `.boundedSingleton`), each through P6 alone,
    /// beside the rules of v0.1 and beside the default rules (`Presolve.Options()`, the rules
    /// that run without options; P6 is among them).
    ///
    /// The known optimal pair of the problem as given is sent down to the reduced problem
    /// (`reducePrimal`, `reducedKnownDuals`) and back, as in the tests of PRE-11.3 to PRE-11.5.
    ///
    /// 1. The point. For **every column P6 removed** on an instance, whatever it was planted
    ///    as or whether it was planted at all, the expanded x_j lies within its bounds as given
    ///    to 1e-9 absolute. That is the number the rows state, and the room the rule has: the
    ///    postsolve value (b − Σ a_ik·x_k)/a lies outside a bound of the column by at most
    ///    τ = feasibility / max(1, |a|) ≤ 1e-9 in exact arithmetic where the other columns sit
    ///    in their boxes (`expanded_within_bounds_of_box_pos` / `_neg`, `isImpliedFree` in
    ///    `PresolveRules+Activity.swift`: τ is the feasibility tolerance, 1e-9, in the column's
    ///    units); the known point has the other columns in their boxes, so the bound is τ plus
    ///    the rounding of one quotient, far below 1e-9 here. The whole point satisfies the
    ///    problem as given with `maxViolation` ≤ 1e-9 on bounds and rows, the number of
    ///    `freeSingletonsExpandToSatisfyTheirRow`.
    /// 2. The duals. The expanded duals are feasible for the problem as given: a reduced cost
    ///    above 1e-9 needs a finite lower bound and one below −1e-9 a finite upper bound
    ///    (the same for a row dual and its row bounds), and the pair is complementary by
    ///    `optimalityViolation` ≤ 1e-7 (its inner tolerance 1e-9, the threshold of
    ///    `theFreeSingletonDualZeroesItsReducedCost`). The reduced cost of every removed
    ///    column is 0 to 1e-9 (`own_reduced_cost_zero`, with the rounding that test allows).
    /// 3. The basis. In each of the four forms of `expandBasis` the basis has exactly m basic
    ///    columns (m the rows of the problem as given, no repeats) and every column P6 removed
    ///    is basic with the logical of its row `.fixed`. The reduced basis is the vertex basis
    ///    of the known point, as in `freeSingletonsComeBackBasic` (surplus columns demoted
    ///    with P6 alone; beside other rules a run whose point is not a vertex is left out and
    ///    counted).
    /// 4. Not on nothing. Each of the 100 instances plants four columns: the kinds are drawn
    ///    by the seed, so the number of implied columns is the generator's, counted from
    ///    `plantedColumns` and not from the run. The test counts the removed columns by what
    ///    they were planted as, asserts that P6 alone removes every planted implied column and
    ///    at least 100 of them (one per instance on average, 4 columns × 100 instances with two
    ///    kinds), and puts the counts into every message.
    ///
    /// Why every P6 column and not only the planted implied ones: under the default rules P6
    /// also takes bounded singletons whose cut bound another rule made implied, and takes
    /// columns that were planted as neither (`impliedFreeSingletonsAreRemoved` says why it
    /// asserts "kept" for P6 alone only). Their bounds as given are the ones the postsolve
    /// must respect all the same.
    @Test func impliedFreeSingletonsPostsolveInsideTheirBounds() {
        struct Tally {
            var runs = 0
            var implied = 0
            var bounded = 0
            var neither = 0
            var basisRuns = 0
            var basisSkipped = 0
            var worstOutside = 0.0
            var worstOwnReducedCost = 0.0
        }
        var tallies: [String: Tally] = [:]
        var plantedImplied = 0
        var instancesWithImplied = 0
        let sets: [(String, Presolve.Options)] = [
            ("P6", Self.onlyFreeSingletons), ("v01+P6", Self.withFreeSingletons), ("default", Presolve.Options()),
        ]
        for seed in UInt64(0)..<100 {
            let planted = Self.impliedInstance(seed)
            let lp = planted.lp
            let kinds = Dictionary(uniqueKeysWithValues: planted.plantedColumns.map { ($0.index, $0.kind) })
            let implied = planted.plantedColumns.filter { $0.kind == .impliedFreeSingleton }.count
            plantedImplied += implied
            if implied > 0 { instancesWithImplied += 1 }
            #expect(optimalityViolation(lp, x: planted.primal, y: planted.dual) <= 1e-7, "seed \(seed): the planted pair")
            for (name, options) in sets {
                let label = "seed \(seed), \(name)"
                guard let (pre, steps, _) = Self.freeRun(lp, options: options) else {
                    Issue.record("\(label): a feasible problem was declared infeasible")
                    continue
                }
                var tally = tallies[name] ?? Tally()
                tally.runs += 1
                let removed = Self.freeSteps(steps).map { Int($0[0]) }
                var removedImplied = 0
                for j in removed {
                    switch kinds[j] {
                    case .some(.impliedFreeSingleton): tally.implied += 1; removedImplied += 1
                    case .some(.boundedSingleton): tally.bounded += 1
                    default: tally.neither += 1
                    }
                }
                if options == Self.onlyFreeSingletons {
                    // Every planted implied column is a P6 firing there (PRE-12.3), counted from the generator.
                    #expect(removedImplied == implied, "\(label): \(removedImplied) of \(implied) planted implied columns removed")
                }
                let context = "\(label): \(removed.count) removed columns"

                // 1. The point.
                let reducedX = pre.reducePrimal(planted.primal)
                let x = pre.expandPrimal(reducedX)
                for j in removed {
                    let outside = Swift.max(lp.xl[j] - x[j], x[j] - lp.xu[j], 0)
                    tally.worstOutside = Swift.max(tally.worstOutside, outside)
                    #expect(
                        lp.xl[j] - x[j] <= 1e-9 && x[j] - lp.xu[j] <= 1e-9,
                        "\(context), column \(j) (planted \(String(describing: kinds[j]))): x = \(x[j]) outside [\(lp.xl[j]), \(lp.xu[j])] by \(outside)")
                }
                let violation = lp.maxViolation(at: x)
                #expect(violation.bounds <= 1e-9 && violation.rows <= 1e-9, "\(context): \(violation)")

                // 2. The duals.
                let reducedY = Self.reducedKnownDuals(planted, pre)
                let y = pre.expandDual(reducedY)
                let d = lp.reducedCosts(forDuals: y)
                for j in 0..<lp.n {
                    #expect(!(d[j] > 1e-9 && lp.xl[j] == -inf) && !(d[j] < -1e-9 && lp.xu[j] == inf), "\(context), column \(j): d = \(d[j]) with bounds [\(lp.xl[j]), \(lp.xu[j])]")
                }
                for i in 0..<lp.m {
                    #expect(!(y[i] > 1e-9 && lp.rl[i] == -inf) && !(y[i] < -1e-9 && lp.ru[i] == inf), "\(context), row \(i): y = \(y[i])")
                }
                #expect(optimalityViolation(lp, x: x, y: y) <= 1e-7, "\(context): the postsolved pair, violation \(optimalityViolation(lp, x: x, y: y))")
                for j in removed {
                    tally.worstOwnReducedCost = Swift.max(tally.worstOwnReducedCost, abs(d[j]))
                    #expect(abs(d[j]) <= 1e-9, "\(context), column \(j): d = \(d[j])")
                }

                // 3. The basis.
                let alone = options == Self.onlyFreeSingletons
                if let reducedBasis = Self.vertexBasis(of: pre.reduced, at: reducedX, demote: alone) {
                    tally.basisRuns += 1
                    let forms = [
                        pre.expandBasis(reducedBasis), pre.expandBasis(reducedBasis, duals: reducedY),
                        pre.expandBasis(reducedBasis, primal: reducedX), pre.expandBasis(reducedBasis, duals: reducedY, primal: reducedX),
                    ]
                    for (form, basis) in forms.enumerated() {
                        #expect(basis.status.count == lp.n + lp.m, "\(context), form \(form)")
                        #expect(
                            basicCount(basis) == lp.m && basis.basic.count == lp.m && Set(basis.basic).count == lp.m,
                            "\(context), form \(form): \(basicCount(basis)) basic for \(lp.m) rows")
                        for step in Self.freeSteps(steps) {
                            #expect(basis.status[Int(step[0])] == .basic, "\(context), form \(form), column \(Int(step[0])) is \(basis.status[Int(step[0])])")
                            #expect(basis.status[lp.n + Int(step[1])] == .fixed, "\(context), form \(form), row \(Int(step[1]))")
                        }
                    }
                } else {
                    tally.basisSkipped += 1
                }
                tallies[name] = tally
            }
        }
        // 4. Not on nothing.
        #expect(plantedImplied >= 100, "\(plantedImplied) planted implied columns on \(instancesWithImplied) instances")
        for (name, _) in sets {
            let t = tallies[name] ?? Tally()
            print("PRE-12.4 \(name): \(t)")
            #expect(t.runs == 100, "\(name): \(t.runs) runs")
            #expect(t.implied + t.bounded + t.neither >= 100 && t.implied >= 100, "\(name): removed columns \(t); \(plantedImplied) planted implied")
        }
        // The basis: as in `freeSingletonsComeBackBasic` (`checked >= 100` over its 300 runs), at least 100
        // of the 300 runs here have a vertex basis to expand; P6 alone judges all 100 (its surplus columns are demoted).
        let basisRuns = tallies.values.reduce(0) { $0 + $1.basisRuns }
        #expect(basisRuns >= 100, "the basis was checked on \(basisRuns) of 300 runs")
        #expect((tallies["P6"]?.basisSkipped ?? 1) == 0, "P6 alone judges every instance")
    }

    // MARK: PRE-12 repair: the promise of an implied free column is checked at the end

    /// The reviewer's model: `min x0 + 2r·x1`, `x0 + r·x1 = r`, `x1 ≥ 1 + eps`, x0 in [0, r],
    /// x1 in [0, 1]. Infeasible by eps. As the finding was met, the singleton row crossed the
    /// bounds of x1 in the first pass, before P6 read them, and the bounds collapsed to
    /// 1 + eps/2. Since 2026-12-14 the gap is read in x1's units (`singletonRows()`,
    /// `RowAgainstABoundTests`; the reading of HiGHS): beyond the tolerance the run ends
    /// there (1e-7 is beyond it, by the rounding of `1 + 1e-7`); within it x1 takes the
    /// row's value 1 + eps, the equation then asks x0 for −r·eps, below its bound 0 by more
    /// than the tolerance, and the run ends there. HiGHS 1.16.1 answers "infeasible" on the
    /// model for eps from 1e-9 to 2e-7, with and without its presolve. (For some hours of
    /// 2026-12-14 x1 stayed at its bound 1 where eps was within the tolerance, and the
    /// answer was "solved".)
    private static func crossedInTheSamePass(r: Double = 1e6, eps: Double = 1e-7) -> CompiledLP {
        denseLP(rows: [[1, r], [0, 1]], rl: [r, 1 + eps], ru: [r, inf], c: [1, 2 * r], xl: [0, 0], xu: [r, 1])
    }

    /// The session's model: the same with the bound of x1 arriving one pass later, through
    /// `x1 + x2 ≥ 6 + eps` and `x2 = 5`, x2 in [0, 10].
    private static func crossedInALaterPass(r: Double = 1e6, eps: Double = 1e-7) -> CompiledLP {
        denseLP(
            rows: [[1, r, 0], [0, 1, 1], [0, 0, 1]], rl: [r, 6 + eps, 5], ru: [r, inf, 5], c: [1, 2 * r, 0],
            xl: [0, 0, 0], xu: [r, 1, 10])
    }

    /// `min x0 + 3·x1`, `x0 + x1 = 4`, `x1 + x2 ≥ 6`, `x2 = 5`, x0 and x1 in [0, 4], x2 in
    /// [0, 10]. In the first pass row 0 leaves x0 the range [4 − 4, 4 − 0] = [0, 4], its
    /// bounds, and P6 takes it. In the second pass x2 = 5 leaves row 1 and x1 gets the lower
    /// bound 6 − 5 = 1: [1, 4], inside the [0, 4] that was read, and x0's range is [0, 3].
    private static func shrunkAfterwards() -> CompiledLP {
        denseLP(
            rows: [[1, 1, 0], [0, 1, 1], [0, 0, 1]], rl: [4, 6, 5], ru: [4, inf, 5], c: [1, 3, 0],
            xl: [0, 0, 0], xu: [4, 4, 10])
    }

    /// The later-pass model with a third column in the equation, which keeps it feasible:
    /// `min x0 + 2r·x1 + x3/2`, `x0 + r·x1 + x3 = r + 1`, `x1 + x2 ≥ 6 + eps`, `x2 = 5`,
    /// x0 in [0, r + 1], x1 in [0, 1], x2 in [0, 10], x3 in [0, 1]; r = 1e6, eps = 1e-7.
    /// In the first pass the row leaves x0 [r + 1 − (r + 1), r + 1 − 0] = [0, r + 1], its
    /// bounds, and P6 takes it. As the repair of PRE-12 was built, the bounds of x1 then
    /// crossed, [1 + eps, 1], and collapsed to 1 + eps/2: the row left x0
    /// [r + 1 − r·(1 + eps/2) − 1, r + 1 − r·(1 + eps/2)] = [−0.05, 0.95], 0.05 below its
    /// lower bound 0 at x3 = 1; the promise did not hold, and the problem had points within
    /// the collapse (x0 + x3 = 0.95). Since 2026-12-14 the gap of the row `x1 ≥ 1 + eps` is
    /// read in x1's units (the reading of HiGHS): within the tolerance x1 takes the row's
    /// value 1 + eps, outside what P6 read, the promise does not hold, and the first run is
    /// withdrawn, as before that day.
    private static func withdrawnAndFeasible(eps: Double = 1e-7) -> CompiledLP {
        let r = 1e6
        return denseLP(
            rows: [[1, r, 0, 1], [0, 1, 1, 0], [0, 0, 1, 0]], rl: [r + 1, 6 + eps, 5], ru: [r + 1, inf, 5],
            c: [1, 2 * r, 0, 0.5], xl: [0, 0, 0, 0], xu: [r + 1, 1, 10, 1])
    }

    /// (a) The two models of the critical finding through `Presolve.run` with the default
    /// options: "infeasible", as with the rule before PRE-12.3. (Until 2026-12-14: the first
    /// run took x0 and was withdrawn; the second kept x0, whose bounds the collapsed x1 then
    /// crossed by 0.05. Since then: the row that asks x1 for more than its bound is refused
    /// in its own rule, in the first run.)
    @Test func aCollapsedRowMateDoesNotLeaveAnImpliedFreeColumnOutsideItsBounds() {
        #expect(Self.isInfeasible(Presolve.run(Self.crossedInTheSamePass())))
        #expect(Self.isInfeasible(Presolve.run(Self.crossedInALaterPass())))
        #expect(Self.isInfeasible(Presolve.run(Self.crossedInALaterPass(eps: 1.9e-7))))
    }

    /// (b) The check itself, on a workspace after its passes with the default rules. With
    /// eps beyond the tolerance (1e-7) the passes end with a halt on both models, before
    /// any promise is asked. With eps within it (5e-8, 1e-8) x1 takes the row's value
    /// 1 + eps, and the equation then asks x0 for a value below its bound 0 by r·eps, more
    /// than the tolerance. On the first model that is a halt in the same passes. On the
    /// second P6 has taken x0 a pass before x1 moves: the passes end without a halt, x1 is
    /// outside what P6 read and the check answers false; the run is made again and ends
    /// "infeasible". HiGHS 1.16.1 answers "infeasible" on each of them, with and without
    /// its presolve; so do all seven solves here (`RowAgainstABoundEngineTests`). (For
    /// some hours of 2026-12-14 x1 stayed at its bound 1 with eps within the tolerance,
    /// the promise held and the answer was "solved".) The answer false is also tested on a
    /// model that stays feasible (`aRowWithinTheToleranceOfItsBoundWithdrawsTheFirstRun`,
    /// below) and where a merge of P8 moves the row-mate (`PRE16FindingTests`,
    /// `ReviewPRE16Step2FindingTests`). And the check answers true where the bounds of the
    /// row-mate shrink after the column was taken and stay inside what was read: the
    /// column stays removed and the firing of P6 is in the result.
    @Test func thePromiseOfAnImpliedFreeColumnIsAskedOverTheFinalBounds() throws {
        for eps in [1e-7, 5e-8, 1e-8] {
            let (same, later) = (Self.crossedInTheSamePass(eps: eps), Self.crossedInALaterPass(eps: eps))
            let sameHalted = Self.freeRun(same, options: Presolve.Options()) == nil
            #expect(sameHalted, "eps \(eps)")
            if let run = Self.freeRun(later, options: Presolve.Options()) {
                #expect(eps < 1e-7, "eps \(eps)")
                #expect(Self.freeSteps(run.steps).map { $0[0] } == [0] && !run.workspace.impliedFreePromisesHold(), "eps \(eps)")
            } else {
                #expect(eps == 1e-7, "eps \(eps)")
            }
            #expect(Self.isInfeasible(Presolve.run(same)) && Self.isInfeasible(Presolve.run(later)), "eps \(eps)")
        }
        let (_, steps, workspace) = try #require(Self.freeRun(Self.shrunkAfterwards(), options: Presolve.Options()))
        #expect(Self.freeSteps(steps) == [[0, 0, 1, 1, 4]])
        #expect(workspace.xl[1] == 1 && workspace.xu[1] == 4)
        #expect(workspace.impliedFreePromisesHold())
        let pre = Presolve.run(Self.shrunkAfterwards())
        #expect(pre.statistics.fired(.freeColumnSingletons) == 1 && !pre.columnOrigin.contains(0))
    }

    /// (c) The model on which the first run is withdrawn. With eps = 1e-7, as it was met,
    /// the row `x1 ≥ 1 + eps` asks x1 for the stored numbers' 1.0000000028e-7 more than its
    /// bound, beyond the tolerance: "infeasible". With eps = 5e-8 the gap is within the
    /// tolerance and x1 takes the row's value (the reading of HiGHS for a column that is
    /// not fixed, 2026-12-14): x1 is outside what P6 read, the promise of x0 does not hold,
    /// the first run is withdrawn, and the second keeps x0. One row and two columns are
    /// left, `x0 + x3 = r + 1 − r·x1`, about 0.95. The point with x0 = 0 comes back with
    /// x1 above its bound by eps and every row held to rounding; it is the point HiGHS
    /// 1.16.1 returns, with and without its presolve (x3 = 0.95). (For some hours of
    /// 2026-12-14 x1 stayed at its bound 1, no run was withdrawn, and the point was x3 = 1
    /// with row 1 missed by eps; this test was then named
    /// `aRowThatAsksForMoreThanItsBoundNoLongerWithdrawsTheFirstRun`.)
    @Test func aRowWithinTheToleranceOfItsBoundWithdrawsTheFirstRun() throws {
        #expect((6 + 1e-7) - 6 > 1e-7)
        #expect(Self.isInfeasible(Presolve.run(Self.withdrawnAndFeasible())))

        let lp = Self.withdrawnAndFeasible(eps: 5e-8)
        let asked = (6 + 5e-8) - 5
        #expect(asked - 1 > 0 && asked - 1 <= 5e-8)
        let (_, steps, first) = try #require(Self.freeRun(lp, options: Presolve.Options()))
        #expect(Self.freeSteps(steps).map { $0[0] } == [0] && !first.impliedFreePromisesHold())
        #expect(first.xl[1] == asked && first.xu[1] == asked)

        let pre = Presolve.run(lp)
        #expect(pre.outcome == .reduced, "\(pre.outcome)")
        #expect(pre.statistics.fired(.freeColumnSingletons) == 0 && pre.columnOrigin == [0, 3], "\(pre.columnOrigin)")
        #expect(pre.reduced.m == 1 && pre.reduced.rl == pre.reduced.ru, "\(pre.reduced.rl) \(pre.reduced.ru)")
        guard pre.outcome == .reduced, pre.columnOrigin == [0, 3], pre.reduced.m == 1 else { return }
        let full = pre.expandPrimal([0, pre.reduced.rl[0]])
        let violation = lp.maxViolation(at: full)
        #expect(violation.bounds > 0 && violation.bounds <= 5e-8 && violation.rows <= 1e-9, "\(full): \(violation)")
        #expect(full[1] == asked && full[2] == 5 && Swift.abs(full[3] - 0.95) <= 1e-9, "\(full)")
    }

    /// (d) The count: over the 100 instances of `impliedInstance` and the three rule sets,
    /// how many first runs are withdrawn. 0 measured: no healthy column of the family is
    /// given up.
    @Test func noFirstRunOfThePlantedImpliedFamilyIsWithdrawn() {
        var runs = 0
        var withdrawn = 0
        for seed in UInt64(0)..<100 {
            let lp = Self.impliedInstance(seed).lp
            for options in [Self.onlyFreeSingletons, Self.withFreeSingletons, Presolve.Options()] {
                guard let (_, _, workspace) = Self.freeRun(lp, options: options) else { continue }
                runs += 1
                if !workspace.impliedFreePromisesHold() { withdrawn += 1 }
            }
        }
        #expect(runs == 300 && withdrawn == 0, "\(withdrawn) of \(runs) first runs withdrawn")
    }

    /// Instance `seed` of the 100 with planted free singletons: the planting base with four
    /// columns of kind `.freeSingleton` appended, each a free column of cost γ ≠ 0 with one
    /// entry a in a new equality row over two to four columns of the base, whose costs the
    /// generator compensated by γ·w/a.
    private static func freeInstance(_ seed: UInt64) -> PlantedInstance {
        InstanceGenerator.planted(plantingBase(seed), columns: 4, seed: seed, kinds: [.freeSingleton])
    }

    /// PRE-11.1. A free singleton is a continuous active column with both working bounds
    /// infinite and exactly one entry that is not 0 in an active row; that entry is finite and
    /// the row has `rl = ru`, finite.
    ///
    ///              x0   x1   x2   x3   x4   x5   x6   x7
    ///     r0 = 6    2    1    .    .    .    .    .   0*       (0*: a stored zero)
    ///     r1 ≤ 5    .    .    1    .    .   0*    .    .
    ///     r2 = 4    .    1    .    3    .    .    .    .
    ///     r3 = 2    .    .    .    .    1   −4    1    .
    ///             free free free [0,10] free free [0,∞) free
    ///                                  int
    ///
    /// x0: free, one entry, in an equation: a free singleton. x1: two rows: not. x2: its row
    /// is an inequality: not. x3: bounded: not. x4: integer: not. x5: one entry that is not 0
    /// (the stored zero in r1 is no entry), in an equation: a free singleton. x6: one finite
    /// bound: not. x7: a stored zero alone is no entry: not.
    @Test func freeSingletonsAreRecognised() {
        let a = SparseCSC(
            rows: 4, cols: 8, colStart: [0, 1, 3, 4, 5, 6, 8, 9, 10], rowIndex: [0, 0, 2, 1, 2, 3, 1, 3, 3, 0],
            values: [2, 1, 1, 1, 3, 1, 0, -4, 1, 0])
        let lp = CompiledLP(
            a: a, c: [1, 1, 1, 1, 1, 1, 1, 1], xl: [-inf, -inf, -inf, 0, -inf, -inf, 0, -inf],
            xu: [inf, inf, inf, 10, inf, inf, inf, inf], rl: [6, -inf, 4, 2], ru: [6, 5, 4, 2], integerColumns: [4])
        var workspace = Self.freeWorkspace(lp)
        #expect((0..<8).map { workspace.isFreeSingleton(column: $0) } == [true, false, false, false, false, true, false, false])
        // The entry the rule will use: the row and the coefficient.
        #expect(workspace.freeSingletonEntry(column: 0).map { [Double($0.row), $0.coefficient] } == [0, 2])
        #expect(workspace.freeSingletonEntry(column: 5).map { [Double($0.row), $0.coefficient] } == [3, -4])
        #expect(workspace.freeSingletonEntry(column: 1) == nil && workspace.freeSingletonEntry(column: 7) == nil)

        // An entry in a removed row does not count. Without r2: x1 is left with r0 alone and
        // is a free singleton; x3 is in no row (and bounded).
        workspace.rowActive[2] = false
        workspace.columnCount[1] -= 1
        workspace.columnCount[3] -= 1
        #expect((0..<8).map { workspace.isFreeSingleton(column: $0) } == [true, true, false, false, false, true, false, false])
        #expect(workspace.freeSingletonEntry(column: 1).map { [Double($0.row), $0.coefficient] } == [0, 1])

        // The working bounds are the ones read: a column that a rule gave a bound is not free.
        workspace.setBounds(column: 5, lower: -inf, upper: 7)
        #expect(!workspace.isFreeSingleton(column: 5))
        // A column that is not active is none.
        workspace.deactivate(column: 0)
        #expect(!workspace.isFreeSingleton(column: 0))

        // An entry that is not finite defines nothing: not a free singleton.
        for bad in [Double.infinity, -Double.infinity, Double.nan] {
            let one = SparseCSC(rows: 1, cols: 2, colStart: [0, 1, 2], rowIndex: [0, 0], values: [bad, 1])
            let odd = CompiledLP(a: one, c: [1, 1], xl: [-inf, 0], xu: [inf, 1], rl: [5], ru: [5])
            #expect(!Self.freeWorkspace(odd).isFreeSingleton(column: 0), "entry \(bad)")
        }
        // A row whose two bounds are equal and not finite is no equation, and neither is a
        // row whose bounds differ by one unit in the last place.
        for (lower, upper) in [(inf, inf), (-inf, -inf), (5.0, (5.0).nextUp), (-inf, inf)] {
            let odd = denseLP(rows: [[1, 1]], rl: [lower], ru: [upper], c: [1, 1], xl: [-inf, 0], xu: [inf, 1])
            #expect(!Self.freeWorkspace(odd).isFreeSingleton(column: 0), "row [\(lower), \(upper)]")
        }

        // A row that carries rounding and whose working bounds are still equal is an
        // equation. 0.1·z + t = 0.3 with z fixed at 3: fl(0.1·3) is 0.30000000000000004, the
        // bounds become 0.3 − that = −2⁻⁵⁴ on both sides, with a rounding number above 0.
        let rounded = denseLP(rows: [[0.1, 1]], rl: [0.3], ru: [0.3], c: [0, 1], xl: [3, -inf], xu: [3, inf])
        var afterFixing = Self.freeWorkspace(rounded, options: .init(rules: [.fixedColumns, .freeColumnSingletons]))
        #expect(afterFixing.fixedColumns() == nil)
        #expect(afterFixing.rl == [-0x1p-54] && afterFixing.ru == [-0x1p-54] && afterFixing.rlRounding[0] > 0)
        #expect(afterFixing.isFreeSingleton(column: 1))
        // A row that a fixed slack widened has equal bounds still: s + t = 5 with s in [2, 2]
        // and no cost becomes t = 3.
        let widened = denseLP(rows: [[1, 1]], rl: [5], ru: [5], c: [0, 1], xl: [2, -inf], xu: [2, inf])
        var afterSlack = Self.freeWorkspace(widened, options: .init(rules: [.slackColumns, .freeColumnSingletons]))
        #expect(afterSlack.slackColumns() == nil)
        #expect(afterSlack.rl == [3] && afterSlack.ru == [3] && afterSlack.isFreeSingleton(column: 1))

        // The planted family: every planted free singleton is one, in its row.
        var plantedSingletons = 0
        for seed in UInt64(0)..<100 {
            let planted = Self.freeInstance(seed)
            let fresh = Self.freeWorkspace(planted.lp)
            for column in planted.plantedColumns where column.kind == .freeSingleton {
                plantedSingletons += 1
                #expect(fresh.isFreeSingleton(column: column.index), "seed \(seed), column \(column.index)")
                #expect(fresh.freeSingletonEntry(column: column.index)?.row == column.row, "seed \(seed), column \(column.index)")
            }
        }
        #expect(plantedSingletons == 400)
    }

    /// The whole run of the presolve on `lp` with `options`, with the steps it recorded and
    /// the workspace it ended in; `nil` where the run ended infeasible.
    private static func freeRun(
        _ lp: CompiledLP, options: Presolve.Options = onlyFreeSingletons
    ) -> (pre: Presolve, steps: [Presolve.Step], workspace: PresolveWorkspace)? {
        var workspace = freeWorkspace(lp, options: options)
        guard workspace.runPasses(stop: { false }) == nil else { return nil }
        return (workspace.assemble(), workspace.steps, workspace)
    }

    /// The `.freeColumnSingleton` steps among `steps`, each as its five numbers: column, row,
    /// coefficient, cost, right-hand side.
    private static func freeSteps(_ steps: [Presolve.Step]) -> [[Double]] {
        steps.compactMap { step in
            guard case .freeColumnSingleton(let column, let row, let a, let cost, let rhs) = step else { return nil }
            return [Double(column), Double(row), a, cost, rhs]
        }
    }

    /// PRE-11.2. On the 100 planted instances every `.freeSingleton` column is removed with
    /// its row: by P6 alone, beside the rules of v0.1, and beside the default rules. The
    /// reduced objective at the known point, restricted to the kept columns, is the known
    /// objective to 1e-9 (`objective_preserved`). With P6 alone every firing is one column and
    /// one row, each planted singleton is taken in its planted row with its entry, the cost
    /// and the row bound of the problem, and nothing the rule calls a free singleton is left
    /// (no guard of the rule declines a column of the family), and no cost written is a NaN
    /// or infinite. Not asserted here: that no column is recorded as improving forever. The
    /// planted problems have an optimum, and on 4 of the 300 runs a column is still recorded
    /// (`unboundedColumn`; 12 before the repair of 2026-12-13, §7.2 as revised), where the
    /// cost's own data were rounded: `noColumnOfAPlantedProblemIsRecordedAsImprovingForever`
    /// in the findings suite counts them, and the engines put the record to the ray check.
    @Test func plantedFreeSingletonsAreRemovedWithTheirRow() {
        var plantedSingletons = 0
        for seed in UInt64(0)..<100 {
            let planted = Self.freeInstance(seed)
            let lp = planted.lp
            let singletons = planted.plantedColumns.filter { $0.kind == .freeSingleton }
            plantedSingletons += singletons.count
            let known = lp.internalObjective(at: planted.primal)
            for (name, options) in [("P6", Self.onlyFreeSingletons), ("v01+P6", Self.withFreeSingletons), ("all+P6", Self.allAndFreeSingletons)] {
                let label = "seed \(seed), \(name)"
                guard let (pre, steps, workspace) = Self.freeRun(lp, options: options) else {
                    Issue.record("\(label): a feasible problem was declared infeasible")
                    continue
                }
                let keptColumns = Set(pre.columnOrigin)
                let keptRows = Set(pre.rowOrigin)
                for column in singletons {
                    #expect(!keptColumns.contains(Int32(column.index)), "\(label), column \(column.index)")
                    #expect(!keptRows.contains(Int32(column.row ?? -1)), "\(label), row of column \(column.index)")
                }
                #expect(pre.statistics.columnsRemoved == pre.removedColumns, "\(label)")
                #expect(pre.statistics.rowsRemoved == pre.removedRows, "\(label)")
                #expect(pre.usedRulesBeyondV01, "\(label)")
                #expect(Self.freeSteps(steps).count == pre.statistics.fired(.freeColumnSingletons), "\(label)")
                let reducedObjective = pre.reduced.internalObjective(at: pre.reducePrimal(planted.primal))
                #expect(abs(reducedObjective - known) <= 1e-9 * (1 + abs(known)), "\(label): \(reducedObjective) for \(known)")
                #expect(pre.reduced.c.allSatisfy { $0.isFinite } && pre.reduced.c0.isFinite, "\(label)")
                if options == Self.onlyFreeSingletons {
                    let fired = pre.statistics.fired(.freeColumnSingletons)
                    #expect(fired == pre.removedColumns && fired == pre.removedRows && fired >= singletons.count, "\(label)")
                    let taken = Self.freeSteps(steps)
                    for column in singletons {
                        let j = column.index
                        let i = column.row ?? -1
                        // The column's one stored entry, the cost and the row bound of the problem.
                        let expected: [Double] = [Double(j), Double(i), lp.a.values[lp.a.colStart[j]], lp.c[j], lp.rl[i]]
                        #expect(taken.contains(expected), "\(label), column \(j)")
                    }
                    #expect(!(0..<lp.n).contains { workspace.isFreeSingleton(column: $0) }, "\(label)")
                }
            }
        }
        #expect(plantedSingletons == 400)
    }

    /// The reduction by hand, both signs of the entry and of the cost.
    ///
    ///     min 3x + 5y + γ·t + 7    r0: 2x − 3y + a·t = 12    x, y in [0, 10], t free
    ///
    /// With q = γ/a: c_x ← 3 − q·2, c_y ← 5 − q·(−3) = 5 + 3q, c0 ← 7 + q·12.
    ///
    ///     a =  4, γ =  2:  q =  0.5:  c_x = 2,  c_y = 6.5,  c0 = 13
    ///     a = −4, γ =  2:  q = −0.5:  c_x = 4,  c_y = 3.5,  c0 = 1
    ///     a =  4, γ = −2:  q = −0.5:  c_x = 4,  c_y = 3.5,  c0 = 1
    ///     a = −4, γ = −2:  q =  0.5:  c_x = 2,  c_y = 6.5,  c0 = 13
    ///
    /// Every number is a dyadic fraction: nothing is rounded. The row and t leave; x and y
    /// stay, in no row. `objective_preserved` at x = 1, y = 2: t = (12 − 2 + 6)/a = 16/a, the
    /// objective 3 + 10 + γ·16/a + 7 = 20 + 16q, and the reduced one c_x + 2·c_y + c0, which is
    /// 2 + 13 + 13 = 28 = 20 + 8 for q = 0.5 and 4 + 7 + 1 = 12 = 20 − 8 for q = −0.5.
    @Test func aFreeSingletonIsRemovedWithItsRow() {
        let cases: [(a: Double, gamma: Double, costs: [Double], constant: Double)] = [
            (4, 2, [2, 6.5], 13), (-4, 2, [4, 3.5], 1), (4, -2, [4, 3.5], 1), (-4, -2, [2, 6.5], 13),
        ]
        for (a, gamma, costs, constant) in cases {
            let label = "a = \(a), γ = \(gamma)"
            let lp = denseLP(
                rows: [[2, -3, a]], rl: [12], ru: [12], c: [3, 5, gamma], xl: [0, 0, -inf], xu: [10, 10, inf], c0: 7)
            guard let (pre, steps, workspace) = Self.freeRun(lp) else {
                Issue.record("\(label): infeasible")
                continue
            }
            #expect(Self.freeSteps(steps) == [[2, 0, a, gamma, 12]] && steps.count == 1, "\(label)")
            #expect(pre.columnOrigin == [0, 1] && pre.rowOrigin == [], "\(label)")
            #expect(pre.reduced.c == costs && pre.reduced.c0 == constant, "\(label): \(pre.reduced.c), \(pre.reduced.c0)")
            #expect(pre.reduced.xl == [0, 0] && pre.reduced.xu == [10, 10] && pre.reduced.a.nnz == 0, "\(label)")
            #expect(pre.statistics.fired(.freeColumnSingletons) == 1, "\(label)")
            #expect(pre.statistics.rowsRemoved == 1 && pre.statistics.columnsRemoved == 1 && pre.usedRulesBeyondV01, "\(label)")
            // The other columns of the row lost their entry in it; the singleton has left.
            #expect(workspace.columnCount[0] == 0 && workspace.columnCount[1] == 0, "\(label)")
            #expect(!workspace.rowActive[0] && !workspace.columnActive[2], "\(label)")
            #expect(pre.reduced.internalObjective(at: [1, 2]) == 20 + 16 * (gamma / a), "\(label)")
        }
        // The rule off, and the mode that keeps rows and columns, leave the column.
        let lp = denseLP(rows: [[2, -3, 4]], rl: [12], ru: [12], c: [3, 5, 2], xl: [0, 0, -inf], xu: [10, 10, inf], c0: 7)
        // (Without P8 as well, PRE-16.6: the three columns of the one row are multiples of one
        // another, and P8 fixes two of them and solves the model.)
        let off = Presolve.run(lp, options: .init(rules: Presolve.Options.Rules.all.subtracting([.freeColumnSingletons, .duplicateColumns])))
        #expect(off.statistics.fired(.freeColumnSingletons) == 0 && off.columnOrigin.contains(2) && off.reduced.c0 == 7)
        let kept = Presolve.run(lp, mode: .boundsOnly, options: Self.onlyFreeSingletons)
        #expect(kept.isIdentityMapping && kept.statistics.fired(.freeColumnSingletons) == 0 && !kept.usedRulesBeyondV01)
        #expect(kept.reduced.c == lp.c && kept.reduced.c0 == 7 && kept.reduced.n == 3 && kept.reduced.m == 1)
    }

    /// A row with only the singleton, a cost of 0, and stored zeros.
    ///
    /// The row alone: min 2t, 4t = 12, t free. q = 0.5, c0 ← 0 + 0.5·12 = 6; nothing is left.
    ///
    /// A cost of 0 (and of −0.0): in `2x − 3y + 4t = 12` with γ = 0 the row and the column
    /// leave and no cost moves: [3, 5] and the constant 7 stay.
    ///
    /// Stored zeros (0*):          x    y    t
    ///                   r0 = 8    0*   2    4       costs 1, 1, 2
    ///                   r1 ≤ 3    1    .    0*
    /// q = 0.5: c_y ← 1 − 0.5·2 = 0; c_x ← 1 − 0.5·0 = 1; c0 ← 0.5·8 = 4. The stored zero of x
    /// in r0 goes with the row (x keeps one entry), the stored zero of t in r1 goes with t (r1
    /// keeps one column).
    @Test func aFreeSingletonAloneInItsRowAndOneWithoutCost() {
        let alone = denseLP(rows: [[4]], rl: [12], ru: [12], c: [2], xl: [-inf], xu: [inf])
        let pre = Presolve.run(alone, options: Self.onlyFreeSingletons)
        #expect(pre.outcome == .solved && pre.reduced.c0 == 6 && pre.statistics.fired(.freeColumnSingletons) == 1)

        for zero in [0.0, -0.0] {
            let lp = denseLP(rows: [[2, -3, 4]], rl: [12], ru: [12], c: [3, 5, zero], xl: [0, 0, -inf], xu: [10, 10, inf], c0: 7)
            guard let (costless, steps, _) = Self.freeRun(lp) else {
                Issue.record("infeasible")
                continue
            }
            #expect(Self.freeSteps(steps) == [[2, 0, 4, 0, 12]])
            #expect(costless.reduced.c == [3, 5] && costless.reduced.c0 == 7 && costless.columnOrigin == [0, 1] && costless.reduced.m == 0)
        }

        let a = SparseCSC(rows: 2, cols: 3, colStart: [0, 2, 3, 5], rowIndex: [0, 1, 0, 0, 1], values: [0, 1, 2, 4, 0])
        let zeros = CompiledLP(a: a, c: [1, 1, 2], xl: [0, 0, -inf], xu: [10, 10, inf], rl: [8, -inf], ru: [8, 3])
        var workspace = Self.freeWorkspace(zeros)
        #expect(workspace.rowCount == [3, 2] && workspace.columnCount == [2, 1, 2])
        workspace.freeColumnSingletons()
        #expect(Self.freeSteps(workspace.steps) == [[2, 0, 4, 2, 8]])
        #expect(workspace.c[0] == 1 && workspace.c[1] == 0 && workspace.c0 == 4)
        #expect(workspace.rowActive == [false, true] && workspace.columnActive == [true, true, false])
        #expect(workspace.columnCount[0] == 1 && workspace.columnCount[1] == 0 && workspace.rowCount[1] == 1)
        #expect(workspace.changed)
    }

    /// Two firings in a chain: the second singleton becomes one when the first row leaves,
    /// and its cost is the one the first firing left.
    ///
    ///              x    y    t1   t2
    ///     r0 = 8    1    .    4    2        costs 1, 1, 2, 3
    ///     r1 = 10   .    1    .   −4        x, y in [0, 10]; t1, t2 free
    ///
    /// t1 (row r0, a = 4, cost 2, b = 8): q = 0.5; c_x ← 1 − 0.5·1 = 0.5; c_t2 ← 3 − 0.5·2 = 2;
    /// c0 ← 0.5·8 = 4. t2 is now in r1 alone (a = −4, working cost 2, b = 10): q = −0.5;
    /// c_y ← 1 + 0.5·1 = 1.5; c0 ← 4 − 0.5·10 = −1. The second step carries the cost 2, not
    /// the 3 of the problem. `objective_preserved`, twice: at x = 2, y = 6, t2 = (10 − 6)/(−4)
    /// = −1 and t1 = (8 − 2 + 2)/4 = 2 the objective is 2 + 6 + 4 − 3 = 9, and the reduced
    /// one is 0.5·2 + 1.5·6 − 1 = 9.
    @Test func twoFreeSingletonsInAChainAreRemoved() {
        let lp = denseLP(
            rows: [[1, 0, 4, 2], [0, 1, 0, -4]], rl: [8, 10], ru: [8, 10], c: [1, 1, 2, 3], xl: [0, 0, -inf, -inf],
            xu: [10, 10, inf, inf])
        guard let (pre, steps, _) = Self.freeRun(lp) else {
            Issue.record("infeasible")
            return
        }
        #expect(Self.freeSteps(steps) == [[2, 0, 4, 2, 8], [3, 1, -4, 2, 10]])
        #expect(pre.reduced.c == [0.5, 1.5] && pre.reduced.c0 == -1 && pre.columnOrigin == [0, 1] && pre.reduced.m == 0)
        #expect(pre.reduced.internalObjective(at: [2, 6]) == 9 && lp.internalObjective(at: [2, 6, 2, -1]) == 9)
    }

    /// A quotient or a cost that is not a finite number is never written: the column is
    /// declined and the workspace is as it was.
    ///
    /// - γ/a overflows: γ = 1e10 over the entry 1e-320 is beyond the largest double.
    /// - γ is NaN.
    /// - a product overflows: γ = 1e200, a = 1e-100, q = 1e300, and the entry 1e10 of x gives
    ///   q·1e10 = 1e310.
    /// - the constant overflows: q = 1e300 and b = 1e10.
    @Test func aCostThatIsNotFiniteIsNotWritten() {
        let models: [(row: [Double], gamma: Double, b: Double)] = [
            ([1, 1e-320], 1e10, 1), ([1, 2], .nan, 1), ([1e10, 1e-100], 1e200, 1), ([1, 1e-100], 1e200, 1e10),
        ]
        for (index, model) in models.enumerated() {
            let lp = denseLP(rows: [model.row], rl: [model.b], ru: [model.b], c: [1, model.gamma], xl: [0, -inf], xu: [10, inf])
            var workspace = Self.freeWorkspace(lp)
            #expect(workspace.isFreeSingleton(column: 1), "model \(index)")
            workspace.freeColumnSingletons()
            #expect(workspace.steps.isEmpty && !workspace.changed, "model \(index)")
            #expect(workspace.c[0] == 1 && workspace.c0 == 0 && workspace.rowActive == [true], "model \(index)")
            #expect(workspace.columnActive == [true, true] && workspace.statistics.fired(.freeColumnSingletons) == 0, "model \(index)")
        }
    }

    /// The rule of the revision (§7.2, P6 as revised; before it this test pinned the cost as
    /// computed, under the name `demonstration_aCostThatIsZeroInExactArithmeticIsLeftAsItsRounding`).
    /// A cost that is 0 in exact arithmetic is written as 0, and the three rules that read
    /// a cost's sign read no cost.
    ///
    ///     min x + t    r0: 3x + 3t = 6    x ≤ 5 (no lower bound), t free
    ///
    /// On the row t = 2 − x and the objective is 2 at every point: the problem has an
    /// optimum, and x is worth nothing. Exactly, c_x ← 1 − 1·3/3 = 0 and c0 ← 1·6/3 = 2.
    /// In doubles q = fl(1/3) = 1/3 − 2⁻⁵⁴/3, so q·3 = 1 − 2⁻⁵⁴ exactly, and the update, one
    /// fused operation, computes 1 − (1 − 2⁻⁵⁴) = 2⁻⁵⁴ exactly: the rounding of the quotient
    /// times the entry. The accounted rounding is 2⁻⁵³·(1 − 2⁻⁵⁴) rounded once, which is 2⁻⁵³
    /// (a tie, to the even side), and 2⁻⁵⁴ ≤ 2⁻⁵³: the cost written is +0.0. The constant is
    /// fl(6·q) = fl(2 − 2⁻⁵³) = 2 (a tie, to the even side).
    ///
    /// - rule 4 (empty columns) and P4 (dominated columns): x has no cost, so neither
    ///   records it as improving forever, alone or among the default rules;
    /// - P5 (slack columns) takes a column whose cost is 0: with x also in a second row,
    ///   `x + z ≤ 4`, x is in one row after the firing and is that row's slack. In a run of
    ///   P5 and P6: P5 takes z (cost 0, one row) in the first pass, P6 takes t, and P5 takes
    ///   x in the second pass. Two slacks, one free singleton.
    @Test func aCostThatIsZeroInExactArithmeticIsWrittenAsZeroAndReadAsNoCost() {
        let lp = denseLP(rows: [[3, 3]], rl: [6], ru: [6], c: [1, 1], xl: [-inf, -inf], xu: [5, inf])
        // What the update computes, and its accounted rounding.
        let q = 1.0 / 3.0
        #expect(PresolveWorkspace.costAfterFreeSingleton(1, quotient: q, entry: 3) == 0x1p-54)
        #expect(PresolveWorkspace.freeSingletonCostRounding(quotient: q, entry: 3, exactQuotient: false) == 0x1p-53)
        for zeroCost in Presolve.Options.ZeroCost.allCases {
            var workspace = Self.freeWorkspace(lp, options: .init(rules: [.freeColumnSingletons], zeroCost: zeroCost))
            workspace.freeColumnSingletons()
            #expect(Self.freeSteps(workspace.steps) == [[1, 0, 3, 1, 6]], "\(zeroCost)")
            #expect(workspace.c[0] == 0 && workspace.c[0].sign == .plus && workspace.c0 == 2, "\(zeroCost): \(workspace.c[0])")
            // Rule 4, P4 and the default rules on what is left.
            for rules: Presolve.Options.Rules in [
                [.freeColumnSingletons, .emptyColumns], [.freeColumnSingletons, .dominatedColumns],
                Presolve.Options.Rules.all.union(.freeColumnSingletons),
            ] {
                let pre = Presolve.run(lp, options: .init(rules: rules, zeroCost: zeroCost))
                #expect(pre.unboundedColumn == nil, "\(zeroCost), rules \(rules.rawValue)")
            }
            // P5: x keeps one row and has no cost.
            let two = denseLP(
                rows: [[3, 0, 3], [1, 1, 0]], rl: [6, -inf], ru: [6, 4], c: [1, 0, 1], xl: [-inf, 0, -inf], xu: [5, 1, inf])
            let both = Presolve.Options(rules: [.freeColumnSingletons, .slackColumns], zeroCost: zeroCost)
            var second = Self.freeWorkspace(two, options: both)
            second.freeColumnSingletons()
            #expect(second.c[0] == 0 && second.columnCount[0] == 1 && second.isSlackSingleton(column: 0), "\(zeroCost)")
            let run = Presolve.run(two, options: both)
            #expect(run.statistics.fired(.slackColumns) == 2 && run.statistics.fired(.freeColumnSingletons) == 1, "\(zeroCost)")
            #expect(run.unboundedColumn == nil, "\(zeroCost)")
        }
    }

    /// Repair A. Every cost that is 0 in exact arithmetic is written as 0
    /// (`exact_zero_is_caught`), by the function and through the rule, with both cases of
    /// the switch. The family is the one of the exact arithmetic run before the proof: with
    /// integers p, d, t and exponents e1, e2, e3,
    ///
    ///     c_j = p·2^e1,  a = d·2^e2,  w = d·t·2^e3,  c_k = p·t·2^(e1 − e2 + e3),
    ///
    /// so c_k·a = p·d·t·2^(e1 + e3) = c_j·w and the exact cost c_k − c_j·w/a is 0. |p|, |d|
    /// are below 2²⁰ and |t| below 2¹², so every product of two of them is below 2³² and each
    /// of the four numbers is a double without rounding; the exponents are within ±30. The
    /// first case is the review's (p = 1, d = 3, t = 1, no exponents: c_j = 1, a = 3, w = 3,
    /// c_k = 1), whose computed cost is 2⁻⁵⁴ (derived in the test above): so at least one
    /// case of the family has a computed cost that is not 0, and the test is not empty.
    /// The model of each case: `min c_k·x + c_j·s`, `w·x + a·s = 0`, x in [0, 1], s free.
    @Test func everyCostThatIsZeroInExactArithmeticIsWrittenAsZero() {
        var rng = SeededGenerator(seed: 11_062)
        var computedNotZero = 0
        for index in 0..<2_000 {
            var p = 1, d = 3, t = 1, e1 = 0, e2 = 0, e3 = 0
            if index > 0 {
                p = Int.random(in: 1..<(1 << 20), using: &rng) * (Bool.random(using: &rng) ? 1 : -1)
                d = Int.random(in: 1..<(1 << 20), using: &rng) * (Bool.random(using: &rng) ? 1 : -1)
                t = Int.random(in: 1..<(1 << 12), using: &rng) * (Bool.random(using: &rng) ? 1 : -1)
                e1 = Int.random(in: -30..<30, using: &rng)
                e2 = Int.random(in: -30..<30, using: &rng)
                e3 = Int.random(in: -30..<30, using: &rng)
            }
            func scaled(_ value: Int, _ exponent: Int) -> Double { Double(sign: .plus, exponent: exponent, significand: Double(value)) }
            let cj = scaled(p, e1), a = scaled(d, e2), w = scaled(d * t, e3), ck = scaled(p * t, e1 - e2 + e3)
            let label = "case \(index): c_j \(cj), a \(a), w \(w), c_k \(ck)"
            let q = cj / a
            if PresolveWorkspace.costAfterFreeSingleton(ck, quotient: q, entry: w) != 0 { computedNotZero += 1 }
            for zeroCost in Presolve.Options.ZeroCost.allCases {
                let written = PresolveWorkspace.freeSingletonCost(ck, quotient: q, entry: w, exactQuotient: false, zeroCost: zeroCost)
                #expect(written == 0 && written.sign == .plus, "\(label), \(zeroCost): \(written)")
                let lp = denseLP(rows: [[w, a]], rl: [0], ru: [0], c: [ck, cj], xl: [0, -inf], xu: [1, inf])
                var workspace = Self.freeWorkspace(lp, options: .init(rules: [.freeColumnSingletons], zeroCost: zeroCost))
                workspace.freeColumnSingletons()
                #expect(workspace.statistics.fired(.freeColumnSingletons) == 1 && workspace.c[0] == 0, "\(label), \(zeroCost): \(workspace.c[0])")
            }
        }
        #expect(computedNotZero >= 1, "the review's case computes 2⁻⁵⁴")
    }

    /// Repair A. A cost that is kept has the sign of the exact cost
    /// (`kept_cost_has_the_exact_sign`), and in this family a cost is written as 0 only where
    /// the exact cost is 0. Integers c_j, a, w, all between 1 and 999 in magnitude, and c_k
    /// the integer quotient c_j·w/a plus −1, 0, 1 or 2: the exact cost c_k − c_j·w/a is
    /// (c_k·a − c_j·w)/a, whose sign is computed in integers (every product is below 10⁷).
    ///
    /// Where the exact cost is not 0 it is at least 1/|a| ≥ 1/999 in magnitude. The
    /// threshold is at most 2⁻⁵³·999·999·(1 + 2⁻⁵²) < 1.2e-10 for the default and at most
    /// 4·ulp(10⁶) = 2⁻³¹ < 4.7e-10 more for the floor (|c_k| and |q·w| are below 10⁶), and
    /// the computed cost is within 2⁻⁵³·|q·w| and half a unit in its last place of the exact
    /// one: so a cost that is not 0 exactly is kept, with both cases of the switch.
    @Test func aKeptCostHasTheSignOfTheExactCost() {
        var rng = SeededGenerator(seed: 11_063)
        var kept = 0, zeros = 0
        for index in 0..<4_000 {
            func integer() -> Int { Int.random(in: 1...999, using: &rng) * (Bool.random(using: &rng) ? 1 : -1) }
            let cj = integer(), a = integer(), w = integer()
            let ck = cj * w / a + Int.random(in: -1...2, using: &rng)
            let numerator = ck * a - cj * w
            let exactSign = numerator.signum() * a.signum()            // the sign of (c_k·a − c_j·w)/a
            let q = Double(cj) / Double(a)
            for zeroCost in Presolve.Options.ZeroCost.allCases {
                let written = PresolveWorkspace.freeSingletonCost(
                    Double(ck), quotient: q, entry: Double(w), exactQuotient: false, zeroCost: zeroCost)
                let writtenSign = written > 0 ? 1 : (written < 0 ? -1 : 0)
                #expect(writtenSign == exactSign, "case \(index), \(zeroCost): c_j \(cj), a \(a), w \(w), c_k \(ck): written \(written)")
            }
            if exactSign == 0 { zeros += 1 } else { kept += 1 }
        }
        // Both kinds occur: c_k = c_j·w/a exactly needs a to divide c_j·w and the added
        // integer to be 0, which a = ±1 gives for a quarter of its cases; and three of the
        // four added integers leave a cost that is not 0 whatever a is.
        #expect(kept >= 3_000 - 200 && zeros + kept == 4_000)
    }

    /// Repair A, the switch both ways. The review's model with the cost of x one unit in the
    /// last place above 1:
    ///
    ///     min (1 + 2⁻⁵²)·x + t    3x + 3t = 6    x ≤ 5 (no lower bound), t free
    ///
    /// The exact cost of x is (1 + 2⁻⁵²) − 1·3/3 = 2⁻⁵² > 0: on the row the objective is
    /// 2 + 2⁻⁵²·x, which falls without end as x goes down. In doubles q·3 = 1 − 2⁻⁵⁴ (see
    /// above) and the update computes 1 + 2⁻⁵² − (1 − 2⁻⁵⁴) = 5·2⁻⁵⁴ exactly.
    ///
    /// - `.withinAccountedRounding`: the threshold is 2⁻⁵³ = 2·2⁻⁵⁴ < 5·2⁻⁵⁴. The cost is kept,
    ///   with the sign of the exact cost, and rule 4 records x as improving forever, which
    ///   is what the data say.
    /// - `.withinRoundingFloor`: the threshold is 2⁻⁵³ + 4·ulp(max(1 + 2⁻⁵², fl(q·3) = 1))
    ///   = 2·2⁻⁵⁴ + 4·2⁻⁵² = 18·2⁻⁵⁴ ≥ 5·2⁻⁵⁴. The cost is written as 0 and nothing is
    ///   recorded: the floor reads the unit in the last place as the rounding of the data.
    ///   That is what the floor costs (§13.17 item 28, (b)).
    ///
    /// The floor has an end: five units above 1, the update computes 5·2⁻⁵² + 2⁻⁵⁴ = 21·2⁻⁵⁴
    /// and the floor's threshold is 2·2⁻⁵⁴ + 4·ulp(1 + 5·2⁻⁵²) = 18·2⁻⁵⁴ < 21·2⁻⁵⁴: kept by
    /// both cases.
    @Test func theFloorWritesZeroWhereTheDefaultKeepsACostOffByAUnitInTheLastPlace() {
        func model(_ cost: Double) -> CompiledLP {
            denseLP(rows: [[3, 3]], rl: [6], ru: [6], c: [cost, 1], xl: [-inf, -inf], xu: [5, inf])
        }
        func costOfX(_ cost: Double, _ zeroCost: Presolve.Options.ZeroCost) -> Double {
            var workspace = Self.freeWorkspace(model(cost), options: .init(rules: [.freeColumnSingletons], zeroCost: zeroCost))
            workspace.freeColumnSingletons()
            return workspace.c[0]
        }
        func recorded(_ cost: Double, _ zeroCost: Presolve.Options.ZeroCost) -> Int? {
            Presolve.run(model(cost), options: .init(rules: [.freeColumnSingletons, .emptyColumns], zeroCost: zeroCost)).unboundedColumn
        }
        let oneUnit = 1 + 0x1p-52
        #expect(costOfX(oneUnit, .withinAccountedRounding) == 5 * 0x1p-54)
        #expect(recorded(oneUnit, .withinAccountedRounding) == 0)
        #expect(costOfX(oneUnit, .withinRoundingFloor) == 0)
        #expect(recorded(oneUnit, .withinRoundingFloor) == nil)
        let fiveUnits = 1 + 5 * 0x1p-52
        for zeroCost in Presolve.Options.ZeroCost.allCases {
            #expect(costOfX(fiveUnits, zeroCost) == 21 * 0x1p-54, "\(zeroCost)")
            #expect(recorded(fiveUnits, zeroCost) == 0, "\(zeroCost)")
        }
        // The default is the default: options that do not name the switch get it.
        #expect(Presolve.Options().zeroCost == .withinAccountedRounding)
        #expect(Presolve.Options(rules: [.freeColumnSingletons]).zeroCost == .withinAccountedRounding)
    }

    /// Repair A, the switch on the planted family. Each of the 100 instances with planted
    /// free singletons has a known optimum, so no column of it improves forever. With
    /// `.withinRoundingFloor` no run records one: P6 alone, beside the rules of v0.1 and
    /// beside the default rules, 300 runs. (With the default case some runs still do, on the
    /// seeds where the generator computed the compensation in another order: the review's
    /// test `noColumnOfAPlantedProblemIsRecordedAsImprovingForever` counts them.)
    @Test func withTheFloorNoColumnOfAPlantedProblemIsRecordedAsImprovingForever() {
        var runs = 0
        for seed in UInt64(0)..<100 {
            let lp = Self.freeInstance(seed).lp
            for (name, options) in [("P6", Self.onlyFreeSingletons), ("v01+P6", Self.withFreeSingletons), ("all+P6", Self.allAndFreeSingletons)] {
                let pre = Presolve.run(lp, options: .init(rules: options.rules, zeroCost: .withinRoundingFloor))
                if case .infeasible = pre.outcome { continue }
                runs += 1
                #expect(pre.unboundedColumn == nil, "seed \(seed), \(name): column \(String(describing: pre.unboundedColumn))")
            }
        }
        #expect(runs == 300)
    }

    /// Repair A. The rule does not eat a real cost. The review's model with the cost of x
    /// 1 + 1e-12 as a double, which is 1 + 4504·2⁻⁵² (1e-12·2⁵² = 4503.6, and the sum rounds
    /// to the nearest multiple of 2⁻⁵² above 1):
    ///
    ///     min (1 + 4504·2⁻⁵²)·x + t    3x + 3t = 6    x ≤ 5 (no lower bound), t free
    ///
    /// The update computes 1 + 4504·2⁻⁵² − (1 − 2⁻⁵⁴) = (4·4504 + 1)·2⁻⁵⁴ = 18017·2⁻⁵⁴, about
    /// 1e-12, exactly. The thresholds are 2·2⁻⁵⁴ (default) and 18·2⁻⁵⁴ (floor): the cost is
    /// kept by both, positive as the exact cost 4504·2⁻⁵² is, and rule 4 records x as
    /// improving forever, as the data say (the objective is 2 + 1e-12·x on the row).
    @Test func aSmallCostThatIsNotRoundingIsKept() {
        let cost = 1 + 1e-12
        #expect(cost == 1 + 4504 * 0x1p-52)
        let lp = denseLP(rows: [[3, 3]], rl: [6], ru: [6], c: [cost, 1], xl: [-inf, -inf], xu: [5, inf])
        for zeroCost in Presolve.Options.ZeroCost.allCases {
            var workspace = Self.freeWorkspace(lp, options: .init(rules: [.freeColumnSingletons], zeroCost: zeroCost))
            workspace.freeColumnSingletons()
            #expect(workspace.c[0] == 18017 * 0x1p-54, "\(zeroCost): \(workspace.c[0])")
            let pre = Presolve.run(lp, options: .init(rules: [.freeColumnSingletons, .emptyColumns], zeroCost: zeroCost))
            #expect(pre.unboundedColumn == 0 && pre.unboundedDirection == -1, "\(zeroCost)")
        }
    }

    /// Repair A, two places where doubles are not the rationals of the proof.
    ///
    /// A subnormal quotient. c_j = 3·2⁻¹⁰⁷⁴, a = 2, w = 2¹⁰⁰⁰, c_k = 3·2⁻⁷⁵: c_k·a = 3·2⁻⁷⁴ =
    /// c_j·w, the exact cost is 0. The quotient 1.5·2⁻¹⁰⁷⁴ is a tie between two subnormals
    /// and rounds to the even one, q = 2⁻¹⁰⁷³: off by a third of itself, not by 2⁻⁵³ of
    /// itself, which is what the theorem assumes. The update computes 3·2⁻⁷⁵ − 2⁻⁷³ = −2⁻⁷⁵.
    /// §7.2's threshold 2⁻⁵³·fl(|q·w|) = 2⁻⁵³·2⁻⁷³ = 2⁻¹²⁶ would keep it, a negative cost where
    /// the exact one is 0. What is built takes the rounding of a subnormal quotient as it
    /// is, half the smallest subnormal: 2⁻¹⁰⁷⁵·2¹⁰⁰⁰ = 2⁻⁷⁵, and the cost is written as 0.
    ///
    /// A product that overflows. c_j = the largest double M = 2¹⁰²⁴ − 2⁹⁷¹, a = 1, so q = M
    /// without rounding; w = 1 + 2⁻⁵², c_k = 1e308. q·w = 2¹⁰²⁴ + 2⁹⁷¹ − 2⁹¹⁹ is above every
    /// double: `fl(|q·w|)` is an infinity and §7.2's threshold with it, which would write the
    /// cost as 0. The exact cost is 1e308 − M·(1 + 2⁻⁵²), about −8.0e307: finite, negative
    /// and no rounding. What is built scales before it multiplies; the threshold is
    /// (M·2⁻⁵³)·(1 + 2⁻⁵²) rounded, about 2⁹⁷¹ (2.0e292), and the cost is kept as computed.
    @Test func theThresholdHoldsForASubnormalQuotientAndAProductThatOverflows() {
        let cj = 3 * Double.leastNonzeroMagnitude, w = 0x1p1000, ck = 3 * 0x1p-75
        let q = cj / 2
        #expect(q == 0x1p-1073)
        #expect(PresolveWorkspace.costAfterFreeSingleton(ck, quotient: q, entry: w) == -0x1p-75)
        #expect(0x1p-53 * (q * w).magnitude == 0x1p-126)
        #expect(PresolveWorkspace.freeSingletonCostRounding(quotient: q, entry: w, exactQuotient: false) == 0x1p-75)
        let big = Double.greatestFiniteMagnitude, entry = 1 + 0x1p-52
        #expect((big * entry).magnitude == .infinity)
        let computed = PresolveWorkspace.costAfterFreeSingleton(1e308, quotient: big, entry: entry)
        #expect(computed.isFinite && computed < -7.9e307 && computed > -8.1e307)
        let rounding = PresolveWorkspace.freeSingletonCostRounding(quotient: big, entry: entry, exactQuotient: false)
        #expect(rounding >= 0x1p970 && rounding <= 0x1p972)
        for zeroCost in Presolve.Options.ZeroCost.allCases {
            #expect(PresolveWorkspace.freeSingletonCost(ck, quotient: q, entry: w, exactQuotient: false, zeroCost: zeroCost) == 0, "\(zeroCost)")
            #expect(PresolveWorkspace.freeSingletonCost(1e308, quotient: big, entry: entry, exactQuotient: false, zeroCost: zeroCost) == computed, "\(zeroCost)")
        }
        // A singleton without cost moves nothing and nothing is written as 0 for it.
        #expect(PresolveWorkspace.freeSingletonCost(0x1p-1074, quotient: 0, entry: 0x1p1000, exactQuotient: true, zeroCost: .withinRoundingFloor) == 0x1p-1074)
    }

    /// PRE-11.3. The known point of each of the 100 instances with planted free singletons
    /// through the presolve and back, with P6 alone, beside v0.1 and beside the default
    /// rules: the expanded point is feasible (`maxViolation` ≤ 1e-9 on bounds and rows) and
    /// has the known objective to 1e-9. Every row the rule removed is closed by the value of
    /// its singleton (`expand_satisfies_row`) up to the rounding of the sums: with n the
    /// number of entries of the row and M the sum of the magnitudes of its terms and of its
    /// bound, the value is computed with at most (n + 4)·2⁻⁵³·M of rounding (n products and
    /// sums, one difference, one quotient) and the row is summed here with (n + 2)·2⁻⁵³·M
    /// more: (2n + 6)·2⁻⁵³·M, at most 16·ulp(1)·M for the rows of the family (n ≤ 13).
    @Test func freeSingletonsExpandToSatisfyTheirRow() {
        var singletons = 0
        for seed in UInt64(0)..<100 {
            let planted = Self.freeInstance(seed)
            let lp = planted.lp
            let objective = lp.internalObjective(at: planted.primal)
            for (name, options) in [("P6", Self.onlyFreeSingletons), ("v01+P6", Self.withFreeSingletons), ("all+P6", Self.allAndFreeSingletons)] {
                let label = "seed \(seed), \(name)"
                guard let (pre, steps, _) = Self.freeRun(lp, options: options) else {
                    Issue.record("\(label): a feasible problem was not reduced")
                    continue
                }
                let x = pre.expandPrimal(pre.reducePrimal(planted.primal))
                let violation = lp.maxViolation(at: x)
                #expect(violation.bounds <= 1e-9 && violation.rows <= 1e-9, "\(label): \(violation)")
                #expect(abs(lp.internalObjective(at: x) - objective) <= 1e-9 * (1 + abs(objective)), "\(label): objective")
                for step in Self.freeSteps(steps) {
                    singletons += 1
                    let i = Int(step[1])
                    var activity = 0.0
                    var magnitude = abs(lp.rl[i])
                    for p in lp.aT.range(ofColumn: i) {
                        let term = lp.aT.values[p] * x[Int(lp.aT.rowIndex[p])]
                        activity += term
                        magnitude += abs(term)
                    }
                    #expect(lp.aT.range(ofColumn: i).count <= 13, "\(label), row \(i)")
                    #expect(abs(activity - lp.rl[i]) <= 16 * Double.ulpOfOne * magnitude, "\(label), row \(i): \(activity - lp.rl[i])")
                }
            }
        }
        #expect(singletons >= 1200)
    }

    /// PRE-11.2 and PRE-11.3, the bound the rows state (added by the session on 2026-12-13
    /// for the gaps the step reviews of PRE-11.2 and PRE-11.3 named: the two tests above
    /// check the objective to 1e-9·(1 + |objective|), and the rows say 1e-9). On the 100
    /// planted instances, with P6 alone, beside v0.1 and beside the default rules: the
    /// reduced objective at the known point, and the objective of the known point sent
    /// through the presolve and back, are each within 1e-9 of the known objective, as an
    /// absolute number. The reviewers' probes measured 5.7e-14 at worst before the repair;
    /// a cost written as 0 moves the reduced objective by at most its rounding times the
    /// column's value (`objective_moves_within_the_rounding`).
    @Test func thePlantedFamilysObjectiveIsKeptToTheBoundTheRowsState() {
        var runs = 0
        var worst = 0.0
        for seed in UInt64(0)..<100 {
            let planted = Self.freeInstance(seed)
            let lp = planted.lp
            let known = lp.internalObjective(at: planted.primal)
            for (name, options) in [("P6", Self.onlyFreeSingletons), ("v01+P6", Self.withFreeSingletons), ("all+P6", Self.allAndFreeSingletons)] {
                guard let (pre, _, _) = Self.freeRun(lp, options: options) else { continue }
                runs += 1
                let reduced = pre.reducePrimal(planted.primal)
                let reducedGap = abs(pre.reduced.internalObjective(at: reduced) - known)
                let expandedGap = abs(lp.internalObjective(at: pre.expandPrimal(reduced)) - known)
                worst = Swift.max(worst, reducedGap, expandedGap)
                #expect(reducedGap <= 1e-9, "seed \(seed), \(name): reduced objective off by \(reducedGap) (objective \(known))")
                #expect(expandedGap <= 1e-9, "seed \(seed), \(name): expanded objective off by \(expandedGap) (objective \(known))")
            }
        }
        #expect(runs == 300)
        // The measurement, pinned loosely: three orders of magnitude inside the rows' bound.
        #expect(worst <= 1e-12, "worst gap \(worst)")
    }

    /// The value by hand: columns of the row that left before the rule fired and after it.
    ///
    ///              x    y    z    t
    ///     r0 = 8    1    .    2    4        costs 0.5, 1, 3, 2
    ///     r1 ≥ 6    1    1    .    .        x, y in [0, 10], z in [1, 5], t free
    ///
    /// P6 takes t (q = 2/4 = 0.5): c_x ← 0.5 − 0.5·1 = 0, c_z ← 3 − 0.5·2 = 2, b = 8.
    ///
    /// With P5 beside it: x has no cost now and one row, r1: a slack, taken in the second
    /// pass (r1 becomes 6 − 10 = −4 ≤ y). From the reduced point y = 4, z = 3 the slack is
    /// undone first: r = 4, the lower bound 0 gives 4 < 6, the upper bound 10 keeps the row:
    /// x = 10. Then t = (8 − 1·10 − 2·3)/4 = −2, and r0 reads 10 + 6 − 8 = 8. (With t taken
    /// before x has its value, t would be (8 − 6)/4 = 0.5 and r0 would read 18.)
    ///
    /// With P4 beside it: in the second pass x (cost 0, no row that raising it can break,
    /// upper bound 10) is fixed at 10 and z (cost 2, in no row) at 1. From y = 4:
    /// t = (8 − 10 − 2·1)/4 = −1, and r0 reads 10 + 2 − 4 = 8.
    ///
    /// A column fixed before the rule fired: with z in [3, 3] and the fixed-column rule, z
    /// leaves first and b = 8 − 2·3 = 2 is the bound the step carries. From x = 1, y = 7:
    /// t = (2 − 1)/4 = 0.25, and r0 reads 1 + 6 + 1 = 8.
    @Test func aFreeSingletonTakesTheValueThatClosesItsRow() {
        func model(zl: Double, zu: Double) -> CompiledLP {
            denseLP(
                rows: [[1, 0, 2, 4], [1, 1, 0, 0]], rl: [8, 6], ru: [8, inf], c: [0.5, 1, 3, 2], xl: [0, 0, zl, -inf],
                xu: [10, 10, zu, inf])
        }
        let lp = model(zl: 1, zu: 5)
        if let (pre, steps, _) = Self.freeRun(lp, options: .init(rules: [.slackColumns, .freeColumnSingletons])) {
            #expect(Self.freeSteps(steps) == [[3, 0, 4, 2, 8]] && Self.slackSteps(steps) == [[0, 1, 1, 0, 10, 6, inf]])
            #expect(pre.columnOrigin == [1, 2] && pre.rowOrigin == [1])
            let x = pre.expandPrimal([4, 3])
            #expect(x == [10, 4, 3, -2] && lp.rowActivity(x) == [8, 14])
        } else {
            Issue.record("P5 and P6: infeasible")
        }
        if let (pre, steps, _) = Self.freeRun(lp, options: .init(rules: [.dominatedColumns, .freeColumnSingletons])) {
            #expect(Self.freeSteps(steps) == [[3, 0, 4, 2, 8]] && pre.columnOrigin == [1] && pre.rowOrigin == [1])
            let x = pre.expandPrimal([4])
            #expect(x == [10, 4, 1, -1] && lp.rowActivity(x) == [8, 14])
        } else {
            Issue.record("P4 and P6: infeasible")
        }
        let fixed = model(zl: 3, zu: 3)
        if let (pre, steps, _) = Self.freeRun(fixed, options: .init(rules: [.fixedColumns, .freeColumnSingletons])) {
            #expect(Self.freeSteps(steps) == [[3, 0, 4, 2, 2]] && pre.columnOrigin == [0, 1])
            let x = pre.expandPrimal([1, 7])
            #expect(x == [1, 7, 3, 0.25] && fixed.rowActivity(x) == [8, 8])
        } else {
            Issue.record("rule 1 and P6: infeasible")
        }
    }

    /// Two free singletons in a chain come back in reverse order (the model of
    /// `twoFreeSingletonsInAChainAreRemoved`): from x = 2, y = 6 first
    /// t2 = (10 − 1·6)/(−4) = −1, then t1 = (8 − 1·2 − 2·(−1))/4 = 2. The rows read
    /// 2 + 8 − 2 = 8 and 6 + 4 = 10, and the objective is 2 + 6 + 2·2 + 3·(−1) = 9.
    ///
    /// A reduced point that misses something else by rounding still closes the removed row:
    /// in `x + 4t = 8` with x ≤ 5 the point x = 5 + 1e-9 gives t = (8 − x)/4, a difference
    /// and a division by a power of two that do not round, so the row reads 8 exactly.
    @Test func freeSingletonsInAChainTakeTheirValuesInReverseOrder() {
        let lp = denseLP(
            rows: [[1, 0, 4, 2], [0, 1, 0, -4]], rl: [8, 10], ru: [8, 10], c: [1, 1, 2, 3], xl: [0, 0, -inf, -inf],
            xu: [10, 10, inf, inf])
        let pre = Presolve.run(lp, options: Self.onlyFreeSingletons)
        let x = pre.expandPrimal([2, 6])
        #expect(x == [2, 6, 2, -1] && lp.rowActivity(x) == [8, 10] && lp.internalObjective(at: x) == 9)
        #expect(pre.reducePrimal(x) == [2, 6])

        let one = denseLP(rows: [[1, 4]], rl: [8], ru: [8], c: [1, 1], xl: [0, -inf], xu: [5, inf])
        let outside = Presolve.run(one, options: Self.onlyFreeSingletons).expandPrimal([5 + 1e-9])
        #expect(outside[0] == 5 + 1e-9 && outside[0] + 4 * outside[1] == 8)
    }

    /// The directions. A direction d of the reduced problem moves a removed singleton by
    /// −(Σ a_ik·d_k)/a (`ray_keeps_row`, `ray_is_forced`), in the same reverse walk.
    ///
    /// The chain model, direction (1, 2) on x and y: t2 moves by −(1·2)/(−4) = 0.5, then t1
    /// by −(1·1 + 2·0.5)/4 = −0.5. The rows move by 1 − 2 + 1 = 0 and 2 − 2 = 0.
    ///
    /// A column that improves forever, recorded after the rule removed its row:
    ///
    ///     min −x + 0.5t    r0: x + a·t = 0    x ≥ 0, t free
    ///
    /// a = −1: t = x, the objective is −0.5x and falls forever. P6 takes t (q = 0.5/(−1) =
    /// −0.5): c_x ← −1 + 0.5·1 = −0.5; x is then in no row, has no upper bound and a cost
    /// below 0: recorded, direction +1. The ray moves t by −(1·1)/(−1) = 1: (1, 1) keeps the
    /// row and has the slope −1 + 0.5 = −0.5. The column alone, (1, 0), breaks the row.
    /// a = −2 with the cost 1 on t: t = x/2, the objective −x + x/2 = −0.5x; q = −0.5,
    /// c_x ← −1 + 0.5 = −0.5; the ray is (1, 0.5).
    @Test func aRayMovesTheFreeSingletonsOfItsRows() {
        let chain = denseLP(
            rows: [[1, 0, 4, 2], [0, 1, 0, -4]], rl: [8, 10], ru: [8, 10], c: [1, 1, 2, 3], xl: [0, 0, -inf, -inf],
            xu: [10, 10, inf, inf])
        let ray = Presolve.run(chain, options: Self.onlyFreeSingletons).expandPrimalRay([1, 2])
        #expect(ray == [1, 2, -0.5, 0.5] && chain.rowActivity(ray) == [0, 0])

        for (a, gamma, expected) in [(-1.0, 0.5, [1.0, 1.0]), (-2.0, 1.0, [1.0, 0.5])] {
            let lp = denseLP(rows: [[1, a]], rl: [0], ru: [0], c: [-1, gamma], xl: [0, -inf], xu: [inf, inf])
            #expect(lp.rayCheck(expected) == nil && lp.rayCheck([1, 0]) != nil, "a = \(a)")
            let ruleSets: [Presolve.Options.Rules] = [
                [.freeColumnSingletons, .emptyColumns], [.freeColumnSingletons, .dominatedColumns],
                Presolve.Options.Rules.all.union(.freeColumnSingletons),
            ]
            for rules in ruleSets {
                let pre = Presolve.run(lp, options: .init(rules: rules))
                #expect(pre.unboundedColumn == 0 && pre.unboundedDirection == 1, "a = \(a), rules \(rules.rawValue)")
                #expect(pre.unboundedColumnRay() == expected, "a = \(a), rules \(rules.rawValue)")
                #expect(pre.unboundedColumnRay().map { lp.rayCheck($0) == nil } == true, "a = \(a), rules \(rules.rawValue)")
            }
        }
    }

    /// PRE-11.4. The known optimal pair of each of the 100 instances with planted free
    /// singletons through the presolve and back (P6 alone, beside v0.1, beside the default
    /// rules). The row of every singleton the rule took gets the dual c_j/a of its step, the
    /// reduced cost of the singleton is then 0 to 1e-9 (`own_reduced_cost_zero`), the dual
    /// of every kept row comes back as it went in, and the pair is optimal by the helper of
    /// `postsolvedDualsAreOptimalOnConstructedProblems` (feasible and complementary).
    /// A planted singleton with the cost γ and the entry a has the known dual γ/a on its row.
    @Test func theFreeSingletonDualZeroesItsReducedCost() {
        var singletons = 0
        for seed in UInt64(0)..<100 {
            let planted = Self.freeInstance(seed)
            let lp = planted.lp
            #expect(optimalityViolation(lp, x: planted.primal, y: planted.dual) <= 1e-7, "seed \(seed): the planted pair")
            for (name, options) in [("P6", Self.onlyFreeSingletons), ("v01+P6", Self.withFreeSingletons), ("all+P6", Self.allAndFreeSingletons)] {
                let label = "seed \(seed), \(name)"
                guard let (pre, steps, _) = Self.freeRun(lp, options: options) else {
                    Issue.record("\(label): a feasible problem was not reduced")
                    continue
                }
                let reducedY = Self.reducedKnownDuals(planted, pre)
                let x = pre.expandPrimal(pre.reducePrimal(planted.primal))
                let y = pre.expandDual(reducedY)
                for (k, origin) in pre.rowOrigin.enumerated() {
                    #expect(y[Int(origin)] == reducedY[k], "\(label), row \(origin)")
                }
                #expect(optimalityViolation(lp, x: x, y: y) <= 1e-7, "\(label): the postsolved pair")
                let d = lp.reducedCosts(forDuals: y)
                for step in Self.freeSteps(steps) {
                    singletons += 1
                    let j = Int(step[0])
                    let i = Int(step[1])
                    #expect(y[i] == step[3] / step[2], "\(label), row \(i)")
                    #expect(abs(d[j]) <= 1e-9, "\(label), column \(j): d = \(d[j])")
                }
                for column in planted.plantedColumns where column.kind == .freeSingleton {
                    let i = column.row ?? -1
                    #expect(abs(y[i] - planted.dual[i]) <= 1e-9, "\(label), row \(i)")
                }
            }
        }
        #expect(singletons >= 1200)
    }

    /// The dual by hand, both signs of the entry and of the cost (the model of
    /// `aFreeSingletonIsRemovedWithItsRow`): y_0 = γ/a = q, and then
    /// d_t = γ − a·q = 0 (`own_reduced_cost_zero`), d_x = 3 − 2q and d_y = 5 + 3q, the costs
    /// of the reduced problem (`reduced_costs_agree`). The reduced optimum is x = y = 0 (both
    /// costs are above 0) with the value c0 = 7 + 12q; back, t = 12/a and the objective is
    /// γ·12/a + 7, the same, and so is the dual objective q·12 + 7 (`dual_objective_agrees`).
    /// In a dual ray the row gets 0: the singleton is free and its entry must carry nothing.
    ///
    /// The chain (the model of `twoFreeSingletonsInAChainAreRemoved`): y_0 = 2/4 = 0.5 and
    /// y_1 = 2/(−4) = −0.5, from the cost 2 that the first firing left on t2, not from the 3
    /// of the problem: d_t2 = 3 − 2·0.5 − (−4)·(−0.5) = 0. With 3/(−4) = −0.75 it would be −1.
    /// d_t1 = 2 − 4·0.5 = 0, d_x = 1 − 0.5 = 0.5 and d_y = 1 + 0.5 = 1.5, the reduced costs.
    @Test func aFreeSingletonGivesItsRowTheDualThatPaysItsCost() {
        for (a, gamma) in [(4.0, 2.0), (-4.0, 2.0), (4.0, -2.0), (-4.0, -2.0)] {
            let label = "a = \(a), γ = \(gamma)"
            let q = gamma / a
            let lp = denseLP(
                rows: [[2, -3, a]], rl: [12], ru: [12], c: [3, 5, gamma], xl: [0, 0, -inf], xu: [10, 10, inf], c0: 7)
            let pre = Presolve.run(lp, options: Self.onlyFreeSingletons)
            let y = pre.expandDual([])
            let x = pre.expandPrimal([0, 0])
            #expect(y == [q] && x == [0, 0, 12 / a], "\(label)")
            #expect(Array(lp.reducedCosts(forDuals: y)[0..<3]) == [3 - 2 * q, 5 + 3 * q, 0], "\(label)")
            #expect(Array(lp.reducedCosts(forDuals: y)[0..<2]) == pre.reduced.c, "\(label)")
            #expect(optimalityViolation(lp, x: x, y: y) == 0, "\(label)")
            #expect(lp.internalObjective(at: x) == 7 + 12 * q && dualObjective(lp, y) + 7 == 7 + 12 * q, "\(label)")
            #expect(pre.expandDual([], objective: false) == [0], "\(label)")
        }
        let chain = denseLP(
            rows: [[1, 0, 4, 2], [0, 1, 0, -4]], rl: [8, 10], ru: [8, 10], c: [1, 1, 2, 3], xl: [0, 0, -inf, -inf],
            xu: [10, 10, inf, inf])
        let y = Presolve.run(chain, options: Self.onlyFreeSingletons).expandDual([])
        #expect(y == [0.5, -0.5])
        #expect(Array(chain.reducedCosts(forDuals: y)[0..<4]) == [0.5, 1.5, 0, 0])
    }

    /// A singleton row that is undone before the free singleton's step, and whose claim
    /// reads a reduced cost that the removed equation's dual is part of.
    ///
    ///              x    z    t
    ///     r0 = 5    .    1    .        costs 3, 0, 1
    ///     r1 = 4    1    .    1        x, z in [0, 10], t free
    ///     r2 ≥ 7    1    1    .
    ///
    /// Rules 1 and 2 and P6. Pass 1: r0 makes z = 5 (both bounds); P6 takes t with r1
    /// (q = 1): c_x ← 3 − 1 = 2, c0 ← 4. Pass 2: z is fixed at 5, r2 becomes x ≥ 2 and
    /// goes as a singleton row that made the lower bound of x. Left: x in [2, 10] with the
    /// cost 2 and no row; its optimum is x = 2.
    ///
    /// Back: y_1 = 1/1 = 1. The row r2 is undone first and claims the reduced cost of x,
    /// 3 − 1·y_1 − 1·y_2 = 2 with y_2 still 0: y_2 = 2. (Read before y_1 is there it would
    /// claim 3, and d_x would end as −1.) Then r0 claims that of z, 0 − y_2 = −2, on the
    /// upper bound it made: y_0 = −2. So y = (−2, 1, 2): d_x = 3 − 1 − 2 = 0, d_z = 2 − 2 = 0,
    /// d_t = 1 − 1 = 0. The point is x = 2, z = 5, t = 4 − 2 = 2 with the objective
    /// 6 + 2 = 8, and the dual objective is −2·5 + 1·4 + 2·7 = 8.
    @Test func aSingletonRowReadsTheDualOfARemovedEquation() {
        let lp = denseLP(
            rows: [[0, 1, 0], [1, 0, 1], [1, 1, 0]], rl: [5, 4, 7], ru: [5, 4, inf], c: [3, 0, 1], xl: [0, 0, -inf],
            xu: [10, 10, inf])
        guard let (pre, steps, _) = Self.freeRun(lp, options: .init(rules: [.fixedColumns, .singletonRows, .freeColumnSingletons]))
        else {
            Issue.record("infeasible")
            return
        }
        #expect(Self.freeSteps(steps) == [[2, 1, 1, 1, 4]] && steps.count == 4)
        #expect(pre.columnOrigin == [0] && pre.rowOrigin == [] && pre.reduced.c == [2] && pre.reduced.xl == [2] && pre.reduced.c0 == 4)
        let x = pre.expandPrimal([2])
        let y = pre.expandDual([])
        #expect(x == [2, 5, 2] && y == [-2, 1, 2])
        #expect(optimalityViolation(lp, x: x, y: y) == 0 && lp.internalObjective(at: x) == 8 && dualObjective(lp, y) == 8)
    }

    /// PRE-11.5. On the 100 instances with planted free singletons (P6 alone, beside v0.1,
    /// beside the default rules) the basis of the known point of the reduced problem comes
    /// back with m basic columns in each of the four forms of `expandBasis`; every singleton
    /// the rule took is `.basic` and the logical of its row is nonbasic and `.fixed`. With
    /// P6 alone the expanded basis reduces to the basis it came from, and it is one the
    /// engines can factor whenever the reduced basis is (`expanded_basis_injective`,
    /// `expanded_basis_surjective`).
    ///
    /// The reduced basis is made from the known point (`vertexBasis`), as in
    /// `slackColumnsPostsolveTheBasis`: where the known point is not a vertex of the reduced
    /// problem the surplus columns are called nonbasic with P6 alone (its postsolve reads no
    /// kept status), and beside other rules such a run is left out and counted.
    @Test func freeSingletonsComeBackBasic() {
        var checked = 0
        var singletons = 0
        var factored = 0
        for seed in UInt64(0)..<100 {
            let planted = Self.freeInstance(seed)
            let lp = planted.lp
            for (name, options) in [("P6", Self.onlyFreeSingletons), ("v01+P6", Self.withFreeSingletons), ("all+P6", Self.allAndFreeSingletons)] {
                let label = "seed \(seed), \(name)"
                guard let (pre, steps, _) = Self.freeRun(lp, options: options) else {
                    Issue.record("\(label): a feasible problem was not reduced")
                    continue
                }
                let reducedX = pre.reducePrimal(planted.primal)
                let alone = options == Self.onlyFreeSingletons
                guard let reducedBasis = Self.vertexBasis(of: pre.reduced, at: reducedX, demote: alone) else { continue }
                checked += 1
                let reducedY = Self.reducedKnownDuals(planted, pre)
                let forms = [
                    pre.expandBasis(reducedBasis), pre.expandBasis(reducedBasis, duals: reducedY),
                    pre.expandBasis(reducedBasis, primal: reducedX), pre.expandBasis(reducedBasis, duals: reducedY, primal: reducedX),
                ]
                for (form, basis) in forms.enumerated() {
                    #expect(basis.status.count == lp.n + lp.m, "\(label), form \(form)")
                    #expect(basicCount(basis) == lp.m && basis.basic.count == lp.m && Set(basis.basic).count == lp.m, "\(label), form \(form)")
                    for step in Self.freeSteps(steps) {
                        singletons += 1
                        #expect(basis.status[Int(step[0])] == .basic, "\(label), form \(form), column \(Int(step[0]))")
                        #expect(basis.status[lp.n + Int(step[1])] == .fixed, "\(label), form \(form), row \(Int(step[1]))")
                    }
                    let back = pre.reduceBasis(basis)
                    #expect(back.status.count == pre.reduced.n + pre.reduced.m, "\(label), form \(form)")
                    if alone {
                        #expect(back.status == reducedBasis.status && Set(back.basic) == Set(reducedBasis.basic), "\(label), form \(form)")
                        if isFactorable(reducedBasis, of: pre.reduced) {
                            factored += 1
                            #expect(isFactorable(basis, of: lp), "\(label), form \(form)")
                        }
                    }
                }
            }
        }
        #expect(checked >= 100 && singletons >= 1600 && factored >= 40)
    }

    /// The basis by hand.
    ///
    /// `2x − 3y + 4t = 12` (the model of `aFreeSingletonIsRemovedWithItsRow`): the reduced
    /// problem has x and y and no row; with both at their lower bounds, t comes back basic
    /// and the logical of the row `.fixed`: one basic column for one row, the 1×1 basis (4).
    /// Reduced again, it is the basis it came from.
    ///
    /// A singleton row whose claim reads the dual of the removed equation, in the basis:
    ///
    ///              x    z    t
    ///     r0 = 5    .    1    .        costs 0.5, 0, 1
    ///     r1 = 4    1    .    1        x in [0, 2], z in [0, 10], t free
    ///     r2 ≥ 7    1    1    .
    ///
    /// Rules 1 and 2 and P6. Pass 1: r0 makes z = 5; P6 takes t with r1 (q = 1):
    /// c_x ← 0.5 − 1 = −0.5, c0 ← 4. Pass 2: z is fixed, r2 becomes x ≥ 2 and makes the
    /// lower bound of x, which is now [2, 2]. Pass 3: x is fixed at 2, c0 ← 4 − 0.5·2 = 3.
    /// Nothing is left. The point is (2, 5, 2) with the objective 1 + 2 = 3.
    ///
    /// Back with duals: y_1 = 1. r2 made the lower bound of x, and the reduced cost of x is
    /// 0.5 − 1·y_1 = −0.5 < 0: the row claims nothing (y_2 = 0), x rests on its own upper
    /// bound 2 and the logical of r2 is basic. (With y_1 not yet there the reduced cost
    /// would read 0.5 and the row would take x into the basis.) t is basic, r1 `.fixed`. z
    /// was fixed by r0 on both sides, with the reduced cost 0 − y_2 = 0: basic, r0 `.fixed`.
    /// Three basic columns, z, t and the logical of r2, for three rows; d_x = −0.5 at an
    /// upper bound, d_z = d_t = 0: optimal, and the dual objective is 1·4 − 0.5·2 = 3.
    @Test func aFreeSingletonIsBasicAndItsRowFixed() {
        let lp = denseLP(rows: [[2, -3, 4]], rl: [12], ru: [12], c: [3, 5, 2], xl: [0, 0, -inf], xu: [10, 10, inf], c0: 7)
        let pre = Presolve.run(lp, options: Self.onlyFreeSingletons)
        let reducedBasis = Basis(status: [.atLower, .atLower], basic: [])
        let forms = [
            pre.expandBasis(reducedBasis), pre.expandBasis(reducedBasis, duals: []),
            pre.expandBasis(reducedBasis, primal: [0, 0]), pre.expandBasis(reducedBasis, duals: [], primal: [0, 0]),
        ]
        for (form, basis) in forms.enumerated() {
            #expect(basis.status == [.atLower, .atLower, .basic, .fixed] && basis.basic == [2], "form \(form)")
            #expect(isFactorable(basis, of: lp) && pre.reduceBasis(basis) == reducedBasis, "form \(form)")
        }

        let second = denseLP(
            rows: [[0, 1, 0], [1, 0, 1], [1, 1, 0]], rl: [5, 4, 7], ru: [5, 4, inf], c: [0.5, 0, 1], xl: [0, 0, -inf],
            xu: [2, 10, inf])
        let solved = Presolve.run(second, options: .init(rules: [.fixedColumns, .singletonRows, .freeColumnSingletons]))
        #expect(solved.outcome == .solved && solved.reduced.c0 == 3 && solved.statistics.fired(.freeColumnSingletons) == 1)
        let x = solved.expandPrimal([])
        let y = solved.expandDual([])
        #expect(x == [2, 5, 2] && y == [0, 1, 0] && optimalityViolation(second, x: x, y: y) == 0)
        #expect(second.internalObjective(at: x) == 3 && dualObjective(second, y) == 3)
        let none = Basis(status: [], basic: [])
        for basis in [solved.expandBasis(none, duals: []), solved.expandBasis(none, duals: [], primal: [])] {
            #expect(basis.status == [.atUpper, .basic, .basic, .fixed, .fixed, .basic], "\(basis.status)")
            #expect(isFactorable(basis, of: second) && solved.reduceBasis(basis) == none)
        }
        for basis in [solved.expandBasis(none), solved.expandBasis(none, primal: [])] {
            #expect(basicCount(basis) == 3 && basis.status[2] == .basic && basis.status[4] == .fixed, "\(basis.status)")
        }
    }

    /// PRE-11.6. A free column with one entry in a row that is not an equation is not P6's:
    /// the row does not define it.
    ///
    ///     min x − t    r0: x + t ≤ 5    x ≥ 0, t free
    ///
    /// With P6 alone nothing is removed, for `≤ 5`, for `≥ −5` (with the cost +1 on t) and
    /// for the range `[1, 5]`. With the default rules the model is solved without P6: P4
    /// fixes x at 0 (cost 1, nothing below it to violate), the row becomes t ≤ 5, a
    /// singleton row, and t, in no row, goes to 5: the value −5.
    ///
    /// The same model with `= 5` is P6's, by default: t leaves with the row (q = −1/1 = −1):
    /// c_x ← 1 + 1 = 2, c0 ← −5; x, in no row, goes to 0; t = (5 − 0)/1 = 5; the value −5.
    @Test func aSingletonInAnInequalityRowIsLeftAlone() {
        for (lower, upper, cost) in [(-inf, 5.0, -1.0), (-5.0, inf, 1.0), (1.0, 5.0, -1.0)] {
            let lp = denseLP(rows: [[1, 1]], rl: [lower], ru: [upper], c: [1, cost], xl: [0, -inf], xu: [inf, inf])
            let alone = Presolve.run(lp, options: Self.onlyFreeSingletons)
            #expect(alone.statistics.fired(.freeColumnSingletons) == 0 && alone.isIdentityMapping, "[\(lower), \(upper)]")
            #expect(alone.reduced.c == lp.c && alone.reduced.c0 == 0, "[\(lower), \(upper)]")
            let byDefault = Presolve.run(lp)
            #expect(byDefault.statistics.fired(.freeColumnSingletons) == 0, "[\(lower), \(upper)]")
        }
        let inequality = denseLP(rows: [[1, 1]], rl: [-inf], ru: [5], c: [1, -1], xl: [0, -inf], xu: [inf, inf])
        let solved = Presolve.run(inequality)
        #expect(solved.outcome == .solved && solved.expandPrimal([]) == [0, 5] && solved.unboundedColumn == nil)

        let equation = denseLP(rows: [[1, 1]], rl: [5], ru: [5], c: [1, -1], xl: [0, -inf], xu: [inf, inf])
        let taken = Presolve.run(equation)
        #expect(taken.statistics.fired(.freeColumnSingletons) == 1 && taken.outcome == .solved && taken.unboundedColumn == nil)
        #expect(taken.expandPrimal([]) == [0, 5] && taken.expandDual([]) == [-1] && taken.reduced.c0 == -5)
    }

    /// PRE-11.6. The rule is among the default rules, and they take every planted free
    /// singleton of the 100 instances: no other rule gets there first (P5 takes a column
    /// without cost and a planted singleton has one; an equation locks its column for P4).
    @Test func freeSingletonsAreInTheDefaultRules() {
        #expect(Presolve.Options.Rules.all.contains(.freeColumnSingletons) && Presolve.Options().rules == .all)
        #expect(!Presolve.Options.Rules.v01.contains(.freeColumnSingletons))
        var fired = 0
        for seed in UInt64(0)..<100 {
            let planted = Self.freeInstance(seed)
            let pre = Presolve.run(planted.lp)
            fired += pre.statistics.fired(.freeColumnSingletons)
            #expect(pre.statistics.fired(.freeColumnSingletons) >= 4, "seed \(seed)")
            let kept = Set(pre.columnOrigin)
            for column in planted.plantedColumns where column.kind == .freeSingleton {
                #expect(!kept.contains(Int32(column.index)), "seed \(seed), column \(column.index)")
            }
        }
        #expect(fired >= 400)
    }

    // MARK: - PRE-13.1: duplicate rows, the normalized row

    /// The row of PRE-13.1: five entries in seven columns, decimals that are not doubles.
    private static let proportionalBase: [(column: Int, value: Double)] = [
        (0, 0.3), (2, -1.7), (3, 2.5), (5, 0.1), (6, -4.9),
    ]
    /// Row r of `proportionalRows()` is `proportionalFactors[r]` times the row above.
    private static let proportionalFactors = [1.0, 2.0, 3.0, -7.0]

    /// The four rows of PRE-13.1 in one problem: the row and its multiples by 2, 3 and −7,
    /// each product computed in doubles, as a planted row is. The triplets are handed over in
    /// descending row and column order; `SparseCSC.fromTriplets` sorts them, so the problem
    /// is the one the ascending order gives (`normalizationIgnoresEntryOrderAndScale` says
    /// where the order of the entries does reach the function).
    private static func proportionalRows() -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (row, factor) in proportionalFactors.enumerated().reversed() {
            for entry in proportionalBase.reversed() { entries.append((row, entry.column, factor * entry.value)) }
        }
        let rows = proportionalFactors.count
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows, cols: 7, entries), c: [Double](repeating: 0, count: 7),
            xl: [Double](repeating: 0, count: 7), xu: [Double](repeating: inf, count: 7),
            rl: [Double](repeating: -inf, count: rows), ru: [Double](repeating: inf, count: rows))
    }

    /// The problem `lp` with the entries of every row stored in descending column order: the
    /// same matrix, and a transpose that `CompiledLP.init` takes as it is handed.
    private static func withDescendingRows(_ lp: CompiledLP) -> CompiledLP {
        var index = lp.aT.rowIndex
        var values = lp.aT.values
        for i in 0..<lp.m {
            index[lp.aT.range(ofColumn: i)].reverse()
            values[lp.aT.range(ofColumn: i)].reverse()
        }
        let descending = SparseCSC(
            rows: lp.aT.rows, cols: lp.aT.cols, colStart: lp.aT.colStart, rowIndex: index, values: values)
        return CompiledLP(a: lp.a, c: lp.c, xl: lp.xl, xu: lp.xu, rl: lp.rl, ru: lp.ru, transpose: descending)
    }

    /// The largest relative difference of two lists of the same length, entry by entry;
    /// infinite when the lengths differ.
    private static func worstRelativeDifference(_ a: [Double], _ b: [Double]) -> Double {
        guard a.count == b.count else { return .infinity }
        return zip(a, b).map { abs($0 - $1) / abs($1) }.max() ?? 0
    }

    /// PRE-13.1. A row, a permutation of its entries and its multiples by 2, 3 and −7
    /// normalize to the same columns and to values equal to 1e-12 relative.
    ///
    /// What a permutation of the entries can be here. Triplets in another order are not one:
    /// `fromTriplets` sorts them (`proportionalRows()` hands them over descending and the
    /// stored rows are ascending, which the first lines check). The order of the entries
    /// reaches the function in two ways, and both are tested: a transpose handed to
    /// `CompiledLP.init`, which is stored as given (`withDescendingRows`), read through
    /// `normalizedRow(row:)` itself; and the function's own sort, `normalized(_:)`, given the
    /// entries of the row in an order that is neither ascending nor descending.
    ///
    /// The row itself: 0.3·(1, −17/3, 25/3, 1/3, −49/3) in the columns 0, 2, 3, 5, 6.
    @Test func normalizationIgnoresEntryOrderAndScale() {
        let lp = Self.proportionalRows()
        let columns: [Int32] = [0, 2, 3, 5, 6]
        #expect(Array(lp.aT.rowIndex[lp.aT.range(ofColumn: 0)]) == columns, "fromTriplets sorts the triplets")
        let workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full)
        let row = workspace.normalizedRow(row: 0)
        let expected = [1.0, -17.0 / 3.0, 25.0 / 3.0, 1.0 / 3.0, -49.0 / 3.0]
        #expect(row.columns == columns && row.divisor == 0.3 && row.values.first == 1)
        let fromExpected = Self.worstRelativeDifference(row.values, expected)
        #expect(fromExpected <= 1e-12, "the row: \(fromExpected) from (1, -17/3, 25/3, 1/3, -49/3)")

        // The multiples by 2, 3 and −7.
        var worstMultiple = 0.0
        for (r, factor) in Self.proportionalFactors.enumerated().dropFirst() {
            let multiple = workspace.normalizedRow(row: r)
            #expect(multiple.columns == columns && multiple.values.first == 1, "factor \(factor)")
            #expect(multiple.divisor == factor * 0.3, "factor \(factor): divisor \(multiple.divisor)")
            let difference = Self.worstRelativeDifference(multiple.values, row.values)
            worstMultiple = max(worstMultiple, difference)
            #expect(difference <= 1e-12, "factor \(factor): the normalized values differ by \(difference) relative")
        }

        // A permutation of the entries: every row stored in descending column order.
        let descending = Self.withDescendingRows(lp)
        #expect(Array(descending.aT.rowIndex[descending.aT.range(ofColumn: 0)]) == columns.reversed())
        let permuted = PresolveWorkspace(descending, tolerances: .default, mode: .full)
        var worstPermuted = 0.0
        for r in Self.proportionalFactors.indices {
            let stored = workspace.normalizedRow(row: r)
            let other = permuted.normalizedRow(row: r)
            let difference = Self.worstRelativeDifference(other.values, stored.values)
            worstPermuted = max(worstPermuted, difference)
            #expect(other.columns == columns && other.divisor == stored.divisor, "row \(r)")
            #expect(difference <= 1e-12, "row \(r), descending: the normalized values differ by \(difference) relative")
        }

        // The function's own sort, on an order that is neither ascending nor descending.
        let entries = Self.proportionalBase.map { (column: Int32($0.column), value: $0.value) }
        let shuffled = [3, 0, 4, 1, 2].map { entries[$0] }
        let sorted = PresolveWorkspace.normalized(shuffled)
        let shuffledDifference = Self.worstRelativeDifference(sorted.values, row.values)
        #expect(sorted.columns == columns && sorted.divisor == 0.3)
        #expect(shuffledDifference <= 1e-12, "shuffled: the normalized values differ by \(shuffledDifference) relative")
        print(
            "PRE-13.1: worst relative difference of the normalized values: multiples \(worstMultiple), "
                + "descending rows \(worstPermuted), shuffled entries \(shuffledDifference), "
                + "the row from its exact values \(fromExpected)")

        // What is not an entry: a column that left the problem. And a row with none left.
        var reduced = workspace
        reduced.deactivate(column: 0)
        let without = reduced.normalizedRow(row: 3)
        #expect(without.columns == [2, 3, 5, 6] && without.divisor == -7.0 * -1.7 && without.values.first == 1)
        for column in [2, 3, 5, 6] { reduced.deactivate(column: column) }
        let empty = reduced.normalizedRow(row: 3)
        #expect(empty.columns.isEmpty && empty.values.isEmpty && empty.divisor == 0)
    }

    // MARK: - PRE-13.2: duplicate rows, the key

    /// PRE-13.2. The four rows of PRE-13.1 (the row and its multiples by 2, 3 and −7) have
    /// one key, whichever way their entries are stored; two rows with different patterns
    /// have different keys, and so have two rows of one pattern that differ in one value.
    ///
    /// The rounding the key is made of, on values worked out by hand. In [1, 2) the numbers
    /// of 30 significant bits are 2⁻²⁹ apart. 1 + 2⁻³⁰ is the midpoint of 1 and 1 + 2⁻²⁹ and
    /// goes to 1 (the even one); 1 + 3·2⁻³⁰ is the midpoint of 1 + 2⁻²⁹ and 1 + 2⁻²⁸ and goes
    /// to 1 + 2⁻²⁸; one last place above or below a midpoint goes to the nearer side. The two
    /// values of the exact arithmetic (part 2b) round as it says they do.
    ///
    /// Not asserted here: that every row and its multiple share a key. They do not (the
    /// row of part 2b and its multiple by −7); the last lines measure that pair and print
    /// what they find.
    @Test func proportionalRowsShareAKey() {
        let lp = Self.proportionalRows()
        let workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full)
        let keys = Self.proportionalFactors.indices.map { workspace.rowKey(row: $0) }
        #expect(Set(keys).count == 1, "the row and its multiples by 2, 3, -7: keys \(keys)")
        let permuted = PresolveWorkspace(Self.withDescendingRows(lp), tolerances: .default, mode: .full)
        #expect(Self.proportionalFactors.indices.map { permuted.rowKey(row: $0) } == keys, "descending rows")
        #expect(workspace.rowKey(row: 0) == PresolveWorkspace(lp, tolerances: .default, mode: .full).rowKey(row: 0))

        // Different patterns (rows 0 and 1), one pattern and a different value (rows 0 and 2),
        // one pattern and proportional (rows 0 and 3).
        let other = denseLP(
            rows: [[1, 0, 2, 3, 0], [1, 0, 2, 0, 3], [1, 0, 2, 3.5, 0], [-2, 0, -4, -6, 0]],
            rl: [0, 0, 0, 0], ru: [1, 1, 1, 1], c: [0, 0, 0, 0, 0],
            xl: [0, 0, 0, 0, 0], xu: [1, 1, 1, 1, 1])
        let others = PresolveWorkspace(other, tolerances: .default, mode: .full)
        let otherKeys = (0..<4).map { others.rowKey(row: $0) }
        #expect(otherKeys[0] != otherKeys[1], "different patterns, one key: \(otherKeys[0])")
        #expect(otherKeys[0] != otherKeys[2], "3 and 3.5 in one entry, one key: \(otherKeys[0])")
        #expect(otherKeys[0] == otherKeys[3], "the row and its multiple by -2: \(otherKeys[0]), \(otherKeys[3])")
        #expect(otherKeys[0] != keys[0])

        // The rounding to 30 significant bits.
        let round = PresolveWorkspace.roundedToKeyBits
        #expect(PresolveWorkspace.duplicateKeyBits == 30)
        #expect(round(1) == 1 && round(-0.75) == -0.75 && round(0.1) != 0.1)
        #expect(abs(round(0.1) - 0.1) <= 0.1 * 0x1p-30, "0.1 rounds to \(round(0.1))")
        #expect(round(0x1.00000004p+0) == 1, "a tie goes to the even side: \(round(0x1.00000004p+0))")
        #expect(round(0x1.0000000cp+0) == 0x1.0000001p+0, "a tie goes to the even side: \(round(0x1.0000000cp+0))")
        #expect(round((0x1.00000004p+0).nextUp) == 0x1.00000008p+0 && round((0x1.0000000cp+0).nextDown) == 0x1.00000008p+0)
        #expect(round(-0x1.00000004p+0) == -1 && round(0x1.00000004p-1060) == 0x1p-1060)
        #expect(round(0x1.fffffffffffffp+3) == 16, "the carry: \(round(0x1.fffffffffffffp+3))")
        #expect(round(0x1.db8af3fc00000p-1) == 0x1.db8af40000000p-1 && round(0x1.db8af3fbfffffp-1) == 0x1.db8af3f800000p-1)
        // What is no number to round comes back as it is, and no key traps on it.
        #expect(round(0) == 0 && round(.infinity) == .infinity && round(.nan).isNaN)
        #expect(round(.leastNonzeroMagnitude) == .leastNonzeroMagnitude && round(.greatestFiniteMagnitude) == .infinity)
        let odd = denseLP(
            rows: [[.nan, 1], [1, .infinity], [1e200, 1e-200], [1e-200, 1e200]], rl: [0, 0, 0, 0], ru: [1, 1, 1, 1],
            c: [0, 0], xl: [0, 0], xu: [1, 1])
        var odds = PresolveWorkspace(odd, tolerances: .default, mode: .full)
        let oddKeys = (0..<4).map { odds.rowKey(row: $0) }
        #expect(oddKeys == (0..<4).map { odds.rowKey(row: $0) })
        odds.deactivate(column: 0)
        odds.deactivate(column: 1)
        #expect(odds.rowKey(row: 0) == odds.rowKey(row: 3), "two rows without an active entry")

        // Measured, not asserted: the pair of part 2b of the exact arithmetic.
        let straddling: [Double] = [0x1.0066fed4b1621p+0, 0x1.dc4a46b82d0f5p-1]
        let pair = denseLP(
            rows: [straddling, straddling.map { -7 * $0 }], rl: [0, 0], ru: [1, 1], c: [0, 0], xl: [0, 0], xu: [1, 1])
        let pairs = PresolveWorkspace(pair, tolerances: .default, mode: .full)
        let (first, second) = (pairs.normalizedRow(row: 0), pairs.normalizedRow(row: 1))
        print(
            "PRE-13.2: the row of part 2b and its multiple by -7: normalized second values \(first.values[1]) and "
                + "\(second.values[1]), relative difference \(Self.worstRelativeDifference(second.values, first.values)); "
                + "one key: \(pairs.rowKey(row: 0) == pairs.rowKey(row: 1))")
    }

    // MARK: - PRE-13.3: duplicate rows, the ratio of two rows

    /// PRE-13.3. `rowsAreProportional(i, k)` returns λ with a_k = λ·a_i: 2, 3 and −7 on the
    /// rows of PRE-13.1, to 1e-10 relative, and `nil` for rows that differ in one coefficient
    /// by 1e-6 (absolutely, 2.5 against 2.500001, and relatively, 2.5 against 2.5·(1 + 1e-6)).
    ///
    /// The test is symmetric: over every pair of rows of the three problems here, `(i, k)`
    /// answers exactly when `(k, i)` does, and the two answers multiply to 1 within 1e-15.
    ///
    /// `nil` besides: different patterns; a row without an active entry; an entry that is
    /// not finite; a ratio that is not finite or is 0 (rows 1e200·r and 1e-200·r are both
    /// multiples of r, with λ = 1e200 and 1e-200, and not of one another: 1e400 and 1e-400
    /// are no doubles); a quotient of two entries of one row that is 0 (row 10 against
    /// itself).
    ///
    /// The tolerance has an edge and the relation is not transitive (the exact arithmetic's
    /// A, B, C): (1, 1) and (1, 1 + 9e-11) are multiples, (1, 1 + 9e-11) and
    /// (1, 1 + 1.8e-10) are, (1, 1) and (1, 1 + 1.8e-10) are not.
    @Test func theRatioIsReturned() {
        let lp = Self.proportionalRows()
        let workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full)
        var worstRatio = 0.0
        for (r, factor) in Self.proportionalFactors.enumerated() {
            let ratio = workspace.rowsAreProportional(0, r)
            let distance = ratio.map { abs($0 - factor) / abs(factor) } ?? .infinity
            worstRatio = max(worstRatio, distance)
            #expect(distance <= 1e-10, "factor \(factor): the ratio is \(String(describing: ratio)), \(distance) from it")
        }
        // Rows 2 and 3 are 3 and −7 times row 0: row 3 is −7/3 times row 2.
        let between = workspace.rowsAreProportional(2, 3)
        #expect(between.map { abs($0 + 7.0 / 3.0) <= 1e-10 * 7.0 / 3.0 } == true, "\(String(describing: between))")
        let permuted = PresolveWorkspace(Self.withDescendingRows(lp), tolerances: .default, mode: .full)
        #expect(permuted.rowsAreProportional(0, 3) == workspace.rowsAreProportional(0, 3))

        let third = 2.5 * (1 + 1e-6)
        let others = denseLP(
            rows: [
                [1, 2, 2.5],                        // 0: r
                [1, 2, 2.500001],                   // 1: one coefficient off by 1e-6
                [1, 2, third],                      // 2: one coefficient off by 1e-6 of itself
                [1, 2, 0],                          // 3: another pattern
                [3, 6, 7.5],                        // 4: 3·r
                [-7, -14, -17.5],                   // 5: −7·r
                [.nan, 2, 2.5],                     // 6: an entry that is not a number
                [1, .infinity, 2.5],                // 7: an entry that is not finite
                [1e200, 2e200, 2.5e200],            // 8: 1e200·r
                [1e-200, 2e-200, 2.5e-200],         // 9: 1e-200·r
                [1e200, 1e-200, 0],                 // 10: its second entry over its first is 0
            ],
            rl: [Double](repeating: 0, count: 11), ru: [Double](repeating: 1, count: 11), c: [0, 0, 0],
            xl: [0, 0, 0], xu: [1, 1, 1])
        var other = PresolveWorkspace(others, tolerances: .default, mode: .full)
        #expect(other.rowsAreProportional(0, 4) == 3 && other.rowsAreProportional(0, 5) == -7)
        #expect(other.rowsAreProportional(4, 5).map { abs($0 + 7.0 / 3.0) <= 1e-10 * 7.0 / 3.0 } == true)
        #expect(other.rowsAreProportional(0, 0) == 1 && other.rowsAreProportional(5, 5) == 1)
        for near in [1, 2] {
            let forward = other.rowsAreProportional(0, near)
            let backward = other.rowsAreProportional(near, 0)
            #expect(forward == nil && backward == nil, "row \(near): \(String(describing: forward)), \(String(describing: backward))")
        }
        #expect(other.rowsAreProportional(0, 3) == nil && other.rowsAreProportional(3, 0) == nil, "different patterns")
        for odd in [6, 7] {
            #expect(other.rowsAreProportional(0, odd) == nil && other.rowsAreProportional(odd, 0) == nil, "row \(odd)")
            #expect(other.rowsAreProportional(odd, odd) == nil, "row \(odd) with itself")
        }
        #expect(other.rowsAreProportional(0, 8) == 1e200 && other.rowsAreProportional(0, 9) == 1e-200)
        #expect(other.rowsAreProportional(8, 9) == nil && other.rowsAreProportional(9, 8) == nil, "a ratio of 1e-400")
        #expect(other.rowsAreProportional(10, 10) == nil, "a normalized value that underflowed")

        // The edge of the tolerance: A and B, B and C, not A and C.
        let edge = denseLP(
            rows: [[1, 1], [1, 1 + 9e-11], [1, 1 + 1.8e-10]], rl: [0, 0, 0], ru: [1, 1, 1], c: [0, 0],
            xl: [0, 0], xu: [1, 1])
        let edges = PresolveWorkspace(edge, tolerances: .default, mode: .full)
        #expect(edges.rowsAreProportional(0, 1) == 1 && edges.rowsAreProportional(1, 2) == 1)
        #expect(edges.rowsAreProportional(0, 2) == nil && edges.rowsAreProportional(2, 0) == nil)

        // Symmetric, with reciprocal answers, over every pair of rows.
        var answered = 0
        var worstProduct = 0.0
        for (space, rows) in [(workspace, lp.m), (other, others.m), (edges, edge.m)] {
            for i in 0..<rows {
                for k in 0..<rows {
                    let forward = space.rowsAreProportional(i, k)
                    let backward = space.rowsAreProportional(k, i)
                    #expect((forward == nil) == (backward == nil), "rows \(i), \(k): \(String(describing: forward)), \(String(describing: backward))")
                    guard let forward, let backward else { continue }
                    answered += 1
                    worstProduct = max(worstProduct, abs(forward * backward - 1))
                }
            }
        }
        // 16 among the four rows; 23 among r, 3·r, −7·r, 1e200·r, 1e-200·r (25 less the two of rows 8 and 9)
        // and rows 1, 2, 3 each with itself; 7 among A, B, C.
        #expect(answered == 16 + 26 + 7, "\(answered) ordered pairs answered")
        #expect(worstProduct <= 1e-15, "the two ratios of a pair multiply to 1 within \(worstProduct)")
        print(
            "PRE-13.3: worst relative distance of the ratio from 1, 2, 3, -7: \(worstRatio); "
                + "\(answered) ordered pairs answered, both ways; worst |ratio·inverse − 1|: \(worstProduct)")

        // A row without an active entry, against itself and against another.
        for column in 0..<3 { other.deactivate(column: column) }
        #expect(other.rowsAreProportional(0, 4) == nil && other.rowsAreProportional(0, 0) == nil)
    }

    // MARK: - PRE-13.4: duplicate rows, every pair

    /// Instance `seed` of the 100 with planted duplicate rows: the planting base with six
    /// rows of kind `.duplicate` appended (λ times a row of the base, λ one of 2, 0.5, 3, −7).
    private static func duplicateInstance(_ seed: UInt64) -> PlantedInstance {
        InstanceGenerator.planted(plantingBase(seed), rows: 6, seed: seed, kinds: [.duplicate])
    }

    /// PRE-13.4. On the 100 planted instances, on a fresh workspace, every planted row of
    /// kind `.duplicate` is the `removed` of a pair whose `kept` is its source and whose
    /// ratio is the planted factor to 1e-10 relative. Where the source is itself the
    /// `removed` of a pair (the base can have proportional rows of its own), the planted
    /// row is paired with the row its source is paired with, and the ratio is the product
    /// of the two; how often that happens is counted and printed. Two planted rows that
    /// share a source are both paired with it: the source stays a kept row. "Every planted
    /// duplicate is found", not "only the planted ones": the pairs among rows that were
    /// not planted are counted and printed, not judged.
    ///
    /// Of every result: `removed` ascending, `kept < removed`, no row removed twice, no
    /// kept row removed, and the same pairs on a second call.
    ///
    /// By hand, on the rows of PRE-13.1 (the row and its multiples by 2, 3 and −7): rows 1,
    /// 2, 3 are paired with row 0; with row 0 not active, rows 2 and 3 with row 1 (3/2 and
    /// −7/2); and the order decides where the relation is not transitive: of A = (1, 1),
    /// B = (1, 1 + 9e-11), C = (1, 1 + 1.8e-10), B is paired with A and C, which is a
    /// multiple of B and not of A, is kept.
    @Test func everyPlantedDuplicateRowIsFound() {
        var planted = 0
        var found = 0
        var throughSource = 0
        var ownPairs = 0
        var worst = 0.0
        for seed in UInt64(0)..<100 {
            let instance = Self.duplicateInstance(seed)
            let workspace = PresolveWorkspace(instance.lp, tolerances: .default, mode: .full)
            let pairs = workspace.duplicateRowPairs()
            var byRemoved: [Int: (kept: Int, ratio: Double)] = [:]
            for pair in pairs { byRemoved[pair.removed] = (pair.kept, pair.ratio) }
            let removed = pairs.map { $0.removed }
            #expect(removed == removed.sorted() && byRemoved.count == pairs.count, "seed \(seed): \(removed)")
            #expect(pairs.allSatisfy { $0.kept < $0.removed && byRemoved[$0.kept] == nil }, "seed \(seed)")
            let again = workspace.duplicateRowPairs()
            #expect(
                again.map { $0.kept } == pairs.map { $0.kept } && again.map { $0.removed } == removed
                    && again.map { $0.ratio } == pairs.map { $0.ratio }, "seed \(seed): a second call")
            let plantedIndices = Set(instance.plantedRows.map { $0.index })
            ownPairs += pairs.filter { !plantedIndices.contains($0.removed) }.count

            for row in instance.plantedRows where row.kind == .duplicate {
                planted += 1
                guard let source = row.source, let factor = row.factor else {
                    Issue.record("seed \(seed), row \(row.index): a planted duplicate without a source or a factor")
                    continue
                }
                guard let pair = byRemoved[row.index] else {
                    Issue.record("seed \(seed), row \(row.index): not paired (source \(source), factor \(factor))")
                    continue
                }
                var kept = source
                var expected = factor
                if let ofSource = byRemoved[source] {
                    kept = ofSource.kept
                    expected = factor * ofSource.ratio
                    throughSource += 1
                }
                let distance = abs(pair.ratio - expected) / abs(expected)
                worst = max(worst, distance)
                #expect(pair.kept == kept, "seed \(seed), row \(row.index): paired with \(pair.kept), not with \(kept)")
                #expect(distance <= 1e-10, "seed \(seed), row \(row.index): ratio \(pair.ratio), \(distance) from \(expected)")
                if pair.kept == kept && distance <= 1e-10 { found += 1 }
            }
        }
        #expect(planted == 600, "\(planted) planted duplicates on the 100 instances")
        #expect(found == planted, "\(found) of \(planted) planted duplicates found")
        print(
            "PRE-13.4: \(found) of \(planted) planted duplicates found; \(throughSource) through a source that was "
                + "itself removed; \(ownPairs) pairs among rows that were not planted; worst relative distance of "
                + "the ratio from the planted factor: \(worst)")

        // By hand.
        var rows = PresolveWorkspace(Self.proportionalRows(), tolerances: .default, mode: .full)
        let all = rows.duplicateRowPairs()
        #expect(all.map { $0.kept } == [0, 0, 0] && all.map { $0.removed } == [1, 2, 3])
        #expect(zip(all, [2.0, 3.0, -7.0]).allSatisfy { abs($0.ratio - $1) <= 1e-10 * abs($1) }, "\(all)")
        rows.rowActive[0] = false
        let rest = rows.duplicateRowPairs()
        #expect(rest.map { $0.kept } == [1, 1] && rest.map { $0.removed } == [2, 3])
        #expect(zip(rest, [1.5, -3.5]).allSatisfy { abs($0.ratio - $1) <= 1e-10 * abs($1) }, "\(rest)")
        for column in [0, 2, 3, 5, 6] { rows.deactivate(column: column) }
        #expect(rows.duplicateRowPairs().isEmpty, "rows without an active entry")

        let edge = denseLP(
            rows: [[1, 1], [1, 1 + 9e-11], [1, 1 + 1.8e-10]], rl: [0, 0, 0], ru: [1, 1, 1], c: [0, 0],
            xl: [0, 0], xu: [1, 1])
        let edges = PresolveWorkspace(edge, tolerances: .default, mode: .full).duplicateRowPairs()
        #expect(edges.count == 1 && edges.first?.kept == 0 && edges.first?.removed == 1 && edges.first?.ratio == 1, "\(edges)")
    }

    // MARK: - PRE-13.5: duplicate rows, what must not pair

    /// `lp` with some of its rows edited, and optionally one column appended. `scale[row]` is
    /// (position, factor): the entry at that position among the row's nonzero entries (in
    /// ascending column order) is multiplied by `factor`. `appended` gives the entries of a
    /// new last column, fixed at `fixedAt` and without cost.
    private static func editedRows(
        _ lp: CompiledLP, scale: [Int: (position: Int, factor: Double)] = [:],
        appended: [Int: Double]? = nil, fixedAt: Double = 2
    ) -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        for i in 0..<lp.m {
            var position = 0
            for k in lp.aT.range(ofColumn: i) where lp.aT.values[k] != 0 {
                var value = lp.aT.values[k]
                if let edit = scale[i], edit.position == position { value *= edit.factor }
                entries.append((i, Int(lp.aT.rowIndex[k]), value))
                position += 1
            }
        }
        var c = lp.c
        var xl = lp.xl
        var xu = lp.xu
        var n = lp.n
        if let appended {
            for (row, value) in appended { entries.append((row, lp.n, value)) }
            c.append(0)
            xl.append(fixedAt)
            xu.append(fixedAt)
            n += 1
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: lp.m, cols: n, entries), c: c, c0: lp.c0, sense: lp.sense,
            xl: xl, xu: xu, rl: lp.rl, ru: lp.ru, integerColumns: lp.integerColumns)
    }

    /// The problem `lp` with the entries of every row stored in a pseudo-random order (a
    /// transpose handed to `CompiledLP.init`, as in `withDescendingRows`); `seed` decides.
    private static func withShuffledRows(_ lp: CompiledLP, seed: UInt64) -> CompiledLP {
        var state = seed &* 0x9E37_79B9_7F4A_7C15 &+ 0x1234_5678_9ABC_DEF1
        func next() -> UInt64 {
            state = state &+ 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        var index = lp.aT.rowIndex
        var values = lp.aT.values
        for i in 0..<lp.m {
            let range = lp.aT.range(ofColumn: i)
            var order = Array(range)
            for k in stride(from: order.count - 1, to: 0, by: -1) { order.swapAt(k, Int(next() % UInt64(k + 1))) }
            for (slot, from) in zip(range, order) {
                index[slot] = lp.aT.rowIndex[from]
                values[slot] = lp.aT.values[from]
            }
        }
        let shuffled = SparseCSC(
            rows: lp.aT.rows, cols: lp.aT.cols, colStart: lp.aT.colStart, rowIndex: index, values: values)
        return CompiledLP(a: lp.a, c: lp.c, xl: lp.xl, xu: lp.xu, rl: lp.rl, ru: lp.ru, transpose: shuffled)
    }

    private typealias DuplicatePair = (kept: Int, removed: Int, ratio: Double)

    /// The same pairs in the same order, the ratios bit for bit.
    private static func samePairs(_ a: [DuplicatePair], _ b: [DuplicatePair]) -> Bool {
        a.count == b.count
            && zip(a, b).allSatisfy { $0.kept == $1.kept && $0.removed == $1.removed && $0.ratio.bitPattern == $1.ratio.bitPattern }
    }

    /// PRE-13.5. What must not pair, on the 100 planted instances (seeds 0 to 99, six planted
    /// duplicates each) and by hand.
    ///
    /// 1. One coefficient off by 1e-6. Variant A: every planted duplicate with at least two
    ///    entries has one entry multiplied by 1 + 1e-6 (a duplicate with one entry cannot be
    ///    told from its source by any scale: counted, not perturbed). The entry is the
    ///    position (seed + k) mod 3 of the k-th planted row: 0 the first entry (the divisor
    ///    of the normalization), 1 the last, 2 the middle one (count/2). Variant B: the same
    ///    for the source rows (each distinct source once, by its index) and the duplicates
    ///    left alone. A: no perturbed duplicate is the removed of a pair with its source or
    ///    with the row its source is paired with in the unchanged instance; the pairs whose
    ///    `removed` is a base row are the pairs of the unchanged instance, bit for bit. B: no
    ///    duplicate is the removed of a pair with its source. In both: no pair has exactly
    ///    one perturbed row (a perturbed row is paired with nothing outside the perturbed
    ///    rows), and every pair of the unchanged instance with neither row perturbed is
    ///    still a pair (new pairs among the others are counted: two duplicates of one
    ///    source whose source is perturbed now pair with each other).
    /// 2. A removed column. Rows that are multiples of one another on every column but one
    ///    do not pair while the column is in the problem and pair, with the ratio of the
    ///    other entries, after `fixedColumns()` took the fixed column out; by hand with the
    ///    column last and first (the divisor changes). On the family: a column fixed at 2
    ///    is appended; each source row s gets the entry s+1 in it and the k-th planted
    ///    duplicate of s the entry λ·(s+1)·(1 + 0.5(k+1)), which is not λ times the source's
    ///    and different for every duplicate. The rows of the other columns are untouched,
    ///    so after the column left the pairs are those of the unchanged instance after the
    ///    same `fixedColumns()` (the base may have fixed columns of its own): the same list
    ///    bit for bit. Before: no pair has a row that carries the column.
    /// 3. The order of the entries. `duplicateRowPairs()` of the instance, of its rows stored
    ///    descending and of its rows stored in a shuffled order (and the same on variant A
    ///    and on the problem with the column) is one list, bit for bit.
    @Test func nearDuplicatesAndFixedColumnsDoNotPair() {
        let relative = 1.0 + 1e-6
        var planted = 0
        var perturbedA = 0
        var onlyOneEntry = 0
        var firstEntry = 0
        var laterEntry = 0
        var pairsUnchanged = 0
        var pairsA = 0
        var pairsB = 0
        var perturbedSources = 0
        var keptPairsA = 0
        var keptPairsB = 0
        var newPairsA = 0
        var newPairsB = 0
        var strayA = 0
        var strayB = 0
        var withSourceA = 0
        var withSourceB = 0
        var baseMismatchA = 0
        var beforePairs = 0
        var beforeTouching = 0
        var afterFound = 0
        var afterMismatch = 0
        var columnLeft = 0
        var orderLists = 0
        var orderPairs = 0
        var orderMismatch = 0

        for seed in UInt64(0)..<100 {
            let instance = Self.duplicateInstance(seed)
            let lp = instance.lp
            let duplicates = instance.plantedRows.filter { $0.kind == .duplicate }
            let firstPlanted = instance.plantedRows.map { $0.index }.min() ?? lp.m
            planted += duplicates.count
            let unchanged = PresolveWorkspace(lp, tolerances: .default, mode: .full).duplicateRowPairs()
            pairsUnchanged += unchanged.count
            var rootOf: [Int: Int] = [:]
            for pair in unchanged { rootOf[pair.removed] = pair.kept }

            func entryCount(_ row: Int) -> Int { lp.aT.range(ofColumn: row).filter { lp.aT.values[$0] != 0 }.count }
            func position(_ k: Int, count: Int) -> Int {
                switch (Int(seed) + k) % 3 {
                case 0: return 0
                case 1: return count - 1
                default: return count / 2
                }
            }

            // Variant A: the duplicates perturbed.
            var scaleA: [Int: (position: Int, factor: Double)] = [:]
            for (k, row) in duplicates.enumerated() {
                let count = entryCount(row.index)
                if count < 2 { onlyOneEntry += 1; continue }
                let at = position(k, count: count)
                scaleA[row.index] = (at, relative)
                if at == 0 { firstEntry += 1 } else { laterEntry += 1 }
            }
            perturbedA += scaleA.count
            let lpA = Self.editedRows(lp, scale: scaleA)
            let pairsOfA = PresolveWorkspace(lpA, tolerances: .default, mode: .full).duplicateRowPairs()
            pairsA += pairsOfA.count
            for row in duplicates where scaleA[row.index] != nil {
                guard let source = row.source else { continue }
                let root = rootOf[source]
                for pair in pairsOfA where pair.removed == row.index {
                    withSourceA += 1
                    #expect(
                        pair.kept != source && pair.kept != root,
                        "seed \(seed), row \(row.index): the perturbed duplicate is paired with \(pair.kept) (source \(source), its root \(String(describing: root)))"
                    )
                }
            }
            let baseA = pairsOfA.filter { $0.removed < firstPlanted }
            let baseUnchanged = unchanged.filter { $0.removed < firstPlanted }
            if !Self.samePairs(baseA, baseUnchanged) { baseMismatchA += 1 }
            #expect(Self.samePairs(baseA, baseUnchanged), "seed \(seed): base pairs \(baseA.count) against \(baseUnchanged.count)")
            let touchedA = Set(scaleA.keys)
            for pair in pairsOfA where touchedA.contains(pair.kept) != touchedA.contains(pair.removed) {
                strayA += 1
                Issue.record("seed \(seed): a perturbed row paired with an untouched one: \(pair)")
            }
            for pair in unchanged where !touchedA.contains(pair.kept) && !touchedA.contains(pair.removed) {
                keptPairsA += 1
                #expect(
                    pairsOfA.contains { $0.kept == pair.kept && $0.removed == pair.removed && $0.ratio.bitPattern == pair.ratio.bitPattern },
                    "seed \(seed): the pair \(pair) of the unchanged instance is gone (variant A)")
            }
            newPairsA += pairsOfA.filter { pair in
                !touchedA.contains(pair.kept) && !touchedA.contains(pair.removed)
                    && !unchanged.contains { $0.kept == pair.kept && $0.removed == pair.removed }
            }.count

            // Variant B: the sources perturbed, the duplicates left alone.
            var scaleB: [Int: (position: Int, factor: Double)] = [:]
            for source in Set(duplicates.compactMap { $0.source }).sorted() {
                let count = entryCount(source)
                if count < 2 { continue }
                scaleB[source] = (position(source, count: count), relative)
            }
            perturbedSources += scaleB.count
            let lpB = Self.editedRows(lp, scale: scaleB)
            let pairsOfB = PresolveWorkspace(lpB, tolerances: .default, mode: .full).duplicateRowPairs()
            pairsB += pairsOfB.count
            for row in duplicates {
                guard let source = row.source, scaleB[source] != nil else { continue }
                for pair in pairsOfB where pair.removed == row.index {
                    withSourceB += 1
                    #expect(pair.kept != source, "seed \(seed), row \(row.index): paired with its perturbed source \(source)")
                }
            }
            let touchedB = Set(scaleB.keys)
            for pair in pairsOfB where touchedB.contains(pair.kept) != touchedB.contains(pair.removed) {
                strayB += 1
                Issue.record("seed \(seed): a perturbed source paired with an untouched row: \(pair)")
            }
            for pair in unchanged where !touchedB.contains(pair.kept) && !touchedB.contains(pair.removed) {
                keptPairsB += 1
                #expect(
                    pairsOfB.contains { $0.kept == pair.kept && $0.removed == pair.removed && $0.ratio.bitPattern == pair.ratio.bitPattern },
                    "seed \(seed): the pair \(pair) of the unchanged instance is gone (variant B)")
            }
            newPairsB += pairsOfB.filter { pair in
                !touchedB.contains(pair.kept) && !touchedB.contains(pair.removed)
                    && !unchanged.contains { $0.kept == pair.kept && $0.removed == pair.removed }
            }.count

            // Part 2 on the family: a fixed column in which the duplicates differ.
            var appended: [Int: Double] = [:]
            var ordinal: [Int: Int] = [:]
            for row in duplicates {
                guard let source = row.source, let factor = row.factor else { continue }
                let alpha = Double(source + 1)
                appended[source] = alpha
                let k = ordinal[source, default: 0]
                ordinal[source] = k + 1
                appended[row.index] = factor * alpha * (1 + 0.5 * Double(k + 1))
            }
            let lpC = Self.editedRows(lp, appended: appended)
            var before = PresolveWorkspace(lpC, tolerances: .default, mode: .full)
            let pairsBefore = before.duplicateRowPairs()
            beforePairs += pairsBefore.count
            let touchedC = Set(appended.keys)
            for pair in pairsBefore where touchedC.contains(pair.kept) || touchedC.contains(pair.removed) {
                beforeTouching += 1
                Issue.record("seed \(seed): with the fixed column in, \(pair) pairs a row that carries it")
            }
            #expect(before.fixedColumns() == nil, "seed \(seed)")
            let left = !before.columnActive[lp.n]
            if left { columnLeft += 1 }
            #expect(left, "seed \(seed): the appended column is still in the problem")
            let pairsAfter = before.duplicateRowPairs()
            var reference = PresolveWorkspace(lp, tolerances: .default, mode: .full)
            #expect(reference.fixedColumns() == nil, "seed \(seed)")
            let expected = reference.duplicateRowPairs()
            if !Self.samePairs(pairsAfter, expected) { afterMismatch += 1 }
            #expect(
                Self.samePairs(pairsAfter, expected),
                "seed \(seed): \(pairsAfter.count) pairs after the column left, \(expected.count) in the instance with the same columns removed")
            let byRemoved = Dictionary(uniqueKeysWithValues: pairsAfter.map { ($0.removed, $0.kept) })
            for row in duplicates {
                guard let source = row.source else { continue }
                let kept = byRemoved[row.index]
                let found = kept == source || (kept != nil && kept == byRemoved[source])
                if found { afterFound += 1 }
                #expect(found, "seed \(seed), row \(row.index): not paired with its source \(source) after the column left (paired with \(String(describing: kept)))")
            }

            // Part 3: the order of the entries.
            let variants: [(String, CompiledLP)] = [
                ("instance", lp), ("variant A", lpA), ("with the column", lpC),
            ]
            for (name, problem) in variants {
                let ordered = PresolveWorkspace(problem, tolerances: .default, mode: .full).duplicateRowPairs()
                orderLists += 1
                orderPairs += ordered.count
                let others = [
                    ("descending", Self.withDescendingRows(problem)),
                    ("shuffled", Self.withShuffledRows(problem, seed: seed)),
                    ("shuffled again", Self.withShuffledRows(problem, seed: seed &+ 1000)),
                ]
                for (how, other) in others {
                    let pairs = PresolveWorkspace(other, tolerances: .default, mode: .full).duplicateRowPairs()
                    orderLists += 1
                    orderPairs += pairs.count
                    if !Self.samePairs(pairs, ordered) { orderMismatch += 1 }
                    #expect(Self.samePairs(pairs, ordered), "seed \(seed), \(name), \(how): \(pairs.count) pairs, \(ordered.count) in the stored order")
                }
            }
        }

        #expect(planted == 600, "\(planted) planted duplicates")
        #expect(perturbedA + onlyOneEntry == planted, "perturbed \(perturbedA) + one entry \(onlyOneEntry) of \(planted)")
        #expect(perturbedA > 0 && firstEntry > 0 && laterEntry > 0, "first \(firstEntry), later \(laterEntry)")
        #expect(pairsUnchanged > 0 && perturbedSources > 0 && keptPairsA > 0 && keptPairsB > 0)
        #expect(columnLeft == 100 && afterFound == planted, "column left on \(columnLeft), duplicates found after \(afterFound) of \(planted)")
        #expect(orderLists == 100 * 3 * 4 && orderMismatch == 0, "\(orderLists) lists, \(orderMismatch) different")
        #expect(beforeTouching == 0 && strayA == 0 && strayB == 0 && baseMismatchA == 0 && afterMismatch == 0)
        print(
            "PRE-13.5: \(planted) planted duplicates; A: \(perturbedA) perturbed (\(firstEntry) first entry, \(laterEntry) later, "
                + "\(onlyOneEntry) with one entry left alone), \(pairsA) pairs against \(pairsUnchanged) unchanged, \(withSourceA) "
                + "perturbed duplicates removed at all, \(keptPairsA) unchanged pairs kept, \(newPairsA) new, \(strayA) stray, "
                + "\(baseMismatchA) seeds with other base pairs; B: \(perturbedSources) perturbed sources, \(pairsB) pairs, "
                + "\(withSourceB) duplicates of a perturbed source removed at all, \(keptPairsB) unchanged pairs kept, \(newPairsB) new, "
                + "\(strayB) stray; fixed column: \(beforePairs) pairs before (\(beforeTouching) touching a carrier), column left on "
                + "\(columnLeft), \(afterFound) of \(planted) duplicates found after, \(afterMismatch) seeds with another list than the "
                + "instance; order: \(orderLists) lists, \(orderPairs) pairs, \(orderMismatch) different")

        // Part 1 by hand: rows (1, 2, 3) and λ times it, one entry off by 1e-6, each position.
        let base = [1.0, 2.0, 3.0]
        for lambda in [2.0, 0.5, 3.0, -7.0] {
            let control = denseLP(
                rows: [base, base.map { lambda * $0 }], rl: [0, 0], ru: [1, 1], c: [0, 0, 0], xl: [0, 0, 0], xu: [1, 1, 1])
            #expect(
                PresolveWorkspace(control, tolerances: .default, mode: .full).duplicateRowPairs().count == 1,
                "λ = \(lambda): the control pairs")
            for at in 0..<3 {
                var off = base.map { lambda * $0 }
                off[at] *= relative
                let lp = denseLP(rows: [base, off], rl: [0, 0], ru: [1, 1], c: [0, 0, 0], xl: [0, 0, 0], xu: [1, 1, 1])
                let pairs = PresolveWorkspace(lp, tolerances: .default, mode: .full).duplicateRowPairs()
                #expect(pairs.isEmpty, "λ = \(lambda), entry \(at) off by 1e-6: \(pairs)")
            }
        }

        // Part 2 by hand: (1, 2, 5) and (2, 4, 7) differ in the last column; (5, 1, 2) and
        // (7, 3, 6) in the first. The column is fixed at 1; the ratios left are 2 and 3.
        let handRows: [([[Double]], Int, Double)] = [([[1, 2, 5], [2, 4, 7]], 2, 2.0), ([[5, 1, 2], [7, 3, 6]], 0, 3.0)]
        for (rows, fixed, ratio) in handRows {
            var xl = [0.0, 0, 0]
            var xu = [10.0, 10, 10]
            xl[fixed] = 1
            xu[fixed] = 1
            var workspace = PresolveWorkspace(
                denseLP(rows: rows, rl: [0, 0], ru: [100, 100], c: [1, 1, 1], xl: xl, xu: xu), tolerances: .default, mode: .full)
            #expect(workspace.duplicateRowPairs().isEmpty, "fixed column \(fixed) in the problem")
            #expect(workspace.fixedColumns() == nil && !workspace.columnActive[fixed] && workspace.rowActive == [true, true])
            let after = workspace.duplicateRowPairs()
            #expect(
                after.count == 1 && after[0].kept == 0 && after[0].removed == 1 && abs(after[0].ratio - ratio) <= 1e-10 * ratio,
                "fixed column \(fixed) out: \(after)")
        }
    }

    // MARK: - PRE-14.1: duplicate rows, the merged range

    /// The merged range of the one pair of a problem of two rows over x, y in [0, 9], with
    /// the ratio the detection returns for it; `nil` when rows 0 and 1 are not that pair.
    private static func mergedRangeOfTwoRows(
        _ rows: [[Double]], rl: [Double], ru: [Double]
    ) -> (range: PresolveWorkspace.MergedRange, ratio: Double)? {
        let lp = denseLP(rows: rows, rl: rl, ru: ru, c: [0, 0], xl: [0, 0], xu: [9, 9])
        let workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full)
        let pairs = workspace.duplicateRowPairs()
        guard pairs.count == 1, pairs[0].kept == 0, pairs[0].removed == 1 else { return nil }
        let before = (workspace.rl, workspace.ru, workspace.rowActive)
        let range = workspace.mergedRange(kept: 0, removed: 1, ratio: pairs[0].ratio)
        // It computes and changes nothing.
        guard before == (workspace.rl, workspace.ru, workspace.rowActive) else { return nil }
        return (range, pairs[0].ratio)
    }

    /// PRE-14.1. The range of the kept row after the merge is the intersection of the two
    /// rows' ranges, the removed row's ends divided by the ratio and swapped where it is
    /// negative, with a flag for each end that the removed row supplied.
    ///
    /// 1. λ = 2: `1 ≤ x + y ≤ 10` and `4 ≤ 2x + 2y ≤ 30`, that is 2 ≤ … ≤ 15: [2, 10], the
    ///    lower end from the removed row.
    /// 2. λ = −1: `1 ≤ x + y ≤ 10` and `−8 ≤ −x − y ≤ −3`, that is 3 ≤ … ≤ 8: [3, 8], both
    ///    ends from the removed row, the lower one from its upper bound.
    /// 3. Each row supplies one end: `1 ≤ x + y ≤ 10` and `0 ≤ 2x + 2y ≤ 16`: [1, 8].
    ///    Beside it: equal ends are a tie and stay the kept row's; an infinite end stays
    ///    infinite with the right sign (`−x − y ≤ −3` has no lower bound: its upper end
    ///    over −1 is +∞, and the kept row's 10 stays).
    /// 4. Two equalities whose ends differ by the rounding of the quotient: `x + y = 0.1`
    ///    and `3x + 3y = fl(3·0.1)`. `fl(fl(3·0.1)/3)` is 0.1 + 2⁻⁵⁶, not 0.1 (asserted), so
    ///    the ends cross by 2⁻⁵⁶, one from each row; moved onto the kept row's end the
    ///    range is the equality at 0.1.
    @Test func theMergedRangeIsTheIntersection() {
        typealias Merged = PresolveWorkspace.MergedRange
        let rows: [[Double]] = [[1, 1], [2, 2]]
        let negated: [[Double]] = [[1, 1], [-1, -1]]

        // 1. λ = 2.
        guard let double = Self.mergedRangeOfTwoRows(rows, rl: [1, 4], ru: [10, 30]) else {
            Issue.record("λ = 2: rows 0 and 1 are not the one pair")
            return
        }
        #expect(double.ratio == 2)
        #expect(double.range == Merged(lower: 2, upper: 10, lowerFromRemoved: true, upperFromRemoved: false, gap: 0), "\(double.range)")

        // 2. λ = −1: the ends are swapped.
        guard let minus = Self.mergedRangeOfTwoRows(negated, rl: [1, -8], ru: [10, -3]) else {
            Issue.record("λ = −1: rows 0 and 1 are not the one pair")
            return
        }
        #expect(minus.ratio == -1)
        #expect(minus.range == Merged(lower: 3, upper: 8, lowerFromRemoved: true, upperFromRemoved: true, gap: 0), "\(minus.range)")

        // 3. One end from each row; a tie; an infinite end.
        let each = Self.mergedRangeOfTwoRows(rows, rl: [1, 0], ru: [10, 16])?.range
        #expect(each == Merged(lower: 1, upper: 8, lowerFromRemoved: false, upperFromRemoved: true, gap: 0), "\(String(describing: each))")
        let tie = Self.mergedRangeOfTwoRows(rows, rl: [1, 2], ru: [10, 20])?.range
        #expect(tie == Merged(lower: 1, upper: 10, lowerFromRemoved: false, upperFromRemoved: false, gap: 0), "\(String(describing: tie))")
        let open = Self.mergedRangeOfTwoRows(negated, rl: [-inf, -inf], ru: [10, -3])?.range
        #expect(open == Merged(lower: 3, upper: 10, lowerFromRemoved: true, upperFromRemoved: false, gap: 0), "\(String(describing: open))")
        let unbounded = Self.mergedRangeOfTwoRows(negated, rl: [-inf, -inf], ru: [inf, inf])?.range
        #expect(unbounded == Merged(lower: -inf, upper: inf, lowerFromRemoved: false, upperFromRemoved: false, gap: 0), "\(String(describing: unbounded))")

        // 4. Two equalities a rounding apart.
        let tenth = 0.1
        let tripled = 3 * tenth
        let back = tripled / 3
        #expect(back != tenth && back - tenth == 0x1p-56, "fl(fl(3·0.1)/3) − 0.1 = \(back - tenth)")
        guard let equal = Self.mergedRangeOfTwoRows([[1, 1], [3, 3]], rl: [tenth, tripled], ru: [tenth, tripled]) else {
            Issue.record("two equalities: rows 0 and 1 are not the one pair")
            return
        }
        #expect(equal.ratio == 3)
        #expect(
            equal.range == Merged(lower: back, upper: tenth, lowerFromRemoved: true, upperFromRemoved: false, gap: 0x1p-56),
            "\(equal.range)")
        let moved = equal.range.movedOntoTheKeptEnd()
        #expect(moved == Merged(lower: tenth, upper: tenth, lowerFromRemoved: true, upperFromRemoved: false, gap: 0), "\(moved)")
        // The mirror image: the removed row's end below the kept row's.
        let below = Self.mergedRangeOfTwoRows([[3, 3], [1, 1]], rl: [tripled, tenth.nextDown], ru: [tripled, tenth.nextDown])?.range
        #expect(below?.lowerFromRemoved == false && below?.upperFromRemoved == true && (below?.gap ?? 0) > 0, "\(String(describing: below))")
        #expect(below?.movedOntoTheKeptEnd().lower == tripled && below?.movedOntoTheKeptEnd().upper == tripled)
        // Nothing moves where nothing crosses.
        #expect(double.range.movedOntoTheKeptEnd() == double.range && minus.range.movedOntoTheKeptEnd() == minus.range)
        print(
            "PRE-14.1: λ = 2 \(double.range); λ = −1 \(minus.range); two equalities: the ends cross by \(equal.range.gap) "
                + "(fl(fl(3·0.1)/3) = \(back)), moved onto the kept end [\(moved.lower), \(moved.upper)]")
    }

    // MARK: - PRE-14.2: duplicate rows, the reduction

    /// Rule P7 alone (and P1's test, which any rule beyond v0.1 switches on).
    private static let onlyDuplicateRows = Presolve.Options(rules: [.duplicateRows])
    /// The rules of v0.1 and P7.
    private static let withDuplicateRows = Presolve.Options(rules: Presolve.Options.Rules.v01.union(.duplicateRows))
    /// The default rules and P7. Since PRE-14.6 P7 is among them and this is the default set,
    /// kept under the name the tests of PRE-14.2 to PRE-14.5 know it by.
    private static let allAndDuplicateRows = Presolve.Options(rules: Presolve.Options.Rules.all.union(.duplicateRows))

    /// One merge, as its step has it.
    private typealias Merge = (kept: Int, removed: Int, ratio: Double, lowerFromRemoved: Bool, upperFromRemoved: Bool)

    /// The whole run of the presolve on `lp` with `options`, as `Presolve.run` does it (the
    /// second run without implied free columns included), with the workspace it ends in:
    /// the steps, which a `Presolve` keeps to itself, the row ends and their rounding
    /// numbers. `nil` when the run ends as infeasible.
    private static func duplicateRun(
        _ lp: CompiledLP, options: Presolve.Options
    ) -> (pre: Presolve, workspace: PresolveWorkspace)? {
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: options)
        guard workspace.runPasses(stop: { false }) == nil else { return nil }
        if !workspace.impliedFreePromisesHold() {
            workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: options)
            workspace.takesImpliedFree = false
            guard workspace.runPasses(stop: { false }) == nil else { return nil }
        }
        return (workspace.assemble(), workspace)
    }

    /// The merges among `steps`, in the order they were made.
    private static func merges(_ steps: [Presolve.Step]) -> [Merge] {
        steps.compactMap { step -> Merge? in
            if case .duplicateRow(let kept, let removed, let ratio, let lower, let upper) = step {
                return (kept, removed, ratio, lower, upper)
            }
            return nil
        }
    }

    /// PRE-14.2. An exact pair whose ranges do not meet ends the run as infeasible, and the
    /// reason names both rows: `x + y ≤ 4` and `2x + 2y ≥ 10` (that is ≥ 5), x, y in
    /// [0, 10]. Neither row is infeasible by itself (P1 has no verdict: 0 ≤ 4, 40 ≥ 10).
    /// The rule does not fire where `rules` does not name it (it is among the default rules
    /// since PRE-14.6) and does nothing in `.boundsOnly`.
    ///
    /// Beside it, what is no infeasibility: ends that cross inside the tolerance. The two
    /// equalities of PRE-14.1, `x + y = 0.1` and `3x + 3y = fl(3·0.1)`, cross by 2⁻⁵⁶ and
    /// merge into the equality at 0.1, the kept row's end, with what was moved in the
    /// row's rounding number. And a merge that does not cross: `1 ≤ x + y ≤ 10` with
    /// `1 ≤ 3x + 3y ≤ 30` gives [fl(1/3), 10], the lower end from the removed row with the
    /// rounding of the quotient recorded (at most half a unit in its last place, and not
    /// 0); with `4 ≤ 2x + 2y ≤ 30` it gives [2, 10] and records no rounding.
    @Test func duplicateRowsWithDisjointRangesAreInfeasible() {
        let lp = denseLP(rows: [[1, 1], [2, 2]], rl: [-inf, 10], ru: [4, inf], c: [1, 1], xl: [0, 0], xu: [10, 10])
        for options in [Self.onlyDuplicateRows, Self.withDuplicateRows, Self.allAndDuplicateRows] {
            let pre = Presolve.run(lp, options: options)
            guard case .infeasible(let reason) = pre.outcome else {
                Issue.record("rules \(options.rules.rawValue): the outcome is \(pre.outcome)")
                continue
            }
            #expect(reason.contains(lp.names.row(0)) && reason.contains(lp.names.row(1)), "\(reason)")
            #expect(reason.contains("multiples of one another"), "\(reason)")
        }
        // Among the default rules since PRE-14.6 (`allAndDuplicateRows` above is the default
        // set); off where `rules` does not name it; nothing in `.boundsOnly`.
        #expect(Presolve.Options.Rules.all.contains(.duplicateRows))
        // (The default rules before P7 and before P8. With P8 and without P7, PRE-16.6, the two
        // columns are one, the rows are singleton rows and their bounds cross:
        // `duplicateColumnsAreInTheDefaultRules`.)
        let ruleOff = Presolve.run(
            lp, options: Presolve.Options(rules: Presolve.Options.Rules.all.subtracting([.duplicateRows, .duplicateColumns])))
        #expect(ruleOff.outcome == .reduced && ruleOff.statistics.fired(.duplicateRows) == 0, "\(ruleOff.outcome)")
        let boundsOnly = Presolve.run(lp, mode: .boundsOnly, options: Self.withDuplicateRows)
        #expect(boundsOnly.outcome == .reduced && boundsOnly.isIdentityMapping && boundsOnly.statistics.fired(.duplicateRows) == 0)
        #expect(boundsOnly.reduced.rl == lp.rl && boundsOnly.reduced.ru == lp.ru)

        // Ends that cross inside the tolerance: an equality at the kept row's end.
        let tenth = 0.1
        let tripled = 3 * tenth
        let equalities = denseLP(
            rows: [[1, 1], [3, 3]], rl: [tenth, tripled], ru: [tenth, tripled], c: [1, 1], xl: [0, 0], xu: [9, 9])
        if let (pre, workspace) = Self.duplicateRun(equalities, options: Self.withDuplicateRows) {
            #expect(pre.outcome == .reduced && pre.rowOrigin == [0], "\(pre.outcome), rows \(pre.rowOrigin)")
            #expect(pre.reduced.rl == [tenth] && pre.reduced.ru == [tenth], "[\(pre.reduced.rl), \(pre.reduced.ru)]")
            #expect(pre.statistics.fired(.duplicateRows) == 1 && pre.statistics.rowsRemoved == 1 && pre.usedRulesBeyondV01)
            let merged = Self.merges(workspace.steps)
            #expect(merged.count == 1 && merged[0].kept == 0 && merged[0].removed == 1 && merged[0].ratio == 3)
            #expect(merged.first?.lowerFromRemoved == true && merged.first?.upperFromRemoved == false)
            // The rounding of the quotient, a third of 2⁻⁵⁶ (fl(0.3)/3 lies 2⁻⁵⁶/3 below the
            // double it rounds to), rounded up. What was moved, 2⁻⁵⁶, is not added: the moved
            // end lies outside the removed row's own (`DuplicateRowsMovedEndTests`; until
            // 2026-12-14 it was added, and this line asked for a number of at least 2⁻⁵⁶).
            #expect(
                workspace.rlRounding[0] > 0 && workspace.rlRounding[0] < 0x1p-56 && workspace.ruRounding[0] == 0,
                "rounding numbers \(workspace.rlRounding[0]), \(workspace.ruRounding[0])")
            #expect(workspace.columnCount == [1, 1] && workspace.rowActive == [true, false])
        } else {
            Issue.record("two equalities a rounding apart were declared infeasible")
        }

        // A merge that does not cross, with and without rounding in the quotient.
        let third = denseLP(rows: [[1, 1], [3, 3]], rl: [0, 1], ru: [10, 30], c: [1, 1], xl: [0, 0], xu: [9, 9])
        if let (pre, workspace) = Self.duplicateRun(third, options: Self.withDuplicateRows) {
            #expect(pre.rowOrigin == [0] && pre.reduced.rl == [1.0 / 3.0] && pre.reduced.ru == [10])
            let rounding = workspace.rlRounding[0]
            #expect(rounding > 0 && rounding <= (1.0 / 3.0).ulp / 2 * (1 + 4 * Double.ulpOfOne), "rounding number \(rounding)")
            #expect(workspace.ruRounding[0] == 0)
        } else {
            Issue.record("1 ≤ x + y ≤ 10 with 1 ≤ 3x + 3y ≤ 30 was declared infeasible")
        }
        let double = denseLP(rows: [[1, 1], [2, 2]], rl: [1, 4], ru: [10, 30], c: [1, 1], xl: [0, 0], xu: [9, 9])
        if let (pre, workspace) = Self.duplicateRun(double, options: Self.withDuplicateRows) {
            #expect(pre.rowOrigin == [0] && pre.reduced.rl == [2] && pre.reduced.ru == [10])
            #expect(workspace.rlRounding[0] == 0 && workspace.ruRounding[0] == 0)
        } else {
            Issue.record("1 ≤ x + y ≤ 10 with 4 ≤ 2x + 2y ≤ 30 was declared infeasible")
        }
    }

    /// PRE-14.2. On the 100 instances with six planted duplicate rows, with the rule
    /// named in `rules`: every planted duplicate is gone from the reduced problem.
    ///
    /// With P7 alone nothing else removes a row, and every one of the 600 is removed by a
    /// merge (the measurement before the build: 329 exact in every entry, 271 rounded
    /// multiples). Beside the rules of v0.1 and beside the default rules a planted row
    /// can leave by another rule (a row whose columns were all fixed is an empty row): it
    /// is counted and printed, not judged, and merged + otherwise is 600.
    ///
    /// Each merge is one firing and one row removed. The default rules hold the rule since
    /// PRE-14.6 and merge 587 rows on the 100 instances, as `all+P7`, the same set, does
    /// (measured 2026-12-14 with the order of §7.4, PRE-17.1: 13 planted rows leave by
    /// another rule before P7 runs in the pass; with P7 ahead of P2 it merged 601).
    @Test func plantedDuplicateRowsAreMerged() {
        for (name, options) in [("P7", Self.onlyDuplicateRows), ("v01+P7", Self.withDuplicateRows), ("all+P7", Self.allAndDuplicateRows)] {
            var planted = 0
            var merged = 0
            var goneOtherwise = 0
            var fired = 0
            var endsFromRemoved = 0
            for seed in UInt64(0)..<100 {
                let instance = Self.duplicateInstance(seed)
                guard let (pre, workspace) = Self.duplicateRun(instance.lp, options: options) else {
                    Issue.record("\(name), seed \(seed): a feasible problem was declared infeasible")
                    continue
                }
                let kept = Set(pre.rowOrigin)
                let steps = Self.merges(workspace.steps)
                let removedByAMerge = Set(steps.map { $0.removed })
                fired += steps.count
                endsFromRemoved += steps.filter { $0.lowerFromRemoved || $0.upperFromRemoved }.count
                #expect(pre.statistics.fired(.duplicateRows) == steps.count && removedByAMerge.count == steps.count, "\(name), seed \(seed)")
                #expect(pre.statistics.rowsRemoved == pre.removedRows, "\(name), seed \(seed)")
                #expect(steps.allSatisfy { !kept.contains(Int32($0.removed)) && $0.kept < $0.removed }, "\(name), seed \(seed)")
                for row in instance.plantedRows where row.kind == .duplicate {
                    planted += 1
                    #expect(!kept.contains(Int32(row.index)), "\(name), seed \(seed): planted row \(row.index) is still there")
                    if removedByAMerge.contains(row.index) {
                        merged += 1
                    } else if !kept.contains(Int32(row.index)) {
                        goneOtherwise += 1
                    }
                }
            }
            #expect(planted == 600, "\(name): \(planted) planted duplicates")
            #expect(merged + goneOtherwise == 600, "\(name): \(merged) merged, \(goneOtherwise) gone by another rule")
            if options == Self.onlyDuplicateRows {
                #expect(merged == 600 && goneOtherwise == 0, "\(name): \(merged) merged, \(goneOtherwise) gone by another rule")
            }
            print(
                "PRE-14.2 \(name): \(planted) planted duplicates, \(merged) removed by a merge, \(goneOtherwise) by another "
                    + "rule first; \(fired) merges in all, \(endsFromRemoved) of them with an end from the removed row")
        }
        var byDefault = 0
        for seed in UInt64(0)..<100 {
            byDefault += Presolve.run(Self.duplicateInstance(seed).lp).statistics.fired(.duplicateRows)
        }
        #expect(byDefault == 587, "the default rules merged \(byDefault) rows")
    }

    /// PRE-14.2. The pair of the closing review of PRE-13: `x1 + x2 ≤ 2000` and
    /// `x1 + (1 + 9e-11)·x2 ≤ 2000`, a pair of the detection with ratio 1 that is not a
    /// rounded multiple (the second residual is 9e-11, 4e5 rounding units). On [0, 2000]²
    /// E = 1.8e-7 is above the removal tolerance 1e-7: both rows stay. On [0, 1000]²
    /// E = 9e-8: merged until 2026-12-14, and left since, because the merge test asks for
    /// twice E within the tolerance (the ends a near multiple gives are moved out by E, and
    /// a point of the merged row is then within 2·E of the removed one:
    /// `DuplicateRowsCrossedEndsTests`). On [0, 500]² E = 4.5e-8: the second row is merged
    /// into the first.
    @Test func aNearMultipleIsMergedOnlyInsideItsBox() {
        let tau = Tolerances.default.primalFeasibility
        for (side, mergedExpected) in [(2000.0, false), (1000.0, false), (500.0, true)] {
            let lp = denseLP(
                rows: [[1, 1], [1, 1 + 9e-11]], rl: [-inf, -inf], ru: [2000, 2000], c: [1, 1], xl: [0, 0], xu: [side, side])
            let fresh = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Self.withDuplicateRows)
            let pairs = fresh.duplicateRowPairs()
            #expect(pairs.count == 1 && pairs.first?.ratio == 1, "side \(side): \(pairs)")
            guard let residuals = fresh.mergeResiduals(kept: 0, removed: 1, ratio: 1) else {
                Issue.record("side \(side): the pair cannot be judged")
                continue
            }
            #expect(!residuals.rounded && fresh.removalTolerance(row: 1) == tau, "side \(side): \(residuals)")
            #expect((2 * residuals.deviation <= tau) == mergedExpected, "side \(side): E = \(residuals.deviation)")
            #expect(abs(residuals.deviation - 9e-11 * side) <= 1e-15 * side, "side \(side): E = \(residuals.deviation)")
            let pre = Presolve.run(lp, options: Self.withDuplicateRows)
            #expect(pre.outcome == .reduced, "side \(side): \(pre.outcome)")
            #expect(pre.rowOrigin == (mergedExpected ? [0] : [0, 1]), "side \(side): rows \(pre.rowOrigin), E = \(residuals.deviation)")
            #expect(pre.statistics.fired(.duplicateRows) == (mergedExpected ? 1 : 0), "side \(side)")
            #expect(pre.reduced.ru.first == 2000 && pre.reduced.rl.first == -inf, "side \(side)")
        }
    }

    /// PRE-14.2. A gap alone proves nothing for a pair that is not exact. The near pair
    /// of the test above on [0, 1000]² (E = 9e-8, inside the removal tolerance), with the
    /// ranges `x1 + x2 ≤ 1000` and `x1 + (1 + 9e-11)·x2 ≥ 1000 + 1.0005e-4`: the ends
    /// cross by 1.0005e-4, beyond the verdict tolerance of the kept row (1e-7·1000 = 1e-4)
    /// and inside tolerance + E/|λ| = 1.0009e-4. The pair is left alone: not merged, not
    /// infeasible. Why: the point (0.9998e-4, 1000) is in the box, misses the kept row by
    /// less than that tolerance and satisfies the removed row (asserted). Since 2026-12-14
    /// the pair is left by the merge test already (twice E is 1.8e-7, above the removal
    /// tolerance); what the test asserts is unchanged.
    ///
    /// The same ranges on the exact pair (`x1 + x2` twice) have E = 0, and the run is
    /// infeasible.
    @Test func aNearMultipleWithAGapIsNotCalledInfeasible() {
        let lower = 1000 + 1.0005e-4
        let near = denseLP(
            rows: [[1, 1], [1, 1 + 9e-11]], rl: [-inf, lower], ru: [1000, inf], c: [1, 1], xl: [0, 0], xu: [1000, 1000])
        let fresh = PresolveWorkspace(near, tolerances: .default, mode: .full, options: Self.withDuplicateRows)
        let range = fresh.mergedRange(kept: 0, removed: 1, ratio: 1)
        let tolerance = fresh.rowMagnitudeTolerance(row: 0)
        let deviation = fresh.mergeResiduals(kept: 0, removed: 1, ratio: 1)?.deviation ?? .nan
        #expect(fresh.duplicateRowPairs().count == 1 && deviation <= fresh.removalTolerance(row: 1), "E = \(deviation)")
        #expect(range.gap > tolerance && range.gap <= tolerance + deviation, "gap \(range.gap), tolerance \(tolerance), E \(deviation)")
        let point = [0.9998e-4, 1000.0]
        #expect(point[0] + point[1] - 1000 < tolerance && point[0] + (1 + 9e-11) * point[1] >= lower)
        let pre = Presolve.run(near, options: Self.withDuplicateRows)
        #expect(pre.outcome == .reduced && pre.rowOrigin == [0, 1], "\(pre.outcome), rows \(pre.rowOrigin), gap \(range.gap)")
        #expect(pre.statistics.fired(.duplicateRows) == 0 && pre.reduced.ru == [1000, inf] && pre.reduced.rl == [-inf, lower])

        let exact = denseLP(
            rows: [[1, 1], [1, 1]], rl: [-inf, lower], ru: [1000, inf], c: [1, 1], xl: [0, 0], xu: [1000, 1000])
        let verdict = Presolve.run(exact, options: Self.withDuplicateRows)
        guard case .infeasible(let reason) = verdict.outcome else {
            Issue.record("the exact pair with the same gap: \(verdict.outcome)")
            return
        }
        #expect(reason.contains(exact.names.row(0)) && reason.contains(exact.names.row(1)), "\(reason)")
    }

    // MARK: - PRE-14.3: duplicate rows, the dual postsolve

    /// A pair by hand for the postsolve of P7: two rows over x, y in [0, 10], row 1 a
    /// multiple of row 0; the range of the merged row; the optimum of the reduced problem
    /// (one row) with its dual; and the duals of the two rows that must come back.
    private struct PairByHand {
        let name: String
        let lp: CompiledLP
        let merged: (lower: Double, upper: Double)
        let x: [Double]
        let dual: Double
        let duals: [Double]
    }

    /// The pairs by hand. `min x + 2y` over `x + y ≥ 3` has the optimum (3, 0) with the dual
    /// 1 (x is basic: 1 − 1 = 0; y rests on 0 with the reduced cost 2 − 1 = 1), objective 3.
    /// `min −x − 2y` over `x + y ≤ 5` has the optimum (0, 5) with the dual −2 (y is basic:
    /// −2 + 2 = 0; x rests on 0 with −1 + 2 = 1), objective −10.
    ///
    /// 0. Lower end from row 1, λ = 2: `x + y ≥ 1`, `2x + 2y ≥ 6`. y_1 = 1/2, on its lower
    ///    bound 6 (dual objective 0.5·6 = 3).
    /// 1. Lower end from row 1, λ = −2: `x + y ≥ 1`, `−2x − 2y ≤ −6`. y_1 = 1/(−2), on its
    ///    upper bound −6 (dual objective (−0.5)·(−6) = 3).
    /// 2. Upper end from row 1, λ = 2: `x + y ≤ 8`, `2x + 2y ≤ 10`. y_1 = −2/2, on its
    ///    upper bound 10 (dual objective −10).
    /// 3. Upper end from row 1, λ = −2: `x + y ≤ 8`, `−2x − 2y ≥ −10`. y_1 = −2/(−2), on
    ///    its lower bound −10 (dual objective −10).
    /// 4. No end from row 1: `x + y ≥ 3`, `2x + 2y ≥ 2`. y_0 = 1.
    /// 5. Row 1 supplies the end the dual does not lean on: `x + y ≥ 3`, `2x + 2y ≤ 16`,
    ///    merged [3, 8], the optimum on 3. y_0 = 1.
    private static let pairsByHand: [PairByHand] = {
        let up: [Double] = [1, 2]
        let down: [Double] = [-1, -2]
        let atThree: [Double] = [3, 0]
        let atFive: [Double] = [0, 5]
        var pairs: [PairByHand] = []
        func add(
            _ name: String, factor: Double, rl: [Double], ru: [Double], c: [Double], lower: Double, upper: Double,
            x: [Double], dual: Double, duals: [Double]
        ) {
            let rows: [[Double]] = [[1, 1], [factor, factor]]
            let lp = denseLP(rows: rows, rl: rl, ru: ru, c: c, xl: [0, 0], xu: [10, 10])
            pairs.append(PairByHand(name: name, lp: lp, merged: (lower, upper), x: x, dual: dual, duals: duals))
        }
        add("lower from row 1, λ = 2", factor: 2, rl: [1, 6], ru: [inf, inf], c: up, lower: 3, upper: inf, x: atThree, dual: 1, duals: [0, 0.5])
        add("lower from row 1, λ = −2", factor: -2, rl: [1, -inf], ru: [inf, -6], c: up, lower: 3, upper: inf, x: atThree, dual: 1, duals: [0, -0.5])
        add("upper from row 1, λ = 2", factor: 2, rl: [-inf, -inf], ru: [8, 10], c: down, lower: -inf, upper: 5, x: atFive, dual: -2, duals: [0, -1])
        add("upper from row 1, λ = −2", factor: -2, rl: [-inf, -10], ru: [8, inf], c: down, lower: -inf, upper: 5, x: atFive, dual: -2, duals: [0, 1])
        add("no end from row 1", factor: 2, rl: [3, 2], ru: [inf, inf], c: up, lower: 3, upper: inf, x: atThree, dual: 1, duals: [1, 0])
        add("the other end from row 1", factor: 2, rl: [3, -inf], ru: [inf, 16], c: up, lower: 3, upper: 8, x: atThree, dual: 1, duals: [1, 0])
        return pairs
    }()

    /// PRE-14.3. The dual of the merged row goes to the row that supplied the end it leans
    /// on: to the removed row, over the ratio, where that end was the removed row's, with
    /// λ > 0 and λ < 0 and at either end; to the kept row otherwise. On each pair by hand
    /// (`pairsByHand` has the arithmetic) the pair that comes back is optimal exactly
    /// and its dual objective is the optimum; a dual ray takes the same path; a dual of 0
    /// gives two zeros.
    ///
    /// On the 100 planted instances (P7 alone, beside v0.1, beside the default rules) the
    /// known pair goes through the presolve and comes back feasible and complementary to
    /// 1e-7. The dual of a merged row in the reduced problem is `y_kept + λ·y_removed` of
    /// the known duals (0 for a planted row; a pair among the base's own rows can carry
    /// one). Which row supplied an end is not asserted there. The brief's sentence that a
    /// planted duplicate never supplies an end is not what the merge finds: the count of
    /// merges with an end from the removed row is printed, with how many of them took a
    /// dual. For every merge: where the removed row has a dual, the kept row has 0 and
    /// the sign is the one the flag of that end allows.
    @Test func theDualGoesToTheRowThatSuppliedTheBound() {
        for pair in Self.pairsByHand {
            let lp = pair.lp
            guard let (pre, workspace) = Self.duplicateRun(lp, options: Self.withDuplicateRows) else {
                Issue.record("\(pair.name): declared infeasible")
                continue
            }
            #expect(pre.rowOrigin == [0] && Self.merges(workspace.steps).count == 1, "\(pair.name): rows \(pre.rowOrigin)")
            #expect(pre.reduced.rl == [pair.merged.lower] && pre.reduced.ru == [pair.merged.upper], "\(pair.name): [\(pre.reduced.rl), \(pre.reduced.ru)]")
            #expect(optimalityViolation(pre.reduced, x: pair.x, y: [pair.dual]) == 0, "\(pair.name): the reduced optimum")
            let x = pre.expandPrimal(pair.x)
            let y = pre.expandDual([pair.dual])
            #expect(x == pair.x && y == pair.duals, "\(pair.name): duals \(y), expected \(pair.duals)")
            #expect(optimalityViolation(lp, x: x, y: y) == 0, "\(pair.name): \(optimalityViolation(lp, x: x, y: y))")
            #expect(dualObjective(lp, y) == lp.internalObjective(at: x), "\(pair.name): dual objective \(dualObjective(lp, y))")
            #expect(pre.expandDual([pair.dual], objective: false) == pair.duals, "\(pair.name): as a ray")
            #expect(pre.expandDual([0]) == [0, 0], "\(pair.name): a dual of 0")
        }

        for (name, options) in [("P7", Self.onlyDuplicateRows), ("v01+P7", Self.withDuplicateRows), ("all+P7", Self.allAndDuplicateRows)] {
            var merges = 0
            var endsFromRemoved = 0
            var dualsOnRemoved = 0
            var worst = 0.0
            for seed in UInt64(0)..<100 {
                let planted = Self.duplicateInstance(seed)
                let lp = planted.lp
                guard let (pre, workspace) = Self.duplicateRun(lp, options: options) else {
                    Issue.record("\(name), seed \(seed): a feasible problem was declared infeasible")
                    continue
                }
                let steps = Self.merges(workspace.steps)
                // The known duals as duals of the reduced problem: a merged row carries
                // both rows' duals, in its own units; a side P2 relaxed carries none.
                var known = planted.dual
                for merge in steps {
                    known[merge.kept] += merge.ratio * known[merge.removed]
                    known[merge.removed] = 0
                }
                var reducedY = pre.rowOrigin.map { known[Int($0)] }
                for k in 0..<pre.reduced.m {
                    let onARelaxedSide = (reducedY[k] > 0 && pre.reduced.rl[k] == -inf) || (reducedY[k] < 0 && pre.reduced.ru[k] == inf)
                    if onARelaxedSide { reducedY[k] = 0 }
                }
                let reducedX = pre.reducePrimal(planted.primal)
                let reducedViolation = optimalityViolation(pre.reduced, x: reducedX, y: reducedY)
                #expect(reducedViolation <= 1e-7, "\(name), seed \(seed): the reduced pair misses by \(reducedViolation)")
                let x = pre.expandPrimal(reducedX)
                let y = pre.expandDual(reducedY)
                let violation = optimalityViolation(lp, x: x, y: y)
                worst = max(worst, violation)
                #expect(violation <= 1e-7, "\(name), seed \(seed): the postsolved pair misses by \(violation)")
                for merge in steps {
                    merges += 1
                    if merge.lowerFromRemoved || merge.upperFromRemoved { endsFromRemoved += 1 }
                    let dual = y[merge.removed]
                    guard dual != 0 else { continue }
                    dualsOnRemoved += 1
                    // In the kept row's units the dual has the sign of dual·λ.
                    let leansOnLower = dual * merge.ratio > 0
                    #expect(y[merge.kept] == 0, "\(name), seed \(seed), rows \(merge.kept), \(merge.removed): both have a dual")
                    #expect(leansOnLower ? merge.lowerFromRemoved : merge.upperFromRemoved, "\(name), seed \(seed), row \(merge.removed): dual \(dual)")
                }
            }
            // Beside every rule 13 planted rows leave by another rule before P7 runs in the
            // pass (the order of §7.4, PRE-17.1): 587 merges, measured 2026-12-14.
            #expect(merges >= (name == "all+P7" ? 587 : 600), "\(name): \(merges) merges")
            print(
                "PRE-14.3 \(name): \(merges) merges, \(endsFromRemoved) with an end from the removed row, \(dualsOnRemoved) "
                    + "removed rows with a dual; worst optimality violation of a postsolved pair \(worst)")
        }
    }

    // MARK: - PRE-14.4: duplicate rows, the basis postsolve

    /// PRE-14.4. Where the merged row's logical is nonbasic at an end the removed row
    /// supplied, the removed row's logical is the nonbasic one, at the bound that made the
    /// end (its other bound for λ < 0), and the kept row's logical is basic; otherwise the
    /// removed row's logical is basic and the kept row's keeps its status.
    ///
    /// On the six pairs by hand, from the optimal basis of the reduced problem (the
    /// structural that is not 0 basic, the logical at the end the dual leans on): the
    /// statuses expected, with and without duals; m basic columns; a basis (factored); the
    /// nonbasic logical's row on its bound at the optimum; and the way back
    /// (`reduceBasis`) gives the reduced basis.
    ///
    /// A merged row that is an equation with an end from each row (`1 ≤ x + y ≤ 5` and
    /// `10 ≤ 2x + 2y ≤ 20`, merged [5, 5]): the `.fixed` logical goes to the row the dual
    /// leans on; with a dual of 0 and without duals, to the kept row, at its own end.
    ///
    /// On the 100 instances, from the logicals and from a basis of columns: m basic
    /// columns, a basis whenever the reduced one is, and every nonbasic logical of a
    /// removed row at a bound that its row has. Counted and printed: the exchanges.
    @Test func duplicateRowsPostsolveTheBasis() {
        let expectedLogicals: [[BasisStatus]] = [
            [.basic, .atLower], [.basic, .atUpper], [.basic, .atUpper], [.basic, .atLower], [.atLower, .basic], [.atLower, .basic],
        ]
        for (index, pair) in Self.pairsByHand.enumerated() {
            let lp = pair.lp
            let pre = Presolve.run(lp, options: Self.withDuplicateRows)
            guard pre.outcome == .reduced, pre.rowOrigin == [0], pre.columnOrigin == [0, 1] else {
                Issue.record("\(pair.name): \(pre.outcome), rows \(pre.rowOrigin), columns \(pre.columnOrigin)")
                continue
            }
            let structurals: [BasisStatus] = pair.x.map { $0 != 0 ? .basic : .atLower }
            let reducedStatus = structurals + [pair.dual > 0 ? BasisStatus.atLower : .atUpper]
            let reduced = Basis(status: reducedStatus, basic: [Int32(pair.x[0] != 0 ? 0 : 1)])
            let expected = structurals + expectedLogicals[index]
            for (form, expanded) in [("no duals", pre.expandBasis(reduced)), ("duals", pre.expandBasis(reduced, duals: [pair.dual]))] {
                #expect(expanded.status == expected, "\(pair.name), \(form): \(expanded.status)")
                #expect(basicCount(expanded) == lp.m && isFactorable(expanded, of: lp), "\(pair.name), \(form)")
                #expect(pre.reduceBasis(expanded) == reduced, "\(pair.name), \(form): back \(pre.reduceBasis(expanded).status)")
            }
            // The nonbasic logical's row is on that bound at the optimum.
            let activity = lp.a.multiply(pair.x)
            for i in 0..<2 {
                switch expectedLogicals[index][i] {
                case .atLower: #expect(activity[i] == lp.rl[i], "\(pair.name), row \(i): \(activity[i])")
                case .atUpper: #expect(activity[i] == lp.ru[i], "\(pair.name), row \(i): \(activity[i])")
                default: break
                }
            }
        }

        // An equation with an end from each row.
        for (c, x, dual, withDuals) in [
            ([1.0, 2.0], [5.0, 0.0], 1.0, [BasisStatus.basic, .atLower, .basic, .atLower]),
            ([-1.0, -2.0], [0.0, 5.0], -2.0, [BasisStatus.atLower, .basic, .atUpper, .basic]),
        ] {
            let lp = denseLP(rows: [[1, 1], [2, 2]], rl: [1, 10], ru: [5, 20], c: c, xl: [0, 0], xu: [10, 10])
            let pre = Presolve.run(lp, options: Self.withDuplicateRows)
            #expect(pre.rowOrigin == [0] && pre.reduced.rl == [5] && pre.reduced.ru == [5], "[\(pre.reduced.rl), \(pre.reduced.ru)]")
            guard pre.rowOrigin == [0], pre.columnOrigin == [0, 1] else { continue }
            #expect(optimalityViolation(pre.reduced, x: x, y: [dual]) == 0 && optimalityViolation(lp, x: x, y: pre.expandDual([dual])) == 0)
            let structurals: [BasisStatus] = x.map { $0 != 0 ? .basic : .atLower }
            let reduced = Basis(status: structurals + [.fixed], basic: [Int32(x[0] != 0 ? 0 : 1)])
            let byDual = pre.expandBasis(reduced, duals: [dual])
            #expect(byDual.status == withDuals && isFactorable(byDual, of: lp), "dual \(dual): \(byDual.status)")
            let without = pre.expandBasis(reduced)
            #expect(without.status == structurals + [.atUpper, .basic] && isFactorable(without, of: lp), "no duals: \(without.status)")
            #expect(pre.expandBasis(reduced, duals: [0]) == without, "a dual of 0")
        }

        for (name, options) in [("P7", Self.onlyDuplicateRows), ("v01+P7", Self.withDuplicateRows), ("all+P7", Self.allAndDuplicateRows)] {
            var bases = 0
            var exchanges = 0
            var backAsItWas = 0
            for seed in UInt64(0)..<100 {
                let lp = Self.duplicateInstance(seed).lp
                guard let (pre, workspace) = Self.duplicateRun(lp, options: options) else {
                    Issue.record("\(name), seed \(seed): a feasible problem was declared infeasible")
                    continue
                }
                let steps = Self.merges(workspace.steps)
                for (form, reduced) in [("logicals", Basis.allLogical(for: pre.reduced)), ("columns", Self.basisOfColumns(for: pre.reduced))] {
                    let label = "\(name), seed \(seed), \(form)"
                    let expanded = pre.expandBasis(reduced)
                    bases += 1
                    #expect(expanded.status.count == lp.n + lp.m && basicCount(expanded) == lp.m, "\(label): \(basicCount(expanded)) basic")
                    #expect(Set(expanded.basic).count == lp.m, "\(label)")
                    #expect(isFactorable(expanded, of: lp) == isFactorable(reduced, of: pre.reduced), "\(label)")
                    for merge in steps {
                        let logical = expanded.status[lp.n + merge.removed]
                        guard logical != .basic else { continue }
                        exchanges += 1
                        #expect(expanded.status[lp.n + merge.kept] == .basic, "\(label), rows \(merge.kept), \(merge.removed)")
                        #expect(merge.lowerFromRemoved || merge.upperFromRemoved, "\(label), row \(merge.removed)")
                        switch logical {
                        case .atLower: #expect(lp.rl[merge.removed].isFinite, "\(label), row \(merge.removed)")
                        case .atUpper: #expect(lp.ru[merge.removed].isFinite, "\(label), row \(merge.removed)")
                        case .fixed: #expect(lp.rl[merge.removed] == lp.ru[merge.removed], "\(label), row \(merge.removed)")
                        default: Issue.record("\(label), row \(merge.removed): \(logical)")
                        }
                    }
                    if pre.reduceBasis(expanded) == reduced { backAsItWas += 1 }
                }
            }
            #expect(bases == 200, "\(name): \(bases) bases")
            print("PRE-14.4 \(name): \(bases) bases expanded, \(exchanges) removed rows with a nonbasic logical, \(backAsItWas) bases reduce to what they came from")
        }
    }

    // MARK: - PRE-14.5: several duplicates of one row

    /// PRE-14.5. Three copies of one row leave one, with the intersection of the three
    /// ranges, and each merge is counted:
    ///
    ///     row 0:    x +  y  in [1, 10]
    ///     row 1:   2x + 2y  in [4, 12]     that is x + y in [2, 6]
    ///     row 2:   −x −  y  in [−7, −3]    that is x + y in [3, 7]
    ///
    /// Row 1 is merged first: [2, 6], both ends from it. Then row 2 against that: [3, 6],
    /// the lower end from row 2 (its upper bound −3), the upper end not from it (it is
    /// still row 1's). Two firings, two rows removed.
    ///
    /// The postsolve undoes the second merge first. `min x + 2y` has the optimum (3, 0)
    /// with the dual 1, on the lower end: it goes to row 2 as 1/(−1), on its upper bound,
    /// and rows 0 and 1 get 0. `min −x − 2y` has the optimum (0, 6) with the dual −2, on
    /// the upper end: the second merge leaves it on the kept row, the first hands it to
    /// row 1 as −2/2, on its upper bound 12. The basis follows: the logical of the row
    /// with the dual nonbasic at that bound, the other two basic.
    ///
    /// On the 100 instances (P7 alone): how many kept rows took more than one row, and
    /// how many removed rows supplied an end, counted and asserted. No kept row there
    /// takes two: the instances do not exercise the chain, the three rows above do.
    @Test func threeCopiesOfARowLeaveOne() {
        let rows: [[Double]] = [[1, 1], [2, 2], [-1, -1]]
        let cases: [(c: [Double], x: [Double], dual: Double, duals: [Double], logicals: [BasisStatus])] = [
            ([1, 2], [3, 0], 1, [0, 0, -1], [.basic, .basic, .atUpper]),
            ([-1, -2], [0, 6], -2, [0, -1, 0], [.basic, .atUpper, .basic]),
        ]
        for (c, x, dual, duals, logicals) in cases {
            let lp = denseLP(rows: rows, rl: [1, 4, -7], ru: [10, 12, -3], c: c, xl: [0, 0], xu: [10, 10])
            guard let (pre, workspace) = Self.duplicateRun(lp, options: Self.withDuplicateRows) else {
                Issue.record("three copies of a row were declared infeasible")
                continue
            }
            #expect(pre.rowOrigin == [0] && pre.reduced.rl == [3] && pre.reduced.ru == [6], "rows \(pre.rowOrigin): [\(pre.reduced.rl), \(pre.reduced.ru)]")
            #expect(pre.statistics.fired(.duplicateRows) == 2 && pre.statistics.rowsRemoved == 2, "\(pre.statistics.fired(.duplicateRows)) firings")
            let merged = Self.merges(workspace.steps)
            #expect(merged.count == 2, "\(merged)")
            if merged.count == 2 {
                #expect(merged[0].kept == 0 && merged[0].removed == 1 && merged[0].ratio == 2, "\(merged[0])")
                #expect(merged[0].lowerFromRemoved && merged[0].upperFromRemoved, "\(merged[0])")
                #expect(merged[1].kept == 0 && merged[1].removed == 2 && merged[1].ratio == -1, "\(merged[1])")
                #expect(merged[1].lowerFromRemoved && !merged[1].upperFromRemoved, "\(merged[1])")
            }
            guard pre.rowOrigin == [0], pre.columnOrigin == [0, 1] else { continue }
            #expect(optimalityViolation(pre.reduced, x: x, y: [dual]) == 0, "dual \(dual): the reduced optimum")
            let y = pre.expandDual([dual])
            #expect(y == duals, "dual \(dual): \(y)")
            #expect(pre.expandDual([dual], objective: false) == duals, "dual \(dual): as a ray")
            #expect(optimalityViolation(lp, x: x, y: y) == 0 && dualObjective(lp, y) == lp.internalObjective(at: x), "dual \(dual): \(dualObjective(lp, y))")
            let structurals: [BasisStatus] = x.map { $0 != 0 ? .basic : .atLower }
            let reduced = Basis(status: structurals + [dual > 0 ? .atLower : .atUpper], basic: [Int32(x[0] != 0 ? 0 : 1)])
            for (form, expanded) in [("no duals", pre.expandBasis(reduced)), ("duals", pre.expandBasis(reduced, duals: [dual]))] {
                #expect(expanded.status == structurals + logicals, "dual \(dual), \(form): \(expanded.status)")
                #expect(basicCount(expanded) == 3 && isFactorable(expanded, of: lp), "dual \(dual), \(form)")
                #expect(pre.reduceBasis(expanded) == reduced, "dual \(dual), \(form): back \(pre.reduceBasis(expanded).status)")
            }
        }

        // The planted instances: a kept row with more than one merge, and whether a planted
        // duplicate supplies an end (the brief has it, from before the build, that none
        // does; the merge finds 15 that do).
        var groups = 0
        var largest = 0
        var merges = 0
        var endsFromPlanted = 0
        var endsFromOthers = 0
        for seed in UInt64(0)..<100 {
            let instance = Self.duplicateInstance(seed)
            guard let (pre, workspace) = Self.duplicateRun(instance.lp, options: Self.onlyDuplicateRows) else {
                Issue.record("seed \(seed): a feasible problem was declared infeasible")
                continue
            }
            let steps = Self.merges(workspace.steps)
            let planted = Set(instance.plantedRows.filter { $0.kind == .duplicate }.map { $0.index })
            var taken: [Int: Int] = [:]
            for merge in steps {
                merges += 1
                taken[merge.kept, default: 0] += 1
                // A row that took others is never removed itself: merges do not chain.
                #expect(!steps.contains { $0.removed == merge.kept }, "seed \(seed): row \(merge.kept) kept and removed")
                if merge.lowerFromRemoved || merge.upperFromRemoved {
                    if planted.contains(merge.removed) { endsFromPlanted += 1 } else { endsFromOthers += 1 }
                }
            }
            groups += taken.values.filter { $0 > 1 }.count
            largest = max(largest, taken.values.max() ?? 0)
            #expect(pre.statistics.fired(.duplicateRows) == steps.count && pre.removedRows == steps.count, "seed \(seed)")
        }
        print(
            "PRE-14.5: \(merges) merges on the 100 instances; \(groups) kept rows took more than one row, the most \(largest); "
                + "an end from the removed row in \(endsFromPlanted) planted duplicates and \(endsFromOthers) other rows")
        // As measured when the step was built: 600 planted duplicates and one pair among a
        // base's own rows; no kept row takes two rows, so the chain of this step is
        // covered by the three rows above only; 15 planted duplicates supply an end.
        #expect(merges == 601, "\(merges) merges")
        #expect(groups == 0 && largest == 1, "\(groups) kept rows took more than one row, the most \(largest)")
        #expect(endsFromPlanted == 15 && endsFromOthers == 1, "\(endsFromPlanted) planted, \(endsFromOthers) other merges with an end from the removed row")
    }

    // MARK: - PRE-15.1: duplicate columns, the key and the ratio of two columns

    /// The column of PRE-15.1: five entries in seven rows, two of them decimals that are
    /// not doubles.
    private static let proportionalColumnBase: [(row: Int, value: Double)] = [
        (0, 3), (2, -1.5), (3, 0.7), (5, 11), (6, 0.1),
    ]

    /// Six columns in seven rows, each product computed in doubles, as a planted column is:
    ///
    ///     0, 1, 2   the column above and its multiples by 2 and −7
    ///     3         its multiple by 3, an integer column
    ///     4         the column itself with one more entry, 5 in row 1
    ///     5         one entry, in row 4, where no other column has one
    private static func proportionalColumns() -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (column, factor) in [1.0, 2.0, -7.0, 3.0].enumerated() {
            for entry in proportionalColumnBase { entries.append((entry.row, column, factor * entry.value)) }
        }
        for entry in proportionalColumnBase { entries.append((entry.row, 4, entry.value)) }
        entries.append((1, 4, 5))
        entries.append((4, 5, 1))
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: 7, cols: 6, entries), c: [Double](repeating: 0, count: 6),
            xl: [Double](repeating: 0, count: 6), xu: [Double](repeating: inf, count: 6),
            rl: [Double](repeating: -inf, count: 7), ru: [Double](repeating: inf, count: 7), integerColumns: [3])
    }

    /// PRE-15.1. A column and its multiples by 2 and −7 share a key, and
    /// `columnsAreProportional(j, k)` returns λ with a_k = λ·a_j to 1e-10 relative, the
    /// reciprocal the other way round; an integer column has no key and is proportional
    /// to nothing, in both argument places (the same column as a continuous one has the
    /// key and the factor 3: it is the integrality that refuses it).
    ///
    /// What an active entry is: an entry in a row that was removed is not one (column 4 is
    /// the base column once row 1 is gone), nor is a stored zero; a column without an
    /// active entry has the key of the empty list and is proportional to nothing, itself
    /// included; `columnActive` is not read.
    ///
    /// Not asserted: that every column and its multiple share a key. They do not (the
    /// pinned pair of PRE-13.2 as columns; the session files that test).
    @Test func proportionalColumnsShareAKey() {
        let lp = Self.proportionalColumns()
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full)
        let keys = (0..<3).map { workspace.columnKey(column: $0) }
        #expect(keys[0] != nil, "a continuous column has a key")
        #expect(keys[1] == keys[0] && keys[2] == keys[0], "the column and its multiples by 2 and -7: keys \(keys)")
        var worst = 0.0
        for (j, k, factor) in [(0, 1, 2.0), (0, 2, -7.0), (1, 2, -3.5), (0, 0, 1.0)] {
            guard let ratio = workspace.columnsAreProportional(j, k), let inverse = workspace.columnsAreProportional(k, j)
            else {
                Issue.record("columns \(j) and \(k), factor \(factor): not proportional")
                continue
            }
            let distance = abs(ratio - factor) / abs(factor)
            let back = abs(inverse - 1 / factor) * abs(factor)
            worst = max(worst, distance, back)
            #expect(distance <= 1e-10, "columns \(j), \(k): ratio \(ratio), \(distance) from \(factor)")
            #expect(back <= 1e-10, "columns \(k), \(j): ratio \(inverse), \(back) from \(1 / factor)")
        }

        // The integer column: no key, proportional to nothing in either place, itself included.
        #expect(workspace.columnKey(column: 3) == nil, "an integer column has the key \(String(describing: workspace.columnKey(column: 3)))")
        for j in 0..<6 {
            let (one, other) = (workspace.columnsAreProportional(3, j), workspace.columnsAreProportional(j, 3))
            #expect(one == nil && other == nil, "integer column 3 and column \(j): \(String(describing: one)), \(String(describing: other))")
        }
        // The same column, continuous: the key of its multiples and the factor 3.
        let continuous = CompiledLP(a: lp.a, c: lp.c, xl: lp.xl, xu: lp.xu, rl: lp.rl, ru: lp.ru)
        let control = PresolveWorkspace(continuous, tolerances: .default, mode: .full)
        #expect(control.columnKey(column: 3) == keys[0], "column 3 as a continuous column")
        let third = control.columnsAreProportional(0, 3)
        #expect(third.map { abs($0 - 3) <= 3e-10 } == true, "column 3 as a continuous column: ratio \(String(describing: third))")

        // Other rows: another key, no ratio. With row 1 removed the entry there is no entry.
        #expect(workspace.columnKey(column: 4) != keys[0] && workspace.columnsAreProportional(0, 4) == nil)
        #expect(workspace.columnKey(column: 5) != keys[0] && workspace.columnsAreProportional(0, 5) == nil)
        workspace.rowActive[1] = false
        workspace.columnCount[4] -= 1
        #expect(workspace.columnKey(column: 4) == keys[0], "column 4 without row 1 is column 0")
        #expect(workspace.columnsAreProportional(0, 4) == 1 && workspace.columnsAreProportional(4, 2) == -7)

        // A column without an active entry: the key of no entries, and proportional to nothing.
        workspace.rowActive[4] = false
        workspace.columnCount[5] -= 1
        #expect(workspace.normalizedColumn(column: 5).columns.isEmpty && workspace.normalizedColumn(column: 5).divisor == 0)
        #expect(workspace.columnKey(column: 5) == PresolveWorkspace.key(of: ([], [], 0)))
        #expect(workspace.columnsAreProportional(5, 5) == nil && workspace.columnsAreProportional(0, 5) == nil)
        #expect(workspace.columnsAreProportional(5, 0) == nil)

        // `columnActive` is not read: a column that left still answers.
        workspace.deactivate(column: 1)
        #expect(workspace.columnKey(column: 1) == keys[0] && workspace.columnsAreProportional(0, 1) == 2)

        // A stored zero is no entry: (1, ·, 2) and (2, 0 stored, 4) are multiples, factor 2.
        let stored = CompiledLP(
            a: SparseCSC(rows: 3, cols: 2, colStart: [0, 2, 5], rowIndex: [0, 2, 0, 1, 2], values: [1, 2, 2, 0, 4]),
            c: [0, 0], xl: [0, 0], xu: [inf, inf], rl: [-inf, -inf, -inf], ru: [inf, inf, inf])
        let zeros = PresolveWorkspace(stored, tolerances: .default, mode: .full)
        #expect(zeros.normalizedColumn(column: 1).columns == [0, 2], "the rows of column 1: \(zeros.normalizedColumn(column: 1).columns)")
        #expect(zeros.columnKey(column: 0) == zeros.columnKey(column: 1) && zeros.columnsAreProportional(0, 1) == 2)
        print("PRE-15.1: worst relative distance of a ratio from its factor: \(worst)")
    }

    // MARK: - PRE-15.2: duplicate columns, every pair

    /// Instance `seed` of the 100 with planted duplicate columns: the planting base with
    /// six columns asked for, of the kinds `.duplicateProportional` (λ times a column of the
    /// base with λ times its cost) and `.duplicateDominated` (λ times a column, at a higher
    /// cost), λ one of 2, 0.5, 3. `plantedColumns` can hold fewer than six.
    private static func duplicateColumnInstance(_ seed: UInt64) -> PlantedInstance {
        InstanceGenerator.planted(
            plantingBase(seed), columns: 6, seed: seed, kinds: [.duplicateProportional, .duplicateDominated])
    }

    /// PRE-15.2. On the 100 planted instances, on a fresh workspace, every planted column
    /// of the kinds `.duplicateProportional` and `.duplicateDominated` is the `removed` of
    /// a pair whose `kept` is its source and whose ratio is the planted factor to 1e-10
    /// relative. "Every planted duplicate is found", not "only the planted ones": the
    /// pairs among columns that were not planted are counted and printed, not judged. Not
    /// on nothing: the planted duplicates of each kind are counted from `plantedColumns`
    /// and both counts are positive.
    ///
    /// Of every result: `removed` ascending, `kept < removed`, no column removed twice, no
    /// kept column removed, and the same pairs on a second call.
    ///
    /// By hand, on the columns of PRE-15.1: columns 1 and 2 are paired with column 0 (2 and
    /// −7), the integer column 3 with nothing; with column 0 not active, column 2 with
    /// column 1 (−3.5); with row 1 removed, column 4 with column 0 (1). And the order
    /// decides where the relation is not transitive: of A = (1, 1), B = (1, 1 + 9e-11),
    /// C = (1, 1 + 1.8e-10), B is paired with A and C, a multiple of B and not of A, is kept.
    @Test func everyPlantedDuplicateColumnIsFound() {
        var planted: [PlantedColumnKind: Int] = [:]
        var found = 0
        var ownPairs = 0
        var worst = 0.0
        for seed in UInt64(0)..<100 {
            let instance = Self.duplicateColumnInstance(seed)
            let workspace = PresolveWorkspace(instance.lp, tolerances: .default, mode: .full)
            let pairs = workspace.duplicateColumnPairs()
            var byRemoved: [Int: (kept: Int, ratio: Double)] = [:]
            for pair in pairs { byRemoved[pair.removed] = (pair.kept, pair.ratio) }
            let removed = pairs.map { $0.removed }
            #expect(removed == removed.sorted() && byRemoved.count == pairs.count, "seed \(seed): \(removed)")
            #expect(pairs.allSatisfy { $0.kept < $0.removed && byRemoved[$0.kept] == nil }, "seed \(seed)")
            let again = workspace.duplicateColumnPairs()
            #expect(
                again.map { $0.kept } == pairs.map { $0.kept } && again.map { $0.removed } == removed
                    && again.map { $0.ratio } == pairs.map { $0.ratio }, "seed \(seed): a second call")
            let plantedIndices = Set(instance.plantedColumns.map { $0.index })
            ownPairs += pairs.filter { !plantedIndices.contains($0.removed) }.count

            for column in instance.plantedColumns
            where column.kind == .duplicateProportional || column.kind == .duplicateDominated {
                planted[column.kind, default: 0] += 1
                guard let source = column.source, let factor = column.factor else {
                    Issue.record("seed \(seed), column \(column.index): a planted duplicate without a source or a factor")
                    continue
                }
                guard let pair = byRemoved[column.index] else {
                    Issue.record("seed \(seed), column \(column.index): not paired (source \(source), factor \(factor))")
                    continue
                }
                let distance = abs(pair.ratio - factor) / abs(factor)
                worst = max(worst, distance)
                #expect(pair.kept == source, "seed \(seed), column \(column.index): paired with \(pair.kept), not with \(source)")
                #expect(distance <= 1e-10, "seed \(seed), column \(column.index): ratio \(pair.ratio), \(distance) from \(factor)")
                if pair.kept == source && distance <= 1e-10 { found += 1 }
            }
        }
        let proportional = planted[.duplicateProportional, default: 0]
        let dominated = planted[.duplicateDominated, default: 0]
        #expect(proportional > 0, "\(proportional) planted proportional duplicates on the 100 instances")
        #expect(dominated > 0, "\(dominated) planted dominated duplicates on the 100 instances")
        #expect(found == proportional + dominated, "\(found) of \(proportional + dominated) planted duplicates found")
        print(
            "PRE-15.2: \(found) of \(proportional + dominated) planted duplicate columns found (\(proportional) "
                + "proportional, \(dominated) dominated, of 600 asked for); \(ownPairs) pairs among columns that were "
                + "not planted; worst relative distance of the ratio from the planted factor: \(worst)")

        // By hand.
        var columns = PresolveWorkspace(Self.proportionalColumns(), tolerances: .default, mode: .full)
        let all = columns.duplicateColumnPairs()
        #expect(all.map { $0.kept } == [0, 0] && all.map { $0.removed } == [1, 2], "\(all)")
        #expect(all.map { $0.ratio } == [2, -7], "\(all)")
        columns.rowActive[1] = false
        for j in 0..<6 where j == 4 { columns.columnCount[j] -= 1 }
        let withoutRow = columns.duplicateColumnPairs()
        #expect(withoutRow.map { $0.kept } == [0, 0, 0] && withoutRow.map { $0.removed } == [1, 2, 4], "\(withoutRow)")
        #expect(withoutRow.last?.ratio == 1, "\(withoutRow)")
        columns.deactivate(column: 0)
        let withoutFirst = columns.duplicateColumnPairs()
        #expect(withoutFirst.map { $0.kept } == [1, 1] && withoutFirst.map { $0.removed } == [2, 4], "\(withoutFirst)")
        #expect(withoutFirst.map { $0.ratio } == [-3.5, 0.5], "\(withoutFirst)")

        // Not transitive: the order decides. As columns of two rows.
        let near = denseLP(
            rows: [[1, 1, 1], [1, 1 + 9e-11, 1 + 1.8e-10]], rl: [-inf, -inf], ru: [inf, inf], c: [0, 0, 0],
            xl: [0, 0, 0], xu: [inf, inf, inf])
        let nearPairs = PresolveWorkspace(near, tolerances: .default, mode: .full).duplicateColumnPairs()
        #expect(nearPairs.map { $0.kept } == [0] && nearPairs.map { $0.removed } == [1], "\(nearPairs)")
    }

    // MARK: - PRE-15.3: duplicate columns, the costs of a pair

    /// A fresh workspace on two columns in two rows, `(1, 3)` and `ratio` times that, with
    /// the costs `costs`, both columns in [0, +∞), the rows free; and the one pair the
    /// detection finds there (`nil`, with an issue recorded, when it finds another list).
    private static func costPair(
        ratio: Double, costs: (Double, Double)
    ) -> (workspace: PresolveWorkspace, pair: (kept: Int, removed: Int, ratio: Double))? {
        let lp = denseLP(
            rows: [[1, ratio], [3, 3 * ratio]], rl: [-inf, -inf], ru: [inf, inf], c: [costs.0, costs.1],
            xl: [0, 0], xu: [inf, inf])
        let workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full)
        let pairs = workspace.duplicateColumnPairs()
        guard pairs.count == 1, pairs[0].kept == 0, pairs[0].removed == 1, pairs[0].ratio == ratio else {
            Issue.record("ratio \(ratio): the detection returns \(pairs)")
            return nil
        }
        return (workspace, pairs[0])
    }

    /// The class of the pair of `costPair(ratio:costs:)`.
    private static func costClass(ratio: Double, costs: (Double, Double)) -> PresolveWorkspace.DuplicateColumnClass? {
        guard let (workspace, pair) = costPair(ratio: ratio, costs: costs) else { return nil }
        return workspace.classify(pair: pair)
    }

    /// PRE-15.3. Four hand-built pairs, j = column 0 the kept column, k = column 1, a unit
    /// of z = x_j + λ·x_k costing c_j by column j and c_k/λ by column k:
    ///
    ///     λ = 2    c = (3, 6)     6/2 = 3            proportional
    ///     λ = 2    c = (3, 7)     7/2 = 3.5 > 3      j cheaper
    ///     λ = 2    c = (3, 5)     5/2 = 2.5 < 3      k cheaper
    ///     λ = −2   c = (3, −5)    −5/−2 = 2.5 < 3    k cheaper
    ///
    /// and for λ < 0 the other two answers: c = (3, −7), 3.5 > 3, j cheaper; c = (3, −6),
    /// proportional. Costs of 0: (0, 0) proportional; (0, 1) j cheaper; (1, 0) k cheaper.
    @Test func duplicatePairsAreClassified() {
        typealias Class = PresolveWorkspace.DuplicateColumnClass
        let cases: [(ratio: Double, costs: (Double, Double), expected: Class, name: String)] = [
            (2, (3, 6), .proportional, "proportional"),
            (2, (3, 7), .dominated(cheaper: 0), "j cheaper"),
            (2, (3, 5), .dominated(cheaper: 1), "k cheaper"),
            (-2, (3, -5), .dominated(cheaper: 1), "a negative ratio, k cheaper"),
            (-2, (3, -7), .dominated(cheaper: 0), "a negative ratio, j cheaper"),
            (-2, (3, -6), .proportional, "a negative ratio, proportional"),
            (0.5, (-4, -2), .proportional, "negative costs, proportional"),
            (0.5, (-4, -3), .dominated(cheaper: 1), "negative costs: -3/0.5 = -6 < -4, k cheaper"),
            (2, (0, 0), .proportional, "no costs"),
            (2, (0, 1), .dominated(cheaper: 0), "only k costs"),
            (2, (1, 0), .dominated(cheaper: 1), "only j costs"),
        ]
        for entry in cases {
            let found = Self.costClass(ratio: entry.ratio, costs: entry.costs)
            #expect(
                found == entry.expected,
                "\(entry.name): ratio \(entry.ratio), costs \(entry.costs): \(String(describing: found))")
        }
        #expect(PresolveWorkspace.duplicateCostTolerance == 1e-10)
    }

    /// The 1e-10 of `classify(pair:)`, held from both sides and on both sides of λ·c_j:
    /// with λ = 2 and c_j = 1 (p = 2), a cost c_k that is 5e-11 relative away from p is
    /// proportional and one that is 2e-10 relative away is dominated, above p (j cheaper)
    /// and below it (k cheaper); the same with λ = −2 (p = −2), where the names swap.
    @Test func theCostToleranceOfDuplicateColumnsIsHeldFromBothSides() {
        typealias Class = PresolveWorkspace.DuplicateColumnClass
        for ratio in [2.0, -2.0] {
            let p = ratio * 1
            for (factor, inside) in [(1 + 5e-11, true), (1 - 5e-11, true), (1 + 2e-10, false), (1 - 2e-10, false)] {
                let cost = p * factor
                let gap = abs(cost - p) / max(abs(cost), abs(p))
                let found = Self.costClass(ratio: ratio, costs: (1, cost))
                // Outside the band: c_k/λ = factor, against c_j = 1.
                let expected: Class = inside ? .proportional : .dominated(cheaper: factor < 1 ? 1 : 0)
                #expect(
                    found == expected,
                    "ratio \(ratio), c_k = \(cost), a relative gap of \(gap): \(String(describing: found)), not \(expected)")
            }
        }
    }

    /// What `classify(pair:)` reads and what it refuses: the working costs (a cost written
    /// into the workspace changes the class, the problem's cost does not hold it back);
    /// a cost that is not finite and a product `λ·c_j` that overflows give no class.
    @Test func theClassOfAPairReadsTheWorkingCostsAndRefusesWhatIsNotFinite() {
        guard let built = Self.costPair(ratio: 2, costs: (3, 6)) else { return }
        var workspace = built.workspace
        let pair = built.pair
        #expect(workspace.classify(pair: pair) == .proportional)
        workspace.c[1] = 7
        #expect(workspace.classify(pair: pair) == .dominated(cheaper: 0), "c_k = 7 in the workspace, 6 in the problem")
        workspace.c[0] = 4
        #expect(workspace.classify(pair: pair) == .dominated(cheaper: 1), "c = (4, 7) in the workspace")
        for (costs, name) in [
            ((Double.infinity, 1.0), "c_j infinite"), ((1.0, -Double.infinity), "c_k infinite"), ((Double.nan, 1.0), "c_j NaN"),
            ((1.0, Double.nan), "c_k NaN"), ((1e308, 1.0), "the product overflows"),
        ] {
            workspace.c[0] = costs.0
            workspace.c[1] = costs.1
            let found = workspace.classify(pair: pair)
            #expect(found == nil, "\(name): \(String(describing: found))")
        }
    }

    /// Which column is called the cheaper, and what that depends on (statement 7(iv) of
    /// `DuplicateColumns.lean`). The pair read the other way round is (kept k, removed j,
    /// ratio 1/λ). For λ > 0 both readings name the same column; for λ < 0 each names its
    /// own removed column.
    @Test func forANegativeRatioTheCheaperColumnDependsOnWhichIsKept() {
        guard let (positive, pair) = Self.costPair(ratio: 2, costs: (3, 5)) else { return }
        #expect(positive.classify(pair: pair) == .dominated(cheaper: 1))
        #expect(positive.classify(pair: (kept: 1, removed: 0, ratio: 0.5)) == .dominated(cheaper: 1))
        guard let (negative, other) = Self.costPair(ratio: -2, costs: (3, -5)) else { return }
        #expect(negative.classify(pair: other) == .dominated(cheaper: 1))
        #expect(negative.classify(pair: (kept: 1, removed: 0, ratio: -0.5)) == .dominated(cheaper: 0))
    }

    // MARK: - PRE-15.4: duplicate columns, the domination

    /// Rule P8 alone (and P1's test, which any rule beyond v0.1 switches on).
    private static let onlyDuplicateColumns = Presolve.Options(rules: [.duplicateColumns])
    /// The rules of v0.1 and P8.
    private static let withDuplicateColumns = Presolve.Options(
        rules: Presolve.Options.Rules.v01.union([.duplicateColumns]))

    /// The `.dominatedColumn` steps among `steps`, in the order they were recorded.
    private static func dominations(_ steps: [Presolve.Step]) -> [(column: Int, value: Double, atUpper: Bool)] {
        steps.compactMap { step -> (column: Int, value: Double, atUpper: Bool)? in
            if case .dominatedColumn(let column, let value, let atUpper) = step { return (column, value, atUpper) }
            return nil
        }
    }

    /// PRE-15.4. On the 100 planted instances of PRE-15.2, with explicit rules (P8 alone,
    /// and the rules of v0.1 with P8), every planted column k of kind `.duplicateDominated`
    /// is removed at 0: one step `.dominatedColumn(column: k, value: 0, atUpper: false)`
    /// and `removedValue[k] == 0` (the copy costs more than its multiple of the source,
    /// the source has no upper bound, the copy's lower bound is 0: the third row of the
    /// table). With P8 alone no `.duplicateProportional` column and no source is removed,
    /// every removed column is one firing of P8 and no row goes.
    ///
    /// Printed and asserted: how the planted pairs pass the residual test on a fresh
    /// workspace: as exact multiples (no residual), as rounded multiples, or through the
    /// range of the fixed column (the exact arithmetic expects none through the range:
    /// the copies are `fl(λ·a)` with λ of 2, 0.5 and 3).
    @Test func plantedDominatedDuplicatesAreFixed() {
        var planted = 0
        var exact = 0
        var rounded = 0
        var throughRange = 0
        var worstUnits = 0.0
        for seed in UInt64(0)..<100 {
            let instance = Self.duplicateColumnInstance(seed)
            let lp = instance.lp
            let dominated = instance.plantedColumns.filter { $0.kind == .duplicateDominated }
            planted += dominated.count
            for (name, options) in [("P8", Self.onlyDuplicateColumns), ("v01+P8", Self.withDuplicateColumns)] {
                guard let (pre, workspace) = Self.duplicateRun(lp, options: options) else {
                    Issue.record("seed \(seed), \(name): a feasible problem was declared infeasible")
                    continue
                }
                let steps = Self.dominations(workspace.steps)
                let kept = Set(pre.columnOrigin)
                for column in dominated {
                    let k = column.index
                    let own = steps.filter { $0.column == k }
                    #expect(
                        own.count == 1 && own.first?.value == 0 && own.first?.atUpper == false,
                        "seed \(seed), \(name), column \(k) (source \(String(describing: column.source))): steps \(own)")
                    #expect(
                        !kept.contains(Int32(k)) && workspace.removedValue[k] == 0,
                        "seed \(seed), \(name), column \(k): kept \(kept.contains(Int32(k))), value \(workspace.removedValue[k])")
                }
                #expect(pre.usedRulesBeyondV01 || steps.isEmpty, "seed \(seed), \(name)")
                guard options == Self.onlyDuplicateColumns else { continue }
                // changed at PRE-16.2: the merge is built
                let removals = steps.count + Self.columnMerges(workspace.steps).count
                #expect(
                    pre.statistics.fired(.duplicateColumns) == removals && pre.removedColumns == removals
                        && pre.removedRows == 0 && workspace.steps.count == removals,
                    "seed \(seed): \(pre.statistics.fired(.duplicateColumns)) firings, \(steps.count) steps, \(pre.removedColumns) columns and \(pre.removedRows) rows removed")
                for column in instance.plantedColumns
                where column.kind == .duplicateProportional || column.kind == .duplicateDominated {
                    // changed at PRE-16.2: the merge is built (a proportional duplicate is merged: `plantedProportionalDuplicatesAreMerged`)
                    if let source = column.source {
                        #expect(kept.contains(Int32(source)), "seed \(seed): source \(source) of column \(column.index) was removed")
                    }
                }
                // How each planted pair passes the residual test.
                let fresh = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: options)
                for column in dominated {
                    guard let source = column.source, let ratio = fresh.columnsAreProportional(source, column.index),
                        let test = fresh.dominationResiduals(kept: source, removed: column.index, ratio: ratio)
                    else {
                        Issue.record("seed \(seed), column \(column.index): no ratio or no residuals")
                        continue
                    }
                    if test.residuals.isEmpty { exact += 1 } else if test.rounded { rounded += 1 } else { throughRange += 1 }
                    for residual in test.residuals {
                        let p = lp.a.range(ofColumn: column.index).first { Int(lp.a.rowIndex[$0]) == residual.row }
                        if let p { worstUnits = max(worstUnits, residual.magnitude / (abs(lp.a.values[p]) * 0x1p-53)) }
                    }
                }
            }
        }
        print(
            "PRE-15.4: \(planted) planted dominated duplicates on the 100 instances; \(exact) exact multiples, "
                + "\(rounded) rounded multiples (worst residual \(worstUnits) rounding units of its entry), "
                + "\(throughRange) through the range test")
        #expect(planted > 0, "\(planted) planted dominated duplicates")
        #expect(exact + rounded + throughRange == planted, "\(exact) + \(rounded) + \(throughRange) of \(planted)")
        #expect(throughRange == 0, "\(throughRange) planted pairs are no rounded multiple")
    }

    /// The four rows of the table of P8, on hand-built pairs: columns j = (1, 3) and
    /// k = λ·(1, 3) in the rows `x_j + λ·x_k ≥ −50` and `3x_j + 3λ·x_k ≤ 200`, P8 alone.
    ///
    ///     cheaper  λ    c         x_j        x_k        fixed          c0       rows after
    ///     k        2    (3, 5)    [1, 10]    [0, +∞)    x_j = 1 (xl)   3        ≥ −51, ≤ 197
    ///     k        −2   (3, −5)   [1, 10]    (−∞, 0]    x_j = 1 (xl)   3        ≥ −51, ≤ 197
    ///     j        2    (3, 7)    [0, +∞)    [2, 9]     x_k = 2 (xl)   14       ≥ −54, ≤ 188
    ///     j        −2   (3, −7)   [0, +∞)    [2, 9]     x_k = 9 (xu)   −63      ≥ −32, ≤ 254
    ///
    /// The step's column, value and `atUpper`, the reduced problem's objective constant and
    /// row bounds, the value the postsolve gives the column. With the rule off (the rules
    /// of v0.1, and the default rules) and in mode `.boundsOnly` the rule does not fire.
    @Test func eachDominationCaseFixesTheRightColumnAtTheRightBound() {
        let cases: [(name: String, ratio: Double, c: [Double], xl: [Double], xu: [Double], column: Int, value: Double, atUpper: Bool)] = [
            ("k cheaper, a positive ratio", 2, [3, 5], [1, 0], [10, inf], 0, 1, false),
            ("k cheaper, a negative ratio", -2, [3, -5], [1, -inf], [10, 0], 0, 1, false),
            ("j cheaper, a positive ratio", 2, [3, 7], [0, 2], [inf, 9], 1, 2, false),
            ("j cheaper, a negative ratio", -2, [3, -7], [0, 2], [inf, 9], 1, 9, true),
        ]
        for entry in cases {
            let name = entry.name
            let lp = denseLP(
                rows: [[1, entry.ratio], [3, 3 * entry.ratio]], rl: [-50, -inf], ru: [inf, 200], c: entry.c,
                xl: entry.xl, xu: entry.xu)
            guard let (pre, workspace) = Self.duplicateRun(lp, options: Self.onlyDuplicateColumns) else {
                Issue.record("\(name): a feasible problem was declared infeasible")
                continue
            }
            let steps = Self.dominations(workspace.steps)
            #expect(
                steps.count == 1 && steps.first?.column == entry.column && steps.first?.value == entry.value
                    && steps.first?.atUpper == entry.atUpper, "\(name): steps \(steps)")
            #expect(workspace.steps.count == 1, "\(name): \(workspace.steps.count) steps")
            let other = 1 - entry.column
            #expect(pre.columnOrigin == [Int32(other)] && pre.rowOrigin == [0, 1], "\(name): columns \(pre.columnOrigin), rows \(pre.rowOrigin)")
            let constant = entry.c[entry.column] * entry.value
            #expect(pre.reduced.c0 == constant, "\(name): objective constant \(pre.reduced.c0), not \(constant)")
            #expect(pre.reduced.c == [entry.c[other]], "\(name): costs \(pre.reduced.c)")
            let coefficient = entry.column == 0 ? 1 : entry.ratio
            #expect(
                pre.reduced.rl == [-50 - coefficient * entry.value, -inf] && pre.reduced.ru == [inf, 200 - 3 * coefficient * entry.value],
                "\(name): rows \(pre.reduced.rl) to \(pre.reduced.ru)")
            #expect(pre.reduced.xl == [entry.xl[other]] && pre.reduced.xu == [entry.xu[other]], "\(name): the staying column's bounds")
            #expect(
                pre.statistics.fired(.duplicateColumns) == 1 && pre.statistics.columnsRemoved == 1
                    && pre.statistics.rowsRemoved == 0 && pre.usedRulesBeyondV01, "\(name): the counts")
            var point = [0.0, 0.0]
            point[other] = 5
            point[entry.column] = entry.value
            #expect(workspace.removedValue[entry.column] == entry.value && pre.expandPrimal([5]) == point, "\(name): \(pre.expandPrimal([5]))")
            #expect(pre.unboundedColumn == nil, "\(name)")

            // The rule off, and where columns are kept.
            let off = Presolve.run(lp, options: .init(rules: .v01))
            #expect(off.columnOrigin == [0, 1] && off.statistics.fired(.duplicateColumns) == 0, "\(name): the rules of v0.1")
            #expect(Presolve.run(lp).statistics.fired(.duplicateColumns) == 0, "\(name): the default rules")
            let boundsOnly = Presolve.run(lp, mode: .boundsOnly, options: Self.onlyDuplicateColumns)
            #expect(boundsOnly.isIdentityMapping && boundsOnly.statistics.fired(.duplicateColumns) == 0, "\(name): bounds only")
        }
    }

    /// A pair whose pushed bound is infinite improves forever (when the problem is
    /// feasible) and is left to the engine: both columns stay, no step, no firing, and
    /// `unboundedColumn` is `nil` (a ray of two columns is not what that record holds).
    /// Columns (1, 3) and 2·(1, 3): with c = (3, 7) column j is the cheaper one and has no
    /// upper bound, and x_k has no lower bound to be fixed at; with c = (3, 5) column k is
    /// the cheaper one and has no upper bound, and x_j has no lower bound.
    @Test func aPairThatImprovesForeverIsLeftAlone() {
        let cases: [(name: String, c: [Double], xl: [Double], xu: [Double])] = [
            ("j cheaper, x_k without a lower bound", [3, 7], [0, -inf], [inf, 5]),
            ("k cheaper, x_j without a lower bound", [3, 5], [-inf, 0], [4, inf]),
        ]
        for entry in cases {
            let lp = denseLP(
                rows: [[1, 2], [3, 6]], rl: [-50, -inf], ru: [inf, 200], c: entry.c, xl: entry.xl, xu: entry.xu)
            let fresh = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Self.onlyDuplicateColumns)
            let pairs = fresh.duplicateColumnPairs()
            #expect(pairs.count == 1, "\(entry.name): the detection returns \(pairs)")
            guard let (pre, workspace) = Self.duplicateRun(lp, options: Self.onlyDuplicateColumns) else {
                Issue.record("\(entry.name): declared infeasible")
                continue
            }
            #expect(pre.columnOrigin == [0, 1] && workspace.steps.isEmpty, "\(entry.name): columns \(pre.columnOrigin), \(workspace.steps.count) steps")
            #expect(
                pre.unboundedColumn == nil && workspace.unboundedColumn == nil,
                "\(entry.name): unboundedColumn \(String(describing: workspace.unboundedColumn))")
            #expect(pre.statistics.fired(.duplicateColumns) == 0 && !pre.usedRulesBeyondV01, "\(entry.name): the counts")
        }
    }

    /// The pair of part 3 of the exact arithmetic: columns j = (1, 1) and k = (1, 1 + 9e-11),
    /// a multiple (λ = 1) only to 1e-10, costs 0 and 1 (j the cheaper), x_j free. The
    /// residual of row 1 is 9e-11, no rounded multiple, and the removal tolerance of the row
    /// is 1e-7. With x_k in [0, 1e6] the residual times the range is 9e-5: both columns
    /// stay. With x_k in [0, 100] it is 9e-9: x_k is fixed at 0.
    ///
    /// And the whole problem of part 3 (`x_j + x_k = 1`, `x_j + (1 + 9e-11)·x_k ≥ 1 + 5e-5`,
    /// x_k in [0, 1e6]), which has the point x_k = 555,555.5…: presolved with P8 alone and
    /// with the rules of v0.1 and P8 it is not answered infeasible and keeps both columns.
    ///
    /// (The range test is the reading `.acceptedInsideRange` of
    /// `Presolve.Options.nearDuplicateColumns`, which this test names since 2026-12-25; until
    /// then options that name no reading were that reading. They are `.left` now, §13.17 item
    /// 106, and leave the pair whatever its range: the lines after "The default".)
    @Test func aNearMultipleColumnIsFixedOnlyInsideItsRange() {
        func near(upper: Double, lower: Double) -> CompiledLP {
            denseLP(
                rows: [[1, 1], [1, 1 + 9e-11]], rl: [1, lower], ru: [1, inf], c: [0, 1], xl: [-inf, 0], xu: [inf, upper])
        }
        let insideRange = Self.duplicateColumnOptions(.acceptedInsideRange)
        let fresh = PresolveWorkspace(near(upper: 1e6, lower: 1), tolerances: .default, mode: .full, options: insideRange)
        let pairs = fresh.duplicateColumnPairs()
        #expect(pairs.count == 1 && pairs.first?.kept == 0 && pairs.first?.removed == 1 && pairs.first?.ratio == 1, "\(pairs)")
        #expect(fresh.classify(pair: (kept: 0, removed: 1, ratio: 1)) == .dominated(cheaper: 0))
        let test = fresh.dominationResiduals(kept: 0, removed: 1, ratio: 1)
        let residual = test?.residuals.first?.magnitude ?? .nan
        let tolerance = fresh.removalTolerance(row: 1)
        #expect(test?.rounded == false && test?.residuals.count == 1 && test?.residuals.first?.row == 1, "\(String(describing: test))")
        #expect(abs(residual - 9e-11) <= 1e-16 && tolerance == 1e-7, "residual \(residual), removal tolerance \(tolerance)")

        // The range decides.
        if let (pre, workspace) = Self.duplicateRun(near(upper: 1e6, lower: 1), options: insideRange) {
            #expect(
                pre.columnOrigin == [0, 1] && workspace.steps.isEmpty,
                "x_k in [0, 1e6], residual times range \(residual * 1e6) against \(tolerance): columns \(pre.columnOrigin)")
        } else {
            Issue.record("x_k in [0, 1e6]: declared infeasible")
        }
        if let (pre, workspace) = Self.duplicateRun(near(upper: 100, lower: 1), options: insideRange) {
            let steps = Self.dominations(workspace.steps)
            #expect(
                steps.count == 1 && steps.first?.column == 1 && steps.first?.value == 0 && steps.first?.atUpper == false
                    && pre.columnOrigin == [0],
                "x_k in [0, 100], residual times range \(residual * 100) against \(tolerance): steps \(steps), columns \(pre.columnOrigin)")
        } else {
            Issue.record("x_k in [0, 100]: declared infeasible")
        }

        // The default: the pair is left whatever its range.
        for upper in [100.0, 1e6] {
            if let (pre, workspace) = Self.duplicateRun(near(upper: upper, lower: 1), options: Self.onlyDuplicateColumns) {
                #expect(
                    pre.columnOrigin == [0, 1] && workspace.steps.isEmpty,
                    "the default, x_k in [0, \(upper)]: steps \(workspace.steps), columns \(pre.columnOrigin)")
            } else {
                Issue.record("the default, x_k in [0, \(upper)]: declared infeasible")
            }
        }

        // The whole problem of part 3: feasible, and not answered infeasible, by the default and
        // behind the reading with the range test.
        let whole = near(upper: 1e6, lower: 1 + 5e-5)
        var withInsideRange = Self.withDuplicateColumns
        withInsideRange.nearDuplicateColumns = .acceptedInsideRange
        for (name, options) in [
            ("P8", Self.onlyDuplicateColumns), ("v01+P8", Self.withDuplicateColumns), ("P8, inside the range", insideRange),
            ("v01+P8, inside the range", withInsideRange),
        ] {
            let pre = Presolve.run(whole, options: options)
            if case .infeasible(let reason) = pre.outcome {
                Issue.record("\(name): a feasible problem was declared infeasible: \(reason)")
                continue
            }
            #expect(pre.columnOrigin == [0, 1] && pre.statistics.fired(.duplicateColumns) == 0, "\(name): columns \(pre.columnOrigin)")
        }
    }

    // MARK: - PRE-15.5: duplicate columns, the postsolve is PRE-09's

    /// PRE-15.5. The known optimal pair of each of the 100 instances of PRE-15.2 and
    /// PRE-15.4 (`duplicateColumnInstance`) through the presolve and back, with explicit
    /// rules (P8 alone, and the rules of v0.1 with P8), as `dominatedColumnsNeedNoDualRepair`
    /// does it for P4. P8 records P4's step `.dominatedColumn`, so the postsolve is P4's and
    /// nothing is added to the duals (`rc_aplus_exact`, `rc_aminus_exact`, `rc_b_exact`,
    /// `rc_c_exact` in `DuplicateColumns.lean`). On the **original** problem, from the
    /// expanded duals:
    ///
    /// - the reduced cost of every column P8 fixed has the sign of the bound it took, to
    ///   1e-9: at least −1e-9 at a lower bound, at most 1e-9 at an upper one;
    /// - the duals are feasible (a positive reduced cost or dual needs a finite lower bound,
    ///   a negative one a finite upper bound; to 1e-9) and complementary (a positive one
    ///   needs its column or row at the lower bound, a negative one at the upper bound; to
    ///   1e-7, as `dominatedColumnsNeedNoDualRepair` judges the pair);
    /// - the basis expanded with those duals has m basic columns, and each fixed column is
    ///   nonbasic on the bound it took (with P8 alone no singleton row made that bound, so
    ///   exactly; with the rules of v0.1 it can be basic where a singleton row made it).
    ///
    /// Not on nothing: the columns P8 fixed over the 100 instances are counted and the count
    /// is asserted positive. Printed: that count, the worst reduced cost against its sign,
    /// the worst dual infeasibility and the worst complementarity.
    @Test func dominatedDuplicatesPostsolve() {
        var fixedColumns = 0
        var worstSign = 0.0
        var worstDualInfeasibility = 0.0
        var worstComplementarity = 0.0
        for seed in UInt64(0)..<100 {
            let planted = Self.duplicateColumnInstance(seed)
            let lp = planted.lp
            #expect(optimalityViolation(lp, x: planted.primal, y: planted.dual) <= 1e-7, "seed \(seed): the planted pair")
            for (name, options) in [("P8", Self.onlyDuplicateColumns), ("v01+P8", Self.withDuplicateColumns)] {
                let label = "seed \(seed), \(name)"
                guard let (pre, workspace) = Self.duplicateRun(lp, options: options) else {
                    Issue.record("\(label): a feasible problem was declared infeasible")
                    continue
                }
                let reducedX = pre.reducePrimal(planted.primal)
                var reducedY = pre.rowOrigin.map { planted.dual[Int($0)] }
                // As in `dominatedColumnsNeedNoDualRepair`: a dual on a side that was relaxed.
                for k in 0..<pre.reduced.m {
                    let onARelaxedSide = (reducedY[k] > 0 && pre.reduced.rl[k] == -inf) || (reducedY[k] < 0 && pre.reduced.ru[k] == inf)
                    if onARelaxedSide { reducedY[k] = 0 }
                }
                let x = pre.expandPrimal(reducedX)
                let y = pre.expandDual(reducedY)
                if options == Self.onlyDuplicateColumns {
                    // No row left the problem and nothing is added: the duals are the known ones.
                    #expect(y == planted.dual, "\(label)")
                }
                let d = lp.reducedCosts(forDuals: y)

                // Dual feasibility and complementarity of the postsolved pair, on the original.
                let tolerance = 1e-9
                let activity = lp.rowActivity(x)
                var infeasibility = 0.0
                var complementarity = 0.0
                for j in 0..<lp.n {
                    if d[j] > tolerance {
                        if lp.xl[j] == -inf { infeasibility = max(infeasibility, d[j]) }
                        complementarity = max(complementarity, abs(x[j] - lp.xl[j]))
                    }
                    if d[j] < -tolerance {
                        if lp.xu[j] == inf { infeasibility = max(infeasibility, -d[j]) }
                        complementarity = max(complementarity, abs(lp.xu[j] - x[j]))
                    }
                }
                for i in 0..<lp.m {
                    if y[i] > tolerance {
                        if lp.rl[i] == -inf { infeasibility = max(infeasibility, y[i]) }
                        complementarity = max(complementarity, abs(activity[i] - lp.rl[i]))
                    }
                    if y[i] < -tolerance {
                        if lp.ru[i] == inf { infeasibility = max(infeasibility, -y[i]) }
                        complementarity = max(complementarity, abs(lp.ru[i] - activity[i]))
                    }
                }
                worstDualInfeasibility = max(worstDualInfeasibility, infeasibility)
                worstComplementarity = max(worstComplementarity, complementarity)
                #expect(infeasibility <= 1e-9, "\(label): dual infeasibility \(infeasibility)")
                #expect(complementarity <= 1e-7, "\(label): complementarity violation \(complementarity)")
                #expect(optimalityViolation(lp, x: x, y: y) <= 1e-7, "\(label): the postsolved pair")

                let basis = pre.expandBasis(Self.basisOfColumns(for: pre.reduced), duals: reducedY)
                #expect(basicCount(basis) == lp.m && basis.basic.count == lp.m, "\(label): \(basicCount(basis)) basic of \(lp.m)")

                for step in Self.dominations(workspace.steps) {
                    let column = step.column
                    fixedColumns += 1
                    #expect(x[column] == step.value, "\(label), column \(column)")
                    let wrong = step.atUpper ? d[column] : -d[column]
                    worstSign = max(worstSign, wrong)
                    #expect(wrong <= 1e-9, "\(label), column \(column): d = \(d[column]) at \(step.atUpper ? "its upper" : "its lower") bound")
                    let onItsBound: BasisStatus = lp.xl[column] == lp.xu[column] ? .fixed : (step.atUpper ? .atUpper : .atLower)
                    if options == Self.onlyDuplicateColumns {
                        #expect(basis.status[column] == onItsBound, "\(label), column \(column): status \(basis.status[column])")
                    } else {
                        #expect(
                            basis.status[column] == onItsBound || basis.status[column] == .basic,
                            "\(label), column \(column): status \(basis.status[column])")
                    }
                }
            }
        }
        print(
            "PRE-15.5: \(fixedColumns) columns fixed by P8 over the 100 instances (two rule sets); worst reduced cost "
                + "against its sign \(worstSign); worst dual infeasibility \(worstDualInfeasibility); worst complementarity "
                + "\(worstComplementarity)")
        #expect(fixedColumns > 0, "\(fixedColumns) columns fixed by P8")
    }

    // MARK: - PRE-15.6: duplicate columns, what must be left alone

    /// PRE-15.6. The four cases of the table of P8 (the rows of
    /// `eachDominationCaseFixesTheRightColumnAtTheRightBound`: columns j = (1, 3) and
    /// k = λ·(1, 3) in the rows `x_j + λ·x_k ≥ −50` and `3x_j + 3λ·x_k ≤ 200`, P8 alone),
    /// each with the cheaper column given a finite bound on the side that grows its share of
    /// z: x_k ≤ 8 for k cheaper with λ > 0, x_k ≥ −5 for k cheaper with λ < 0, x_j ≤ 20 for
    /// j cheaper. The pair is still found and is still `.dominated` by the same column, but
    /// the cheaper column can take over only up to that bound: the other one is not fixed.
    /// Both columns stay, no step is recorded, nothing fires. Beside each, the same pair with
    /// that bound removed (+∞, or −∞) is fixed, as the row of the table says: one step, the
    /// column, the value and the side of the table.
    @Test func aCheaperColumnWithABoundDoesNotDominate() {
        let cases: [
            (name: String, ratio: Double, c: [Double], xl: [Double], xu: [Double], bound: (column: Int, upper: Bool, value: Double),
             cheaper: Int, fixed: Int, value: Double, atUpper: Bool)
        ] = [
            ("k cheaper, a positive ratio", 2, [3, 5], [1, 0], [10, inf], (1, true, 8), 1, 0, 1, false),
            ("k cheaper, a negative ratio", -2, [3, -5], [1, -inf], [10, 0], (1, false, -5), 1, 0, 1, false),
            ("j cheaper, a positive ratio", 2, [3, 7], [0, 2], [inf, 9], (0, true, 20), 0, 1, 2, false),
            ("j cheaper, a negative ratio", -2, [3, -7], [0, 2], [inf, 9], (0, true, 20), 0, 1, 9, true),
        ]
        for entry in cases {
            func model(bounded: Bool) -> CompiledLP {
                var xl = entry.xl
                var xu = entry.xu
                if bounded {
                    if entry.bound.upper { xu[entry.bound.column] = entry.bound.value } else { xl[entry.bound.column] = entry.bound.value }
                }
                return denseLP(
                    rows: [[1, entry.ratio], [3, 3 * entry.ratio]], rl: [-50, -inf], ru: [inf, 200], c: entry.c, xl: xl, xu: xu)
            }
            // The cheaper column has the bound.
            let lp = model(bounded: true)
            let fresh = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Self.onlyDuplicateColumns)
            let pairs = fresh.duplicateColumnPairs()
            #expect(pairs.count == 1 && pairs.first?.kept == 0 && pairs.first?.removed == 1, "\(entry.name): the detection returns \(pairs)")
            if let pair = pairs.first {
                #expect(
                    fresh.classify(pair: pair) == .dominated(cheaper: entry.cheaper),
                    "\(entry.name): class \(String(describing: fresh.classify(pair: pair)))")
            }
            if let (pre, workspace) = Self.duplicateRun(lp, options: Self.onlyDuplicateColumns) {
                #expect(
                    pre.columnOrigin == [0, 1] && workspace.columnActive == [true, true] && workspace.steps.isEmpty,
                    "\(entry.name), with the bound: columns \(pre.columnOrigin), active \(workspace.columnActive), \(workspace.steps.count) steps")
                #expect(
                    pre.statistics.fired(.duplicateColumns) == 0 && pre.statistics.columnsRemoved == 0 && !pre.usedRulesBeyondV01
                        && pre.unboundedColumn == nil,
                    "\(entry.name), with the bound: the counts")
            } else {
                Issue.record("\(entry.name), with the bound: declared infeasible")
            }
            // The same pair with that bound removed: the table's row fixes a column.
            if let (pre, workspace) = Self.duplicateRun(model(bounded: false), options: Self.onlyDuplicateColumns) {
                let steps = Self.dominations(workspace.steps)
                #expect(
                    steps.count == 1 && steps.first?.column == entry.fixed && steps.first?.value == entry.value
                        && steps.first?.atUpper == entry.atUpper && pre.columnOrigin == [Int32(1 - entry.fixed)],
                    "\(entry.name), without the bound: steps \(steps), columns \(pre.columnOrigin)")
            } else {
                Issue.record("\(entry.name), without the bound: declared infeasible")
            }
        }
    }

    /// PRE-15.6. Two proportional columns with different cost per unit, bounds under which
    /// the rule would fix one if both were continuous (`x_j + 2x_k ≥ −50`,
    /// `3x_j + 6x_k ≤ 200`, c = (3, 5), x_j in [1, 10], x_k in [0, +∞): k is the cheaper
    /// column and has no upper bound, so x_j is fixed at 1). With both continuous, P8 alone
    /// fixes column 0 at 1, one step. With column 0 an integer column, with column 1 one,
    /// and with both (§7.2: continuous columns only): `duplicateColumnPairs()` is empty, both
    /// columns stay, no step is recorded and nothing fires. The key of an integer column is
    /// `nil`, and the same holds when the pair is as a mirror (j cheaper with no upper bound,
    /// the other fixed at its lower bound).
    @Test func integerDuplicatesAreLeftAlone() {
        let shapes: [(name: String, c: [Double], xl: [Double], xu: [Double], fixed: Int, value: Double)] = [
            ("k cheaper", [3, 5], [1, 0], [10, inf], 0, 1),
            ("j cheaper", [3, 7], [0, 2], [inf, 9], 1, 2),
        ]
        for shape in shapes {
            for (kind, integer) in [("both continuous", [Int32]()), ("column 0 integer", [0]), ("column 1 integer", [1]), ("both integer", [0, 1])] {
                let name = "\(shape.name), \(kind)"
                let lp = denseLP(
                    rows: [[1, 2], [3, 6]], rl: [-50, -inf], ru: [inf, 200], c: shape.c, xl: shape.xl, xu: shape.xu,
                    integer: integer)
                let fresh = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Self.onlyDuplicateColumns)
                let pairs = fresh.duplicateColumnPairs()
                guard let (pre, workspace) = Self.duplicateRun(lp, options: Self.onlyDuplicateColumns) else {
                    Issue.record("\(name): declared infeasible")
                    continue
                }
                if integer.isEmpty {
                    let steps = Self.dominations(workspace.steps)
                    #expect(pairs.count == 1, "\(name): the detection returns \(pairs)")
                    #expect(
                        steps.count == 1 && steps.first?.column == shape.fixed && steps.first?.value == shape.value
                            && pre.columnOrigin == [Int32(1 - shape.fixed)] && pre.statistics.fired(.duplicateColumns) == 1,
                        "\(name): steps \(steps), columns \(pre.columnOrigin)")
                } else {
                    #expect(pairs.isEmpty, "\(name): the detection returns \(pairs)")
                    #expect(
                        fresh.columnsAreProportional(0, 1) == nil && fresh.columnsAreProportional(1, 0) == nil,
                        "\(name): proportional \(String(describing: fresh.columnsAreProportional(0, 1)))")
                    #expect(
                        pre.columnOrigin == [0, 1] && workspace.steps.isEmpty && workspace.columnActive == [true, true],
                        "\(name): columns \(pre.columnOrigin), \(workspace.steps.count) steps")
                    #expect(
                        pre.statistics.fired(.duplicateColumns) == 0 && pre.statistics.columnsRemoved == 0 && !pre.usedRulesBeyondV01,
                        "\(name): the counts")
                }
            }
        }
    }

    // MARK: - PRE-16.1: duplicate columns, the merged range

    /// PRE-16.1. `mergedBounds(_:_:ratio:)` on pairs computed by hand: columns j = (1, 3)
    /// and k = λ·(1, 3), read from the working bounds of a workspace.
    ///
    ///     λ     x_j          x_k           z = x_j + λ·x_k
    ///     2     [1, 10]      [0.5, 4]      [2, 18]
    ///     −2    [1, 10]      [0.5, 4]      [−7, 9]        (x_k's ends swapped)
    ///     2     [1, 10]      [0, +∞)       [1, +∞)        one infinite bound
    ///     −2    [1, 10]      [0, +∞)       (−∞, 10]
    ///     2     (−∞, 10]     [0, 4]        (−∞, 18]
    ///     3     free         free          (−∞, +∞)       both columns free
    ///     −3    free         free          (−∞, +∞)
    ///
    /// A finite end is the double the expression gives, not rounded outward: for λ = 3,
    /// x_j in [0.1, 0.7], x_k in [0.2, 0.3] the ends are `0.1 + 3·0.2` and `0.7 + 3·0.3` as
    /// doubles (0.7000000000000001 and 1.5999999999999999). The overflow: with bounds of
    /// 1e308 an end made of two finite bounds is not finite, and the function answers `nil`
    /// (the upper end for λ = 2, the lower end for λ = −2; the product alone for λ = 4).
    /// The working bounds are read: after `setBounds` the range is that of the new bounds.
    /// A ratio of 0, a ratio that is not finite and a NaN bound give `nil`.
    @Test func mergedBoundsMatchHandComputation() {
        func workspace(_ ratio: Double, _ xl: [Double], _ xu: [Double]) -> PresolveWorkspace {
            let lp = denseLP(
                rows: [[1, ratio], [3, 3 * ratio]], rl: [-inf, -inf], ru: [inf, inf], c: [1, ratio], xl: xl, xu: xu)
            return PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Self.onlyDuplicateColumns)
        }
        let cases: [(name: String, ratio: Double, xl: [Double], xu: [Double], lower: Double, upper: Double)] = [
            ("a positive ratio", 2, [1, 0.5], [10, 4], 2, 18),
            ("a negative ratio", -2, [1, 0.5], [10, 4], -7, 9),
            ("x_k without an upper bound, a positive ratio", 2, [1, 0], [10, inf], 1, inf),
            ("x_k without an upper bound, a negative ratio", -2, [1, 0], [10, inf], -inf, 10),
            ("x_j without a lower bound", 2, [-inf, 0], [10, 4], -inf, 18),
            ("both free, a positive ratio", 3, [-inf, -inf], [inf, inf], -inf, inf),
            ("both free, a negative ratio", -3, [-inf, -inf], [inf, inf], -inf, inf),
            ("not rounded outward", 3, [0.1, 0.2], [0.7, 0.3], 0.7000000000000001, 1.5999999999999999),
        ]
        for entry in cases {
            let merged = workspace(entry.ratio, entry.xl, entry.xu).mergedBounds(0, 1, ratio: entry.ratio)
            #expect(
                merged?.lower == entry.lower && merged?.upper == entry.upper,
                "\(entry.name): \(String(describing: merged)), not [\(entry.lower), \(entry.upper)]")
        }
        #expect(0.1 + 3 * 0.2 == 0.7000000000000001 && 0.7 + 3 * 0.3 == 1.5999999999999999, "the expression as written")

        // The overflow: an end of two finite bounds that is not finite.
        #expect(workspace(2, [0, 0], [1e308, 1e308]).mergedBounds(0, 1, ratio: 2) == nil, "the upper end overflows")
        #expect(workspace(-2, [-1e308, 0], [0, 1e308]).mergedBounds(0, 1, ratio: -2) == nil, "the lower end overflows")
        #expect(workspace(4, [0, 0], [1, 1e308]).mergedBounds(0, 1, ratio: 4) == nil, "the product overflows")
        // The same bounds where the end that would overflow has an infinite part: no arithmetic.
        let half = workspace(2, [0, 0], [inf, 1e308]).mergedBounds(0, 1, ratio: 2)
        #expect(half?.lower == 0 && half?.upper == inf, "\(String(describing: half))")

        // The working bounds are read.
        var moved = workspace(2, [1, 0.5], [10, 4])
        moved.setBounds(column: 1, lower: 1, upper: 3)
        let after = moved.mergedBounds(0, 1, ratio: 2)
        #expect(after?.lower == 3 && after?.upper == 16, "\(String(describing: after))")

        // What is no range.
        let plain = workspace(2, [1, 0.5], [10, 4])
        #expect(plain.mergedBounds(0, 1, ratio: 0) == nil && plain.mergedBounds(0, 1, ratio: .nan) == nil)
        #expect(plain.mergedBounds(0, 1, ratio: .infinity) == nil)
        #expect(
            PresolveWorkspace.mergedBounds(keptLower: .nan, keptUpper: 1, removedLower: 0, removedUpper: 1, ratio: 2) == nil
                && PresolveWorkspace.mergedBounds(keptLower: 0, keptUpper: 1, removedLower: inf, removedUpper: inf, ratio: 2) == nil,
            "a NaN bound, a column without a finite value")
    }

    // MARK: - PRE-16.2: duplicate columns, the merge

    /// One merge, as its step has it.
    private typealias ColumnMerge = (
        kept: Int, removed: Int, ratio: Double, keptLower: Double, keptUpper: Double, removedLower: Double,
        removedUpper: Double
    )

    /// The `.mergedColumn` steps among `steps`, in the order they were recorded.
    private static func columnMerges(_ steps: [Presolve.Step]) -> [ColumnMerge] {
        steps.compactMap { step -> ColumnMerge? in
            if case .mergedColumn(let kept, let removed, let ratio, let keptLower, let keptUpper, let removedLower, let removedUpper) = step {
                return (kept, removed, ratio, keptLower, keptUpper, removedLower, removedUpper)
            }
            return nil
        }
    }

    /// P8 alone and the rules of v0.1 with P8, under a reading of the switch.
    private static func duplicateColumnOptions(_ near: Presolve.Options.NearDuplicateColumns) -> Presolve.Options {
        Presolve.Options(rules: [.duplicateColumns], nearDuplicateColumns: near)
    }

    /// PRE-16.2. On the 100 planted instances (`duplicateColumnInstance`), with explicit
    /// rules (P8 alone, and the rules of v0.1 with P8): every planted column k of kind
    /// `.duplicateProportional` is removed by one `.mergedColumn` step whose kept column is
    /// its source, or the column its source was merged into, with the planted factor as
    /// ratio to 1e-10 relative; `removedValue[k]` is 0. With P8 alone: every step is a
    /// merge or a domination, each one firing and one column removed, no row goes, no row
    /// bound, no cost and not the objective constant changes, and a kept column of a merge
    /// has, in the reduced problem, the range `mergedBounds` gives for the bounds its last
    /// step carries.
    ///
    /// Printed and asserted: how each planted pair passes tests 1 and 2 on a fresh
    /// workspace (the columns: exact, rounded, through the bounds; the costs: a rounded
    /// product, through the dual tolerance), and how many proportional pairs of the
    /// detection test 3 leaves. Not on nothing: the planted proportional duplicates are
    /// counted and the count is positive.
    @Test func plantedProportionalDuplicatesAreMerged() {
        var planted = 0
        var merged = 0
        var columnsPass: [String: Int] = [:]
        var costsPass: [String: Int] = [:]
        var leftByTheFreeTest = 0
        var proportionalPairs = 0
        for seed in UInt64(0)..<100 {
            let instance = Self.duplicateColumnInstance(seed)
            let lp = instance.lp
            let proportional = instance.plantedColumns.filter { $0.kind == .duplicateProportional }
            planted += proportional.count
            for (name, options) in [("P8", Self.onlyDuplicateColumns), ("v01+P8", Self.withDuplicateColumns)] {
                let label = "seed \(seed), \(name)"
                guard let (pre, workspace) = Self.duplicateRun(lp, options: options) else {
                    Issue.record("\(label): a feasible problem was declared infeasible")
                    continue
                }
                let merges = Self.columnMerges(workspace.steps)
                let kept = Set(pre.columnOrigin)
                // The column each removed column was merged into, to the end of the chain.
                var into: [Int: Int] = [:]
                for merge in merges { into[merge.removed] = merge.kept }
                func final(_ column: Int) -> Int {
                    var at = column
                    while let next = into[at] { at = next }
                    return at
                }
                for column in proportional {
                    let k = column.index
                    guard let source = column.source, let factor = column.factor else {
                        Issue.record("\(label), column \(k): a planted duplicate without a source or a factor")
                        continue
                    }
                    let own = merges.filter { $0.removed == k }
                    #expect(own.count == 1, "\(label), column \(k) (source \(source)): \(own.count) merge steps")
                    guard let step = own.first else { continue }
                    #expect(
                        step.kept == source || step.kept == final(source),
                        "\(label), column \(k): merged into \(step.kept), source \(source)")
                    #expect(abs(step.ratio - factor) <= 1e-10 * abs(factor), "\(label), column \(k): ratio \(step.ratio), planted \(factor)")
                    #expect(!kept.contains(Int32(k)) && workspace.removedValue[k] == 0, "\(label), column \(k)")
                    #expect(step.keptLower <= step.keptUpper && step.removedLower <= step.removedUpper, "\(label), column \(k): the step's bounds")
                    if options == Self.onlyDuplicateColumns { merged += 1 }
                }
                guard options == Self.onlyDuplicateColumns else { continue }
                let dominations = Self.dominations(workspace.steps)
                #expect(
                    workspace.steps.count == merges.count + dominations.count
                        && pre.statistics.fired(.duplicateColumns) == workspace.steps.count
                        && pre.statistics.columnsRemoved == workspace.steps.count && pre.removedColumns == workspace.steps.count
                        && pre.statistics.rowsRemoved == 0 && pre.removedRows == 0,
                    "\(label): \(workspace.steps.count) steps, \(merges.count) merges, \(dominations.count) dominations, \(pre.statistics.fired(.duplicateColumns)) firings, \(pre.removedColumns) columns removed")
                // A merge moves nothing into a row, a cost or the constant.
                if dominations.isEmpty {
                    #expect(pre.reduced.rl == lp.rl && pre.reduced.ru == lp.ru && pre.reduced.c0 == lp.c0, "\(label): the rows and the constant")
                }
                #expect(pre.reduced.c == pre.columnOrigin.map { lp.c[Int($0)] }, "\(label): the costs")
                // The kept column has the merged range of its last step.
                var range: [Int: (lower: Double, upper: Double)] = [:]
                for merge in merges {
                    range[merge.kept] = PresolveWorkspace.mergedBounds(
                        keptLower: merge.keptLower, keptUpper: merge.keptUpper, removedLower: merge.removedLower,
                        removedUpper: merge.removedUpper, ratio: merge.ratio)
                    #expect(range[merge.kept] != nil, "\(label): a merge without a merged range")
                }
                for (k, origin) in pre.columnOrigin.enumerated() {
                    guard let expected = range[Int(origin)] else { continue }
                    #expect(
                        pre.reduced.xl[k] == expected.lower && pre.reduced.xu[k] == expected.upper,
                        "\(label), column \(origin): [\(pre.reduced.xl[k]), \(pre.reduced.xu[k])], not \(expected)")
                }
                // How the planted pairs pass tests 1 and 2, and what test 3 leaves.
                let fresh = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: options)
                for column in proportional {
                    guard let source = column.source, let ratio = fresh.columnsAreProportional(source, column.index) else {
                        Issue.record("\(label), column \(column.index): no ratio")
                        continue
                    }
                    let columns = fresh.mergeColumnsTest(kept: source, removed: column.index, ratio: ratio)
                    let costs = fresh.mergeCostsTest(kept: source, removed: column.index, ratio: ratio)
                    columnsPass[columns.map { "\($0)" } ?? "refused", default: 0] += 1
                    costsPass[costs.map { "\($0)" } ?? "refused", default: 0] += 1
                }
                for pair in fresh.duplicateColumnPairs() where fresh.classify(pair: pair) == .proportional {
                    proportionalPairs += 1
                    guard let range = fresh.mergedBounds(pair.kept, pair.removed, ratio: pair.ratio) else { continue }
                    if range.lower == -inf && range.upper == inf
                        && !fresh.freeMergeSplitsOntoBounds(kept: pair.kept, removed: pair.removed, ratio: pair.ratio)
                    {
                        leftByTheFreeTest += 1
                    }
                }
            }
        }
        print(
            "PRE-16.2: \(planted) planted proportional duplicates on the 100 instances, \(merged) merged with P8 alone; "
                + "test 1 (the columns): \(columnsPass.sorted { $0.key < $1.key }); test 2 (the costs): "
                + "\(costsPass.sorted { $0.key < $1.key }); \(proportionalPairs) proportional pairs of the detection, "
                + "\(leftByTheFreeTest) left by test 3 (a merged column without bounds)")
        #expect(planted > 0, "\(planted) planted proportional duplicates")
        #expect(merged == planted, "\(merged) of \(planted) planted proportional duplicates merged with P8 alone")
        #expect(columnsPass["refused", default: 0] == 0 && costsPass["refused", default: 0] == 0, "\(columnsPass), \(costsPass)")
    }

    /// What a run of P8 alone made of the two columns j = 0 and k = 1 of `lp`: whether
    /// the pair was merged (one `.mergedColumn` step, column 1 gone, one firing) or left
    /// (both columns, no step, no firing), or `nil` with an issue where it is neither.
    private static func mergedOrLeft(
        _ lp: CompiledLP, _ near: Presolve.Options.NearDuplicateColumns, _ name: String
    ) -> Bool? {
        guard let (pre, workspace) = duplicateRun(lp, options: duplicateColumnOptions(near)) else {
            Issue.record("\(name), \(near): declared infeasible")
            return nil
        }
        let merges = columnMerges(workspace.steps)
        if merges.count == 1, workspace.steps.count == 1, pre.columnOrigin == [0], merges[0].kept == 0, merges[0].removed == 1,
            pre.statistics.fired(.duplicateColumns) == 1, pre.statistics.columnsRemoved == 1, pre.usedRulesBeyondV01
        {
            return true
        }
        if workspace.steps.isEmpty, pre.columnOrigin == [0, 1], pre.statistics.fired(.duplicateColumns) == 0,
            pre.statistics.columnsRemoved == 0, !pre.usedRulesBeyondV01, workspace.columnActive == [true, true]
        {
            return false
        }
        Issue.record("\(name), \(near): \(workspace.steps.count) steps, columns \(pre.columnOrigin), \(pre.statistics.fired(.duplicateColumns)) firings")
        return nil
    }

    /// PRE-16.2, by hand: each of the four tests refusing a pair, under the three readings
    /// of `nearDuplicateColumns` (`.accepted`, `.acceptedInsideRange`, `.left`), P8 alone.
    /// "Merged": one `.mergedColumn` step, column 1 gone, one firing; "left": both columns,
    /// no step, no firing.
    ///
    ///     the pair                                              accepted   inside range   left
    ///     1. columns (1, 1), (1, 1 + 9e-11), x_k in [0, 1e6]    merged     left           left
    ///        the same, x_k in [0, 100]                          merged     merged         left
    ///        the same, x_k in [0, +∞)                           merged     left           left
    ///     2. costs 1e4 and 1e4·(1 − 9e-11)                      merged     left           left
    ///        costs 1 and 1 − 9e-11 (9e-11 ≤ 1e-7)               merged     merged         left
    ///        costs 3 and fl(2·3), λ = 2                         merged     merged         merged
    ///     3. x_j ≥ 1, x_k ≤ 5, λ = 1 (z free, no split of 0)    left       left           left
    ///        x_j ≥ 0, x_k ≥ 0, λ = −1 (z free, split (0, 0))    merged     merged         merged
    ///     4. x_j, x_k in [0, 1e308], λ = 2 (the end overflows)  left       left           left
    ///
    /// The merged pair of row 2c: the kept column has [1 + 2·0.5, 10 + 2·4] = [2, 18] and
    /// the cost 3, the rows and the objective constant are as given, the step carries the
    /// four bounds, both rows have one column left (`rowCount`).
    @Test func eachMergeTestRefusesItsPair() {
        let readings: [Presolve.Options.NearDuplicateColumns] = [.accepted, .acceptedInsideRange, .left]
        func near(_ upper: Double) -> CompiledLP {
            denseLP(rows: [[1, 1], [1, 1 + 9e-11]], rl: [1, 1], ru: [inf, inf], c: [1, 1], xl: [0, 0], xu: [10, upper])
        }
        func costs(_ c: [Double], ratio: Double = 1) -> CompiledLP {
            denseLP(
                rows: [[1, ratio], [3, 3 * ratio]], rl: [-50, -inf], ru: [inf, 200], c: c, xl: [1, 0.5], xu: [10, 4])
        }
        let free = denseLP(rows: [[1, 1], [3, 3]], rl: [-50, -inf], ru: [inf, 200], c: [1, 1], xl: [1, -inf], xu: [inf, 5])
        let freeOnBounds = denseLP(
            rows: [[1, -1], [3, -3]], rl: [-50, -inf], ru: [inf, 200], c: [1, -1], xl: [0, 0], xu: [inf, inf])
        let overflow = denseLP(
            rows: [[1, 2], [3, 6]], rl: [-50, -inf], ru: [inf, 200], c: [1, 2], xl: [0, 0], xu: [1e308, 1e308])
        let cases: [(name: String, lp: CompiledLP, expected: [Bool])] = [
            ("near columns, x_k in [0, 1e6]", near(1e6), [true, false, false]),
            ("near columns, x_k in [0, 100]", near(100), [true, true, false]),
            ("near columns, x_k without an upper bound", near(inf), [true, false, false]),
            ("costs 1e4 and 1e4·(1 − 9e-11)", costs([1e4, 1e4 * (1 - 9e-11)]), [true, false, false]),
            ("costs 1 and 1 − 9e-11", costs([1, 1 - 9e-11]), [true, true, false]),
            ("costs 3 and 6, a ratio of 2", costs([3, 6], ratio: 2), [true, true, true]),
            ("a free merged column that does not split onto bounds", free, [false, false, false]),
            ("a free merged column that splits onto bounds", freeOnBounds, [true, true, true]),
            ("an end that overflows", overflow, [false, false, false]),
        ]
        for entry in cases {
            // The detection finds the pair and its costs are proportional: what refuses is the merge.
            let fresh = PresolveWorkspace(entry.lp, tolerances: .default, mode: .full, options: Self.onlyDuplicateColumns)
            let pairs = fresh.duplicateColumnPairs()
            #expect(pairs.count == 1 && pairs.first?.kept == 0 && pairs.first?.removed == 1, "\(entry.name): \(pairs)")
            if let pair = pairs.first { #expect(fresh.classify(pair: pair) == .proportional, "\(entry.name)") }
            for (reading, expected) in zip(readings, entry.expected) {
                let result = Self.mergedOrLeft(entry.lp, reading, entry.name)
                #expect(result == expected, "\(entry.name), \(reading): merged \(String(describing: result)), expected \(expected)")
            }
        }

        // Which test it was, on a fresh workspace under the reading `.acceptedInsideRange` (until
        // 2026-12-25 these lines ran on options that name no reading, which were that reading;
        // what those options do now is asked after them: §13.17 item 106).
        func tests(
            _ lp: CompiledLP, _ ratio: Double, _ reading: Presolve.Options.NearDuplicateColumns = .acceptedInsideRange
        ) -> (columns: PresolveWorkspace.MergeColumnsPass?, costs: PresolveWorkspace.MergeCostsPass?, bounds: Bool, free: Bool) {
            let w = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Self.duplicateColumnOptions(reading))
            return (
                w.mergeColumnsTest(kept: 0, removed: 1, ratio: ratio), w.mergeCostsTest(kept: 0, removed: 1, ratio: ratio),
                w.mergedBounds(0, 1, ratio: ratio) != nil, w.freeMergeSplitsOntoBounds(kept: 0, removed: 1, ratio: ratio)
            )
        }
        #expect(tests(near(1e6), 1).columns == nil && tests(near(1e6), 1).costs == .roundedProduct && tests(near(1e6), 1).bounds)
        #expect(tests(near(100), 1).columns == .throughBounds && tests(near(inf), 1).columns == nil)
        let heavy = tests(costs([1e4, 1e4 * (1 - 9e-11)]), 1)
        #expect(heavy.columns == .exact && heavy.costs == nil && heavy.bounds, "\(heavy)")
        #expect(tests(costs([1, 1 - 9e-11]), 1).costs == .throughDualTolerance && tests(costs([3, 6], ratio: 2), 2).costs == .roundedProduct)
        let unsplit = tests(free, 1)
        #expect(unsplit.columns == .exact && unsplit.costs == .roundedProduct && unsplit.bounds && !unsplit.free, "\(unsplit)")
        #expect(tests(freeOnBounds, -1).free && tests(freeOnBounds, -1).bounds)
        let over = tests(overflow, 2)
        #expect(over.columns == .exact && over.costs == .roundedProduct && !over.bounds, "\(over)")
        let asGiven = PresolveWorkspace(near(1e6), tolerances: .default, mode: .full, options: Self.duplicateColumnOptions(.accepted))
        #expect(asGiven.mergeColumnsTest(kept: 0, removed: 1, ratio: 1) == .notAsked && asGiven.mergeCostsTest(kept: 0, removed: 1, ratio: 1) == .notAsked)
        // The default, `.left`: near columns and near costs are refused whatever the bounds, and a
        // multiple with a rounded product passes both tests as it does above.
        #expect(PresolveWorkspace(near(100), tolerances: .default, mode: .full, options: Self.onlyDuplicateColumns).nearDuplicateColumns == .left)
        #expect(tests(near(100), 1, .left).columns == nil && tests(near(100), 1, .left).costs == .roundedProduct)
        #expect(tests(costs([1, 1 - 9e-11]), 1, .left).columns == .exact && tests(costs([1, 1 - 9e-11]), 1, .left).costs == nil)
        let whole = tests(costs([3, 6], ratio: 2), 2, .left)
        #expect(whole.columns == .exact && whole.costs == .roundedProduct && whole.bounds, "\(whole)")

        // The merged pair, in full.
        let lp = costs([3, 6], ratio: 2)
        if let (pre, workspace) = Self.duplicateRun(lp, options: Self.onlyDuplicateColumns) {
            let merges = Self.columnMerges(workspace.steps)
            #expect(
                merges.count == 1 && merges.first?.ratio == 2 && merges.first?.keptLower == 1 && merges.first?.keptUpper == 10
                    && merges.first?.removedLower == 0.5 && merges.first?.removedUpper == 4, "\(merges)")
            #expect(pre.reduced.xl == [2] && pre.reduced.xu == [18] && pre.reduced.c == [3] && pre.reduced.c0 == 0, "[\(pre.reduced.xl), \(pre.reduced.xu)], \(pre.reduced.c)")
            #expect(pre.reduced.rl == [-50, -inf] && pre.reduced.ru == [inf, 200] && pre.rowOrigin == [0, 1], "\(pre.reduced.rl), \(pre.reduced.ru)")
            #expect(workspace.rowCount == [1, 1] && workspace.removedValue == [0, 0] && workspace.columnActive == [true, false])
        } else {
            Issue.record("the merged pair: declared infeasible")
        }
    }

    /// PRE-16.2. Three proportional columns become one: A = (1, 3) in [0, 10] at cost 2,
    /// B = 2·A in [0, 4] at cost 4, C = 0.5·A in [1, 6] at cost 1. Two merges into column
    /// 0, in the order of the detection: the second reads the merged bounds of the first,
    /// [0, 18], and the column ends with [0 + 0.5·1, 18 + 0.5·6] = [0.5, 21]. Two firings,
    /// two columns removed, rows and costs as given.
    ///
    /// And where the rule does not run: with the rules of v0.1 and with the default rules
    /// nothing fires; in mode `.boundsOnly` the result is an identity mapping.
    @Test func threeProportionalColumnsBecomeOne() {
        let lp = denseLP(
            rows: [[1, 2, 0.5], [3, 6, 1.5]], rl: [-50, -inf], ru: [inf, 200], c: [2, 4, 1], xl: [0, 0, 1], xu: [10, 4, 6])
        guard let (pre, workspace) = Self.duplicateRun(lp, options: Self.onlyDuplicateColumns) else {
            Issue.record("declared infeasible")
            return
        }
        let merges = Self.columnMerges(workspace.steps)
        #expect(merges.count == 2 && workspace.steps.count == 2, "\(merges)")
        guard merges.count == 2 else { return }
        #expect(merges[0].kept == 0 && merges[0].removed == 1 && merges[0].ratio == 2 && merges[0].keptLower == 0 && merges[0].keptUpper == 10, "\(merges[0])")
        #expect(
            merges[1].kept == 0 && merges[1].removed == 2 && merges[1].ratio == 0.5 && merges[1].keptLower == 0
                && merges[1].keptUpper == 18 && merges[1].removedLower == 1 && merges[1].removedUpper == 6, "\(merges[1])")
        #expect(pre.columnOrigin == [0] && pre.reduced.xl == [0.5] && pre.reduced.xu == [21] && pre.reduced.c == [2] && pre.reduced.c0 == 0)
        #expect(pre.reduced.rl == [-50, -inf] && pre.reduced.ru == [inf, 200] && workspace.rowCount == [1, 1])
        #expect(pre.statistics.fired(.duplicateColumns) == 2 && pre.statistics.columnsRemoved == 2 && pre.statistics.rowsRemoved == 0)

        let off = Presolve.run(lp, options: .init(rules: .v01))
        #expect(off.columnOrigin == [0, 1, 2] && off.statistics.fired(.duplicateColumns) == 0, "the rules of v0.1")
        let boundsOnly = Presolve.run(lp, mode: .boundsOnly, options: Self.onlyDuplicateColumns)
        #expect(boundsOnly.isIdentityMapping && boundsOnly.statistics.fired(.duplicateColumns) == 0 && boundsOnly.reduced.xu == lp.xu, "bounds only")
    }

    // MARK: - PRE-16.3: duplicate columns, the split of a merged column

    /// PRE-16.3. `Presolve.splitMergedColumn` on values computed by hand: every branch
    /// for a ratio of both signs (the two ends, a z beyond an end, x_k on its bound nearest
    /// zero, x_j through its lower and through its upper bound), a free x_k (at 0), bounds
    /// of x_k equally near zero (the lower), one value each, an infinite z, the clamp where
    /// the quotient lies beyond x_k's bound (bounds of 1e308, which have no merged range),
    /// and a z that is not a number (NaN for both, `.notANumber`).
    ///
    /// Then a sweep: 7 ratios, 3 boxes of x_j, 3 of x_k, 67 values of z across the merged
    /// range (65 evenly, and the neighbours of the two ends). Each split is inside both
    /// boxes exactly and sums to z to 1e-12. Printed: the splits, each branch, how often
    /// the quotient lay outside x_k's box before the clamp, and the worst sum.
    @Test func theSplitOfAMergedColumnByHand() {
        func split(_ z: Double, _ j: (Double, Double), _ k: (Double, Double), _ ratio: Double)
            -> (kept: Double, removed: Double, branch: Presolve.MergedSplit)
        {
            Presolve.splitMergedColumn(
                z: z, keptLower: j.0, keptUpper: j.1, removedLower: k.0, removedUpper: k.1, ratio: ratio)
        }
        let cases: [(name: String, z: Double, j: (Double, Double), k: (Double, Double), ratio: Double, kept: Double, removed: Double, branch: Presolve.MergedSplit)] = [
            ("ratio 2, the lower end", 2, (1, 10), (0.5, 4), 2, 1, 0.5, .lowerEnd),
            ("ratio 2, below the lower end", 1, (1, 10), (0.5, 4), 2, 1, 0.5, .lowerEnd),
            ("ratio 2, the upper end", 18, (1, 10), (0.5, 4), 2, 10, 4, .upperEnd),
            ("ratio 2, above the upper end", 20, (1, 10), (0.5, 4), 2, 10, 4, .upperEnd),
            ("ratio 2, x_k on its bound", 5, (1, 10), (0.5, 4), 2, 4, 0.5, .removedAtItsBound),
            ("ratio 2, x_j through its upper bound", 15, (1, 10), (0.5, 4), 2, 10, 2.5, .keptAtUpper),
            ("ratio 2, x_j through its lower bound", -3, (1, 10), (-4, -0.5), 2, 1, -2, .keptAtLower),
            ("ratio 2, x_k on its upper bound, the nearer to zero", 0, (1, 10), (-4, -0.5), 2, 1, -0.5, .removedAtItsBound),
            ("ratio -2, the lower end", -7, (1, 10), (0.5, 4), -2, 1, 4, .lowerEnd),
            ("ratio -2, the upper end", 9, (1, 10), (0.5, 4), -2, 10, 0.5, .upperEnd),
            ("ratio -2, x_k on its bound", 5, (1, 10), (0.5, 4), -2, 6, 0.5, .removedAtItsBound),
            ("ratio -2, x_j through its lower bound", -3, (1, 10), (0.5, 4), -2, 1, 2, .keptAtLower),
            ("ratio -2, x_j through its upper bound", 15, (1, 10), (-4, -0.5), -2, 10, -2.5, .keptAtUpper),
            ("x_k free, at 0", 3, (0, 10), (-inf, inf), 1, 3, 0, .removedAtItsBound),
            ("x_k free, x_j through its upper bound", 13, (0, 10), (-inf, inf), 1, 10, 3, .keptAtUpper),
            ("x_k free, x_j through its lower bound", -2, (0, 10), (-inf, inf), 1, 0, -2, .keptAtLower),
            ("bounds of x_k equally near zero", 4, (0, 10), (-2, 2), 1, 6, -2, .removedAtItsBound),
            ("one value each", 5, (3, 3), (1, 1), 2, 3, 1, .lowerEnd),
            ("an infinite z with an upper end", inf, (1, 10), (0.5, 4), 2, 10, 4, .upperEnd),
            ("an infinite z, x_j without an upper bound", inf, (1, inf), (0.5, 4), 2, inf, 0.5, .removedAtItsBound),
            ("the clamp, without a merged range", inf, (0, 1e308), (0, 1e308), 2, 1e308, 1e308, .keptAtUpper),
        ]
        for entry in cases {
            let s = split(entry.z, entry.j, entry.k, entry.ratio)
            #expect(
                s.kept == entry.kept && s.removed == entry.removed && s.branch == entry.branch,
                "\(entry.name): (\(s.kept), \(s.removed), \(s.branch)), not (\(entry.kept), \(entry.removed), \(entry.branch))")
        }
        let none = split(.nan, (1, 10), (0.5, 4), 2)
        #expect(none.kept.isNaN && none.removed.isNaN && none.branch == .notANumber, "a z that is not a number: \(none)")
        #expect(Presolve.boundNearestZero(lower: -inf, upper: inf) == 0 && Presolve.boundNearestZero(lower: -inf, upper: -3) == -3)
        #expect(Presolve.boundNearestZero(lower: 2, upper: inf) == 2 && Presolve.boundNearestZero(lower: -5, upper: 4) == 4)

        var splits = 0
        var clamped = 0
        var worst = 0.0
        var branches: [Presolve.MergedSplit: Int] = [:]
        let boxesOfKept: [(Double, Double)] = [(0.1, 0.7), (-1.3, 2.9), (0, 1)]
        let boxesOfRemoved: [(Double, Double)] = [(0.2, 0.3), (-0.6, 1.7), (-2.3, -0.4)]
        for ratio in [2.0, -2, 3, -7, 0.5, 1.0 / 3, -0.1] {
            for j in boxesOfKept {
                for k in boxesOfRemoved {
                    guard let range = PresolveWorkspace.mergedBounds(
                        keptLower: j.0, keptUpper: j.1, removedLower: k.0, removedUpper: k.1, ratio: ratio)
                    else {
                        Issue.record("ratio \(ratio), \(j), \(k): no merged range")
                        continue
                    }
                    var values = (0...64).map { range.lower + Double($0) / 64 * (range.upper - range.lower) }
                    values += [range.lower.nextUp, range.upper.nextDown]
                    for z in values {
                        let s = split(z, j, k, ratio)
                        splits += 1
                        branches[s.branch, default: 0] += 1
                        #expect(
                            j.0 <= s.kept && s.kept <= j.1 && k.0 <= s.removed && s.removed <= k.1,
                            "ratio \(ratio), \(j), \(k), z \(z): (\(s.kept), \(s.removed)) outside a box")
                        let miss = abs(s.kept + ratio * s.removed - z)
                        worst = max(worst, miss)
                        #expect(miss <= 1e-12, "ratio \(ratio), \(j), \(k), z \(z): the sum misses z by \(miss)")
                        if s.branch == .keptAtLower || s.branch == .keptAtUpper {
                            let quotient = (z - s.kept) / ratio
                            if quotient < k.0 || quotient > k.1 { clamped += 1 }
                        }
                    }
                }
            }
        }
        print(
            "PRE-16.3 by hand: \(splits) splits; branches \(branches.map { "\($0.key): \($0.value)" }.sorted()); "
                + "\(clamped) quotients outside the box of x_k before the clamp; worst |x_j + ratio*x_k - z| = \(worst)")
        #expect(splits == 7 * 3 * 3 * 67, "\(splits) splits")
    }

    /// PRE-16.3. On the 100 planted instances (P8 alone, and the rules of v0.1 with P8):
    /// the known optimal point reduced and expanded, and, with P8 alone, the reduced point
    /// with every merged column at its lower end and at its upper end (where finite). The
    /// test undoes the merges itself, last first, with `splitMergedColumn` on the value
    /// the kept column has then, and asserts of every split: both values inside the
    /// bounds the step carries, **exactly**; `x_j + ratio·x_k = z` to 1e-12; at an end of
    /// the reduced column the branch is that end's. And `expandPrimal` returns exactly
    /// those values (these runs have no slack and no free column singleton).
    ///
    /// Printed: the points, the splits, the worst distance outside a box (0), the worst
    /// sum, how often each branch ran, and the ends judged.
    @Test func aMergedColumnSplitsInsideBothBounds() {
        var points = 0
        var splits = 0
        var ends = 0
        var worstSum = 0.0
        var worstOutside = 0.0
        var branches: [Presolve.MergedSplit: Int] = [:]
        for seed in UInt64(0)..<100 {
            let planted = Self.duplicateColumnInstance(seed)
            let lp = planted.lp
            for (name, options) in [("P8", Self.onlyDuplicateColumns), ("v01+P8", Self.withDuplicateColumns)] {
                guard let (pre, workspace) = Self.duplicateRun(lp, options: options) else {
                    Issue.record("seed \(seed), \(name): a feasible problem was declared infeasible")
                    continue
                }
                let merges = Self.columnMerges(workspace.steps)
                guard !merges.isEmpty else { continue }
                var lastOfKept: [Int: Int] = [:]
                for (index, merge) in merges.enumerated() { lastOfKept[merge.kept] = index }
                func check(_ reducedPoint: [Double], end: Presolve.MergedSplit?, ended: Set<Int>, _ what: String) {
                    let label = "seed \(seed), \(name), \(what)"
                    points += 1
                    var v = workspace.removedValue
                    for (k, origin) in pre.columnOrigin.enumerated() { v[Int(origin)] = reducedPoint[k] }
                    let x = pre.expandPrimal(reducedPoint)
                    for (index, merge) in merges.enumerated().reversed() {
                        let z = v[merge.kept]
                        let s = Presolve.splitMergedColumn(
                            z: z, keptLower: merge.keptLower, keptUpper: merge.keptUpper, removedLower: merge.removedLower,
                            removedUpper: merge.removedUpper, ratio: merge.ratio)
                        splits += 1
                        branches[s.branch, default: 0] += 1
                        v[merge.kept] = s.kept
                        v[merge.removed] = s.removed
                        let miss = abs(s.kept + merge.ratio * s.removed - z)
                        let outside = max(
                            0, merge.keptLower - s.kept, s.kept - merge.keptUpper, merge.removedLower - s.removed,
                            s.removed - merge.removedUpper)
                        worstSum = max(worstSum, miss)
                        worstOutside = max(worstOutside, outside)
                        #expect(outside == 0, "\(label), columns \(merge.kept), \(merge.removed): outside a box by \(outside)")
                        #expect(miss <= 1e-12, "\(label), columns \(merge.kept), \(merge.removed): z \(z), the sum misses it by \(miss)")
                        if let end, lastOfKept[merge.kept] == index, ended.contains(merge.kept) {
                            ends += 1
                            #expect(s.branch == end, "\(label), columns \(merge.kept), \(merge.removed): branch \(s.branch) at z = \(z)")
                        }
                    }
                    #expect(x == v, "\(label): expandPrimal and the splits by hand differ")
                }
                let reducedX = pre.reducePrimal(planted.primal)
                check(reducedX, end: nil, ended: [], "the known point")
                guard options == Self.onlyDuplicateColumns else { continue }
                var atLower = reducedX
                var atUpper = reducedX
                var lowered: Set<Int> = []
                var raised: Set<Int> = []
                for (k, origin) in pre.columnOrigin.enumerated() where lastOfKept[Int(origin)] != nil {
                    if pre.reduced.xl[k].isFinite { atLower[k] = pre.reduced.xl[k]; lowered.insert(Int(origin)) }
                    if pre.reduced.xu[k].isFinite { atUpper[k] = pre.reduced.xu[k]; raised.insert(Int(origin)) }
                }
                check(atLower, end: .lowerEnd, ended: lowered, "the lower ends")
                check(atUpper, end: .upperEnd, ended: raised, "the upper ends")
            }
        }
        print(
            "PRE-16.3: \(points) points expanded on the 100 instances, \(splits) splits; worst distance outside a box "
                + "\(worstOutside); worst |x_j + ratio*x_k - z| = \(worstSum); branches "
                + "\(branches.map { "\($0.key): \($0.value)" }.sorted()); \(ends) ends of a merged column judged")
        #expect(splits > 0 && ends > 0, "\(splits) splits, \(ends) ends")
    }

    /// PRE-16.3, through the presolve, by hand.
    ///
    /// A merge inside a merge: A = (1, 3) in [0, 10], B = 2·A in [0, 4], C = 0.5·A in
    /// [1, 6], merged into one column in [0.5, 21] (`threeProportionalColumnsBecomeOne`).
    /// The last merge is undone first, and its kept share is the z of the first:
    ///
    ///     z      (A, B, C)
    ///     0.5    (0, 0, 1)        both lower ends
    ///     21     (10, 4, 6)       both upper ends
    ///     5      (4.5, 0, 1)      C and B on their bounds nearest zero
    ///     15     (10, 2.25, 1)    A through its upper bound in the first merge
    ///     20     (10, 4, 4)       [0, 18] through its upper bound in the second
    ///
    /// A slack and a merge in one row (`A + 2B + s = 12`, s in [0, 5] without cost;
    /// `3A + 6B ≤ 60`): with the slack taken before the merge and with the slack taken
    /// after it (the two rules called in that order on a workspace), the reduced point
    /// z = 11.5 comes back as (A, B, s) = (10, 0.75, 0.5) and z = 9 as (9, 0, 3), and the
    /// rows of the problem as given hold exactly.
    ///
    /// Rays. The improving merged column: x_j in [0, 10], x_k ≥ 0, ratio 1, costs −1,
    /// nothing keeping z. The direction of z goes to x_k, since x_j has an upper bound:
    /// `expandPrimalRay([1])` is (0, 1), a ray of the problem as given
    /// (`CompiledLP.rayCheck`), and (1, 0) is not one. With the rules of v0.1 and P8 the
    /// merged column loses its rows and is recorded as improving forever:
    /// `unboundedColumnRay()` is that ray. A negative ratio (x_k ≤ 0, ratio −1): (0, −1).
    /// Where neither column can carry the direction, x_j gets it.
    @Test func mergedColumnsExpandThroughTheWalk() {
        let three = denseLP(
            rows: [[1, 2, 0.5], [3, 6, 1.5]], rl: [-50, -inf], ru: [inf, 200], c: [2, 4, 1], xl: [0, 0, 1], xu: [10, 4, 6])
        let pre = Presolve.run(three, options: Self.onlyDuplicateColumns)
        #expect(pre.columnOrigin == [0], "\(pre.columnOrigin)")
        if pre.columnOrigin == [0] {
            for (z, expected) in [(0.5, [0, 0, 1]), (21, [10, 4, 6]), (5, [4.5, 0, 1]), (15, [10, 2.25, 1]), (20, [10, 4, 4])] as [(Double, [Double])] {
                #expect(pre.expandPrimal([z]) == expected, "z = \(z): \(pre.expandPrimal([z])), not \(expected)")
            }
            #expect(pre.expandPrimal([.nan]).allSatisfy { $0.isNaN }, "a NaN: \(pre.expandPrimal([.nan]))")
        }

        // A slack taken before the merge, and one taken after it.
        let withSlack = denseLP(
            rows: [[1, 2, 1], [3, 6, 0]], rl: [12, -inf], ru: [12, 60], c: [1, 2, 0], xl: [0, 0, 0], xu: [10, 4, 5])
        for slackFirst in [true, false] {
            let name = slackFirst ? "the slack before the merge" : "the slack after the merge"
            var workspace = PresolveWorkspace(
                withSlack, tolerances: .default, mode: .full, options: .init(rules: [.duplicateColumns, .slackColumns]))
            if slackFirst {
                #expect(workspace.slackColumns() == nil && workspace.duplicateColumns() == nil, "\(name)")
            } else {
                #expect(workspace.duplicateColumns() == nil && workspace.slackColumns() == nil, "\(name)")
            }
            let kinds = workspace.steps.map { step -> String in
                if case .slackColumn = step { return "slack" }
                if case .mergedColumn = step { return "merge" }
                return "other"
            }
            #expect(kinds == (slackFirst ? ["slack", "merge"] : ["merge", "slack"]), "\(name): \(kinds)")
            let result = workspace.assemble()
            #expect(result.columnOrigin == [0] && result.reduced.rl == [7, -inf] && result.reduced.ru == [12, 60], "\(name): rows \(result.reduced.rl), \(result.reduced.ru)")
            guard result.columnOrigin == [0] else { continue }
            for (z, expected) in [(11.5, [10, 0.75, 0.5]), (9, [9, 0, 3])] as [(Double, [Double])] {
                let x = result.expandPrimal([z])
                #expect(x == expected, "\(name), z = \(z): \(x), not \(expected)")
                let violation = withSlack.maxViolation(at: x)
                #expect(violation.bounds == 0 && violation.rows == 0, "\(name), z = \(z): \(violation)")
            }
        }

        // Rays.
        func improving(_ ratio: Double, xl: [Double], xu: [Double]) -> CompiledLP {
            denseLP(rows: [[1, ratio], [3, 3 * ratio]], rl: [1, -inf], ru: [inf, inf], c: [-1, -ratio], xl: xl, xu: xu)
        }
        let lp = improving(1, xl: [0, 0], xu: [10, inf])
        let merged = Presolve.run(lp, options: Self.onlyDuplicateColumns)
        #expect(merged.columnOrigin == [0] && merged.reduced.xu == [inf], "\(merged.columnOrigin), \(merged.reduced.xu)")
        if merged.columnOrigin == [0] {
            let ray = merged.expandPrimalRay([1])
            #expect(ray == [0, 1] && lp.rayCheck(ray) == nil, "\(ray): \(String(describing: lp.rayCheck(ray)))")
            #expect(lp.rayCheck([1, 0]) != nil, "the direction on x_j alone is no ray: x_j has an upper bound")
        }
        let recorded = Presolve.run(lp, options: Self.withDuplicateColumns)
        #expect(recorded.unboundedColumn == 0 && recorded.unboundedDirection == 1, "\(String(describing: recorded.unboundedColumn))")
        if let ray = recorded.unboundedColumnRay() {
            #expect(ray == [0, 1] && lp.rayCheck(ray) == nil, "\(ray): \(String(describing: lp.rayCheck(ray)))")
        } else {
            Issue.record("the rules of v0.1 with P8: no column recorded as improving forever")
        }
        let negative = improving(-1, xl: [0, -inf], xu: [10, 0])
        let mergedNegative = Presolve.run(negative, options: Self.onlyDuplicateColumns)
        #expect(mergedNegative.columnOrigin == [0], "\(mergedNegative.columnOrigin)")
        if mergedNegative.columnOrigin == [0] {
            let ray = mergedNegative.expandPrimalRay([1])
            #expect(ray == [0, -1] && negative.rayCheck(ray) == nil, "\(ray): \(String(describing: negative.rayCheck(ray)))")
        }
        // The function itself: every case of a direction.
        func ray(_ dz: Double, _ j: (Double, Double), _ k: (Double, Double), _ ratio: Double) -> [Double] {
            let parts = Presolve.mergedColumnRay(
                direction: dz, keptLower: j.0, keptUpper: j.1, removedLower: k.0, removedUpper: k.1, ratio: ratio)
            return [parts.kept, parts.removed]
        }
        #expect(ray(3, (0, inf), (0, inf), 2) == [3, 0] && ray(3, (0, 10), (0, inf), 2) == [0, 1.5])
        #expect(ray(3, (0, 10), (-inf, 4), -2) == [0, -1.5] && ray(-3, (-inf, 10), (0, 4), 2) == [-3, 0])
        #expect(ray(-3, (0, 10), (-inf, 4), 2) == [0, -1.5] && ray(-3, (0, 10), (0, inf), -2) == [0, 1.5])
        #expect(ray(3, (0, 10), (0, 4), 2) == [3, 0] && ray(-3, (0, 10), (0, 4), -2) == [-3, 0], "neither can carry it: x_j gets it")
        #expect(ray(0, (0, 10), (0, inf), 2) == [0, 0] && ray(.nan, (0, 10), (0, inf), 2)[0].isNaN)
    }

    // MARK: - PRE-16.4: duplicate columns, a point of the original in the merged column

    /// PRE-16.4. `reducePrimal` gives a merged column `z = x_j + ratio·x_k`. On the 100
    /// planted instances (P8 alone, and the rules of v0.1 with P8), the known optimal
    /// point reduced and expanded again:
    ///
    /// - the objective is the known point's to 1e-9, and `maxViolation` (bounds, rows) is
    ///   what it was to 1e-9;
    /// - the reduced point is a point of the reduced problem: its objective there is the
    ///   known one to 1e-9 and its violation at most 1e-9 above the known point's;
    /// - a kept column that one merge made has exactly `fl(x_j + fl(ratio·x_k))`.
    ///
    /// The point itself need not come back: the split has its own rule for the shares.
    /// Counted and printed: the merges, the points that come back as they were, the worst
    /// change of the objective and of the violation.
    ///
    /// By hand, on the three columns of `threeProportionalColumnsBecomeOne` (ratios 2 and
    /// 0.5): (3, 1, 2) reduces to 3 + 2·1 + 0.5·2 = 6; a point outside its bounds is not
    /// clamped, (100, 100, 100) gives 350 beside a merged range of [0.5, 21]; a NaN stays
    /// a NaN; and a presolve without a merge reduces as before.
    @Test func aPointOfTheOriginalMapsToTheMergedColumn() {
        var mergesSeen = 0
        var points = 0
        var backAsItWas = 0
        var worstObjective = 0.0
        var worstViolation = 0.0
        var worstReduced = 0.0
        for seed in UInt64(0)..<100 {
            let planted = Self.duplicateColumnInstance(seed)
            let lp = planted.lp
            let known = lp.maxViolation(at: planted.primal)
            let knownObjective = lp.objective(at: planted.primal)
            for (name, options) in [("P8", Self.onlyDuplicateColumns), ("v01+P8", Self.withDuplicateColumns)] {
                let label = "seed \(seed), \(name)"
                guard let (pre, workspace) = Self.duplicateRun(lp, options: options) else {
                    Issue.record("\(label): a feasible problem was declared infeasible")
                    continue
                }
                let merges = Self.columnMerges(workspace.steps)
                mergesSeen += merges.count
                points += 1
                let reducedX = pre.reducePrimal(planted.primal)
                #expect(reducedX.count == pre.reduced.n, "\(label)")
                // A kept column of exactly one merge, itself never merged away.
                for merge in merges
                where merges.filter({ $0.kept == merge.kept || $0.removed == merge.kept || $0.kept == merge.removed }).count == 1 {
                    guard let k = pre.columnOrigin.firstIndex(of: Int32(merge.kept)) else { continue }
                    let z = planted.primal[merge.kept] + merge.ratio * planted.primal[merge.removed]
                    #expect(reducedX[k] == z, "\(label), columns \(merge.kept), \(merge.removed): \(reducedX[k]), not \(z)")
                }
                let inReduced = pre.reduced.maxViolation(at: reducedX)
                let reducedObjective = abs(pre.reduced.objective(at: reducedX) - knownObjective)
                worstReduced = max(worstReduced, reducedObjective, inReduced.bounds - known.bounds, inReduced.rows - known.rows)
                #expect(reducedObjective <= 1e-9, "\(label): the reduced objective is off by \(reducedObjective)")
                #expect(
                    inReduced.bounds <= known.bounds + 1e-9 && inReduced.rows <= known.rows + 1e-9,
                    "\(label): the reduced point violates by \(inReduced), the known point by \(known)")

                let x = pre.expandPrimal(reducedX)
                if x == planted.primal { backAsItWas += 1 }
                let objective = abs(lp.objective(at: x) - knownObjective)
                let violation = lp.maxViolation(at: x)
                let moved = max(abs(violation.bounds - known.bounds), abs(violation.rows - known.rows))
                worstObjective = max(worstObjective, objective)
                worstViolation = max(worstViolation, moved)
                #expect(objective <= 1e-9, "\(label): the objective changed by \(objective)")
                #expect(moved <= 1e-9, "\(label): the violation went from \(known) to \(violation)")
            }
        }
        print(
            "PRE-16.4: \(points) points reduced and expanded on the 100 instances (\(mergesSeen) merges); "
                + "\(backAsItWas) come back as they were; worst change of the objective \(worstObjective), of the "
                + "violation \(worstViolation); worst of the reduced point against the known one \(worstReduced)")
        #expect(mergesSeen > 0 && points == 200, "\(mergesSeen) merges, \(points) points")

        // By hand.
        let three = denseLP(
            rows: [[1, 2, 0.5], [3, 6, 1.5]], rl: [-50, -inf], ru: [inf, 200], c: [2, 4, 1], xl: [0, 0, 1], xu: [10, 4, 6])
        let pre = Presolve.run(three, options: Self.onlyDuplicateColumns)
        #expect(pre.columnOrigin == [0] && pre.reducePrimal([3, 1, 2]) == [6], "\(pre.reducePrimal([3, 1, 2]))")
        #expect(pre.reducePrimal([100, 100, 100]) == [350] && pre.reduced.xu == [21], "not clamped: \(pre.reducePrimal([100, 100, 100]))")
        #expect(pre.reducePrimal([3, .nan, 2]).allSatisfy { $0.isNaN }, "a NaN")
        #expect(pre.expandPrimal(pre.reducePrimal([3, 1, 2])) == [5.5, 0, 1], "\(pre.expandPrimal(pre.reducePrimal([3, 1, 2])))")
        let without = Presolve.run(three, options: .init(rules: .v01))
        #expect(without.reducePrimal([3, 1, 2]) == [3, 1, 2], "no merge")
    }

    // MARK: - PRE-16.5: duplicate columns, the statuses of a merged column

    /// PRE-16.5, by hand. Columns A = (1, 3) in [1, 10] and B = ratio·A in [0.5, 4], merged
    /// by P8 alone into z (two rows kept), from a reduced basis with z basic or nonbasic:
    ///
    ///     ratio   z                    A          B
    ///     2       basic, z = 5         basic      at lower    (B on its bound nearest zero)
    ///     2       basic, z = 15        at upper   basic       (A through its upper bound)
    ///     2       basic, z = 2         basic      at lower    (the lower end, degenerate)
    ///     2       basic, z = 18        basic      at upper    (the upper end)
    ///     2       basic, no point      basic      at lower    (a hint)
    ///     2       at lower             at lower   at lower
    ///     2       at upper             at upper   at upper
    ///     −2      basic, z = 5         basic      at lower
    ///     −2      basic, z = −3        at lower   basic       (A through its lower bound)
    ///     −2      basic, z = −7        basic      at upper    (the lower end: B's upper bound)
    ///     −2      at lower             at lower   at upper    (B on the opposite side)
    ///     −2      at upper             at upper   at lower
    ///
    /// Of each: two basic columns, a basis the product factors, every nonbasic column of
    /// the two on the bound its status names at the point `expandPrimal` gives, the same
    /// with duals given, and `reduceBasis` gives the reduced basis back. A merged column
    /// without bounds (x_j ≥ 0, x_k ≥ 0, ratio −1), `.free`: both at their lower bounds, and
    /// back `.free`. One value each (A = 3, B = 1, ratio 2): `.fixed` gives `.fixed` for
    /// both, and back.
    @Test func theStatusesOfAMergedColumnByHand() {
        let cases: [(ratio: Double, z: BasisStatus, point: Double?, kept: BasisStatus, removed: BasisStatus)] = [
            (2, .basic, 5, .basic, .atLower), (2, .basic, 15, .atUpper, .basic), (2, .basic, 2, .basic, .atLower),
            (2, .basic, 18, .basic, .atUpper), (2, .basic, nil, .basic, .atLower), (2, .atLower, 2, .atLower, .atLower),
            (2, .atUpper, 18, .atUpper, .atUpper), (-2, .basic, 5, .basic, .atLower), (-2, .basic, -3, .atLower, .basic),
            (-2, .basic, -7, .basic, .atUpper), (-2, .atLower, -7, .atLower, .atUpper), (-2, .atUpper, 9, .atUpper, .atLower),
        ]
        func onItsBound(_ lp: CompiledLP, _ j: Int, _ status: BasisStatus, _ x: [Double]) -> Bool {
            switch status {
            case .basic: return true
            case .atLower: return x[j] == lp.xl[j]
            case .atUpper: return x[j] == lp.xu[j]
            case .fixed: return lp.xl[j] == lp.xu[j] && x[j] == lp.xl[j]
            case .free: return lp.xl[j] == -inf && lp.xu[j] == inf && x[j] == 0
            }
        }
        for entry in cases {
            let name = "ratio \(entry.ratio), z \(entry.z) at \(String(describing: entry.point))"
            let lp = denseLP(
                rows: [[1, entry.ratio], [3, 3 * entry.ratio]], rl: [-50, -inf], ru: [inf, 200], c: [3, 3 * entry.ratio],
                xl: [1, 0.5], xu: [10, 4])
            let pre = Presolve.run(lp, options: Self.onlyDuplicateColumns)
            guard pre.columnOrigin == [0], pre.rowOrigin == [0, 1] else {
                Issue.record("\(name): columns \(pre.columnOrigin), rows \(pre.rowOrigin)")
                continue
            }
            let reduced = entry.z == .basic
                ? Basis(status: [.basic, .atLower, .basic], basic: [0, 2])
                : Basis(status: [entry.z, .basic, .basic], basic: [1, 2])
            var forms: [(String, Basis)] = []
            if let z = entry.point {
                forms = [("the point", pre.expandBasis(reduced, primal: [z])), ("duals and the point", pre.expandBasis(reduced, duals: [0, 0], primal: [z]))]
            } else {
                forms = [("statuses alone", pre.expandBasis(reduced)), ("duals", pre.expandBasis(reduced, duals: [0, 0]))]
            }
            if entry.z != .basic { forms.append(("statuses alone", pre.expandBasis(reduced))) }
            for (form, expanded) in forms {
                #expect(
                    Array(expanded.status[0..<2]) == [entry.kept, entry.removed],
                    "\(name), \(form): \(expanded.status), not \(entry.kept), \(entry.removed)")
                #expect(Array(expanded.status[2...]) == Array(reduced.status[1...]), "\(name), \(form): the logicals \(expanded.status)")
                #expect(basicCount(expanded) == 2 && isFactorable(expanded, of: lp), "\(name), \(form): \(expanded.status)")
                #expect(pre.reduceBasis(expanded) == reduced, "\(name), \(form): back \(pre.reduceBasis(expanded).status)")
                if let z = entry.point {
                    let x = pre.expandPrimal([z])
                    #expect(
                        onItsBound(lp, 0, expanded.status[0], x) && onItsBound(lp, 1, expanded.status[1], x),
                        "\(name), \(form): \(expanded.status) at \(x)")
                }
            }
        }

        // A merged column without bounds, nonbasic: `.free`.
        let free = denseLP(rows: [[1, -1], [3, -3]], rl: [-50, -inf], ru: [inf, 200], c: [1, -1], xl: [0, 0], xu: [inf, inf])
        let preFree = Presolve.run(free, options: Self.onlyDuplicateColumns)
        #expect(preFree.columnOrigin == [0] && preFree.reduced.xl == [-inf] && preFree.reduced.xu == [inf])
        if preFree.columnOrigin == [0] {
            let reduced = Basis(status: [.free, .basic, .basic], basic: [1, 2])
            for expanded in [preFree.expandBasis(reduced), preFree.expandBasis(reduced, primal: [0])] {
                #expect(expanded.status == [.atLower, .atLower, .basic, .basic], "\(expanded.status)")
                #expect(preFree.reduceBasis(expanded) == reduced, "back \(preFree.reduceBasis(expanded).status)")
            }
            #expect(preFree.expandPrimal([0]) == [0, 0])
            // Basic, with a point: z = 3 leaves x_k on its bound, z = −3 takes x_j through its lower bound.
            let basic = Basis(status: [.basic, .atLower, .basic], basic: [0, 2])
            #expect(Array(preFree.expandBasis(basic, primal: [3]).status[0..<2]) == [.basic, .atLower] && preFree.expandPrimal([3]) == [3, 0])
            #expect(Array(preFree.expandBasis(basic, primal: [-3]).status[0..<2]) == [.atLower, .basic] && preFree.expandPrimal([-3]) == [0, 3])
        }

        // One value each.
        let fixed = denseLP(rows: [[1, 2], [3, 6]], rl: [-50, -inf], ru: [inf, 200], c: [3, 6], xl: [3, 1], xu: [3, 1])
        let preFixed = Presolve.run(fixed, options: Self.onlyDuplicateColumns)
        #expect(preFixed.columnOrigin == [0] && preFixed.reduced.xl == [5] && preFixed.reduced.xu == [5], "\(preFixed.columnOrigin)")
        if preFixed.columnOrigin == [0] {
            let reduced = Basis(status: [.fixed, .basic, .basic], basic: [1, 2])
            let expanded = preFixed.expandBasis(reduced, primal: [5])
            #expect(expanded.status == [.fixed, .fixed, .basic, .basic] && preFixed.reduceBasis(expanded) == reduced, "\(expanded.status)")
            #expect(preFixed.expandPrimal([5]) == [3, 1])
        }
    }

    /// PRE-16.5. On the 100 planted instances (P8 alone, and the rules of v0.1 with P8),
    /// from the known optimal point and duals, reduced and expanded:
    ///
    /// - the duals come back feasible and complementary with the expanded point to 1e-9
    ///   (a merge touches no dual; measured as `dominatedDuplicatesPostsolve` measures);
    /// - from the statuses the reduced point has (a column on a bound nonbasic there, any
    ///   other basic; the logicals basic), expanded with the duals and the point: as many
    ///   basic columns as the reduced statuses have, plus one per row that came back; and
    ///   with P8 alone every nonbasic column is on the bound its status names, exactly,
    ///   at the point `expandPrimal` gives;
    /// - from a basis of columns and from the logicals (`basisOfColumns`, `allLogical`),
    ///   in all four forms of `expandBasis`: m basic columns, and a basis the product
    ///   factors whenever the reduced one is.
    ///
    /// Counted and printed: how often the merged column was basic, at an end, fixed, free
    /// in the statuses of the point; the pairs of statuses the two columns got; the bases
    /// that reduce to what they came from.
    @Test func mergedColumnsPostsolveTheBasis() {
        var mergesSeen = 0
        var ofMerged: [String: Int] = [:]
        var pairs: [String: Int] = [:]
        var offItsBoundWithV01 = 0
        var bases = 0
        var backAsItWas = 0
        var worstDualInfeasibility = 0.0
        var worstComplementarity = 0.0
        for seed in UInt64(0)..<100 {
            let planted = Self.duplicateColumnInstance(seed)
            let lp = planted.lp
            for (name, options) in [("P8", Self.onlyDuplicateColumns), ("v01+P8", Self.withDuplicateColumns)] {
                let label = "seed \(seed), \(name)"
                guard let (pre, workspace) = Self.duplicateRun(lp, options: options) else {
                    Issue.record("\(label): a feasible problem was declared infeasible")
                    continue
                }
                let merges = Self.columnMerges(workspace.steps)
                mergesSeen += merges.count
                let reducedX = pre.reducePrimal(planted.primal)
                var reducedY = pre.rowOrigin.map { planted.dual[Int($0)] }
                for k in 0..<pre.reduced.m {
                    let onARelaxedSide = (reducedY[k] > 0 && pre.reduced.rl[k] == -inf) || (reducedY[k] < 0 && pre.reduced.ru[k] == inf)
                    if onARelaxedSide { reducedY[k] = 0 }
                }
                let x = pre.expandPrimal(reducedX)
                let y = pre.expandDual(reducedY)
                let d = lp.reducedCosts(forDuals: y)
                let tolerance = 1e-9
                let activity = lp.rowActivity(x)
                var infeasibility = 0.0
                var complementarity = 0.0
                for j in 0..<lp.n {
                    if d[j] > tolerance {
                        if lp.xl[j] == -inf { infeasibility = max(infeasibility, d[j]) }
                        complementarity = max(complementarity, abs(x[j] - lp.xl[j]))
                    }
                    if d[j] < -tolerance {
                        if lp.xu[j] == inf { infeasibility = max(infeasibility, -d[j]) }
                        complementarity = max(complementarity, abs(lp.xu[j] - x[j]))
                    }
                }
                for i in 0..<lp.m {
                    if y[i] > tolerance {
                        if lp.rl[i] == -inf { infeasibility = max(infeasibility, y[i]) }
                        complementarity = max(complementarity, abs(activity[i] - lp.rl[i]))
                    }
                    if y[i] < -tolerance {
                        if lp.ru[i] == inf { infeasibility = max(infeasibility, -y[i]) }
                        complementarity = max(complementarity, abs(lp.ru[i] - activity[i]))
                    }
                }
                worstDualInfeasibility = max(worstDualInfeasibility, infeasibility)
                worstComplementarity = max(worstComplementarity, complementarity)
                #expect(infeasibility <= 1e-9, "\(label): dual infeasibility \(infeasibility)")
                #expect(complementarity <= 1e-9, "\(label): complementarity violation \(complementarity)")

                // The statuses of the reduced point.
                var ofPoint = [BasisStatus](repeating: .basic, count: pre.reduced.n + pre.reduced.m)
                for k in 0..<pre.reduced.n {
                    if pre.reduced.xl[k] == pre.reduced.xu[k] {
                        ofPoint[k] = .fixed
                    } else if reducedX[k] == pre.reduced.xl[k] {
                        ofPoint[k] = .atLower
                    } else if reducedX[k] == pre.reduced.xu[k] {
                        ofPoint[k] = .atUpper
                    }
                }
                let basic = ofPoint.indices.filter { ofPoint[$0] == .basic }.map { Int32($0) }
                let reducedBasis = Basis(status: ofPoint, basic: basic)
                let expanded = pre.expandBasis(reducedBasis, duals: reducedY, primal: reducedX)
                #expect(
                    basicCount(expanded) == basic.count + lp.m - pre.reduced.m,
                    "\(label): \(basicCount(expanded)) basic from \(basic.count), \(lp.m - pre.reduced.m) rows back")
                var involved: Set<Int> = []
                var lastOfKept: [Int: Int] = [:]
                for (index, merge) in merges.enumerated() {
                    involved.insert(merge.kept)
                    involved.insert(merge.removed)
                    lastOfKept[merge.kept] = index
                    pairs["\(expanded.status[merge.kept]), \(expanded.status[merge.removed])", default: 0] += 1
                }
                for (k, origin) in pre.columnOrigin.enumerated() where lastOfKept[Int(origin)] != nil {
                    ofMerged["\(ofPoint[k])", default: 0] += 1
                }
                for j in 0..<lp.n {
                    let onItsBound: Bool
                    switch expanded.status[j] {
                    case .basic: onItsBound = true
                    case .atLower: onItsBound = x[j] == lp.xl[j]
                    case .atUpper: onItsBound = x[j] == lp.xu[j]
                    case .fixed: onItsBound = lp.xl[j] == lp.xu[j] && x[j] == lp.xl[j]
                    case .free: onItsBound = lp.xl[j] == -inf && lp.xu[j] == inf && x[j] == 0
                    }
                    if options == Self.onlyDuplicateColumns {
                        #expect(onItsBound, "\(label), column \(j): \(expanded.status[j]) at \(x[j]) in [\(lp.xl[j]), \(lp.xu[j])]")
                    } else if !onItsBound && involved.contains(j) {
                        offItsBoundWithV01 += 1
                    }
                }

                // A basis of columns and the logicals, in the four forms.
                for (form, reduced) in [("logicals", Basis.allLogical(for: pre.reduced)), ("columns", Self.basisOfColumns(for: pre.reduced))] {
                    let factorable = isFactorable(reduced, of: pre.reduced)
                    let forms = [
                        pre.expandBasis(reduced), pre.expandBasis(reduced, primal: reducedX), pre.expandBasis(reduced, duals: reducedY),
                        pre.expandBasis(reduced, duals: reducedY, primal: reducedX),
                    ]
                    for (index, basis) in forms.enumerated() {
                        bases += 1
                        #expect(
                            basicCount(basis) == lp.m && Set(basis.basic).count == lp.m,
                            "\(label), \(form), form \(index): \(basicCount(basis)) basic of \(lp.m)")
                        #expect(isFactorable(basis, of: lp) == factorable, "\(label), \(form), form \(index): factorable \(isFactorable(basis, of: lp)), the reduced one \(factorable)")
                        if pre.reduceBasis(basis) == reduced { backAsItWas += 1 }
                    }
                }
            }
        }
        print(
            "PRE-16.5: \(mergesSeen) merges on the 100 instances (two rule sets); the merged column in the statuses of the "
                + "point: \(ofMerged.sorted { $0.key < $1.key }); the two columns after the expansion: "
                + "\(pairs.sorted { $0.key < $1.key }); with v01+P8, \(offItsBoundWithV01) merged columns off the bound their "
                + "status names; \(bases) bases expanded in four forms, \(backAsItWas) reduce to what they came from; worst "
                + "dual infeasibility \(worstDualInfeasibility), worst complementarity \(worstComplementarity)")
        #expect(mergesSeen > 0 && bases == 1600, "\(mergesSeen) merges, \(bases) bases")
    }

    // MARK: - PRE-16.6: duplicate columns among the default rules

    /// PRE-16 and rule P6's promise (`impliedFreePromisesHold()`), where an implied free
    /// column was taken before a merge and its row holds a column of the pair. Columns
    /// f, A, B; `f + A = 10` with f in [9, 10] (the range the row leaves it over A in
    /// [0, 1]: an implied free singleton), `A + 2B ≥ −50`, `3A + 6B ≤ 200`, B in [0, 1],
    /// costs (1, 3, 4). Rule P6 takes f with its row and moves its cost onto A (3 − 1 = 2);
    /// only then are A and B multiples of one another (the row of f held A alone), with
    /// costs in the ratio (2, 4), and P8 merges them into z in [0, 3].
    ///
    /// The promise is asked over the columns the row had when P6 fired: A with the bounds
    /// it had then, [0, 1], which the merge step carries, and not with the merged range
    /// [0, 3], over which the row would leave f the range [7, 10] and the promise would
    /// be called broken. So: the promise holds, the run is not made again without
    /// implied free columns (f and B are removed, A stays), and every reduced point comes
    /// back inside all bounds and rows of the problem as given.
    @Test func anImpliedFreeColumnTakenBeforeAMergeKeepsItsPromise() {
        let lp = denseLP(
            rows: [[1, 1, 0], [0, 1, 2], [0, 3, 6]], rl: [10, -50, -inf], ru: [10, inf, 200], c: [1, 3, 4],
            xl: [9, 0, 0], xu: [10, 1, 1])
        let options = Presolve.Options(rules: [.freeColumnSingletons, .duplicateColumns])
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: options)
        #expect(workspace.runPasses(stop: { false }) == nil, "declared infeasible or stopped")
        let kinds = workspace.steps.map { step -> String in
            if case .freeColumnSingleton = step { return "free singleton" }
            if case .mergedColumn = step { return "merge" }
            return "other"
        }
        #expect(kinds == ["free singleton", "merge"], "\(kinds)")
        #expect(workspace.xl[1] == 0 && workspace.xu[1] == 3, "the merged range: [\(workspace.xl[1]), \(workspace.xu[1])]")
        #expect(workspace.impliedFreePromisesHold(), "the promise of f over A in [0, 1]")
        let pre = Presolve.run(lp, options: options)
        #expect(pre.columnOrigin == [1] && pre.rowOrigin == [1, 2], "columns \(pre.columnOrigin), rows \(pre.rowOrigin)")
        guard pre.columnOrigin == [1] else { return }
        for (z, expected) in [(0, [10, 0, 0]), (1.5, [9, 1, 0.25]), (3, [9, 1, 1])] as [(Double, [Double])] {
            let x = pre.expandPrimal([z])
            let violation = lp.maxViolation(at: x)
            #expect(x == expected && violation.bounds == 0 && violation.rows == 0, "z = \(z): \(x), violation \(violation)")
        }
    }

    /// PRE-16.6. Rule P8 is among the default rules: by default two columns that are
    /// multiples of one another, costs included, become one.
    ///
    /// And what the default rules answer now on the small models of the older rules' tests
    /// that this step pinned to the rules before P8 (`beforeDuplicateColumns`): each of them
    /// held two columns that are multiples of one another once a row had left, and each is
    /// now decided by presolve alone, with the optimal point, optimal duals and a basis of m
    /// columns that can be factored (the expected points are the ones their tests' comments
    /// derive; measured 2026-12-14).
    @Test func duplicateColumnsAreInTheDefaultRules() {
        typealias Rules = Presolve.Options.Rules
        #expect(Rules.all.contains(.duplicateColumns) && Presolve.Options().rules == .all)
        #expect(!Rules.v01.contains(.duplicateColumns))
        // a₁ = 2·a₀ and c₁ = 2·c₀: z = x₀ + 2·x₁ in [0, 4 + 2·3], and x₁ leaves.
        let lp = denseLP(rows: [[1, 2, 1], [2, 4, -1]], rl: [2, -inf], ru: [inf, 9], c: [1, 2, 1], xl: [0, 0, 0], xu: [4, 3, 5])
        let pre = Presolve.run(lp)
        #expect(pre.outcome == .reduced && pre.statistics.fired(.duplicateColumns) == 1 && pre.columnOrigin == [0, 2])
        #expect(pre.reduced.xl == [0, 0] && pre.reduced.xu == [10, 5] && pre.usedRulesBeyondV01)
        let before = Presolve.run(lp, options: Self.beforeDuplicateColumns)
        #expect(before.statistics.fired(.duplicateColumns) == 0 && before.columnOrigin == [0, 1, 2])

        // The models pinned by this step, under the default rules.
        let withoutP6 = Presolve.Options(rules: Rules.all.subtracting(.freeColumnSingletons))
        let solved: [(name: String, lp: CompiledLP, options: Presolve.Options, x: [Double], y: [Double])] = [
            ("ofSeveralRowsOnOneColumnTheTightestClaimsTheDual", Self.twoSingletons, Presolve.Options(), [2, 3], [0, 1, 1]),
            ("anEqualitySingletonFixesItsColumn",
             denseLP(rows: [[2, 0], [1, 1]], rl: [3, 4], ru: [3, inf], c: [1, 1], xl: [0, 0], xu: [inf, inf]), Presolve.Options(), [1.5, 2.5], [0, 1]),
            ("emptyRowsAreCheckedAndRemoved",
             denseLP(rows: [[0, 0], [1, 1]], rl: [-1, 2], ru: [2, inf], c: [1, 1], xl: [0, 0], xu: [inf, inf]), Presolve.Options(), [2, 0], [0, 1]),
            ("aRowEmptiedBySubstitutionIsChecked",
             denseLP(rows: [[1, 1, 0], [0, 0, 1]], rl: [1, -inf], ru: [inf, 1.5], c: [1, 1, 1], xl: [0, 0, 1], xu: [inf, inf, 1]),
             Presolve.Options(), [1, 0, 1], [1, 0]),
            ("aFarSideDoesNotMakeTheNearSideRedundant",
             denseLP(rows: [[1, 1]], rl: [1], ru: [1e9], c: [1, 1], xl: [0, 0], xu: [1, 1]), Presolve.Options(), [1, 0], [1]),
            ("aFarSideDoesNotMakeTheNearSideRedundant, the mirror",
             denseLP(rows: [[1, 1]], rl: [-1e9], ru: [1], c: [-1, -1], xl: [0, 0], xu: [1, 1]), Presolve.Options(), [1, 0], [-1]),
            ("aRowFreedByItsSlackIsRemoved",
             denseLP(rows: [[1, 1, 1]], rl: [3], ru: [inf], c: [1, 1, 0], xl: [0, 0, -inf], xu: [10, 10, inf]), Presolve.Options(), [0, 0, 3], [0]),
            ("aRowFreedByItsSlackIsRemoved, the slack with a bound",
             denseLP(rows: [[1, 1, 1]], rl: [3], ru: [inf], c: [1, 1, 0], xl: [0, 0, 1], xu: [10, 10, inf]), Presolve.Options(), [0, 0, 3], [0]),
            ("aFreeSingletonIsRemovedWithItsRow, P6 off",
             denseLP(rows: [[2, -3, 4]], rl: [12], ru: [12], c: [3, 5, 2], xl: [0, 0, -inf], xu: [10, 10, inf], c0: 7), withoutP6, [0, 0, 3], [0.5]),
        ]
        let none = Basis(status: [], basic: [])
        for model in solved {
            let pre = Presolve.run(model.lp, options: model.options)
            #expect(pre.outcome == .solved && pre.statistics.fired(.duplicateColumns) >= 1, "\(model.name): \(pre.outcome)")
            guard pre.outcome == .solved else { continue }
            let x = pre.expandPrimal([])
            let y = pre.expandDual([])
            #expect(x == model.x && y == model.y, "\(model.name): x = \(x), y = \(y)")
            #expect(optimalityViolation(model.lp, x: x, y: y) == 0, "\(model.name)")
            let basis = pre.expandBasis(none)
            #expect(basicCount(basis) == model.lp.m && isFactorable(basis, of: model.lp), "\(model.name): \(basis.status)")
            #expect(pre.reduceBasis(basis) == none, "\(model.name)")
        }
        // `anEmptyColumnThatImprovesForeverIsRecordedNotDecided`: the rest is solved, the record stays.
        let down = denseLP(rows: [[1, 1, 0]], rl: [1], ru: [inf], c: [1, 1, 1], xl: [0, 0, -inf], xu: [inf, inf, 5])
        let preDown = Presolve.run(down)
        #expect(preDown.outcome == .solved && preDown.unboundedColumn == 2 && preDown.unboundedDirection == -1)
        #expect(preDown.expandPrimal([]) == [1, 0, 5] && preDown.unboundedColumnRay().map { down.rayCheck($0) == nil } == true)
        // `duplicateRowsWithDisjointRangesAreInfeasible`: x + y ≤ 4 and 2x + 2y ≥ 10 are bounds of
        // the merged column, 5 above 4, under the rules without P7 (`beforeDuplicateRows`), where
        // P7 has not fired. By default P7, among the default rules since PRE-14.6 and before P8
        // in a pass, gives the verdict itself, by the two rows.
        let disjoint = denseLP(rows: [[1, 1], [2, 2]], rl: [-inf, 10], ru: [4, inf], c: [1, 1], xl: [0, 0], xu: [10, 10])
        let withoutP7 = Presolve.run(disjoint, options: Self.beforeDuplicateRows)
        if case .infeasible(let reason) = withoutP7.outcome {
            #expect(reason.contains("lower bound 5.0 above upper bound 4.0"), "\(reason)")
        } else {
            Issue.record("the outcome is \(withoutP7.outcome)")
        }
        #expect(withoutP7.statistics.fired(.duplicateRows) == 0)
        if case .infeasible(let reason) = Presolve.run(disjoint).outcome {
            #expect(reason.contains("multiples of one another"), "\(reason)")
        } else {
            Issue.record("by default the outcome is \(Presolve.run(disjoint).outcome)")
        }
    }

    // MARK: - PRE-14.6: duplicate rows are in the default rules

    /// The default rules as they were before rule P7 joined them (PRE-14.6), for the claims
    /// of the older tests that need the rule off. What the default rules answer on those
    /// models now is in `duplicateRowsAreInTheDefaultRules`.
    private static let beforeDuplicateRows = Presolve.Options(
        rules: Presolve.Options.Rules.all.subtracting(.duplicateRows))

    /// PRE-14.6. Rule P7 is among the default rules: by default a row that is a multiple of
    /// an earlier row is merged into it and removed.
    ///
    /// One planted pair: `1 ≤ x₀ + 2x₁ + x₂ ≤ 10` and `4 ≤ 2x₀ + 4x₁ + 2x₂ ≤ 30`, which is
    /// [2, 15] in the first row's units. The merged row is [2, 10], its lower end from the
    /// removed row. The third row, `x₀ − x₁ + 3x₂ ≤ 9`, keeps the three columns from being
    /// multiples of one another once the pair is one row, so rule P8 has nothing to take
    /// and the problem stays a problem. Three points of the reduced problem (one on each
    /// end of the merged row, one inside) expand to points of the problem as given.
    @Test func duplicateRowsAreInTheDefaultRules() {
        typealias Rules = Presolve.Options.Rules
        #expect(Rules.all.contains(.duplicateRows) && Presolve.Options().rules == .all)
        #expect(!Rules.v01.contains(.duplicateRows))
        let lp = denseLP(
            rows: [[1, 2, 1], [2, 4, 2], [1, -1, 3]], rl: [1, 4, -inf], ru: [10, 30, 9], c: [1, 2, 1], xl: [0, 0, 0], xu: [4, 3, 5])
        let pre = Presolve.run(lp)
        #expect(
            pre.outcome == .reduced && pre.statistics.fired(.duplicateRows) == 1 && pre.rowOrigin == [0, 2],
            "\(pre.outcome), \(pre.statistics.fired(.duplicateRows)) firings, rows \(pre.rowOrigin)")
        #expect(pre.statistics.rowsRemoved == 1 && pre.columnOrigin == [0, 1, 2] && pre.usedRulesBeyondV01)
        #expect(pre.reduced.rl == [2, -inf] && pre.reduced.ru == [10, 9], "[\(pre.reduced.rl), \(pre.reduced.ru)]")
        let before = Presolve.run(lp, options: Self.beforeDuplicateRows)
        #expect(before.statistics.fired(.duplicateRows) == 0 && before.rowOrigin == [0, 1, 2], "rows \(before.rowOrigin)")
        guard pre.rowOrigin == [0, 2] && pre.columnOrigin == [0, 1, 2] else { return }
        // On the merged row: 2 (the end the removed row gave), 10 (the kept row's own end), 4.
        for z in [[2, 0, 0], [4, 3, 0], [1, 1, 1]] as [[Double]] {
            let inReduced = pre.reduced.maxViolation(at: z)
            let x = pre.expandPrimal(z)
            let violation = lp.maxViolation(at: x)
            #expect(inReduced.bounds == 0 && inReduced.rows == 0, "z = \(z): not a point of the reduced problem, \(inReduced)")
            #expect(x == z && violation.bounds == 0 && violation.rows == 0, "z = \(z): x = \(x), violation \(violation)")
            #expect(lp.objective(at: x) == pre.reduced.objective(at: z), "z = \(z)")
        }
    }

    // MARK: - PRE-17.1: the order of a pass

    /// PRE-17.1. A pass runs the rules in the order of §7.4: the singleton rows before
    /// rule P7 (duplicate rows), which comes after the empty rows and columns and before P8.
    ///
    /// How the order shows: rows 0 and 1 are `x₀ ≥ 1` and `2x₀ ≥ 4`, two rows of one column
    /// and so multiples of one another. Both the singleton-row rule and rule P7 can take
    /// them, and whichever runs first in the first pass does. In the order of §7.4 the
    /// singleton-row rule turns both into the bound `x₀ ≥ 2` (2 firings) and P7 never sees
    /// them. With P7 ahead of the singleton rows, as it was before this step, P7 merges
    /// row 1 into row 0 (1 firing more of P7) and one singleton row is left (1 firing less).
    /// Rows 2 to 4 over the other three columns are the model of
    /// `duplicateRowsAreInTheDefaultRules`: a pair of longer rows that only P7 can take, so
    /// the count of P7 is 1 and not 0, which a run with the rule off would also give.
    @Test func theRulesRunInTheOrderOfTheSpecification() {
        let lp = denseLP(
            rows: [[1, 0, 0, 0], [2, 0, 0, 0], [0, 1, 2, 1], [0, 2, 4, 2], [0, 1, -1, 3]],
            rl: [1, 4, 1, 4, -inf], ru: [inf, inf, 10, 30, 9], c: [1, 1, 2, 1],
            xl: [0, 0, 0, 0], xu: [9, 4, 3, 5])
        let pre = Presolve.run(lp)
        #expect(Presolve.Options().rules.contains([.duplicateRows, .singletonRows]))
        #expect(
            pre.statistics.fired(.singletonRows) == 2 && pre.statistics.fired(.duplicateRows) == 1,
            "singleton rows \(pre.statistics.fired(.singletonRows)), duplicate rows \(pre.statistics.fired(.duplicateRows))")
        // The answer does not depend on the order here: x₀ leaves at 2, its tighter bound.
        guard case .reduced = pre.outcome, !pre.columnOrigin.contains(0) else {
            Issue.record("\(pre.outcome), columns \(pre.columnOrigin)")
            return
        }
        let z = [Double](repeating: 0, count: pre.reduced.n)
        #expect(pre.expandPrimal(z)[0] == 2, "x = \(pre.expandPrimal(z))")
        print("PRE-17.1 order: singleton rows \(pre.statistics.fired(.singletonRows)), duplicate rows \(pre.statistics.fired(.duplicateRows)), rows \(pre.rowOrigin), columns \(pre.columnOrigin)")
    }

    // MARK: - PRE-17.2: the hashing rules run in at most two passes

    /// PRE-17.2. The hashing rules P7 and P8 run in at most two passes of a run: the
    /// workspace's `hashingPasses` is 2 on a model that offers a new duplicate in each of
    /// four passes, and what the later passes offer stays in the reduced problem.
    ///
    /// The model: four pairs of rows over y₀, y₁, y₂. Pair k is
    /// `1 ≤ y₀ + 2y₁ + (k+2)y₂ + t_k ≤ 20` and `4 ≤ 2y₀ + 4y₁ + 2(k+2)y₂ + 3t_k ≤ 60`:
    /// twice one another but for the column t_k (1 against 3), so a duplicate only once t_k
    /// has left; no two pairs are multiples of one another (the coefficient of y₂). A chain
    /// of singleton rows makes t_k leave in pass k, one link per pass, as in
    /// `aChainLongerThanThePassLimitLeavesAConsistentRemainder` (a singleton row gives its
    /// column a bound in one pass; the fixed column leaves at the start of the next):
    /// t₁ is fixed by its bounds (leaves in pass 1); `t₂ = 1` (pass 2); `s₃ = 1` and
    /// `t₃ + s₃ = 2` (s₃ leaves in pass 2, t₃ in pass 3); `r₄ = 1`, `s₄ + r₄ = 2` and
    /// `t₄ + s₄ = 2` (r₄ in pass 2, s₄ in pass 3, t₄ in pass 4). The rules are those of
    /// v0.1 with P7 and P8, so that nothing but the chain moves the model.
    ///
    /// Claimed: the count is 2; P7 fired twice (pairs 1 and 2); pairs 3 and 4 are both rows
    /// still, and in the reduced problem each is a pair of multiples (the duplicate was
    /// offered and not taken); the run is not infeasible; two points of the reduced problem
    /// (one of them on the end a merged row took from its removed row) expand to points of
    /// the model. With the default rules the count is at most 2 as well.
    @Test func hashingRulesRunAtMostTwice() {
        var rows: [[Double]] = []
        var rl: [Double] = []
        var ru: [Double] = []
        // Columns: y₀ y₁ y₂ | t₁ t₂ t₃ t₄ | s₃ s₄ | r₄.
        for k in 1...4 {
            var first = [Double](repeating: 0, count: 10)
            first[0] = 1; first[1] = 2; first[2] = Double(k + 2); first[2 + k] = 1
            var second = first.map { 2 * $0 }
            second[2 + k] = 3
            rows += [first, second]
            rl += [1, 4]
            ru += [20, 60]
        }
        func row(_ columns: [Int]) -> [Double] {
            var r = [Double](repeating: 0, count: 10)
            for j in columns { r[j] = 1 }
            return r
        }
        rows += [row([4]), row([7]), row([5, 7]), row([9]), row([8, 9]), row([6, 8])]
        rl += [1, 1, 2, 1, 2, 2]
        ru += [1, 1, 2, 1, 2, 2]
        var xl = [Double](repeating: 0, count: 10)
        var xu = [Double](repeating: 5, count: 10)
        for j in 0..<3 { xu[j] = 4 }
        xl[3] = 1; xu[3] = 1
        let lp = denseLP(rows: rows, rl: rl, ru: ru, c: [Double](repeating: 1, count: 10), xl: xl, xu: xu)
        #expect(PresolveWorkspace.hashingPassLimit == 2)

        let options = Presolve.Options(rules: Presolve.Options.Rules.v01.union([.duplicateRows, .duplicateColumns]))
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: options)
        #expect(workspace.hashingPasses == 0)
        let halt = workspace.runPasses(stop: { false })
        #expect(halt == nil, "the run ended with \(String(describing: halt))")
        #expect(workspace.hashingPasses == 2, "the hashing rules ran in \(workspace.hashingPasses) passes")
        let pre = workspace.assemble()
        #expect(pre.outcome == .reduced, "\(pre.outcome)")
        #expect(pre.statistics.fired(.duplicateRows) == 2, "P7 fired \(pre.statistics.fired(.duplicateRows)) times")
        #expect(pre.rowOrigin == [0, 2, 4, 5, 6, 7] && pre.columnOrigin == [0, 1, 2], "rows \(pre.rowOrigin), columns \(pre.columnOrigin)")
        print("PRE-17.2 hashing: passes with the hashing rules \(workspace.hashingPasses), duplicate rows fired \(pre.statistics.fired(.duplicateRows)), duplicate columns fired \(pre.statistics.fired(.duplicateColumns)), rows \(pre.rowOrigin), columns \(pre.columnOrigin)")
        guard pre.rowOrigin == [0, 2, 4, 5, 6, 7] && pre.columnOrigin == [0, 1, 2] else { return }
        // Pairs 3 and 4 are duplicates in the reduced problem: offered in passes 3 and 4.
        var dense = [[Double]](repeating: [Double](repeating: 0, count: 3), count: 6)
        let a = pre.reduced.a
        for j in 0..<3 {
            for p in a.colStart[j]..<a.colStart[j + 1] { dense[Int(a.rowIndex[p])][j] = a.values[p] }
        }
        #expect(dense[3] == dense[2].map { 2 * $0 } && dense[5] == dense[4].map { 2 * $0 }, "\(dense)")
        #expect(pre.reduced.rl[0] == 0.5 && pre.reduced.ru[0] == 19, "[\(pre.reduced.rl[0]), \(pre.reduced.ru[0])]")
        // (1, 1, 1) inside every row; (0.5, 0, 0) on the lower end of the merged rows, which
        // is the removed row's, and on the lower end of the second row of pairs 3 and 4.
        for z in [[1, 1, 1], [0.5, 0, 0]] as [[Double]] {
            let inReduced = pre.reduced.maxViolation(at: z)
            let x = pre.expandPrimal(z)
            let violation = lp.maxViolation(at: x)
            #expect(inReduced.bounds == 0 && inReduced.rows == 0, "z = \(z): not a point of the reduced problem, \(inReduced)")
            #expect(x == z + [Double](repeating: 1, count: 7), "z = \(z): x = \(x)")
            #expect(violation.bounds == 0 && violation.rows == 0, "z = \(z): x = \(x), violation \(violation)")
        }

        // The default rules: every rule P2 to P8 beside the chain. The limit holds.
        var byDefault = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Presolve.Options())
        let defaultHalt = byDefault.runPasses(stop: { false })
        #expect(defaultHalt == nil, "by default the run ended with \(String(describing: defaultHalt))")
        #expect(byDefault.hashingPasses >= 1 && byDefault.hashingPasses <= 2, "by default \(byDefault.hashingPasses) passes")
        let defaultPre = byDefault.assemble()
        print("PRE-17.2 hashing, default rules: passes with the hashing rules \(byDefault.hashingPasses), duplicate rows fired \(defaultPre.statistics.fired(.duplicateRows)), duplicate columns fired \(defaultPre.statistics.fired(.duplicateColumns)), rows \(defaultPre.rowOrigin), columns \(defaultPre.columnOrigin)")
    }

    // MARK: - PRE-17.3: every plant at once

    /// PRE-17.3. Instance `seed` of the 50: one base (`plantingBase`), then six rows planted on
    /// it (every row kind: redundant, forcing, duplicate) and fourteen columns (every column
    /// kind: slack, free singleton, dominated, proportional duplicate, dominated duplicate,
    /// implied free singleton, bounded singleton), all in the one model. Rows first, then
    /// columns, as the generator asks: its second stage keeps the first one's rows and the
    /// sources of its duplicate rows out of every planted column, and takes no planted column
    /// into a new row (a free singleton's row may take a column's duplicate), so the plants
    /// sit on disjoint rows and columns by construction and no plant destroys the structure
    /// another one needs. The known point and its objective are the generator's.
    private static func everyPlantInstance(_ seed: UInt64) -> PlantedInstance {
        let rows = InstanceGenerator.planted(plantingBase(seed), rows: 6, seed: seed, kinds: PlantedRowKind.allCases)
        return InstanceGenerator.planted(rows, columns: 14, seed: seed &+ 500, kinds: PlantedColumnKind.everyKind)
    }

    /// The planted counts per kind of an instance, which step PRE-17.4 compares with what
    /// `Statistics` counts as removed.
    private static func plantedCounts(_ planted: PlantedInstance) -> (rows: [PlantedRowKind: Int], columns: [PlantedColumnKind: Int]) {
        var rows: [PlantedRowKind: Int] = [:]
        var columns: [PlantedColumnKind: Int] = [:]
        for row in planted.plantedRows { rows[row.kind, default: 0] += 1 }
        for column in planted.plantedColumns { columns[column.kind, default: 0] += 1 }
        return (rows, columns)
    }

    /// PRE-17.3. On the 50 instances of `everyPlantInstance`, with the default rules (P2 to P8):
    /// the run is not infeasible; it reaches a fixed point within 20 passes, which is read from
    /// the workspace (`changed` is false when `runPasses` returns with `maxPasses: 20`: the
    /// loop ended because a pass changed nothing, not because the passes ran out) and from the
    /// outcome (the run with `maxPasses: 40` gives the same rows, columns, bounds and costs of
    /// the reduced problem); and the known point, taken to the reduced problem and expanded
    /// back, is feasible for the model with the known objective to 1e-9, the reduced problem
    /// having the same objective at the reduced point. The known point is expanded, not a
    /// solved optimum: the Core tests have no engine, and the other planted tests of this
    /// file do the same. A duplicate that a third or later pass makes stays in the reduced
    /// problem (PRE-17.2); the planted ones are in the model from the start, so they are
    /// offered in the first two passes. Prints one line per kind: planted and removed counts
    /// over the 50 (a planted row is removed when its index is not in `rowOrigin`, a planted
    /// column when its index is not in `columnOrigin`) and the instances that carry the kind.
    @Test func everyPlantAtOnceReachesAFixedPoint() {
        var plantedRows: [PlantedRowKind: Int] = [:]
        var removedRows: [PlantedRowKind: Int] = [:]
        var carryingRows: [PlantedRowKind: Int] = [:]
        var plantedColumns: [PlantedColumnKind: Int] = [:]
        var removedColumns: [PlantedColumnKind: Int] = [:]
        var carryingColumns: [PlantedColumnKind: Int] = [:]
        var mostHashing = 0
        for seed in UInt64(0)..<50 {
            let planted = Self.everyPlantInstance(seed)
            let lp = planted.lp
            let counts = Self.plantedCounts(planted)
            for (kind, count) in counts.rows { plantedRows[kind, default: 0] += count; carryingRows[kind, default: 0] += 1 }
            for (kind, count) in counts.columns { plantedColumns[kind, default: 0] += count; carryingColumns[kind, default: 0] += 1 }

            let options = Presolve.Options(maxPasses: 20)
            var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: options)
            let halt = workspace.runPasses(stop: { false })
            #expect(halt == nil, "seed \(seed): the run ended with \(String(describing: halt))")
            #expect(!workspace.changed, "seed \(seed): the 20 passes ran out with a change in the last one")
            mostHashing = Swift.max(mostHashing, workspace.hashingPasses)

            let pre = Presolve.run(lp, options: options)
            if case .infeasible(let reason) = pre.outcome {
                Issue.record("seed \(seed): a feasible problem was declared infeasible: \(reason)")
                continue
            }
            let longer = Presolve.run(lp, options: Presolve.Options(maxPasses: 40))
            #expect(
                pre.rowOrigin == longer.rowOrigin && pre.columnOrigin == longer.columnOrigin
                    && pre.reduced.xl == longer.reduced.xl && pre.reduced.xu == longer.reduced.xu
                    && pre.reduced.rl == longer.reduced.rl && pre.reduced.ru == longer.reduced.ru
                    && pre.reduced.c == longer.reduced.c && pre.reduced.c0 == longer.reduced.c0,
                "seed \(seed): 20 passes and 40 passes give different reduced problems")

            let keptRows = Set(pre.rowOrigin)
            let keptColumns = Set(pre.columnOrigin)
            for row in planted.plantedRows where !keptRows.contains(Int32(row.index)) { removedRows[row.kind, default: 0] += 1 }
            for column in planted.plantedColumns where !keptColumns.contains(Int32(column.index)) {
                removedColumns[column.kind, default: 0] += 1
            }

            let known = lp.internalObjective(at: planted.primal)
            let reducedX = pre.reducePrimal(planted.primal)
            let inReduced = pre.reduced.maxViolation(at: reducedX)
            #expect(inReduced.bounds <= 1e-9 && inReduced.rows <= 1e-9, "seed \(seed): the reduced point: \(inReduced)")
            #expect(abs(pre.reduced.internalObjective(at: reducedX) - known) <= 1e-9, "seed \(seed): reduced objective")
            let x = pre.expandPrimal(reducedX)
            let violation = lp.maxViolation(at: x)
            #expect(violation.bounds <= 1e-9 && violation.rows <= 1e-9, "seed \(seed): the expanded point: \(violation)")
            #expect(abs(lp.internalObjective(at: x) - known) <= 1e-9, "seed \(seed): expanded objective")
            #expect(abs(lp.objective(at: x) - planted.objective) <= 1e-9, "seed \(seed): the known objective")
        }
        #expect(mostHashing <= 2)
        for kind in PlantedRowKind.allCases {
            let planted = plantedRows[kind, default: 0]
            #expect(planted > 0, "no planted row of kind \(kind.rawValue) on the 50 instances")
            print("PRE-17.3 row kind \(kind.rawValue): planted \(planted), removed \(removedRows[kind, default: 0]), instances carrying it \(carryingRows[kind, default: 0]) of 50")
        }
        for kind in PlantedColumnKind.everyKind {
            let planted = plantedColumns[kind, default: 0]
            #expect(planted > 0, "no planted column of kind \(kind.rawValue) on the 50 instances")
            print("PRE-17.3 column kind \(kind.rawValue): planted \(planted), removed \(removedColumns[kind, default: 0]), instances carrying it \(carryingColumns[kind, default: 0]) of 50")
        }
    }

    // MARK: - PRE-17.4: the statistics count the plants

    /// PRE-17.4. On the 50 instances of `everyPlantInstance`, with the default rules, the
    /// statistics of `Presolve.run`: `rowsRemoved` and `columnsRemoved` are exactly what left
    /// the problem (the model's rows and columns less the reduced problem's: nothing a rule
    /// removes goes uncounted); `rowsRemoved` is at least the planted rows (all three kinds
    /// are planted to leave) and `columnsRemoved` at least the planted columns of the kinds
    /// planted to leave (every kind but `boundedSingleton`, which rule P6 must keep and
    /// which is not counted); and over the 50 `fired` is positive for the rule of every
    /// planted kind (redundant: P2; forcing: P3; dominated: P4; slack: P5; free and implied
    /// free singleton: P6; duplicate row: P7; the two duplicate columns: P8). A planted row
    /// or column may leave by another rule than its kind's, so per instance the rule of a
    /// kind the instance carries is counted where it did not fire and printed, not asserted.
    /// Prints one line per rule (`fired`, rows, columns and bounds over the 50), and one line
    /// per planted column of a leaving kind that stays, with what a second run on the reduced
    /// problem (two fresh hashing passes) does with it.
    @Test func statisticsCountThePlants() {
        let rowRule: [PlantedRowKind: Presolve.Options.Rules] = [
            .redundant: .redundantRows, .forcing: .forcingRows, .duplicate: .duplicateRows,
        ]
        let columnRule: [PlantedColumnKind: Presolve.Options.Rules] = [
            .slack: .slackColumns, .freeSingleton: .freeColumnSingletons, .impliedFreeSingleton: .freeColumnSingletons,
            .dominated: .dominatedColumns, .duplicateProportional: .duplicateColumns, .duplicateDominated: .duplicateColumns,
        ]
        let rules: [(String, Presolve.Options.Rules)] = [
            ("fixedColumns", .fixedColumns), ("singletonRows", .singletonRows), ("emptyRows", .emptyRows),
            ("emptyColumns", .emptyColumns), ("integerRounding", .integerRounding), ("P2 redundantRows", .redundantRows),
            ("P3 forcingRows", .forcingRows), ("P4 dominatedColumns", .dominatedColumns), ("P5 slackColumns", .slackColumns),
            ("P6 freeColumnSingletons", .freeColumnSingletons), ("P7 duplicateRows", .duplicateRows),
            ("P8 duplicateColumns", .duplicateColumns),
        ]
        var fired = [Int](repeating: 0, count: rules.count)
        var instancesFired = [Int](repeating: 0, count: rules.count)
        var rowsRemoved = 0, columnsRemoved = 0, boundsTightened = 0, rowBoundsTightened = 0
        var plantedRows = 0, plantedLeavingColumns = 0
        var notFiredRows: [PlantedRowKind: Int] = [:]
        var notFiredColumns: [PlantedColumnKind: Int] = [:]
        for seed in UInt64(0)..<50 {
            let planted = Self.everyPlantInstance(seed)
            let lp = planted.lp
            let counts = Self.plantedCounts(planted)
            let options = Presolve.Options(maxPasses: 20)
            let pre = Presolve.run(lp, options: options)
            if case .infeasible(let reason) = pre.outcome {
                Issue.record("seed \(seed): a feasible problem was declared infeasible: \(reason)")
                continue
            }
            let statistics = pre.statistics
            #expect(statistics.rowsRemoved == lp.m - pre.rowOrigin.count, "seed \(seed): rows counted \(statistics.rowsRemoved), gone \(lp.m - pre.rowOrigin.count)")
            #expect(statistics.columnsRemoved == lp.n - pre.columnOrigin.count, "seed \(seed): columns counted \(statistics.columnsRemoved), gone \(lp.n - pre.columnOrigin.count)")
            let rowsPlanted = counts.rows.values.reduce(0, +)
            let columnsPlanted = counts.columns.filter { $0.key != .boundedSingleton }.values.reduce(0, +)
            #expect(statistics.rowsRemoved >= rowsPlanted, "seed \(seed): rows removed \(statistics.rowsRemoved), planted \(rowsPlanted)")
            #expect(statistics.columnsRemoved >= columnsPlanted, "seed \(seed): columns removed \(statistics.columnsRemoved), planted to leave \(columnsPlanted)")
            plantedRows += rowsPlanted
            plantedLeavingColumns += columnsPlanted
            rowsRemoved += statistics.rowsRemoved
            columnsRemoved += statistics.columnsRemoved
            boundsTightened += statistics.boundsTightened
            rowBoundsTightened += statistics.rowBoundsTightened
            for (k, rule) in rules.enumerated() {
                fired[k] += statistics.fired(rule.1)
                if statistics.fired(rule.1) > 0 { instancesFired[k] += 1 }
            }
            for (kind, rule) in rowRule where counts.rows[kind, default: 0] > 0 && statistics.fired(rule) == 0 {
                notFiredRows[kind, default: 0] += 1
            }
            for (kind, rule) in columnRule where counts.columns[kind, default: 0] > 0 && statistics.fired(rule) == 0 {
                notFiredColumns[kind, default: 0] += 1
            }
            // A planted column of a leaving kind that stays: what a second run does with it.
            let stays = planted.plantedColumns.filter { $0.kind != .boundedSingleton && pre.columnOrigin.contains(Int32($0.index)) }
            if !stays.isEmpty {
                var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: options)
                _ = workspace.runPasses(stop: { false })
                let again = Presolve.run(pre.reduced, options: options)
                for column in stays {
                    let inReduced = pre.columnOrigin.firstIndex(of: Int32(column.index))!
                    let leavesAgain = !again.columnOrigin.contains(Int32(inReduced))
                    print("PRE-17.4 stays: seed \(seed), column \(column.index), kind \(column.kind.rawValue), bounds [\(pre.reduced.xl[inReduced]), \(pre.reduced.xu[inReduced])], cost \(pre.reduced.c[inReduced]); hashing passes of the run \(workspace.hashingPasses) of limit \(PresolveWorkspace.hashingPassLimit), P8 fired \(statistics.fired(.duplicateColumns)); a second run on the reduced problem \(leavesAgain ? "removes it" : "keeps it") (P8 fired \(again.statistics.fired(.duplicateColumns)), columns removed \(again.statistics.columnsRemoved), rows removed \(again.statistics.rowsRemoved))")
                }
            }
        }
        for (kind, rule) in rowRule {
            let k = rules.firstIndex { $0.1 == rule }!
            #expect(fired[k] > 0, "rule \(rules[k].0) of the planted row kind \(kind.rawValue) never fired")
        }
        for (kind, rule) in columnRule {
            let k = rules.firstIndex { $0.1 == rule }!
            #expect(fired[k] > 0, "rule \(rules[k].0) of the planted column kind \(kind.rawValue) never fired")
        }
        for (k, rule) in rules.enumerated() {
            print("PRE-17.4 rule \(rule.0): fired \(fired[k]) on \(instancesFired[k]) of 50 instances")
        }
        print("PRE-17.4 totals over 50: rows removed \(rowsRemoved) (planted \(plantedRows)), columns removed \(columnsRemoved) (planted to leave \(plantedLeavingColumns)), column bounds tightened \(boundsTightened), row ends tightened by P7 \(rowBoundsTightened)")
        // A measured number of these 50 instances (2026-12-14), not a derived one: the ends
        // that the kept rows of rule P7 took from their duplicates.
        #expect(rowBoundsTightened == 7)
        for kind in PlantedRowKind.allCases {
            print("PRE-17.4 row kind \(kind.rawValue): instances carrying it where its rule did not fire \(notFiredRows[kind, default: 0])")
        }
        for kind in PlantedColumnKind.everyKind where kind != .boundedSingleton {
            print("PRE-17.4 column kind \(kind.rawValue): instances carrying it where its rule did not fire \(notFiredColumns[kind, default: 0])")
        }
    }

    /// PRE-17.4. `Statistics.rowBoundsTightened` counts the ends a kept row takes from the
    /// duplicate merged into it. Two columns in [0, 10] with costs 1 and 2, row 0 is
    /// `2 ≤ x0 + x1 ≤ 8`, row 1 a multiple of it; rule P7 alone (`[.duplicateRows]`), so no
    /// other rule can take a row or a column. (a) `2 ≤ 2x0 + 2x1 ≤ 20` is `[1, 10]` in row
    /// 0's units and supplies neither end: 0, row 0 stays `[2, 8]`. (b) `6 ≤ … ≤ 20` is
    /// `[3, 10]`, the lower end only: 1, `[3, 8]`. (c) `6 ≤ … ≤ 14` is `[3, 7]`, both: 2,
    /// `[3, 7]`. (d) the negative multiple `−20 ≤ −2x0 − 2x1 ≤ −6` is `[3, 10]`, its upper
    /// end becoming row 0's lower one: 1, `[3, 8]`. In each: P7 fired once, one row removed,
    /// row 0 kept, no column bound counted.
    @Test func rowEndsTightenedByAMergeAreCounted() {
        let cases: [(name: String, factor: Double, rl: Double, ru: Double, count: Int, lower: Double, upper: Double)] = [
            ("a", 2, 2, 20, 0, 2, 8), ("b", 2, 6, 20, 1, 3, 8), ("c", 2, 6, 14, 2, 3, 7), ("d", -2, -20, -6, 1, 3, 8),
        ]
        for item in cases {
            let lp = denseLP(
                rows: [[1, 1], [item.factor, item.factor]], rl: [2, item.rl], ru: [8, item.ru], c: [1, 2], xl: [0, 0],
                xu: [10, 10])
            let pre = Presolve.run(lp, options: Presolve.Options(rules: [.duplicateRows]))
            let statistics = pre.statistics
            print("PRE-17.4 case \(item.name): rowOrigin \(pre.rowOrigin), kept row [\(pre.reduced.rl), \(pre.reduced.ru)], rowBoundsTightened \(statistics.rowBoundsTightened), P7 fired \(statistics.fired(.duplicateRows)), rows removed \(statistics.rowsRemoved), columns removed \(statistics.columnsRemoved), boundsTightened \(statistics.boundsTightened)")
            #expect(pre.rowOrigin == [0], "case \(item.name)")
            #expect(statistics.rowBoundsTightened == item.count, "case \(item.name)")
            #expect(statistics.fired(.duplicateRows) == 1, "case \(item.name)")
            #expect(statistics.fired(.all) == 1, "case \(item.name)")
            #expect(statistics.rowsRemoved == 1 && statistics.columnsRemoved == 0, "case \(item.name)")
            #expect(statistics.boundsTightened == 0, "case \(item.name)")
            #expect(pre.reduced.rl == [item.lower] && pre.reduced.ru == [item.upper], "case \(item.name)")
        }
    }
}
