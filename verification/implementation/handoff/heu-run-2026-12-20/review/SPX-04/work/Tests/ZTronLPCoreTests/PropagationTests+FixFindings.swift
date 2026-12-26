// Defect tests of the verification of the first build of the PRP-01 fix pass of
// `LinearPropagator` (specification v0.2 §8.2, rows PRP-01.1 to PRP-01.8): the findings F1, F1e,
// F2, F3 and F4 of verification/implementation/handoff/DECISIONS-PRP-01-fix-pass.md, section
// "After the build and the first verification" (decisions D-N, D-S, D-T, D-O, D-P, D-Q).
//
// The propagator answers to the incumbent test `IncumbentRule.admits` (§4.1): it never excludes
// a point that rule admits, as the rule computes it in doubles, and `.infeasible` says that no
// admitted point exists. Every finding here is a hole of the rule as the first build has it
// (the Python prototype gives the same answers): a negative feasibility tolerance, products
// that underflow, an infinite tolerance, an infinite coefficient. Each test fails on the code of
// the first build, at the expectation that pins its defect, and must pass on the second build.
//
// What is asserted is what the amended rows and the decisions promise: admitted points kept
// (compared with the bounds directly, or by the measure of D-S: a continuous coordinate within
// the room max(0, τ + r·abs(bound)) of each finite bound), verdicts that are not `.infeasible`,
// bounds that stay at least or at most a value; exact values only where the decisions fix them
// (F3's [−∞, +∞]; F3's controls at τ = −∞, the crossed [5, 3] with `.infeasible(row: 0)` and
// [3.2, 3.8] kept as given, which pass on the first build too; F4's untouched bound 5 and its
// absent implied bound). The values of the second build quoted in the comments are those of the
// decisions and of the prototype (verification/implementation/handoff/precheck-prp01/amended.py,
// rule "second", which now holds D-S, the room-0 crossing test, and D-T, with Swift rounding and
// running sums; D-U, added to that rule after the second build, moves none of these values).
// Only API that exists in the first build and stays is used. Notation: τ the feasibility
// tolerance of the test, r = 1e4 × 2⁻⁵² (the rule's allowance for rounding), u_i =
// min(1, largest abs(a_ij)) or 1 for a row without a nonzero, E the allowance of a row and E′
// that of one entry's implied bound (§8.2).

import Testing
@testable import ZTronLPCore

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

/// The default tolerances with the feasibility tolerance τ set to `feasibility`.
fileprivate func tolerances(feasibility: Double) -> Tolerances {
    var tolerances = Tolerances()
    tolerances.primalFeasibility = feasibility
    return tolerances
}

/// The problem with the one row `rl ≤ Σ coefficients[j]·x_j ≤ ru` over the column bounds `xl`,
/// `xu`. Every coefficient is stored as it is given (the pattern of `PropagationTests.oneRow`).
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
/// `tighten(row:)` does can be seen.
fileprivate func drainedPropagator(_ lp: CompiledLP, tolerances: Tolerances = .default) -> LinearPropagator {
    var propagator = LinearPropagator(lp, tolerances: tolerances)
    while propagator.nextRow() != nil {}
    return propagator
}

/// The room of a bound in the measure of D-S (PRP-01.8 as amended): τ + r·abs(bound) evaluated
/// in doubles, taken as 0 when it is below 0 (a NaN kept).
fileprivate func room(_ bound: Double, feasibility: Double) -> Double {
    let c = feasibility + roundoff * Swift.abs(bound)
    return c < 0 ? 0 : c
}

/// Whether the working bounds of `propagator` keep `point`, by the measure of D-S: an integer
/// coordinate within its bounds, a continuous one within the room max(0, τ + r·abs(bound)) of
/// each finite bound, τ being the propagator's feasibility tolerance; a missing bound, −∞ below
/// or +∞ above, keeps every value (PRP-01.8: at τ = −∞ its room is NaN; no test here reaches
/// that), and a bound infinite the other way keeps none. (With the rule's own τ + r·abs(bound),
/// which is below 0 at τ < 0, the measure would reject F1's admitted points.) Says nothing about
/// the verdict, which each test asserts on its own.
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
        } else if !((lower == -.infinity || v >= lower - room(lower, feasibility: feasibility))
            && (upper == .infinity || v <= upper + room(upper, feasibility: feasibility)))
        {
            return false
        }
    }
    return true
}

