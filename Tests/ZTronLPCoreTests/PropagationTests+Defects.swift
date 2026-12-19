// Defect tests for the fix pass of `LinearPropagator` (specification v0.2 §8.2, rows PRP-01.1
// to PRP-01.8): the findings of the review of PRP-01.6 (R1 to R6), the holes found by the check
// of the rule (H-A to H-G) and the mutant killers K1 to K5, as listed in
// verification/implementation/handoff/DECISIONS-PRP-01-fix-pass.md.
//
// The propagator answers to the incumbent test `IncumbentRule.admits` (§4.1): it never excludes
// a point that rule admits, and `.infeasible` says that no admitted point exists. Each red test
// fails on the code before the fix, at the expectation that pins its defect, and passes after
// it. The killers K3, K4 and K5 pass before and after and fail on the mutant they name; K1 and
// K2 pin thresholds that come with the fix, so they fail before it too.
//
// The expected values are those of the amended rows and of the decisions, as the Python
// prototype of the amended rule computed them (verification/implementation/handoff/
// precheck-prp01/amended.py; every instance under the code before the fix, the brief's rule and
// the amended rule in instances.out beside it).
// Only API that exists before and after the fix is used. Notation: τ = 1e-7 (the default
// feasibility tolerance), r = 1e4 × 2⁻⁵² (the rule's allowance for rounding), u_i =
// min(1, largest abs(a_ij)) or 1 for a row without a nonzero, E the allowance of a row (§8.2).

import Testing
@testable import ZTronLPCore

/// τ: `Tolerances.default.primalFeasibility`.
fileprivate let tau = 1e-7
/// r: the incumbent rule's allowance for rounding, 1e4 units in the last place.
fileprivate let roundoff = 1e4 * Double.ulpOfOne

/// A copy of `IncumbentRule` from `Sources/ZTronLPBranchAndBound/IncumbentRule.swift`
/// (specification §4.1), verbatim but for two lines: r is written out as its value, and since
/// 2026-12-17 the rule refuses a row with a bound whose magnitude overflows, which this copy
/// admits, as the rule did before.
/// So it admits every point the rule admits, and a propagator that excludes none of its
/// points excludes none of the rule's. The rule lives in the module ZTronLPBranchAndBound,
/// which this test target does not import; the propagator answers to it.
fileprivate enum IncumbentRule {
    /// Allowance for rounding, relative to the magnitudes a value is computed from (the sum of
    /// |aᵢⱼ·xⱼ| for a row activity, |bound| for a column): 1e4 units in the last place. It keeps
    /// a feasible point with large values from being rejected for the rounding of A·x or of the
    /// LP solve behind it; at 2.2e-12 it stays below one unit of integer data up to 4.5e11.
    static var roundoff: Double { 1e4 * Double.ulpOfOne }

    /// Whether `point` may become an incumbent of `lp`: every value finite, every integer
    /// column exactly integral, every column bound met within `feasibility` (absolute, plus
    /// rounding), every row bound met within `feasibility` in the model's units and in the
    /// row's own units (the row divided by its largest coefficient), plus rounding.
    static func admits(_ point: [Double], on lp: CompiledLP, feasibility: Double) -> Bool {
        guard point.count == lp.n else { return false }
        for column in lp.integerColumns {
            let v = point[Int(column)]
            if v != v.rounded() { return false }
        }
        for j in 0..<lp.n {
            let v = point[j]
            guard v.isFinite else { return false }
            if v < lp.xl[j] - (feasibility + roundoff * Swift.abs(lp.xl[j])) { return false }
            if v > lp.xu[j] + (feasibility + roundoff * Swift.abs(lp.xu[j])) { return false }
        }
        var activity = [Double](repeating: 0, count: lp.m)
        var magnitude = [Double](repeating: 0, count: lp.m)
        var largest = [Double](repeating: 0, count: lp.m)
        let a = lp.a
        for j in 0..<lp.n {
            let v = point[j]
            for p in a.colStart[j]..<a.colStart[j + 1] {
                let i = Int(a.rowIndex[p])
                let term = a.values[p] * v
                activity[i] += term
                magnitude[i] += Swift.abs(term)
                largest[i] = Swift.max(largest[i], Swift.abs(a.values[p]))
            }
        }
        for i in 0..<lp.m {
            // A row without coefficients has no units of its own.
            let unit = largest[i] > 0 ? Swift.min(1, largest[i]) : 1
            let slack = feasibility * unit + roundoff * magnitude[i]
            if !(activity[i] >= lp.rl[i] - slack && activity[i] <= lp.ru[i] + slack) { return false }
        }
        return true
    }
}

/// The problem with the one row `rl ≤ Σ coefficients[j]·x_j ≤ ru` over the column bounds `xl`,
/// `xu`. Every coefficient is stored as it is given, a zero included (the pattern of
/// `PropagationTests.oneRow`).
fileprivate func oneRowProblem(
    _ coefficients: [Double], rl: Double, ru: Double, xl: [Double], xu: [Double], integerColumns: [Int32] = []
) -> CompiledLP {
    let n = coefficients.count
    return CompiledLP(
        a: SparseCSC(
            rows: 1, cols: Int32(n), colStart: Array(0...n), rowIndex: [Int32](repeating: 0, count: n),
            values: coefficients),
        c: [Double](repeating: 0, count: n), xl: xl, xu: xu, rl: [rl], ru: [ru], integerColumns: integerColumns)
}

/// The problem with the rows `rl[i] ≤ Σ rows[i][j]·x_j ≤ ru[i]`; a coefficient of 0 is not
/// stored (the pattern of `PropagationTests.problem`).
fileprivate func rowsProblem(
    _ rows: [[Double]], rl: [Double], ru: [Double], xl: [Double], xu: [Double], integerColumns: [Int32] = []
) -> CompiledLP {
    var entries: [(row: Int, col: Int, value: Double)] = []
    for (i, row) in rows.enumerated() {
        for (j, value) in row.enumerated() where value != 0 { entries.append((i, j, value)) }
    }
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: rows.count, cols: xl.count, entries),
        c: [Double](repeating: 0, count: xl.count), xl: xl, xu: xu, rl: rl, ru: ru,
        integerColumns: integerColumns)
}

/// A problem without rows over the column bounds `xl`, `xu`.
fileprivate func rowlessProblem(xl: [Double], xu: [Double], integerColumns: [Int32] = []) -> CompiledLP {
    CompiledLP(
        a: SparseCSC(rows: 0, cols: xl.count), c: [Double](repeating: 0, count: xl.count), xl: xl, xu: xu,
        rl: [], ru: [], integerColumns: integerColumns)
}

/// A new propagator over `lp` with every row taken off the queue, so that what one
/// `tighten(row:)` queues can be seen.
fileprivate func drainedPropagator(_ lp: CompiledLP, tolerances: Tolerances = .default) -> LinearPropagator {
    var propagator = LinearPropagator(lp, tolerances: tolerances)
    while propagator.nextRow() != nil {}
    return propagator
}

/// Whether the working bounds of `propagator` keep `point`, by the measure of PRP-01.8
/// (`noAdmittedPointIsExcluded`): an integer coordinate within its bounds, a continuous one
/// within τ + r·abs(bound) of each bound, τ being the propagator's feasibility tolerance. Says
/// nothing about the verdict, which each test asserts on its own.
fileprivate func keeps(_ point: [Double], _ propagator: LinearPropagator) -> Bool {
    let lp = propagator.lp
    let integer = lp.integerMask()
    let feasibility = propagator.tolerances.primalFeasibility
    for j in 0..<lp.n {
        let v = point[j]
        let lower = propagator.lower[j]
        let upper = propagator.upper[j]
        if integer[j] {
            if !(lower <= v && v <= upper) { return false }
        } else if !(v >= lower - (feasibility + roundoff * Swift.abs(lower))
            && v <= upper + (feasibility + roundoff * Swift.abs(upper)))
        {
            return false
        }
    }
    return true
}

