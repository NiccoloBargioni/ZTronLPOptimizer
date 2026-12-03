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
    private static let twoSingletons = denseLP(
        rows: [[1, 0], [2, 0], [1, 1]], rl: [1, 4, 5], ru: [inf, inf, inf], c: [3, 1], xl: [0, 0], xu: [inf, inf])

    @Test func ofSeveralRowsOnOneColumnTheTightestClaimsTheDual() {
        let lp = Self.twoSingletons
        let pre = Presolve.run(lp)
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
        let pre = Presolve.run(lp)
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
        let pre = Presolve.run(feasible)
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
        let pre = Presolve.run(fine)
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
        let preDown = Presolve.run(down)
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
        let pre = Presolve.run(lp)
        #expect(pre.outcome == .reduced)
        #expect(pre.reduced.xl == [2, 0] && pre.reduced.m == 1)
        #expect(Presolve.run(lp, mode: .boundsOnly).reduced.xl == [2, 0])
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
        #expect(pre.reduced.rl == lp.rl && pre.reduced.ru == lp.ru)        // rows are untouched
        #expect(pre.reduced.xl == [1.5, 1, 4])                              // singleton row, rounding
        #expect(pre.reduced.xu == [inf, 2, 4])
        #expect(pre.expandPrimal([1.5, 1, 4]) == [1.5, 1, 4])
        #expect(pre.columnOrigin == [0, 1, 2] && pre.rowOrigin == [0, 1])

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
        for seed in 0..<60 {
            let lp = RandomProblems.everyShape(rows: 3 + seed % 7, columns: 4 + seed % 9, seed: UInt64(seed) &* 31 &+ 5)
            let pre = Presolve.run(lp)
            if case .infeasible = pre.outcome { continue }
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
            #expect(maxAbsDifference(expandedX, x) <= 1e-9, "seed \(seed): primal")
            let expandedY = pre.expandDual(reducedY)
            #expect(optimalityViolation(decorated, x: expandedX, y: expandedY) <= 1e-7, "seed \(seed): postsolved duals")
            #expect(abs(dualObjective(decorated, expandedY) - objective) <= 1e-7 * (1 + abs(objective)), "seed \(seed): dual objective")
        }
        // The decoration really produced what this test is about.
        #expect(singletonRows > 150 && removedColumns > 40)
        #expect(dualsOnARelaxedSide > 0)                  // … and a dual on a side P2 relaxed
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
            // Rows are never removed in `.boundsOnly`: the rule does nothing there.
            let boundsOnly = Presolve.run(planted.lp, mode: .boundsOnly, options: Self.withRedundantRows)
            #expect(boundsOnly.isIdentityMapping && boundsOnly.statistics.fired(.redundantRows) == 0, "seed \(seed)")
            #expect(boundsOnly.reduced.rl == planted.lp.rl && boundsOnly.reduced.ru == planted.lp.ru, "seed \(seed)")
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
        // in the same pass; in `.boundsOnly` the row keeps both sides.
        let mirror = denseLP(rows: [[1, 1]], rl: [-5], ru: [1], c: [-1, -2], xl: [0, 0], xu: [1, 1])
        let mirrored = Presolve.run(mirror, options: Self.withRedundantRows)
        #expect(mirrored.reduced.rl == [-inf] && mirrored.reduced.ru == [1] && mirrored.statistics.rowsRemoved == 0)
        let oneSided = denseLP(rows: [[1, 1]], rl: [-inf], ru: [5], c: [1, 2], xl: [0, 0], xu: [1, 1])
        let gone = Presolve.run(oneSided, options: .init(rules: Self.withRedundantRows.rules, maxPasses: 1))
        #expect(gone.rowOrigin.isEmpty && gone.statistics.fired(.redundantRows) == 1 && gone.statistics.rowsRemoved == 1)
        let boundsOnly = Presolve.run(lp, mode: .boundsOnly, options: Self.withRedundantRows)
        #expect(boundsOnly.isIdentityMapping && boundsOnly.reduced.ru == [5] && boundsOnly.statistics.fired(.redundantRows) == 0)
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
        // The default rules give the same.
        #expect(Presolve.run(lp).rowOrigin == [0] && Presolve.run(mirror).rowOrigin == [0])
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
        #expect(Rules.all.contains(.forcingRows) && Rules.all == Rules.v01.union([.redundantRows, .forcingRows]))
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
            // In `.boundsOnly` nothing is removed or fixed: the rule does nothing, and the
            // bounds are those the rules of v0.1 leave (a singleton row of the base tightens).
            let boundsOnly = Presolve.run(lp, mode: .boundsOnly, options: Self.withForcingRows)
            let v01Only = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: .v01))
            #expect(boundsOnly.isIdentityMapping && boundsOnly.statistics.fired(.forcingRows) == 0, "seed \(seed)")
            #expect(boundsOnly.reduced.xl == v01Only.reduced.xl && boundsOnly.reduced.xu == v01Only.reduced.xu, "seed \(seed)")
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
        // Not without the rule, not in `.boundsOnly`, and not the row of the review of PRE-06.
        #expect(Presolve.run(lp, options: .init(rules: .v01)).rowOrigin == [0, 1])
        #expect(Presolve.run(lp, mode: .boundsOnly, options: Self.withForcingRows).isIdentityMapping)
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
            case .fixedColumn, .emptyColumn, .relaxedRowSide: break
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
}