@Suite("LinearPropagator: defects found by the verification of the first build")
struct PropagationTestsFixFindings {
    /// **F1** (D-N, D-S; the edge-case verifier's `negativeToleranceReportsARowWithAnAdmittedPoint`
    /// and `negativeDefaultSizedTolerance…`). Defect: at a negative feasibility tolerance D-A's
    /// factor (1 + 3r + γ_i) makes E's τ part more negative than the rule's own, so an implied
    /// bound excludes admitted points and `propagate` reports a row that has some.
    ///
    /// - Instances:
    ///   (a) τ = −0.5, `x ≤ 1`, x continuous in [0, 10]: E′ of x's entry, its implied upper
    ///       bound, one drained `tighten(row: 0)`, `propagate`.
    ///   (b) τ = −1e-7, `x ≤ 2e-7`, x continuous in [0, 1]: the same four.
    ///   (c) τ = −0.5, `x + y ≤ 2.5`, x and y continuous in [0, 10]: `propagate`.
    /// - Admitted points: (a) x in [0.5, 0.5000000000011102] (the column needs x ≥ 0 + 0.5, the
    ///   row x ≤ 1 − 0.5 + r·x); (b) x in [1e-7, 1.0000000000022204e-07]; (c) (1.5000000000044411,
    ///   0.5) and (0.5, 1.5000000000044411), 1.5000000000044411 the largest admitted x and y.
    ///   Each end is asserted with the local copy of the rule, and its outer neighbour rejected.
    /// - First build: (a) E′ = −0.500000000003331 (below τ·u_i = −0.5), implied upper bound and
    ///   tightened upper bound 0.49999999999888967 (they exclude x = 0.5), `propagate`
    ///   `.infeasible(row: 0)` at work 0 (the row test: 0 > 1 + E, E = −1.000000000006662).
    ///   (b) E′ = −1.0000000000066619e-07, upper 9.999999999977794e-08, `.infeasible(row: 0)`,
    ///   work 0. (c) `.consistent`, both upper bounds 1.5000000000000002 (they exclude the points).
    /// - Second build: (a) E′ ≥ −0.5 (about −0.499999999996669), the implied and the tightened
    ///   upper bound at least 0.5000000000011102 (0.5000000000055518), `.consistent` with x in
    ///   [0, 0.5000000000055518] at work 2 (D-N alone gives the bound but still
    ///   `.infeasible(row: 0)` at work 2: D-G's crossing test applied the room τ + r·abs(b) ≈ −0.5
    ///   to the bound `tighten` set; D-S takes that room as 0). (b) E′ ≥ −1e-7, upper bounds at
    ///   least 1.0000000000022204e-07 (1.0000000000111034e-07), `.consistent`. (c) `.consistent`,
    ///   both upper bounds at least 1.5000000000044411 (2.0000000000122142 with D-T; D-N alone
    ///   1.5000000000133245).
    /// - Rule (§8.2, D-N): E's τ part is (1 + 3r + γ_i)·τ·S for τ ≥ 0 and (1 − 3r − γ_i)·τ·S for
    ///   τ < 0, so never below τ·S, and S′ = u_i for these entries; (PRP-01.5, D-S) a continuous
    ///   column is crossed only when `lower − ρ(lower) > upper + ρ(upper)`, ρ(b) = τ + r·abs(b)
    ///   taken as 0 below 0. A bound holds at every admitted point and `.infeasible` says there
    ///   is none.
    @Test("F1: a negative feasibility tolerance excludes no admitted point")
    func f1NegativeToleranceExcludesNoAdmittedPoint() {
        let inf = Double.infinity

        for (name, tau, ru, xu, smallest, largest) in [
            ("(a)", -0.5, 1.0, 10.0, 0.5, 0.5000000000011102),
            ("(b)", -1e-7, 2e-7, 1.0, 1e-7, 1.0000000000022204e-07),
        ] {
            let lp = oneRowProblem([1], rl: -inf, ru: ru, xl: [0], xu: [xu])
            let given = tolerances(feasibility: tau)
            #expect(IncumbentRule.admits([smallest], on: lp, feasibility: tau), "\(name)")
            #expect(IncumbentRule.admits([largest], on: lp, feasibility: tau), "\(name)")
            #expect(!IncumbentRule.admits([smallest.nextDown], on: lp, feasibility: tau), "\(name)")
            #expect(!IncumbentRule.admits([largest.nextUp], on: lp, feasibility: tau), "\(name)")

            // E′ of x's entry (the row has no other entry): its τ part is never below τ·u_i.
            let fresh = LinearPropagator(lp, tolerances: given)
            let allowance = fresh.rowAllowance(row: 0, atMinimum: true, without: 0)
            #expect(allowance >= tau, "\(name) E′ without x \(allowance), below τ·u_i = \(tau)")
            let implied = fresh.impliedBounds(row: 0, entry: 0).upper
            #expect(implied >= largest, "\(name) implied upper \(implied) excludes x = \(largest)")

            var tightened = drainedPropagator(lp, tolerances: given)
            tightened.tighten(row: 0)
            #expect(
                tightened.upper[0] >= largest, "\(name) tighten: upper \(tightened.upper[0]) excludes x = \(largest)")
            #expect(keeps([smallest], tightened) && keeps([largest], tightened), "\(name) tighten")

            var propagator = LinearPropagator(lp, tolerances: given)
            let verdict = propagator.propagate(workLimit: .max)
            #expect(
                verdict == .consistent,
                "\(name) \(verdict) at work \(propagator.work), x in [\(propagator.lower[0]), \(propagator.upper[0])]")
            #expect(
                propagator.lower[0] <= smallest && propagator.upper[0] >= largest,
                "\(name) x in [\(propagator.lower[0]), \(propagator.upper[0])]")
            #expect(keeps([smallest], propagator) && keeps([largest], propagator), "\(name)")
        }

        // (c) An implied bound of a two-entry row at τ = −0.5.
        let pair = oneRowProblem([1, 1], rl: -inf, ru: 2.5, xl: [0, 0], xu: [10, 10])
        let largest = 1.5000000000044411
        #expect(IncumbentRule.admits([largest, 0.5], on: pair, feasibility: -0.5))
        #expect(IncumbentRule.admits([0.5, largest], on: pair, feasibility: -0.5))
        #expect(!IncumbentRule.admits([largest.nextUp, 0.5], on: pair, feasibility: -0.5))
        var c = LinearPropagator(pair, tolerances: tolerances(feasibility: -0.5))
        let cVerdict = c.propagate(workLimit: .max)
        #expect(cVerdict == .consistent, "(c) \(cVerdict) at work \(c.work)")
        #expect(
            c.upper[0] >= largest && c.upper[1] >= largest,
            "(c) upper bounds \(c.upper) exclude the admitted x = \(largest) or y = \(largest)")
        #expect(keeps([largest, 0.5], c) && keeps([0.5, largest], c), "(c) bounds [\(c.lower), \(c.upper)]")
    }

    /// **F1e** (D-T; found by the check of the amendment D-S). Defect: at τ < 0, E and E′ give
    /// each continuous entry the share τ·abs(a_ij), as though the column lay abs(τ) inside its
    /// bound; that holds at a bound as given, not at one that `tighten` set, on which an admitted
    /// point may lie, so each row narrows once more the bound the other row set.
    ///
    /// - Instances:
    ///   (a) τ = −1e-7, the rows `x ≤ 3` and `x ≥ 3 − 2e-7`, x continuous in [0, 10], in both
    ///       orders: `propagate`.
    ///   (b) τ = −0.5, the rows `x ≤ 3` and `−x + y ≤ 0`, x and y continuous in [0, 10], in both
    ///       orders: `propagate`.
    ///   (c) τ = −0.5, `x + y ≤ 2.5`, x and y continuous in [0, 10]: E over the whole row at
    ///       the minimum activity (every b_j = 0).
    /// - Admitted points: (a) x = 2.9999999; the admitted x are [2.9999998999933384,
    ///   2.9999999000066615]. (b) (2.5, 2); the smallest admitted x is 0.9999999999966693 (at
    ///   y = 0.5, the smallest admitted y), the largest 2.500000000005551, and there y up to
    ///   2.000000000015543. Asserted with the local copy of the rule, the outer neighbours
    ///   rejected. (c) none needed: E's τ part is pinned against the formula of §8.2.
    /// - First build: (a) `.infeasible(row: 1)` at work 3 in both orders (A, B: upper
    ///   2.999999900013324 set by row 0, then row 1 fails; B, A: lower 2.9999998999866757, then
    ///   row 1 fails). (b) `.consistent` with x in [1.0000000000022204, 2.500000000007773] and
    ///   y ≤ 1.500000000024428 (work 9; 11 in the order B, A), which exclude (2.5, 2) and
    ///   (0.9999999999966693, 0.5). (c) E = −1.500000000009993 (D-N alone −1.4999999999900067).
    /// - Second build: (a) `.consistent` in both orders, x in [2.9999998999866757,
    ///   2.999999900013324], work 7 (D-N and D-S alone still `.infeasible(row: 1)` at work 3).
    ///   (b) `.consistent` in both orders, y ≤ 2.000000000043304, x's bounds keeping
    ///   [0.9999999999966693, 2.500000000005551]. (c) E ≥ τ·u_i = −0.5 (−0.499999999996669).
    /// - Rule (§8.2, D-T): for τ < 0, S = u_i and S′ = u_i: the τ part is (1 − 3r − γ_i)·τ·u_i,
    ///   the row's own tolerance only; a continuous column's room is max(0, τ + r·abs(b)), as in
    ///   the crossing test of D-S, and where it is above 0 it lies in the magnitude term.
    @Test("F1e: at a negative tolerance a continuous column has no room in the allowance")
    func f1eNegativeToleranceGivesContinuousColumnsNoRoomInTheAllowance() {
        let inf = Double.infinity

        // (a) Two rows that each narrow the bound the other set.
        let small = tolerances(feasibility: -1e-7)
        let smallest = 2.9999998999933384
        let largest = 2.9999999000066615
        for (name, lp) in [
            ("(a) A, B", rowsProblem([[1], [1]], rl: [-inf, 3 - 2e-7], ru: [3, inf], xl: [0], xu: [10])),
            ("(a) B, A", rowsProblem([[1], [1]], rl: [3 - 2e-7, -inf], ru: [inf, 3], xl: [0], xu: [10])),
        ] {
            for x in [2.9999999, smallest, largest] {
                #expect(IncumbentRule.admits([x], on: lp, feasibility: -1e-7), "\(name) x = \(x)")
            }
            #expect(!IncumbentRule.admits([smallest.nextDown], on: lp, feasibility: -1e-7), "\(name)")
            #expect(!IncumbentRule.admits([largest.nextUp], on: lp, feasibility: -1e-7), "\(name)")
            var propagator = LinearPropagator(lp, tolerances: small)
            let verdict = propagator.propagate(workLimit: .max)
            #expect(
                verdict == .consistent,
                "\(name) \(verdict) at work \(propagator.work), x in [\(propagator.lower[0]), \(propagator.upper[0])]")
            #expect(
                propagator.lower[0] <= smallest && propagator.upper[0] >= largest,
                "\(name) x in [\(propagator.lower[0]), \(propagator.upper[0])]")
            #expect(keeps([2.9999999], propagator), "\(name)")
        }

        // (b) The bound one row sets on x, read by the other row as y's room.
        let half = tolerances(feasibility: -0.5)
        let smallestX = 0.9999999999966693
        let largestX = 2.500000000005551
        let largestY = 2.000000000015543
        for (name, lp) in [
            ("(b) A, B", rowsProblem([[1, 0], [-1, 1]], rl: [-inf, -inf], ru: [3, 0], xl: [0, 0], xu: [10, 10])),
            ("(b) B, A", rowsProblem([[-1, 1], [1, 0]], rl: [-inf, -inf], ru: [0, 3], xl: [0, 0], xu: [10, 10])),
        ] {
            for point in [[2.5, 2], [smallestX, 0.5], [largestX, largestY]] {
                #expect(IncumbentRule.admits(point, on: lp, feasibility: -0.5), "\(name) \(point)")
            }
            #expect(!IncumbentRule.admits([smallestX.nextDown, 0.5], on: lp, feasibility: -0.5), "\(name)")
            #expect(!IncumbentRule.admits([largestX.nextUp, 0.5], on: lp, feasibility: -0.5), "\(name)")
            #expect(!IncumbentRule.admits([largestX, largestY.nextUp], on: lp, feasibility: -0.5), "\(name)")
            var propagator = LinearPropagator(lp, tolerances: half)
            let verdict = propagator.propagate(workLimit: .max)
            #expect(verdict == .consistent, "\(name) \(verdict) at work \(propagator.work)")
            #expect(
                propagator.upper[1] >= largestY,
                "\(name) y ≤ \(propagator.upper[1]) excludes (2.5, 2) and (\(largestX), \(largestY))")
            #expect(
                propagator.lower[0] <= smallestX && propagator.upper[0] >= largestX,
                "\(name) x in [\(propagator.lower[0]), \(propagator.upper[0])]")
            #expect(propagator.lower[1] <= 0.5, "\(name) y ≥ \(propagator.lower[1])")
            #expect(keeps([2.5, 2], propagator), "\(name) bounds [\(propagator.lower), \(propagator.upper)]")
        }

        // (c) E's τ part over a row of two continuous entries: τ·u_i, not τ·(u_i + 2).
        let pair = oneRowProblem([1, 1], rl: -inf, ru: 2.5, xl: [0, 0], xu: [10, 10])
        let allowance = LinearPropagator(pair, tolerances: half).rowAllowance(row: 0, atMinimum: true, without: nil)
        #expect(allowance >= -0.5, "(c) E \(allowance), below τ·u_i = −0.5")
    }

    /// **F2** (D-O; the fuzzer's U1 and U2, the edge-case verifier's
    /// `zeroToleranceExcludesAPointWhoseTermUnderflows`). Defect: at τ = 0 the rule's products
    /// a_ij·x_j and its r·Σ fall below 2⁻¹⁰²² and round by up to 2⁻¹⁰⁷⁵ each, which no relative
    /// term of E covers, so a bound excludes admitted points and `propagate` reports rows that
    /// have some.
    ///
    /// - Instances (τ = 0):
    ///   (a) U1: `0 ≤ 0.2·x ≤ 0` and `0.2·x ≤ 0`, x continuous in [0, ∞): `propagate`.
    ///   (b) U2: the rows `0 ≤ 0.2·x ≤ 0` and `x ≥ 1e-323`, x continuous in [0, ∞), in both
    ///       orders: `propagate`; and the form of the decisions and of PRP-01.5, `0.2·x ≤ 0`
    ///       (rl = −∞) with the row `x ≥ 1e-323`, in both orders: `propagate`.
    ///   (c) `d·x ≤ 0`, d = 2⁻¹⁰⁷⁴ (5e-324), x continuous in [0, 1]: one drained
    ///       `tighten(row: 0)`.
    ///   (d) The row of (c) and the row `x ≥ 0.25`: `propagate`.
    ///   (e) `0.5·x ≤ 0`, x continuous in [0, 1]: one drained `tighten(row: 0)`.
    /// - Admitted points: (a), (b) x = 1e-323 (0.2·1e-323 rounds to 0; 1.5e-323 is rejected).
    ///   (c) x = 0.5 (d·0.5 rounds to 0, a tie to even; its next double up is rejected). (d) x in
    ///   [0.2499999999994449, 0.5]. (e) x = 5e-324 (1e-323 is rejected).
    /// - First build: (a) `.consistent` with x ≤ 0, work 2. (b) A, B: `.infeasible(row: 1)`,
    ///   work 3; B, A: `.infeasible(row: 0)`, work 4; x in [0, 0]; the same for both forms.
    ///   (c) x ≤ 0, work 2. (d) `.infeasible(row: 1)`, x in [0, 0], work 3. (e) x ≤ 0, work 2.
    /// - Second build: (a) `.consistent`, upper bound at least 1e-323 (26·2⁻¹⁰⁷⁴ with Swift's
    ///   rounding). (b) `.consistent` in both orders and both forms, x in [0, 26·2⁻¹⁰⁷⁴] (work 4
    ///   and 5); the form with rl = −∞ is asserted as PRP-01.5 words it: not `.infeasible`, and
    ///   x = 1e-323 kept. (c) upper bound at
    ///   least 0.5 (1, untouched: the implied bound 5.000000000000001 is not taken). (d)
    ///   `.consistent`, lower bound at most 0.2499999999994449 (0.2499999999988896), upper at
    ///   least 0.5. (e) upper bound at least 5e-324 (11·2⁻¹⁰⁷⁴).
    /// - Rule (§8.2, D-O): E and E′ gain (n_i + 3)·2⁻¹⁰⁷⁴, added last and rounded up, which
    ///   covers the row's n_i products, the slack's two and the entry's own.
    @Test("F2: a product that underflows in the rule does not lose its point")
    func f2AnUnderflowingProductDoesNotLoseItsPoint() {
        let inf = Double.infinity
        let zero = tolerances(feasibility: 0)
        let tiny = Double.leastNonzeroMagnitude
        #expect(0.2 * 1e-323 == 0 && tiny * 0.5 == 0 && 0.5 * tiny == 0)

        // (a) U1.
        for rl in [0, -inf] {
            let lp = oneRowProblem([0.2], rl: rl, ru: 0, xl: [0], xu: [inf])
            #expect(IncumbentRule.admits([1e-323], on: lp, feasibility: 0), "(a) rl \(rl)")
            #expect(!IncumbentRule.admits([1.5e-323], on: lp, feasibility: 0), "(a) rl \(rl)")
            var propagator = LinearPropagator(lp, tolerances: zero)
            let verdict = propagator.propagate(workLimit: .max)
            #expect(verdict == .consistent, "(a) rl \(rl): \(verdict) at work \(propagator.work)")
            #expect(propagator.upper[0] >= 1e-323, "(a) rl \(rl): upper \(propagator.upper[0]) excludes x = 1e-323")
            #expect(keeps([1e-323], propagator), "(a) rl \(rl)")
        }

        // (b) U2, both orders of the rows.
        for (name, lp) in [
            ("(b) A, B", rowsProblem([[0.2], [1]], rl: [0, 1e-323], ru: [0, inf], xl: [0], xu: [inf])),
            ("(b) B, A", rowsProblem([[1], [0.2]], rl: [1e-323, 0], ru: [inf, 0], xl: [0], xu: [inf])),
        ] {
            #expect(IncumbentRule.admits([1e-323], on: lp, feasibility: 0), "\(name)")
            var propagator = LinearPropagator(lp, tolerances: zero)
            let verdict = propagator.propagate(workLimit: .max)
            #expect(
                verdict == .consistent,
                "\(name) \(verdict) at work \(propagator.work), queue \(propagator.queue.rows), x in [\(propagator.lower[0]), \(propagator.upper[0])]")
            #expect(
                propagator.lower[0] <= 1e-323 && propagator.upper[0] >= 1e-323,
                "\(name) x in [\(propagator.lower[0]), \(propagator.upper[0])]")
        }

        // (b) The form of the decisions and of PRP-01.5: `0.2·x ≤ 0` (rl = −∞) beside `x ≥ 1e-323`.
        for (name, lp) in [
            ("(b) rl −∞, A, B", rowsProblem([[0.2], [1]], rl: [-inf, 1e-323], ru: [0, inf], xl: [0], xu: [inf])),
            ("(b) rl −∞, B, A", rowsProblem([[1], [0.2]], rl: [1e-323, -inf], ru: [inf, 0], xl: [0], xu: [inf])),
        ] {
            #expect(IncumbentRule.admits([1e-323], on: lp, feasibility: 0), "\(name)")
            #expect(!IncumbentRule.admits([1.5e-323], on: lp, feasibility: 0), "\(name)")
            var propagator = LinearPropagator(lp, tolerances: zero)
            let verdict = propagator.propagate(workLimit: .max)
            var infeasible = false
            if case .infeasible = verdict { infeasible = true }
            #expect(
                !infeasible,
                "\(name) \(verdict) at work \(propagator.work), queue \(propagator.queue.rows), x in [\(propagator.lower[0]), \(propagator.upper[0])]")
            #expect(
                propagator.lower[0] <= 1e-323 && propagator.upper[0] >= 1e-323,
                "\(name) x in [\(propagator.lower[0]), \(propagator.upper[0])]")
            #expect(keeps([1e-323], propagator), "\(name)")
        }

        // (c) A subnormal coefficient.
        let subnormal = oneRowProblem([tiny], rl: -inf, ru: 0, xl: [0], xu: [1])
        #expect(IncumbentRule.admits([0.5], on: subnormal, feasibility: 0))
        #expect(!IncumbentRule.admits([Double(0.5).nextUp], on: subnormal, feasibility: 0))
        var c = drainedPropagator(subnormal, tolerances: zero)
        c.tighten(row: 0)
        #expect(c.upper[0] >= 0.5, "(c) upper \(c.upper[0]) excludes x = 0.5, work \(c.work), queue \(c.queue.rows)")

        // (d) The same row beside `x ≥ 0.25`.
        let two = rowsProblem([[tiny], [1]], rl: [-inf, 0.25], ru: [0, inf], xl: [0], xu: [1])
        let smallest = 0.2499999999994449
        #expect(IncumbentRule.admits([smallest], on: two, feasibility: 0))
        #expect(IncumbentRule.admits([0.5], on: two, feasibility: 0))
        #expect(!IncumbentRule.admits([smallest.nextDown], on: two, feasibility: 0))
        var d = LinearPropagator(two, tolerances: zero)
        let dVerdict = d.propagate(workLimit: .max)
        #expect(dVerdict == .consistent, "(d) \(dVerdict) at work \(d.work), x in [\(d.lower[0]), \(d.upper[0])]")
        #expect(d.lower[0] <= smallest && d.upper[0] >= 0.5, "(d) x in [\(d.lower[0]), \(d.upper[0])]")

        // (e) A normal coefficient, a subnormal point.
        let half = oneRowProblem([0.5], rl: -inf, ru: 0, xl: [0], xu: [1])
        #expect(IncumbentRule.admits([tiny], on: half, feasibility: 0))
        #expect(!IncumbentRule.admits([2 * tiny], on: half, feasibility: 0))
        var e = drainedPropagator(half, tolerances: zero)
        e.tighten(row: 0)
        #expect(e.upper[0] >= tiny, "(e) upper \(e.upper[0]) excludes x = 5e-324")
    }

    /// **F3** (D-P; the edge-case verifier's `infiniteToleranceReportsAnIntegerColumn…` and
    /// `integerBoundsKeptNonIntegralAtInfiniteTolerance`). Defect: at τ = +∞ D-B's reading of an
    /// integer column's bounds gives l − ∞ = −∞ and u + ∞ = +∞, and "a result that is not finite
    /// keeps the bound as given" kept them: a column given as [5, 3] is reported crossed and
    /// [3.2, 3.8] stays non-integral, although the rule then admits every integer.
    ///
    /// - Instances (τ = +∞, integrality 1e-6):
    ///   (a) x an integer given [5, 3] with the row `x ≤ 10`: the new propagator, `propagate`.
    ///   (b) x an integer given [3.2, 3.8], no rows: the new propagator, `propagate`.
    ///   Control (c), τ = −∞, integrality 1e-6: the column and row of (a): the new propagator,
    ///   `propagate`. t is usable and decides the readings: ceil(min(5 − (−∞ + r·5), 5 − 1e-6)) =
    ///   ceil(4.999999) = 5 and floor(max(3 + (−∞ + r·3), 3 + 1e-6)) = floor(3.000001) = 3, both
    ///   finite, so D-P's clause on a reading infinite the other way is not reached; the bounds
    ///   stay [5, 3], crossed, and `propagate` reports them (D-B and the integer crossing test).
    ///   Control (d), τ = −∞, integrality 1.5 (t left out): the column of (b): the new propagator.
    ///   The readings 3.2 − (−∞ + r·3.2) = +∞ for the lower bound and 3.8 + (−∞ + r·3.8) = −∞
    ///   for the upper are infinite the other way, so each bound is kept as given: [3.2, 3.8]
    ///   (D-P as corrected after the amendment's check).
    ///   (c) and (d) are controls, not defects: the rule admits nothing at τ = −∞; (d) pins the
    ///   spec's clause "infinite the other way keeps the bound as given".
    /// - Admitted points: (a) x = 4, 1e300, −1e300. (b) x = 3, 4, 1e300. (c) none (3, 4, 5 are
    ///   rejected). (d) none (3 and 4 are rejected).
    /// - First build: (a) bounds [5, 3], `.infeasible(row: 0)`, work 0. (b) bounds [3.2, 3.8]
    ///   (not integers), `.consistent`. (c) [5, 3], `.infeasible(row: 0)`. (d) [3.2, 3.8].
    /// - Second build: (a) bounds [−∞, +∞], `.consistent` (work 1). (b) [−∞, +∞], `.consistent`.
    ///   (c) unchanged: [5, 3], `.infeasible(row: 0)`, work 0. (d) unchanged: [3.2, 3.8]. (The
    ///   NaN-τ half of the verifier's test is left out: D-P puts a NaN τ outside the promise.)
    /// - Rule (§8.2, D-P): a lower result of −∞ and an upper result of +∞ are taken; any other
    ///   result that is not finite (NaN, or infinite the other way) keeps the bound as given. The
    ///   working bounds the initializer gives an integer column are integers or infinite, unless
    ///   τ is NaN or, with t left out, a reading is infinite the other way.
    @Test("F3: at an infinite tolerance an integer column takes its infinite readings")
    func f3AnInfiniteToleranceGivesAnIntegerColumnItsInfiniteReadings() {
        let inf = Double.infinity
        let infinite = tolerances(feasibility: inf)

        // (a) Given [5, 3], with a row.
        let crossed = oneRowProblem([1], rl: -inf, ru: 10, xl: [5], xu: [3], integerColumns: [0])
        for x in [4, 1e300, -1e300] {
            #expect(IncumbentRule.admits([x], on: crossed, feasibility: inf), "(a) x = \(x)")
        }
        let a = LinearPropagator(crossed, tolerances: infinite)
        #expect(a.lower == [-inf] && a.upper == [inf], "(a) initializer: [\(a.lower[0]), \(a.upper[0])]")
        var aRun = a
        let aVerdict = aRun.propagate(workLimit: .max)
        #expect(aVerdict == .consistent, "(a) \(aVerdict) at work \(aRun.work), [\(aRun.lower[0]), \(aRun.upper[0])]")
        #expect(keeps([4], aRun), "(a) [\(aRun.lower[0]), \(aRun.upper[0])]")

        // (b) Given [3.2, 3.8], no rows.
        let fractional = rowlessProblem(xl: [3.2], xu: [3.8], integerColumns: [0])
        for x in [3, 4, 1e300] {
            #expect(IncumbentRule.admits([x], on: fractional, feasibility: inf), "(b) x = \(x)")
        }
        let b = LinearPropagator(fractional, tolerances: infinite)
        #expect(b.lower == [-inf] && b.upper == [inf], "(b) initializer: [\(b.lower[0]), \(b.upper[0])]")
        var bRun = b
        #expect(bRun.propagate(workLimit: .max) == .consistent, "(b)")

        // (c) Control, τ = −∞, integrality 1e-6: the t term decides the readings, ceil(5 − 1e-6) =
        // 5 and floor(3 + 1e-6) = 3, both finite; the column stays crossed and is reported. The
        // rule admits nothing.
        for x in [3.0, 4, 5] {
            #expect(!IncumbentRule.admits([x], on: crossed, feasibility: -inf), "(c) x = \(x)")
        }
        var c = LinearPropagator(crossed, tolerances: tolerances(feasibility: -inf))
        #expect(c.lower == [5] && c.upper == [3], "(c) initializer: [\(c.lower[0]), \(c.upper[0])]")
        let cVerdict = c.propagate(workLimit: .max)
        #expect(cVerdict == .infeasible(row: 0), "(c) \(cVerdict) at work \(c.work)")

        // (d) Control, τ = −∞, integrality 1.5 (t left out): the readings +∞ (lower) and −∞
        // (upper) are infinite the other way, so each bound is kept as given (D-P as corrected
        // after the amendment's check). The rule admits nothing at τ = −∞: this pins the spec's
        // clause, it is not a defect.
        for x in [3.0, 4] {
            #expect(!IncumbentRule.admits([x], on: fractional, feasibility: -inf), "(d) x = \(x)")
        }
        var leftOut = tolerances(feasibility: -inf)
        leftOut.integrality = 1.5
        let d = LinearPropagator(fractional, tolerances: leftOut)
        #expect(d.lower == [3.2] && d.upper == [3.8], "(d) initializer: [\(d.lower[0]), \(d.upper[0])]")
    }

    /// **F4** (D-Q; the edge-case verifier's `infiniteCoefficientFixesItsColumnAtZero`). Defect:
    /// an entry whose coefficient is ±∞ gives its column the implied bound ±5e-324 (N/∞ stepped
    /// outward): an integer column becomes [0, 0] and a continuous one [0, 5e-324], values at
    /// which the rule computes ∞·0 = NaN and rejects every point, while it admits every x0 > 0.
    ///
    /// - Instances (τ = 1e-7): `∞·x0 + x1 ≤ 1`, x0 in [0, 5], x1 continuous in [0, 1]:
    ///   (a) x0 an integer: `impliedBounds(row: 0, entry: 0)`, one drained `tighten(row: 0)`,
    ///       `propagate`. (b) x0 continuous: the same.
    ///   (c) The mirror of (b), a coefficient of −∞: `−∞·x0 + x1 ≤ 1`, x0 continuous in [0, 5]:
    ///       the same three. It is red on the first build too, at the implied bounds only.
    /// - Admitted points: (a) (1, 0) and (5, 1) (the row's activity and magnitude are ∞, its
    ///   slack ∞); (0, 0) is rejected (∞·0 = NaN). (b) (1, 0), (1e-300, 0), (5, 1). (c) (1, 0),
    ///   (1e-300, 0) and (5, 1); (0, 0) rejected.
    /// - First build: (a) implied (−∞, 5e-324); `tighten`: x0 in [0, 0], queue [0], work 3;
    ///   `propagate`: `.consistent` with x0 in [0, 0], work 5. (b) implied (−∞, 5e-324);
    ///   `tighten`: x0 in [0, 5e-324], work 3; `propagate`: x0 ≤ 5e-324. (c) implied (−5e-324,
    ///   +∞), not (−∞, +∞), which fails; the lower bound −5e-324 is not taken, so x0 keeps
    ///   [0, 5] after `tighten` and after `propagate` (`.consistent`), which pass.
    /// - Second build: the entry offers no bound: implied (−∞, +∞) in (a), (b) and (c); x0
    ///   keeps its upper bound 5 after `tighten` (work 2, queue empty) and after `propagate`
    ///   (`.consistent`, work 2).
    /// - Rule (§8.2, PRP-01.2, D-Q): an entry whose coefficient is 0, NaN or infinite gives no
    ///   bound (such a row is outside the promise already, its Σ abs(a_ij·x_j) overflowing
    ///   wherever x_j ≠ 0, but its column must not be fixed where the rule rejects every point).
    @Test("F4: an infinite coefficient offers no bound")
    func f4AnInfiniteCoefficientOffersNoBound() {
        let inf = Double.infinity
        #expect((inf * 0).isNaN)

        let cases: [(name: String, coefficient: Double, integerColumns: [Int32])] = [
            ("(a) integer", inf, [0]), ("(b) continuous", inf, []), ("(c) −∞, continuous", -inf, []),
        ]
        for (name, coefficient, integerColumns) in cases {
            let lp = oneRowProblem(
                [coefficient, 1], rl: -inf, ru: 1, xl: [0, 0], xu: [5, 1], integerColumns: integerColumns)
            #expect(IncumbentRule.admits([1, 0], on: lp, feasibility: 1e-7), "\(name)")
            #expect(IncumbentRule.admits([5, 1], on: lp, feasibility: 1e-7), "\(name)")
            #expect(!IncumbentRule.admits([0, 0], on: lp, feasibility: 1e-7), "\(name)")
            if integerColumns.isEmpty {
                #expect(IncumbentRule.admits([1e-300, 0], on: lp, feasibility: 1e-7), "\(name)")
            }

            let implied = LinearPropagator(lp).impliedBounds(row: 0, entry: 0)
            #expect(
                implied.lower == -inf && implied.upper == inf,
                "\(name) implied bounds of x0 (\(implied.lower), \(implied.upper)), not (−∞, +∞)")

            var tightened = drainedPropagator(lp)
            tightened.tighten(row: 0)
            #expect(
                tightened.upper[0] == 5 && tightened.lower[0] <= 1,
                "\(name) tighten: x0 in [\(tightened.lower[0]), \(tightened.upper[0])], work \(tightened.work), queue \(tightened.queue.rows)")
            #expect(keeps([1, 0], tightened) && keeps([5, 1], tightened), "\(name) tighten")

            var propagator = LinearPropagator(lp)
            let verdict = propagator.propagate(workLimit: .max)
            #expect(verdict == .consistent, "\(name) \(verdict) at work \(propagator.work)")
            #expect(
                propagator.upper[0] == 5,
                "\(name) propagate: x0 in [\(propagator.lower[0]), \(propagator.upper[0])], work \(propagator.work)")
            #expect(keeps([1, 0], propagator), "\(name)")
        }
    }
}