/// Whether `value` is within `tolerance` of `expected`.
fileprivate func near(_ value: Double, _ expected: Double, within tolerance: Double) -> Bool {
    Swift.abs(value - expected) <= tolerance
}

@Suite("LinearPropagator: defects of the review of PRP-01.6 and of the check of its rule")
struct PropagationTestsDefects {
    /// **R1** (review finding 1). Defect: the verdict of `propagate` depends on the order of the
    /// rows, because the implied bounds are exact while the clamps accept a point that misses a
    /// row by up to τ, but only when the other bound is already in place.
    ///
    /// - Instance: A: `1e-3·x ≤ 3e-3 − 5e-8` (= 0.00299995), B: the row `x ≥ 3`, x continuous
    ///   in [0, 10]; and A: `0.01·x ≤ 0.029999985`, B: `x ≥ 3`, x an integer in [0, 10]. Each
    ///   in the order A, B and in the order B, A; `propagate`. Row 1 is B in the first order
    ///   and A in the second.
    /// - Admitted point: none (the prototype found 0 of 114 candidates, and 0 of 13 for the
    ///   integer column): B needs x ≥ 3 − (τ + 3r) ≈ 2.9999999, A needs x ≤ 2.9999501. x = 3,
    ///   where the code before the fix fixes the column in the order B, A, is not admitted.
    /// - Before the fix: A, B: `.infeasible(row: 1)` (continuous upper 2.99995, integer [0, 2]).
    ///   B, A: `.consistent` with x fixed at [3, 3], work 7, queue empty, in both kinds.
    /// - After the fix: `.infeasible(row: 1)` in both orders and both kinds. Prototype: B, A
    ///   continuous lower 2.9999998999866757, upper 10, work 3; integer [3, 10], work 3.
    /// - Rule (§8.2; PRP-01.5 `theVerdictDoesNotDependOnTheOrderOfTheRows`): each implied
    ///   bound carries its row's allowance E′ and nothing is clamped, so a bound holds at every
    ///   admitted point and `.infeasible` says there is none, in either order.
    @Test("R1: the verdict does not depend on the order of the rows")
    func r1VerdictDoesNotDependOnTheOrderOfTheRows() {
        let inf = Double.infinity
        for (a, ru, integer) in [(1e-3, 3e-3 - 5e-8, false), (0.01, 0.029999985, true)] {
            let integerColumns: [Int32] = integer ? [0] : []
            let ab = rowsProblem(
                [[a], [1]], rl: [-inf, 3], ru: [ru, inf], xl: [0], xu: [10], integerColumns: integerColumns)
            let ba = rowsProblem(
                [[1], [a]], rl: [3, -inf], ru: [inf, ru], xl: [0], xu: [10], integerColumns: integerColumns)
            // No admitted point: neither 3 (what the order B, A keeps) nor A's own bound.
            #expect(!IncumbentRule.admits([3], on: ab, feasibility: tau))
            #expect(!IncumbentRule.admits([integer ? 2 : 2.99995], on: ab, feasibility: tau))

            var first = LinearPropagator(ab)
            let firstVerdict = first.propagate(workLimit: .max)
            #expect(firstVerdict == .infeasible(row: 1), "integer \(integer), order A, B")

            var second = LinearPropagator(ba)
            let secondVerdict = second.propagate(workLimit: .max)
            #expect(
                secondVerdict == .infeasible(row: 1),
                "integer \(integer), order B, A: bounds [\(second.lower[0]), \(second.upper[0])], work \(second.work)")
        }
    }

    /// **R2** (review finding 2). Defect: a row whose sides differ the wrong way by τ to 2τ·u_i
    /// is reported infeasible, or has its column fixed at the lower side, although the rule
    /// admits points between the sides.
    ///
    /// - Instance: `rl ≤ x ≤ 0.5`, x continuous in [0, 1], `propagate`, for rl = 0.50000015 and
    ///   rl = 0.50000005.
    /// - Admitted point: x = 0.500000075 for 0.50000015 (it misses each side by 7.5e-8 < τ) and
    ///   x = 0.500000025 for 0.50000005.
    /// - Before the fix: 0.50000015: `.infeasible(row: 0)`, work 0 (the sides test is
    ///   rl − ru > τ). 0.50000005: `.consistent` with x fixed at [0.50000005, 0.50000005].
    /// - After the fix: `.consistent`, x in [0.50000005, 0.5000001] and in
    ///   [0.49999995, 0.5000001] to 1e-11 (prototype: 0.5000000499977791 and
    ///   0.5000001000022208; 0.49999994999777936 and 0.5000001000022208).
    /// - Rule (D-F; PRP-01.5 `aRowWhoseSidesContradictIsReported`): the sides contradict only
    ///   when rl − ru > 2τ·u_i + 2r·(abs(rl) + abs(ru)) + 2·ulp(max(abs(rl), abs(ru))), here
    ///   2.0000444e-7; the implied bounds are rl − E′ and ru + E′. (`0.5000003 ≤ x ≤ 0.5`,
    ///   `.infeasible(row: 0)` before and after, is in PropagationTests.swift.)
    @Test("R2: sides that differ by τ to 2τ·u are not a contradiction")
    func r2SidesWithinTwiceTheToleranceAreNoContradiction() {
        for (rl, point, lower, upper) in [
            (0.50000015, 0.500000075, 0.50000005, 0.5000001), (0.50000005, 0.500000025, 0.49999995, 0.5000001),
        ] {
            let lp = oneRowProblem([1], rl: rl, ru: 0.5, xl: [0], xu: [1])
            #expect(IncumbentRule.admits([point], on: lp, feasibility: tau))
            var propagator = LinearPropagator(lp)
            let verdict = propagator.propagate(workLimit: .max)
            #expect(verdict == .consistent, "rl \(rl)")
            #expect(near(propagator.lower[0], lower, within: 1e-11), "rl \(rl): lower \(propagator.lower[0])")
            #expect(near(propagator.upper[0], upper, within: 1e-11), "rl \(rl): upper \(propagator.upper[0])")
            #expect(keeps([point], propagator), "rl \(rl)")
        }
    }

    /// **R3** (review finding 3). Defect: the verdicts measure a column by τ·max(1, abs(l)) and a
    /// row by an absolute τ, which disagree with the rule's τ + r·abs(bound) and
    /// τ·u_i + r·Σ abs(a_ij·x_j): admitted points are reported, and a column that no admitted
    /// point fits is fixed.
    ///
    /// - Instances and admitted points:
    ///   (a) x continuous given [0.3 + 1.5e-7, 0.3] (= [0.30000014999999997, 0.3]) with the row
    ///       0 ≤ x ≤ 1e12: x = 0.300000075 is admitted.
    ///   (b) x continuous given [1e7 + 0.5, 1e7], the same row: no point is admitted (the window
    ///       2·(τ + r·1e7) = 4.46e-5 is far below 0.5); 1e7 + 0.5 is not.
    ///   (c) x continuous given [5e6, 5e6] with `x ≤ 5e6 − 1.5e-7`: x = 5e6 is admitted (the
    ///       row's slack is τ + r·5e6 = 1.12e-5).
    ///   (d) x continuous in [1 + 2e-7, 2] with `x ≤ 1`: x = 1.0000001 is admitted.
    ///   Each: `propagate`.
    /// - Before the fix: (a) `.infeasible(row: 0)`, work 0 (crossed by 1.5e-7 > τ·max(1, 0.3)).
    ///   (b) `.consistent` with x fixed at [1e7 + 0.5, 1e7 + 0.5] (0.5 ≤ τ·1e7). (c) and (d)
    ///   `.infeasible(row: 0)`, work 0 (the row test is min activity > ru + τ).
    /// - After the fix: (a) `.consistent`, bounds as given. (b) `.infeasible(row: 0)`, bounds as
    ///   given. (c) `.consistent`, [5e6, 5e6]. (d) `.consistent`, lower 1 + 2e-7 as given and
    ///   upper 1 + 1e-7 to 1e-11 (prototype 1.0000001000044416; the value of `x ≤ 1` in
    ///   PRP-01.4's `0.05 ≤ x ≤ 1`).
    /// - Rule (D-G and the row test of PRP-01.5): a continuous column is crossed only when
    ///   `lower − (τ + r·abs(lower)) > upper + (τ + r·abs(upper))`; a row fails only when its
    ///   minimum activity, rounded outward, is above ru + E; nothing is clamped.
    @Test("R3: the verdicts measure columns and rows as the rule does")
    func r3VerdictsMeasureColumnsAndRowsAsTheRuleDoes() {
        let inf = Double.infinity

        // (a) Crossed by 1.5e-7: within the rule's window, so no finding.
        let given = oneRowProblem([1], rl: 0, ru: 1e12, xl: [0.3 + 1.5e-7], xu: [0.3])
        #expect(IncumbentRule.admits([0.300000075], on: given, feasibility: tau))
        var a = LinearPropagator(given)
        #expect(a.propagate(workLimit: .max) == .consistent, "(a)")
        #expect(a.lower[0].bitPattern == (0.3 + 1.5e-7).bitPattern, "(a) lower \(a.lower[0])")
        #expect(a.upper[0].bitPattern == (0.3).bitPattern, "(a) upper \(a.upper[0])")
        #expect(keeps([0.300000075], a), "(a)")

        // (b) Crossed by 0.5 at 1e7: no admitted point, so `.infeasible`, and nothing fixed.
        let far = oneRowProblem([1], rl: 0, ru: 1e12, xl: [1e7 + 0.5], xu: [1e7])
        for x in [1e7, 1e7 + 0.25, 1e7 + 0.5] {
            #expect(!IncumbentRule.admits([x], on: far, feasibility: tau))
        }
        var b = LinearPropagator(far)
        let bVerdict = b.propagate(workLimit: .max)
        #expect(bVerdict == .infeasible(row: 0), "(b) bounds [\(b.lower[0]), \(b.upper[0])]")
        #expect(b.lower[0] == 1e7 + 0.5, "(b) lower \(b.lower[0])")
        #expect(b.upper[0] == 1e7, "(b) upper \(b.upper[0])")

        // (c) The row test in the rule's units: 5e6 misses the row by 1.5e-7 < τ + r·5e6.
        let fixed = oneRowProblem([1], rl: -inf, ru: 5e6 - 1.5e-7, xl: [5e6], xu: [5e6])
        #expect(IncumbentRule.admits([5e6], on: fixed, feasibility: tau))
        var c = LinearPropagator(fixed)
        #expect(c.propagate(workLimit: .max) == .consistent, "(c)")
        #expect(c.lower == [5e6] && c.upper == [5e6], "(c) bounds [\(c.lower[0]), \(c.upper[0])]")

        // (d) x ≤ 1 on [1 + 2e-7, 2]: the upper bound 1 + 1e-7 crosses the lower by 1e-7,
        // which is no crossing under D-G.
        let above = oneRowProblem([1], rl: -inf, ru: 1, xl: [1 + 2e-7], xu: [2])
        #expect(IncumbentRule.admits([1.0000001], on: above, feasibility: tau))
        var d = LinearPropagator(above)
        #expect(d.propagate(workLimit: .max) == .consistent, "(d)")
        #expect(d.lower[0] == 1 + 2e-7, "(d) lower \(d.lower[0])")
        #expect(near(d.upper[0], 1 + 1e-7, within: 1e-11), "(d) upper \(d.upper[0])")
        #expect(keeps([1.0000001], d), "(d)")
    }

    /// **R4** (review finding 4). Defect: which bound a clamp keeps decides the verdict: the
    /// initializer keeps the lower bound, `setBounds` the side given first.
    ///
    /// - Instance: `1000·x ≤ 300` with x continuous given [0.3 + 5e-8, 0.3], `propagate` after
    ///   (i) the initializer; (ii) x in [0, 1] and `setBounds(0, 0.3 + 5e-8, 0.3)`; (iii) x in
    ///   [0, 1], `setBounds` of the upper side 0.3, then of the lower side; (iv) the lower side,
    ///   then the upper.
    /// - Admitted point: x = 0.3 (it is within τ + r·0.3 of the lower bound and meets the row).
    /// - Before the fix: (i) `.infeasible(row: 0)` with x fixed at 0.30000005, work 0; (ii)
    ///   `.infeasible(row: 0)`; (iii) `.consistent` with x fixed at [0.3, 0.3]; (iv)
    ///   `.infeasible(row: 0)`.
    /// - After the fix: `.consistent` in all four, the bounds as given: lower 0.3 + 5e-8
    ///   (0.30000004999999996), upper 0.3.
    /// - Rule (PRP-01.6 `boundsWithinTheAllowanceAreNotACrossing`, D-G): nothing is clamped; a
    ///   continuous column crossed by less than the rule's window is no finding and is used as
    ///   it stands, by the initializer and by `setBounds` in either order.
    @Test("R4: the verdict does not depend on which bound is given first")
    func r4TheVerdictDoesNotDependOnWhichBoundIsGivenFirst() {
        let inf = Double.infinity
        let lower = 0.3 + 5e-8
        let given = oneRowProblem([1000], rl: -inf, ru: 300, xl: [lower], xu: [0.3])
        #expect(IncumbentRule.admits([0.3], on: given, feasibility: tau))
        let unit = oneRowProblem([1000], rl: -inf, ru: 300, xl: [0], xu: [1])

        var oneCall = LinearPropagator(unit)
        oneCall.setBounds(column: 0, lower: lower, upper: 0.3)
        var upperFirst = LinearPropagator(unit)
        upperFirst.setBounds(column: 0, lower: -inf, upper: 0.3)
        upperFirst.setBounds(column: 0, lower: lower, upper: inf)
        var lowerFirst = LinearPropagator(unit)
        lowerFirst.setBounds(column: 0, lower: lower, upper: inf)
        lowerFirst.setBounds(column: 0, lower: -inf, upper: 0.3)

        for (name, start) in [
            ("(i) initializer", LinearPropagator(given)), ("(ii) one setBounds", oneCall),
            ("(iii) upper, then lower", upperFirst), ("(iv) lower, then upper", lowerFirst),
        ] {
            var propagator = start
            let verdict = propagator.propagate(workLimit: .max)
            #expect(verdict == .consistent, "\(name): bounds [\(propagator.lower[0]), \(propagator.upper[0])]")
            #expect(propagator.lower[0] == lower, "\(name): lower \(propagator.lower[0])")
            #expect(propagator.upper[0] == 0.3, "\(name): upper \(propagator.upper[0])")
            #expect(keeps([0.3], propagator), "\(name)")
        }
    }

    /// **R5** (the brief's item 4). Defect: the clamps exclude admitted points, and the integer
    /// clamp keeps a column fixed at a value the rule rejects.
    ///
    /// - Instances and admitted points:
    ///   (a) `x ≤ −1e-12`, x continuous in [0, 1], `propagate`: x = 5e-8 is admitted.
    ///   (b) `0.05 ≤ x ≤ 1`, x continuous in [0, 100], `propagate`: x = 1 + 5e-8 is admitted.
    ///   (c) `0.01·x ≤ 0.029999985`, x an integer in [3, 10]: (i) `propagate`; (ii) drained,
    ///       one `tighten(row: 0)`. No point is admitted: x = 3 misses the row by 1.5e-8, and
    ///       the row's slack is τ·0.01 + r·0.03 ≈ 1e-9.
    ///   (d) x an integer given [2e7, 2e7] with `x ≤ 2e7 − 1`, drained, one `tighten(row: 0)`.
    ///       No point is admitted: x = 2e7 misses the row by 1.
    /// - Before the fix: (a) x fixed at [0, 0]. (b) [0.05, 1]. (c) (i) `.consistent` with x
    ///   fixed at [3, 3]; (ii) [3, 3]. (d) [2e7, 2e7]. In (a) and (b) the points are still
    ///   within τ + r·abs(bound) of the old bounds (PRP-01.8's measure), so the bound values
    ///   are what is asserted.
    /// - After the fix: (a) `.consistent`, [0, 1e-7 − 1e-12] to 1e-15 (prototype
    ///   9.999900000111035e-08). (b) `.consistent`, [0.05 − 1e-7, 1 + 1e-7] to 1e-11.
    ///   (c) (i) `.infeasible(row: 0)` (the row test fails first: 0.03 > ru + E); (ii) [3, 2].
    ///   (d) [2e7, 2e7 − 1].
    /// - Rule (PRP-01.4 `anImpliedBoundCarriesTheAllowanceOfItsRow`,
    ///   `aRefusedSideIsOfferedAgainAfterTheOtherMoves`; PRP-01.5's row test): an implied bound
    ///   is (ru + E′ − L′)/a (mirrored for the lower side), nothing is clamped and no column is
    ///   fixed for a crossing; an integer column's crossing is `lower > upper`.
    @Test("R5: no clamp excludes an admitted point or keeps a rejected one")
    func r5NoClampExcludesAnAdmittedPointOrKeepsARejectedOne() {
        let inf = Double.infinity

        // (a) x ≤ −1e-12 on [0, 1]: the upper bound is ru + E′ = −1e-12 + τ, not 0.
        let negative = oneRowProblem([1], rl: -inf, ru: -1e-12, xl: [0], xu: [1])
        #expect(IncumbentRule.admits([5e-8], on: negative, feasibility: tau))
        var a = LinearPropagator(negative)
        #expect(a.propagate(workLimit: .max) == .consistent, "(a)")
        #expect(a.lower == [0], "(a) lower \(a.lower[0])")
        #expect(near(a.upper[0], 1e-7 - 1e-12, within: 1e-15), "(a) upper \(a.upper[0])")
        #expect(keeps([5e-8], a), "(a)")

        // (b) 0.05 ≤ x ≤ 1 on [0, 100]: both bounds carry τ.
        let window = oneRowProblem([1], rl: 0.05, ru: 1, xl: [0], xu: [100])
        #expect(IncumbentRule.admits([1 + 5e-8], on: window, feasibility: tau))
        var b = LinearPropagator(window)
        #expect(b.propagate(workLimit: .max) == .consistent, "(b)")
        #expect(near(b.lower[0], 0.05 - 1e-7, within: 1e-11), "(b) lower \(b.lower[0])")
        #expect(near(b.upper[0], 1 + 1e-7, within: 1e-11), "(b) upper \(b.upper[0])")
        #expect(keeps([1 + 5e-8], b), "(b)")

        // (c) The integer clamp: x = 3 is rejected by the rule, so the column must not be fixed
        // there.
        let integerRow = oneRowProblem([0.01], rl: -inf, ru: 0.029999985, xl: [3], xu: [10], integerColumns: [0])
        #expect(!IncumbentRule.admits([3], on: integerRow, feasibility: tau))
        var c1 = LinearPropagator(integerRow)
        let c1Verdict = c1.propagate(workLimit: .max)
        #expect(c1Verdict == .infeasible(row: 0), "(c)(i) bounds [\(c1.lower[0]), \(c1.upper[0])]")
        var c2 = drainedPropagator(integerRow)
        c2.tighten(row: 0)
        #expect(c2.lower == [3], "(c)(ii) lower \(c2.lower[0])")
        #expect(c2.upper == [2], "(c)(ii) upper \(c2.upper[0])")

        // (d) x fixed at 2e7 with x ≤ 2e7 − 1: the rounded bound 2e7 − 1 is set, crossed.
        let large = oneRowProblem([1], rl: -inf, ru: 2e7 - 1, xl: [2e7], xu: [2e7], integerColumns: [0])
        #expect(!IncumbentRule.admits([2e7], on: large, feasibility: tau))
        var d = drainedPropagator(large)
        d.tighten(row: 0)
        #expect(d.lower == [2e7], "(d) lower \(d.lower[0])")
        #expect(d.upper == [2e7 - 1], "(d) upper \(d.upper[0])")
    }

    /// **R6** (review finding 6). Defect: an integrality tolerance of 0.5 or more makes the
    /// initializer, `setBounds` and `accepted` loosen bounds: the rounding passes the next
    /// integer outward.
    ///
    /// - Instance (integrality tolerance 1.5): (a) x an integer given [0.2, 3.2] with the row
    ///   `x ≤ 100`: the new propagator, then `propagate`. (b) x an integer in [0, 10], the same
    ///   row, `setBounds(0, 0.2, 3.2)`. (c) x an integer in [0, 10] with the row `x ≤ 3.2`,
    ///   drained, one `tighten(row: 0)`.
    /// - Admitted points: x = 1, 2, 3 in (a) and (b); x = 3 in (c). x = −1 and x = 4, which the
    ///   loosened bounds hold in (a), are not admitted.
    /// - Before the fix: (a) [−1, 4] (ceil(0.2 − 1.5), floor(3.2 + 1.5)), and after
    ///   `propagate` too. (b) [−1, 4] (the initializer gives [−1, 11]). (c) [−1, 4].
    /// - After the fix: (a) [1, 3]: D-B reads a problem bound with the rule's τ + r·abs(b) and
    ///   leaves the invalid tolerance out; `.consistent`, still [1, 3]. (b) [0.2, 3.2]: a
    ///   caller's bounds are kept as given with such a tolerance. (c) [0, 10]: `accepted` takes
    ///   no integer bound with it.
    /// - Rule (D-B; PRP-01.1, PRP-01.3, PRP-01.6): an integrality tolerance that is negative,
    ///   not finite, or 0.5 or more is invalid.
    @Test("R6: an integrality tolerance of 0.5 or more loosens no bound")
    func r6AnIntegralityToleranceOfAHalfOrMoreLoosensNoBound() {
        let inf = Double.infinity
        var loose = Tolerances()
        loose.integrality = 1.5

        // (a) The initializer.
        let given = oneRowProblem([1], rl: -inf, ru: 100, xl: [0.2], xu: [3.2], integerColumns: [0])
        #expect(IncumbentRule.admits([1], on: given, feasibility: tau))
        #expect(!IncumbentRule.admits([-1], on: given, feasibility: tau))
        #expect(!IncumbentRule.admits([4], on: given, feasibility: tau))
        var a = LinearPropagator(given, tolerances: loose)
        #expect(a.lower == [1], "(a) new: lower \(a.lower[0])")
        #expect(a.upper == [3], "(a) new: upper \(a.upper[0])")
        #expect(a.propagate(workLimit: .max) == .consistent, "(a)")
        #expect(a.lower == [1] && a.upper == [3], "(a) after propagate: [\(a.lower[0]), \(a.upper[0])]")

        // (b) setBounds: kept as given.
        let wide = oneRowProblem([1], rl: -inf, ru: 100, xl: [0], xu: [10], integerColumns: [0])
        var b = LinearPropagator(wide, tolerances: loose)
        b.setBounds(column: 0, lower: 0.2, upper: 3.2)
        #expect(b.lower == [0.2], "(b) lower \(b.lower[0])")
        #expect(b.upper == [3.2], "(b) upper \(b.upper[0])")

        // (c) accepted: no integer bound is taken.
        let row = oneRowProblem([1], rl: -inf, ru: 3.2, xl: [0], xu: [10], integerColumns: [0])
        #expect(IncumbentRule.admits([3], on: row, feasibility: tau))
        var c = drainedPropagator(row, tolerances: loose)
        c.tighten(row: 0)
        #expect(c.lower == [0], "(c) lower \(c.lower[0])")
        #expect(c.upper == [10], "(c) upper \(c.upper[0])")
    }

    /// **H-A, implied bound** (D-A). Defect: the allowance E′ does not cover the rounding of the
    /// rule's own sums, which `admits` adds term by term in doubles, so an implied bound
    /// excludes an admitted point on a long row.
    ///
    /// - Instance: `x0 + 0.0625·(x1 + … + x24000) ≤ 2⁴⁹ − 1250`, x0 an integer in [0, 2⁵⁰] (the
    ///   first column), x1 … x24000 integers in [1, 2]; the implied upper bound of x0
    ///   (`impliedBounds(row: 0, entry: 0)`, O(n) before and after the fix), and the bound one
    ///   `tighten(row: 0)` sets (PRP-01.4 lets `tighten` take E′ from the row's sums less the
    ///   entry's terms, another path than `impliedBounds` may take; O(n) as well).
    /// - Admitted point: (2⁴⁹, 1, …, 1): ulp(2⁴⁹) = 0.125, so each + 0.0625 is a tie that rounds
    ///   back to 2⁴⁹, the rule's activity is 2⁴⁹ and its slack is τ + r·2⁴⁹ = 1250.
    /// - Before the fix: 562949953418562 = 2⁴⁹ − 2750 (exact: ru − 1500), and `tighten` sets it.
    ///   The brief's rule (E′ without γ_i): 2⁴⁹ − 249.94, and `tighten` sets 2⁴⁹ − 250.
    /// - After the fix: at least 2⁴⁹ (prototype 562949953422562.4 = 2⁴⁹ + 1250.4; the numerator
    ///   is widened by (2r + γ_i)·abs(N), γ_i·2⁴⁹ = 1500); `tighten` sets 2⁴⁹ + 1250.
    /// - Rule (D-A; PRP-01.4 `theAllowanceCoversTheRulesOwnSums`): E′ and the widening carry
    ///   γ_i = (n_i + 3)·2⁻⁵³/(1 − (n_i + 3)·2⁻⁵³), n_i the row's stored entries. Without γ_i
    ///   (the mutant `E_no_gamma`) the bound is 2⁴⁹ − 249.94, so this test kills that mutant.
    @Test("H-A: an implied bound covers the rounding of the rule's own sums")
    func hAAnImpliedBoundCoversTheRoundingOfTheRulesOwnSums() {
        let m = 24000
        let lp = oneRowProblem(
            [1] + [Double](repeating: 0.0625, count: m), rl: -.infinity, ru: 0x1p49 - 1250,
            xl: [0] + [Double](repeating: 1, count: m), xu: [0x1p50] + [Double](repeating: 2, count: m),
            integerColumns: Array(0...Int32(m)))
        let point = [0x1p49] + [Double](repeating: 1, count: m)
        #expect(IncumbentRule.admits(point, on: lp, feasibility: tau))

        let propagator = LinearPropagator(lp)
        let entry = lp.aT.range(ofColumn: 0).lowerBound
        #expect(lp.aT.rowIndex[entry] == 0)
        let upper = propagator.impliedBounds(row: 0, entry: entry).upper
        #expect(upper.isFinite)
        #expect(upper >= 0x1p49, "implied upper of x0: 2^49 + \(upper - 0x1p49)")

        // The bound one `tighten` sets: x0 is the row's first entry, so the other columns are
        // still at their given bounds when it is offered.
        var tightened = drainedPropagator(lp)
        tightened.tighten(row: 0)
        #expect(tightened.upper[0] >= 0x1p49, "upper of x0 after tighten: 2^49 + \(tightened.upper[0] - 0x1p49)")
        #expect(keeps(point, tightened))
    }

    /// **H-A, row test** (D-A). Defect: the row test's allowance E does not cover the rounding
    /// of the rule's own sums, so a row at which an admitted point exists is reported.
    ///
    /// - Instance: `2⁴⁰·x0 + 2⁻¹³·(x1 + … + x41000) ≤ 0x1.fffffffffb1e0p+39` (= 2⁴⁰ − 2.44140625),
    ///   every column an integer in [1, 2]; `propagate(workLimit: 0)`. The row test runs before
    ///   the limit can stop anything; the limit 0 lets one `tighten` follow instead of two.
    ///   Cost after the fix: PRP-01.4 takes E′ in constant time per entry (DECISIONS, D-L), so
    ///   the `tighten` is O(n); summed in one pass per entry it would be O(n²), about 2·10⁹
    ///   steps (the prototype's benchmark: several minutes at -Onone).
    /// - Admitted point: (1, …, 1): ulp(2⁴⁰) = 2⁻¹², each + 2⁻¹³ is a tie back to 2⁴⁰, and the
    ///   slack τ + r·2⁴⁰ = 2.44 covers ru.
    /// - Before the fix: `.infeasible(row: 0)`, work 0: the outward minimum 2⁴⁰ + 5.0049 is above
    ///   ru + τ. The brief's rule: E = 7.3242, ru + E = 2⁴⁰ + 4.88, still `.infeasible(row: 0)`.
    /// - After the fix: not `.infeasible`: E = 12.3296 (γ_41001·M = 5.005), ru + E = 2⁴⁰ + 9.888
    ///   (prototype: x0 becomes [1, 1], the row is queued again, so `.limit` here and
    ///   `.consistent` with work 82003 without a limit).
    /// - Rule (D-A; PRP-01.4 `theAllowanceCoversTheRulesOwnSums`, PRP-01.5's row test with E
    ///   over all the row's entries, γ_i included).
    @Test("H-A: the row test covers the rounding of the rule's own sums")
    func hATheRowTestCoversTheRoundingOfTheRulesOwnSums() {
        let m = 41000
        let ones = [Double](repeating: 1, count: m + 1)
        let lp = oneRowProblem(
            [0x1p40] + [Double](repeating: 0x1p-13, count: m), rl: -.infinity, ru: 0x1.fffffffffb1e0p+39,
            xl: ones, xu: [Double](repeating: 2, count: m + 1), integerColumns: Array(0...Int32(m)))
        #expect(0x1p40 - lp.ru[0] == 2.44140625)
        #expect(IncumbentRule.admits(ones, on: lp, feasibility: tau))

        var propagator = LinearPropagator(lp)
        let verdict = propagator.propagate(workLimit: 0)
        // Not `.infeasible`, whichever row: `.limit` when the row was queued again, else
        // `.consistent`.
        #expect(verdict == .limit || verdict == .consistent, "\(verdict), work \(propagator.work)")
    }

    /// **H-B** (D-B). Defect: a non-integral bound of an integer column is rounded inward with
    /// the integrality tolerance, where the rule allows τ + r·abs(b), which is wider from
    /// abs(b) ≈ 4.05e5 on (and wider than a tolerance of 0 anywhere): admitted integers are
    /// dropped.
    ///
    /// - Instances and admitted points:
    ///   (1) y an integer given [1e6 + 1.5e-6, 1e6 + 0.5], no rows, and again with the harmless
    ///       row `y ≤ 2e6`: y = 1e6 is admitted (τ + r·1e6 = 2.32e-6 > 1.5e-6).
    ///   (2) y an integer given [3.00000005, 10], integrality tolerance 0, no rows: y = 3 is
    ///       admitted.
    ///   (3) `0.30518417179607166·x + 0.1·y ≤ 137438953471.69539`, x an integer in [b, b + 10],
    ///       b = 450347580818, y an integer in [0, 1]: (b − 1, 0) is admitted, because
    ///       fl(b − (τ + r·b)) = b − 1; it is the only admitted point (x = b misses the row).
    ///   Each: the new propagator, then `propagate`.
    /// - Before the fix: (1) [1000001, 1e6], `.infeasible(row: nil)` (with the row
    ///   `.infeasible(row: 0)`). (2) lower 4. (3) `.infeasible(row: 0)`, work 0 (a·b = ru + 0.61).
    /// - After the fix: (1) [1e6, 1e6], `.consistent`. (2) lower 3, `.consistent`.
    ///   (3) `.consistent`, x in [b − 1, b + 11] (D-B's upper: fl(b + 10 + 0.99997) = b + 11),
    ///   y in [0, 1]. The upper b + 11 stays because the row implies b + 0.00024, which rounds
    ///   to b, an improvement of 11 that the integer threshold 1e-6·abs(old) ≈ 4.5e5 refuses
    ///   (PRP-01.3) and that does not reach the lower bound b − 1. It needs γ_i (D-A): without
    ///   it the row implies b − 0.00006, which rounds to b − 1, reaches the lower bound and is
    ///   taken, so a fix without γ_i fails the line of the upper bound although D-B holds
    ///   (prototype, both cases; (b − 1, 0) is kept in both).
    /// - Rule (D-B; PRP-01.1): the initializer reads a finite bound of an integer column as the
    ///   rule reads it: lower ceil(min(l − (τ + r·abs(l)), l − t)), upper
    ///   floor(max(u + (τ + r·abs(u)), u + t)), evaluated in doubles as written.
    @Test("H-B: the initializer reads an integer column's bounds as the rule does")
    func hBTheInitializerReadsIntegerBoundsAsTheRuleDoes() {
        let inf = Double.infinity

        // (1) Without rows, and with the row y ≤ 2e6.
        for lp in [
            rowlessProblem(xl: [1e6 + 1.5e-6], xu: [1e6 + 0.5], integerColumns: [0]),
            oneRowProblem([1], rl: -inf, ru: 2e6, xl: [1e6 + 1.5e-6], xu: [1e6 + 0.5], integerColumns: [0]),
        ] {
            #expect(IncumbentRule.admits([1e6], on: lp, feasibility: tau))
            var propagator = LinearPropagator(lp)
            #expect(propagator.lower == [1e6], "(1) rows \(lp.m): lower \(propagator.lower[0])")
            #expect(propagator.upper == [1e6], "(1) rows \(lp.m): upper \(propagator.upper[0])")
            let verdict = propagator.propagate(workLimit: .max)
            #expect(verdict == .consistent, "(1) rows \(lp.m)")
        }

        // (2) An integrality tolerance of 0: the rule's τ + r·3 is the wider.
        var exact = Tolerances()
        exact.integrality = 0
        let near3 = rowlessProblem(xl: [3.00000005], xu: [10], integerColumns: [0])
        #expect(IncumbentRule.admits([3], on: near3, feasibility: tau))
        var two = LinearPropagator(near3, tolerances: exact)
        #expect(two.lower == [3], "(2) lower \(two.lower[0])")
        #expect(two.upper == [10], "(2) upper \(two.upper[0])")
        #expect(two.propagate(workLimit: .max) == .consistent, "(2)")
        #expect(two.lower == [3], "(2) after propagate: lower \(two.lower[0])")

        // (3) At 4.5e11 the rule's allowance on an integral bound is a whole unit.
        let b = 450347580818.0
        let row = oneRowProblem(
            [0.30518417179607166, 0.1], rl: -inf, ru: 137438953471.69539, xl: [b, 0], xu: [b + 10, 1],
            integerColumns: [0, 1])
        #expect(IncumbentRule.admits([b - 1, 0], on: row, feasibility: tau))
        #expect(!IncumbentRule.admits([b, 0], on: row, feasibility: tau))
        var three = LinearPropagator(row)
        let verdict = three.propagate(workLimit: .max)
        #expect(verdict == .consistent, "(3) bounds \(three.lower), \(three.upper)")
        #expect(three.lower == [b - 1, 0], "(3) lower \(three.lower)")
        #expect(three.upper == [b + 11, 1], "(3) upper \(three.upper)")
        #expect(keeps([b - 1, 0], three), "(3)")
    }

    /// **H-C** (D-C). Defect: a column the row holds twice, as two stored entries, loses the
    /// second entry's share of the allowance if E′ is summed over the row's other columns
    /// rather than its other entries, and the row test has no allowance for the continuous
    /// column's room at all, so an admitted point is reported.
    ///
    /// - Instance: `1·x + 5·x ≤ 5.9999993`, stored as two entries of column 0 (a matrix built
    ///   directly), x continuous in [1, 10]; `propagate`.
    /// - Admitted point: x = 0.9999999 (within τ + r of the lower bound; the rule sums
    ///   0.9999999 + 4.9999995 = 5.9999994 ≤ ru + τ + r·5.9999994).
    /// - Before the fix: `.infeasible(row: 0)`, work 0 (minimum 6 > ru + τ = 5.9999994).
    /// - After the fix: `.consistent`, lower 1, and the upper bound keeps x = 0.9999999 within
    ///   τ + r·abs(bound) (prototype upper 0.9999999000377514; summed over the other columns,
    ///   E′ gives 0.9999994 and `.infeasible`).
    /// - Rule (D-C; PRP-01.4): every sum in E, and u_i, goes over the stored entries; for an
    ///   implied bound E′ and L′ leave out the one entry and keep a second entry of the same
    ///   column.
    @Test("H-C: the allowance is summed over stored entries")
    func hCTheAllowanceIsSummedOverStoredEntries() {
        let lp = CompiledLP(
            a: SparseCSC(rows: 1, cols: 1, colStart: [0, 2], rowIndex: [0, 0], values: [1, 5]),
            c: [0], xl: [1], xu: [10], rl: [-.infinity], ru: [5.9999993])
        #expect(lp.aT.range(ofColumn: 0).count == 2)
        #expect(IncumbentRule.admits([0.9999999], on: lp, feasibility: tau))
        var propagator = LinearPropagator(lp)
        let verdict = propagator.propagate(workLimit: .max)
        #expect(verdict == .consistent, "work \(propagator.work)")
        #expect(propagator.lower == [1], "lower \(propagator.lower[0])")
        #expect(keeps([0.9999999], propagator), "upper \(propagator.upper[0])")
    }

    /// **H-F** (D-F). Defect: the sides test misses the ulp that the rule's own `rl − slack`
    /// and `ru + slack` round, so a row whose sides the rule meets at a point is reported.
    ///
    /// - Instance: `0.5000000505022205 ≤ 0.5·x1 − 0.25·x2 ≤ 0.4999999504977796`, x1 continuous
    ///   in [−1.499999999, ∞), x2 an integer in [−3, −2]; `propagate`.
    /// - Admitted point: (−0.499999999, −3).
    /// - Before the fix: `.infeasible(row: 0)`, work 0 (rl − ru = 1.00004e-7 > τ). The brief's
    ///   threshold 2τ·u + 2r·(abs(rl) + abs(ru)) = 1.0000444089210294e-7 is below
    ///   rl − ru = 1.0000444089497407e-7, so it reports the row too.
    /// - After the fix: `.consistent` (prototype x1 in [−0.49999999900777264, 1.0e-9], x2 in
    ///   [−3, −2], work 3); the point is kept.
    /// - Rule (D-F; PRP-01.5): the sides contradict only when rl − ru > 2τ·u_i +
    ///   2r·(abs(rl) + abs(ru)) + 2·ulp(max(abs(rl), abs(ru))) = 1.0000444111414755e-7. The
    ///   mutant without the 2·ulp term (`sides_no_ulp`) gives `.infeasible(row: 0)` here.
    @Test("H-F: the sides test allows the rule's own rounding of the sides")
    func hFTheSidesTestAllowsTheRulesOwnRoundingOfTheSides() {
        let lp = oneRowProblem(
            [0.5, -0.25], rl: 0.5000000505022205, ru: 0.4999999504977796, xl: [-1.499999999, -3],
            xu: [.infinity, -2], integerColumns: [1])
        let point = [-0.499999999, -3]
        #expect(IncumbentRule.admits(point, on: lp, feasibility: tau))
        var propagator = LinearPropagator(lp)
        let verdict = propagator.propagate(workLimit: .max)
        #expect(verdict == .consistent, "work \(propagator.work)")
        #expect(propagator.lower[1] == -3 && propagator.upper[1] == -2, "x2 [\(propagator.lower[1]), \(propagator.upper[1])]")
        #expect(keeps(point, propagator), "x1 [\(propagator.lower[0]), \(propagator.upper[0])]")
    }

    /// **H-G** (D-G). Defect: a continuous column's crossing is judged by the difference of its
    /// bounds, not by the rule's two rounded bound tests, so a column at which the rule admits
    /// a value is reported crossed.
    ///
    /// - Instance: x continuous given [0.3, 0.2999997999986677] with the row 0 ≤ x ≤ 1e12;
    ///   `propagate`.
    /// - Admitted point: x = 0.29999989999933385, the only one among the prototype's 121
    ///   candidates: both rounded bound tests of the rule meet exactly there.
    /// - Before the fix: `.infeasible(row: 0)`, work 0 (crossed by 2.000013e-7 > τ·max(1, 0.3)).
    ///   The brief's test `lower − upper > (τ + r·lower) + (τ + r·upper)` = 2.0000000133e-7
    ///   reports it too.
    /// - After the fix: `.consistent`, the bounds as given.
    /// - Rule (D-G; PRP-01.5): a continuous column is crossed when
    ///   `lower − (τ + r·abs(lower)) > upper + (τ + r·abs(upper))`, evaluated in doubles in
    ///   that order.
    @Test("H-G: a continuous crossing is judged in the rule's own arithmetic")
    func hGAContinuousCrossingIsJudgedInTheRulesOwnArithmetic() {
        let lp = oneRowProblem([1], rl: 0, ru: 1e12, xl: [0.3], xu: [0.2999997999986677])
        let point = 0.29999989999933385
        #expect(IncumbentRule.admits([point], on: lp, feasibility: tau))
        var propagator = LinearPropagator(lp)
        let verdict = propagator.propagate(workLimit: .max)
        #expect(verdict == .consistent, "work \(propagator.work)")
        #expect(propagator.lower == [0.3], "lower \(propagator.lower[0])")
        #expect(propagator.upper == [0.2999997999986677], "upper \(propagator.upper[0])")
        #expect(keeps([point], propagator))
    }

    /// **K1** (killer, red before the fix). Defect pinned: the r term of the sides threshold.
    ///
    /// - Instance: `1e7 + 5e-5 ≤ x ≤ 1e7` and `1e7 + 3e-5 ≤ x ≤ 1e7`, x continuous in
    ///   [1e7 − 1, 1e7 + 1]; `propagate`.
    /// - Admitted point: none for 5e-5 (the window 2·(τ + r·1e7) = 4.46e-5 is below 5e-5:
    ///   `.consistent` there is a property of the threshold); x = 1e7 + 1.5e-5 for 3e-5.
    /// - Before the fix: `.infeasible(row: 0)`, work 0, in both (the sides test is rl − ru > τ).
    /// - After the fix: `.consistent` in both (prototype: [1e7 + 5.485e-6, 1e7 + 4.4515e-5]
    ///   and [1e7 − 1.4516e-5, 1e7 + 4.4515e-5], work 2).
    /// - Rule (D-F): the threshold 2τ·u_i + 2r·(abs(rl) + abs(ru)) + 2·ulp(1e7) ≈ 8.90e-5.
    /// - Mutant killed: the threshold without 2r·(abs(rl) + abs(ru)), i.e. 2τ·u_i + 2·ulp, gives
    ///   `.infeasible(row: 0)` at work 0 in both. That behavior is the code before the fix's
    ///   (its threshold is τ), so the test is red before the fix; the mutant `sides_no_ulp`
    ///   survives it (H-F kills that one).
    @Test("K1 (killer): the sides threshold carries 2r·(abs(rl) + abs(ru))")
    func k1TheSidesThresholdCarriesTheRoundoffOfTheSides() {
        let cases: [(rl: Double, point: Double?)] = [(1e7 + 5e-5, nil), (1e7 + 3e-5, 1e7 + 1.5e-5)]
        for (rl, point) in cases {
            let lp = oneRowProblem([1], rl: rl, ru: 1e7, xl: [1e7 - 1], xu: [1e7 + 1])
            var propagator = LinearPropagator(lp)
            let verdict = propagator.propagate(workLimit: .max)
            #expect(verdict == .consistent, "rl \(rl): work \(propagator.work)")
            if let point {
                #expect(IncumbentRule.admits([point], on: lp, feasibility: tau))
                #expect(keeps([point], propagator), "rl \(rl)")
            }
        }
    }

    /// **K2** (killer, red before the fix). Defect pinned: the row test at ru + E, within 1 %.
    ///
    /// - Instance: x continuous given [5e6, 5e6] with `x ≤ 5e6 − f·E`, E the row's allowance at
    ///   that point, f = 0.99 and f = 1.01; `propagate`. With n_i = 1, u_i = 1 and the column
    ///   continuous, E = (1 + 3r + γ_1)·τ·(1 + 1) + (3r + γ_1)·5e6, γ_1 = 4·2⁻⁵³/(1 − 4·2⁻⁵³):
    ///   3.3508911184805286e-5 (the prototype's value, summed upward; the test computes it to
    ///   nearest, which the 1 % margin does not see).
    /// - Admitted point: none at either f (the rule's slack τ + r·5e6 = 1.12e-5 < 0.99·E).
    /// - Before the fix: `.infeasible(row: 0)` at both (the row test is min > ru + τ).
    /// - After the fix: f = 0.99 `.consistent` (prototype upper 4999999.999989134, not crossed
    ///   under D-G); f = 1.01 `.infeasible(row: 0)`.
    /// - Rule (PRP-01.5): a row fails when its outward minimum activity is above ru + E.
    /// - Mutants killed: the row test at ru + τ (the code before the fix: `.infeasible` at 0.99),
    ///   at ru + 2E (`.consistent` at 1.01) and at ru + E/2 (`.infeasible` at 0.99). E without
    ///   γ_i or without its τ term moves E by 0.0066 % and 0.6 %, so they survive (H-A kills
    ///   the first).
    @Test("K2 (killer): the row test is at ru + E, to 1 %")
    func k2TheRowTestIsAtTheAllowance() {
        let gamma = 4 * 0x1p-53 / (1 - 4 * 0x1p-53)
        let e = (1 + 3 * roundoff + gamma) * tau * (1 + 1) + (3 * roundoff + gamma) * 5e6
        #expect(near(e, 3.3508911184805286e-5, within: 1e-15))
        for (f, expected) in [(0.99, LinearPropagator.Result.consistent), (1.01, .infeasible(row: 0))] {
            let lp = oneRowProblem([1], rl: -.infinity, ru: 5e6 - f * e, xl: [5e6], xu: [5e6])
            #expect(!IncumbentRule.admits([5e6], on: lp, feasibility: tau))
            var propagator = LinearPropagator(lp)
            let verdict = propagator.propagate(workLimit: .max)
            #expect(verdict == expected, "f \(f): ru \(lp.ru[0]), work \(propagator.work)")
        }
    }

    /// **K3** (killer). Defect pinned: the lower side of "a bound rounded outward, to the
    /// integer it is within the tolerance of, does not queue the row" (review finding 5).
    ///
    /// - Instance: `x ≥ 3.0000005` with x an integer in [0, 10], drained, one
    ///   `tighten(row: 0)`; the mirror `x ≤ 2.9999995`.
    /// - Admitted points: 4 … 10 (mirror 0 … 2). x = 3 is not admitted (the row's slack is
    ///   τ + 3r = 1.00007e-7): the bound 3 is the outward rounding by the integrality
    ///   tolerance, ceil(3.0000005 − 1e-6), and keeps every admitted point.
    /// - Before and after the fix: lower 3, upper 10, the queue empty (mirror: upper 3, lower
    ///   0, the queue empty). After the fix the implied values with the allowance are about
    ///   3.0000004 and 2.9999996, which 3 lies outside of.
    /// - Rule (PRP-01.4, D-I): an integer bound taken strictly inside its unrounded implied
    ///   value queues the row again; one rounded outward does not.
    /// - Mutants killed: the lower side's test as `taken != implied` gives the queue [0] (on
    ///   the code before the fix and after it); `taken != implied` on both sides gives [0] on
    ///   the mirror too.
    @Test("K3 (killer): a bound rounded outward does not queue the row, on either side")
    func k3ABoundRoundedOutwardDoesNotQueueTheRow() {
        let inf = Double.infinity
        let below = oneRowProblem([1], rl: 3.0000005, ru: inf, xl: [0], xu: [10], integerColumns: [0])
        #expect(!IncumbentRule.admits([3], on: below, feasibility: tau))
        #expect(IncumbentRule.admits([4], on: below, feasibility: tau))
        var lower = drainedPropagator(below)
        lower.tighten(row: 0)
        #expect(lower.lower == [3] && lower.upper == [10], "x ≥ 3.0000005: [\(lower.lower[0]), \(lower.upper[0])]")
        #expect(lower.queue.isEmpty, "x ≥ 3.0000005: queue \(lower.queue.rows)")

        let above = oneRowProblem([1], rl: -inf, ru: 2.9999995, xl: [0], xu: [10], integerColumns: [0])
        #expect(!IncumbentRule.admits([3], on: above, feasibility: tau))
        #expect(IncumbentRule.admits([2], on: above, feasibility: tau))
        var upper = drainedPropagator(above)
        upper.tighten(row: 0)
        #expect(upper.lower == [0] && upper.upper == [3], "x ≤ 2.9999995: [\(upper.lower[0]), \(upper.upper[0])]")
        #expect(upper.queue.isEmpty, "x ≤ 2.9999995: queue \(upper.queue.rows)")
    }

    /// **K4** (killer). Defect pinned: u_i of a row whose stored coefficients are all 0.
    ///
    /// - Instance: `0·x ≤ −5e-8`, one stored entry of value 0, x continuous in [0, 1];
    ///   `propagate`.
    /// - Admitted point: x = 0.5 (the rule's unit for such a row is 1, so its slack is τ and
    ///   0 ≤ −5e-8 + τ).
    /// - Before and after the fix: `.consistent`, x keeps [0, 1].
    /// - Rule (D-D): u_i = min(1, largest abs(a_ij)) when that is above 0, else 1, in E and in
    ///   the sides threshold.
    /// - Mutant killed: u_i = min(1, largest abs(a_ij)) without the "else 1", so u_i = 0 and
    ///   E = 0: `.infeasible(row: 0)` at work 0.
    @Test("K4 (killer): a row of zero coefficients has the unit 1")
    func k4ARowOfZeroCoefficientsHasTheUnitOne() {
        let lp = oneRowProblem([0], rl: -.infinity, ru: -5e-8, xl: [0], xu: [1])
        #expect(lp.aT.range(ofColumn: 0).count == 1)
        #expect(IncumbentRule.admits([0.5], on: lp, feasibility: tau))
        var propagator = LinearPropagator(lp)
        let verdict = propagator.propagate(workLimit: .max)
        #expect(verdict == .consistent, "work \(propagator.work)")
        #expect(propagator.lower == [0] && propagator.upper == [1], "[\(propagator.lower[0]), \(propagator.upper[0])]")
    }

    /// **K5** (killer). Defect pinned: the row test reads the activities rounded outward
    /// (`minActivityBelow`, `maxActivityAbove`), not the nearest ones (D-J).
    ///
    /// - Instances: (i) `1e-12·x + 1e-12·y ≤ 8e-12`, x an integer in [−9e26, 0], y an integer
    ///   in [8, 8], `fix(x, 0)`, `propagate`. (ii) At a feasibility tolerance of 0:
    ///   `0.6063151133477824·y + z ≤ 4e-9`, y continuous in [−1644299513976797, 0], z fixed at
    ///   4e-9, `fix(y, 0)`, `propagate`.
    /// - Admitted points: (i) (0, 8); (ii) (0, 4e-9) at τ = 0.
    /// - Before and after the fix: `.consistent` in both, the bounds as fixed (prototype work 3).
    /// - Rule (PRP-01.5 `theRowTestReadsOutwardActivities`): the double-double's history took
    ///   out the terms −9e14 and 0.6063151133477824·1644299513976797; the nearest minimum then
    ///   lies above ru + E (in (i) by 33 times E after the fix).
    /// - Mutant killed: the row test on `minActivity`/`maxActivity`: `.infeasible(row: 0)` at
    ///   work 1 in (ii) on the code before the fix and in both after it ((i) does not kill it
    ///   before the fix, where ru + τ is wider than ru + E).
    @Test("K5 (killer): the row test reads the outward activities")
    func k5TheRowTestReadsTheOutwardActivities() {
        let inf = Double.infinity

        // (i)
        let first = oneRowProblem(
            [1e-12, 1e-12], rl: -inf, ru: 8e-12, xl: [-9e26, 8], xu: [0, 8], integerColumns: [0, 1])
        #expect(IncumbentRule.admits([0, 8], on: first, feasibility: tau))
        var one = LinearPropagator(first)
        one.fix(column: 0, value: 0)
        let oneVerdict = one.propagate(workLimit: .max)
        #expect(oneVerdict == .consistent, "(i) work \(one.work)")
        #expect(one.lower == [0, 8] && one.upper == [0, 8], "(i) \(one.lower), \(one.upper)")

        // (ii) τ = 0.
        var exact = Tolerances()
        exact.primalFeasibility = 0
        let second = oneRowProblem(
            [0.6063151133477824, 1], rl: -inf, ru: 4e-9, xl: [-1644299513976797, 4e-9], xu: [0, 4e-9])
        #expect(IncumbentRule.admits([0, 4e-9], on: second, feasibility: 0))
        var two = LinearPropagator(second, tolerances: exact)
        two.fix(column: 0, value: 0)
        let twoVerdict = two.propagate(workLimit: .max)
        #expect(twoVerdict == .consistent, "(ii) work \(two.work)")
        #expect(two.lower == [0, 4e-9] && two.upper == [0, 4e-9], "(ii) \(two.lower), \(two.upper)")
    }
}
