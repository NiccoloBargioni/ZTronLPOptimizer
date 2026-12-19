// Tests of the verification of the second build of the PRP-01 fix pass of `LinearPropagator`
// (specification v0.2 §8.2, rows PRP-01.4 and PRP-01.5, §13.17 item 10): the findings DM-1,
// DM-2, C4R2-F1, C4R2-F2, C4R2-F3 and R2-m1 and the edge-case verifier's question, with the
// decisions taken on them in verification/implementation/handoff/DECISIONS-PRP-01-fix-pass.md
// (D-M as corrected, D-U, and the section "After the second build and its verification").
//
// The propagator answers to the incumbent test `IncumbentRule.admits` (§4.1): it never excludes
// a point that rule admits, as the rule computes it in doubles, and `.infeasible` says that no
// admitted point exists. Each test names its kind in its doc comment:
// - DEFECT: fails on the second build (D-A to D-T) at the expectations that pin D-U, and passes
//   once D-U is built. At τ = ±0 the τ part of E is 0 whatever S; the second build computed
//   0·∞ = NaN when the double S = u_i + Σ abs(a_ij) over the continuous entries overflowed, so
//   E and E′ were NaN: no row test failed and no bound was derived.
// - DEMONSTRATION: passes on the second build and after D-U. The code is right; a sentence of
//   D-M and of PRP-01.4 was wrong, and the test measures the code against the sentence that
//   replaced it (the cost derived from the algorithm).
// - CONTROL: pins the present answer to an open question of §13.17; the owner may change it.
//
// The values quoted are those of the prototype (verification/implementation/handoff/
// precheck-prp01/amended.py, rule "second" with Swift activity, rounding and running sums; the
// second build is its decisions without U), of the decisions file and of the amended rows.
// Notation as in PropagationTests+FixFindings.swift: τ the feasibility tolerance, r = 1e4 × 2⁻⁵²
// (the rule's allowance for rounding), u_i = min(1, largest abs(a_ij)) or 1 for a row without a
// nonzero, n_i the number of the row's stored entries, γ_i = (n_i + 3)·2⁻⁵³/(1 − (n_i + 3)·2⁻⁵³),
// E the allowance of a row and E′ that of one entry's implied bound (§8.2).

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
/// `xu`. Every coefficient is stored as it is given, in column order, so that the row's stored
/// entry k (a position in `lp.aT`) is column k.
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

/// Whether the working bounds of `propagator` keep `point`, by the measure of D-S (PRP-01.8 as
/// amended): an integer coordinate within its bounds, a continuous one within the room
/// max(0, τ + r·abs(bound)) of each finite bound, τ being the propagator's feasibility
/// tolerance; a missing bound, −∞ below or +∞ above, keeps every value (at τ = −∞ its room is
/// NaN), and a bound infinite the other way keeps none. Says nothing about the verdict, which
/// each test asserts on its own.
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

/// An ulp as PRP-01.4 counts it, never below 2⁻¹⁰⁷⁴; +∞ for a value that is not finite.
fileprivate func lastPlace(_ x: Double) -> Double {
    x.isFinite ? Swift.max(x.ulp, Double.leastNonzeroMagnitude) : .infinity
}

/// At least `x` (x ≥ 0, the result of one operation rounded to nearest): the next double up.
fileprivate func above(_ x: Double) -> Double { x.nextUp }

/// How far PRP-01.4 lets `tighten(row: 0)` set the upper bound of row 0's first stored entry
/// above the one-pass bound `impliedBounds(row: 0, entry:)` of the same entry, on a propagator
/// whose row 0 has not been tightened in the call yet (so k = 0: the call changed no bound before
/// that entry, and H, the largest value the minimum's magnitude sum held, is that sum at the
/// start of the call). The amended row bounds the excess of E′ by
///
///     D = (3r + γ_i)·(n_i + 3k + 1 + j)·ulp(H) + (1 + 3r + γ_i)·τ·(n_i + 1)·ulp(S) + 5·ulp(P),
///
/// j the terms taken out whose products are below 2⁻⁹⁶⁸ (here the entry's own or none), S the
/// running u_i + Σ abs(a_ij) over the continuous entries, the τ part for τ > 0 only, P the
/// largest of abs(E′), its τ part and its magnitude part; and "a bound moves by the excess over
/// abs(a_ik), widened by 2r + γ_i, and by the last places of its own numerator": the five
/// roundings of ru + E′ − L′, of its widening and of the quotient, each at most 1.5 ulp of its
/// result (9 ulp of a bound on the numerator's magnitudes in all, over abs(a_ik), and 2 ulp of
/// the bound). H, S, P, the factors and every step are estimated from above (each operation
/// rounded to nearest, then the next double up), so the value is at least the one stated.
fileprivate func statedLoosening(_ propagator: LinearPropagator) -> Double {
    let lp = propagator.lp
    let integer = lp.integerMask()
    let entries = lp.aT.range(ofColumn: 0)
    let count = entries.count
    let tau = propagator.tolerances.primalFeasibility
    let share = Double(count + 3) * 0x1p-53
    let gamma = above(share / (1 - share))
    let magnitudeFactor = above(3 * roundoff + gamma)
    let widening = above(2 * roundoff + gamma)
    let tauFactor = tau > 0 ? above(above(1 + 3 * roundoff + gamma) * tau) : 0
    var largest = 0.0
    for p in entries { largest = Swift.max(largest, Swift.abs(lp.aT.values[p])) }
    var h = 0.0
    var s = largest > 0 ? Swift.min(1, largest) : 1
    for p in entries {
        let a = lp.aT.values[p]
        if a == 0 { continue }
        let column = Int(lp.aT.rowIndex[p])
        let b = a > 0 ? propagator.lower[column] : propagator.upper[column]
        if a.isFinite && b.isFinite { h = above(h + above(Swift.abs(a) * Swift.abs(b))) }
        if a.isFinite && !integer[column] { s = above(s + Swift.abs(a)) }
    }
    let first = entries.lowerBound
    let a = lp.aT.values[first]
    let column = Int(lp.aT.rowIndex[first])
    let b = a > 0 ? propagator.lower[column] : propagator.upper[column]
    let own: Double = b != 0 && Swift.abs(a) * Swift.abs(b) < 0x1p-968 ? 1 : 0
    let magnitudePart = above(above(magnitudeFactor * (Double(count + 1) + own)) * lastPlace(h))
    let tauPart = tau > 0 ? above(above(tauFactor * Double(count + 1)) * lastPlace(s)) : 0
    let onePass = propagator.rowAllowance(row: 0, atMinimum: true, without: first)
    // P ≤ E′ ≤ E′ of one pass + D, and 5·ulp(P) ≤ 5·2⁻⁵²·P + 5·2⁻¹⁰⁷⁴.
    let p = above(2 * above(above(onePass + magnitudePart) + tauPart)) + 8 * Double.leastNonzeroMagnitude
    let excess = above(above(magnitudePart + tauPart) + 5 * lastPlace(p))
    let residual = propagator.activity.minActivityBelow(
        0, withoutEntry: a, lower: propagator.lower[column], upper: propagator.upper[column])
    let numerator = above(
        above(above(above(Swift.abs(lp.ru[0]) + onePass) + excess) + Swift.abs(residual)) * above(1 + widening))
    let inUnits = above(
        above(above(excess * above(1 + widening)) / Swift.abs(a)) + above(9 * lastPlace(numerator) / Swift.abs(a)))
    let bound = above(Swift.abs(propagator.impliedBounds(row: 0, entry: first).upper) + inUnits)
    return above(inUnits + 2 * lastPlace(bound))
}

/// One row of D-M's cost: `Σ coefficients[j]·x_j ≤ ru` (rl = −∞) at the default τ = 1e-7, the
/// upper bound of its first entry (column 0) measured.
fileprivate struct CostCase {
    let name: String
    let coefficients: [Double]
    let xl: [Double]
    let xu: [Double]
    let ru: Double
    var integerColumns: [Int32] = []
    /// The admitted point with the largest x_0, the other columns at their smallest admitted
    /// values (its x_0's next double up is rejected); nil when the rule admits no point.
    let largest: [Double]?
    /// Points the rule rejects, for a row that admits none.
    var rejected: [[Double]] = []
}

@Suite("LinearPropagator: findings of the verification of the second build")
struct PropagationTestsSecondFindings {
    /// **DEFECT** (D-U; C4R2-F3 and R2-m1, the edge-case verifier and the review of the second
    /// build). Defect: at τ = ±0 E's τ part is τ·S, and the double S = u_i + Σ abs(a_ij) over the
    /// continuous entries overflows when the coefficients are near 1e308, so `rowAllowance` gives
    /// 0·∞ = NaN where the exact τ·S is 0 (S sums finite coefficients); its doc promised a NaN E
    /// for a NaN τ only.
    ///
    /// - Instance: the row `1e308·x + 1e308·y ≤ 1e8` (rl = −∞), x and y continuous in [0, 1e-300],
    ///   at τ = 0 and at τ = −0: E of both sides (`without: nil`), and E′ without each entry.
    ///   S = 1 + 2·10³⁰⁸ overflows; S′ = 1 + 10³⁰⁸ does not.
    /// - Exact values (Python fractions, `second-findings/exact_e.py` in
    ///   `verification/implementation/handoff/evidence-prp01/`: E = (3r + γ_i)·
    ///   Σ abs(a_ij·b_j) + (n_i + 3)·2⁻¹⁰⁷⁴ with γ_i exact and the τ part exactly 0), as the
    ///   smallest double at or above them: E at the minimum (b_j = 0) and every E′ there
    ///   5·2⁻¹⁰⁷⁴ = 2.5e-323; E at the maximum (b_j = 1e-300) 0x1.5d466af140001p-10
    ///   (0.0013323786518526506); E′ there 0x1.5d466af140001p-11 (0.0006661893259263253).
    /// - Second build: E is NaN on both sides at τ = 0 and at −0; the E′ are finite
    ///   (2.5e-323 and 0.0006661893259263255), as S′ is.
    /// - After D-U: E at the minimum 2.5e-323, at the maximum 0.001332378651852651
    ///   (0x1.5d466af140003p-10); the E′ unchanged.
    /// - Rule (§8.2, PRP-01.4, PRP-01.5, D-U): the τ part is 0 at τ = ±0 whatever S; elsewhere a
    ///   non-finite E stays as built. E is at least its exact value.
    @Test("D-U: at τ = ±0 the allowance of a row whose S overflows is a number, at least the exact E")
    func duAllowanceAtZeroToleranceIsANumber() {
        let inf = Double.infinity
        let tiny = Double.leastNonzeroMagnitude
        #expect((1 + 1e308 + 1e308) == inf && (1 + 1e308).isFinite)
        let lp = oneRowProblem([1e308, 1e308], rl: -inf, ru: 1e8, xl: [0, 0], xu: [1e-300, 1e-300])
        let exact: [(atMinimum: Bool, without: Int?, ceiling: Double)] = [
            (true, nil, 5 * tiny), (false, nil, 0x1.5d466af140001p-10),
            (true, 0, 5 * tiny), (false, 0, 0x1.5d466af140001p-11),
            (true, 1, 5 * tiny), (false, 1, 0x1.5d466af140001p-11),
        ]
        for tau in [0.0, -0.0] {
            let propagator = LinearPropagator(lp, tolerances: tolerances(feasibility: tau))
            for (atMinimum, without, ceiling) in exact {
                let name = "τ = \(tau), atMinimum \(atMinimum), without \(String(describing: without))"
                let allowance = propagator.rowAllowance(row: 0, atMinimum: atMinimum, without: without)
                #expect(allowance.isFinite, "\(name): E \(allowance) (NaN: the τ part is 0·∞)")
                #expect(allowance >= ceiling, "\(name): E \(allowance) below the exact \(ceiling)")
            }
        }
    }

    /// **DEFECT** (D-U; C4R2-F3). Defect: at τ = 0 the row test's E is NaN where S overflows
    /// (see the test above), `ru + E` is NaN, and a row on which the rule admits no point passes:
    /// `propagate` answers `.consistent`.
    ///
    /// - Instance: `1e308·x + 1e308·y ≤ 1e8` (rl = −∞), x and y continuous in [1e-300, 2e-300],
    ///   at τ = 0 and at τ = −0: `propagate`.
    /// - Admitted points: none. The rule's column test passes x and y in
    ///   [9.999999999977796e-301, 2.000000000004441e-300] (the given bounds less and plus
    ///   τ + r·abs(bound), in doubles); every term is positive, so the activity it computes equals
    ///   its Σ abs(a_ij·x_j), is nondecreasing in x and y, and is at least 199999999.99955592 at the
    ///   smallest pair; a point passes the row only with activity ≤ 1e8 + 0·u_i + r·activity,
    ///   activity ≤ about 1e8. Asserted on an 11 × 11 grid over that box with the local copy of
    ///   the rule, and the column test's ends.
    /// - Second build: `.consistent` at work 2, bounds unchanged (E NaN: the row test never
    ///   fails, and `tighten` derives nothing).
    /// - After D-U: `.infeasible(row: 0)` at work 0: E at the minimum is 0.001332378651852651, and
    ///   the minimum activity 2e8 lies above ru + E = 100000000.00133239.
    /// - Rule (PRP-01.5, D-U): the row test with E's τ part 0 at τ = ±0 whatever S; `.infeasible`
    ///   where no admitted point exists.
    @Test("D-U: at τ = 0 a row that admits no point is reported although its S overflows")
    func duRowTestAtZeroToleranceReportsTheRow() {
        let inf = Double.infinity
        let lp = oneRowProblem([1e308, 1e308], rl: -inf, ru: 1e8, xl: [1e-300, 1e-300], xu: [2e-300, 2e-300])
        for tau in [0.0, -0.0] {
            let lowest = 1e-300 - (tau + roundoff * 1e-300)
            let highest = 2e-300 + (tau + roundoff * 2e-300)
            #expect(lowest == 9.999999999977796e-301 && highest == 2.000000000004441e-300, "τ = \(tau)")
            #expect(!IncumbentRule.admits([lowest.nextDown, lowest], on: lp, feasibility: tau), "τ = \(tau)")
            #expect(!IncumbentRule.admits([lowest, highest.nextUp], on: lp, feasibility: tau), "τ = \(tau)")
            #expect(1e308 * lowest + 1e308 * lowest == 199999999.99955592, "τ = \(tau)")
            let grid = (0...10).map { lowest + (highest - lowest) * Double($0) / 10 } + [highest]
            let admitted = grid.flatMap { x in grid.map { y in [x, y] } }.filter {
                IncumbentRule.admits($0, on: lp, feasibility: tau)
            }
            #expect(admitted.isEmpty, "τ = \(tau): admitted \(admitted)")

            var propagator = LinearPropagator(lp, tolerances: tolerances(feasibility: tau))
            let verdict = propagator.propagate(workLimit: .max)
            #expect(
                verdict == .infeasible(row: 0),
                "τ = \(tau): \(verdict) at work \(propagator.work), E \(propagator.rowAllowance(row: 0, atMinimum: true, without: nil))")
        }
    }

    /// **DEFECT** (D-U; C4R2-F2 at τ = 0, the edge-case verifier's `runningSOverflowLosesTheBound`).
    /// Defect: `tighten`'s running S is summed once per call over every continuous entry; it
    /// overflows, less the entry's own abs(a) it stays +∞, and at τ = 0 the running E′ is
    /// 0·∞ = NaN, so the column gets no bound where `impliedBounds` gives one.
    ///
    /// - Instance: `1e308·x0 + 1e308·x1 ≤ 1` (rl = −∞), x0 continuous in [0, ∞), x1 continuous in
    ///   [0, 1e-300], at τ = 0 and at τ = −0: one drained `tighten(row: 0)`.
    /// - Admitted points: (x0, x1) with x0, x1 ≥ 0 (the room of the bound 0 is 0) and
    ///   1e308·(x0 + x1) at most about 1 + r; the largest x0 is 1.00000000000222e-308 (x1 = 0;
    ///   its next double up is rejected), and so the largest x1 (x0 = 0). Asserted: (that, 0),
    ///   (0, that), (0, 0) and (half, half).
    /// - Second build: x0 keeps +∞ (work 2): the running E′ is NaN.
    /// - After D-U: x0 ≤ 1.000000000004442e-308, the one-pass value of `impliedBounds`, at work 3;
    ///   x1 keeps [0, 1e-300] (its implied bound, about 1e-308, improves by less than the
    ///   continuous threshold). The running E′ is 5·2⁻¹⁰⁷⁴.
    /// - Rule (PRP-01.4, D-U): the τ part is 0 at τ = ±0 whatever S′, in the running sums too; a
    ///   bound holds at every admitted point.
    @Test("D-U: at τ = 0 tighten bounds a column although its running S overflows")
    func duTightenAtZeroToleranceBoundsTheColumn() {
        let inf = Double.infinity
        let lp = oneRowProblem([1e308, 1e308], rl: -inf, ru: 1, xl: [0, 0], xu: [inf, 1e-300])
        let largest = 1.00000000000222e-308
        for tau in [0.0, -0.0] {
            let points: [[Double]] = [[largest, 0], [0, largest], [0, 0], [largest / 2, largest / 2]]
            for point in points {
                #expect(IncumbentRule.admits(point, on: lp, feasibility: tau), "τ = \(tau): \(point)")
            }
            #expect(!IncumbentRule.admits([largest.nextUp, 0], on: lp, feasibility: tau), "τ = \(tau)")
            #expect(!IncumbentRule.admits([0, -Double.leastNonzeroMagnitude], on: lp, feasibility: tau), "τ = \(tau)")

            var tightened = drainedPropagator(lp, tolerances: tolerances(feasibility: tau))
            tightened.tighten(row: 0)
            #expect(
                tightened.upper[0].isFinite,
                "τ = \(tau): x0 ≤ \(tightened.upper[0]) (no bound), work \(tightened.work)")
            #expect(
                tightened.upper[0] >= largest,
                "τ = \(tau): x0 ≤ \(tightened.upper[0]) excludes x0 = \(largest)")
            for point in points {
                #expect(
                    keeps(point, tightened),
                    "τ = \(tau): \(point) outside [\(tightened.lower), \(tightened.upper)]")
            }
        }
    }

    /// **DEMONSTRATION** (D-M as corrected; DM-1 and DM-2 of the differential verifier, C4R2-F1
    /// of the edge-case verifier). The code is right; D-M's sentence on the cost of `tighten`'s
    /// running sums was wrong. It said that E′ from the running sums exceeds the one-pass value by
    /// at most (3r + γ_i)·2·ulp of the largest magnitude sum, its τ part by
    /// (1 + 3r + γ_i)·abs(τ)·2·ulp(u_i + Σ abs(a_ij)), and that a bound loosens by more than τ
    /// only where Σ abs(a_ij·b_j) is above about 3·10¹⁹. But every upward addition after a
    /// dominant term keeps up to an ulp of it, and a term below 2⁻⁹⁶⁸ is put in a place up and
    /// taken out a place down. The excess of `tighten`'s bound over the one-pass bound against
    /// the old sentence (in the column's units): DM-1 2.728e-7 against 2.73e-8 (10×), DM-1b
    /// 1.698e-7 against 1.71e-9 (99×), DM-1t 1.5e-22 against 2.5e-23 (6×), C4R2-F1 8.669e-7
    /// against 1.73e-9 and 1.64e-20 against 3.28e-23 (500× each), DM-2 1 against 2.0e-7. The
    /// reproducers that asserted the old sentence failed on the second build (in
    /// `verification/implementation/handoff/evidence-prp01/`):
    /// `refute-round2/differential/Refute_differential.swift` (`dm1_longRowAt1e19`,
    /// `dm1b_longRowAt1e18`, `dm1t_tauPart`) and `refute-round2/edges/Refute_edges.swift`
    /// (`runningSumsExceedTheStatedBound`, `runningTauPartExceedsTheStatedBound`; its
    /// `runningSOverflowLosesTheBound` is the next test at τ = 1e-7 and the third DEFECT test at
    /// τ = 0).
    ///
    /// - Instances (τ = 1e-7, rl = −∞, one drained `tighten(row: 0)`, column 0's upper bound
    ///   against `impliedBounds(row: 0, entry: 0)` before it):
    ///   DM-1: `x0 + x1 + … + x20 ≤ 0`, x0 continuous in [−1e19, ∞), x1 … x20 integers in [1, 2];
    ///   DM-1b: the same with 200 integers and x0 ≥ −1e18;
    ///   DM-1t: `1e15·x0 + 0.3·(x1 + … + x20) ≤ 1`, all continuous in [0, ∞);
    ///   C4R2-F1: `x0 + y1 + … + y1000 ≤ 15`, x0 in [−1e18, ∞), y in [0.01, 1], continuous; and
    ///   `1e20·x0 + 0.01·(y1 + … + y1000) ≤ 0`, x0 in [0, ∞), y in [0, 1], continuous;
    ///   DM-2: `5e-324·x ≤ 0`, x continuous in [1, 100] (the rule admits no point: for x at
    ///   least 0.9999998999977796, the column test's end, the product rounds to 2⁻¹⁰⁷⁴ or more
    ///   and the slack τ·u_i + r·Σ underflows to 0), and `5e-324·x ≤ 5e-323` on the same column
    ///   (admitted x up to 10.5, a tie that rounds to 10·2⁻¹⁰⁷⁴).
    /// - Admitted points: the largest x0 with the other columns at their smallest admitted values
    ///   (integers 1, continuous columns at their bound less its room), its next double up
    ///   rejected: −19.999999899911185, −199.99999989911183, 1.0000007000022214e-15,
    ///   5.000100100055739, 1.1000000000046639e-26 and x = 10.5.
    /// - Second build and after D-U (D-U moves nothing at τ = 1e-7): one pass against `tighten`
    ///   −19.999999899777848 / −19.999999626953578 (2.73·τ looser), −199.99999989777046 /
    ///   −199.9999997279972, 1.000000700004444e-15 / 1.000000850004444e-15, 5.000100100090493 /
    ///   5.000100966941745 (8.67·τ), 1.100000000012537e-26 / 1.640038400018575e-20,
    ///   13.000000000000002 / 14.000000000000002 and 23.000000000000004 / 24.000000000000004 (a
    ///   whole unit of x: one 2⁻¹⁰⁷⁴ of E′ over a = 2⁻¹⁰⁷⁴). E′'s excess is 0.909, 0.982, 0.546,
    ///   0.998, 0.999 and 0.2 of the amended bound (`amend-round3/dm_bound.py` in
    ///   `verification/implementation/handoff/evidence-prp01/`).
    /// - Rule (PRP-01.4 as amended, D-M): E′ of an entry exceeds the one-pass value by at most
    ///   (3r + γ_i)·(n_i + 3k + 1 + j)·ulp(H) + (1 + 3r + γ_i)·τ·(n_i + 1)·ulp(S) + 5·ulp(P), and a
    ///   bound moves by that over abs(a_ik), widened by 2r + γ_i, and by the last places of its
    ///   own numerator (`statedLoosening`); it is a weakening, never a refusal: the bound is at
    ///   least the one-pass bound and keeps every admitted point.
    @Test("D-M: tighten's bound exceeds the one-pass bound by at most the cost PRP-01.4 derives")
    func dmRunningSumsLoosenByAtMostTheDerivedCost() {
        let inf = Double.infinity
        let ones = { (count: Int) in [Double](repeating: 1, count: count) }
        let cases: [CostCase] = [
            CostCase(
                name: "DM-1", coefficients: ones(21), xl: [-1e19] + ones(20), xu: [inf] + [Double](repeating: 2, count: 20),
                ru: 0, integerColumns: (1...20).map { Int32($0) }, largest: [-19.999999899911185] + ones(20)),
            CostCase(
                name: "DM-1b", coefficients: ones(201), xl: [-1e18] + ones(200),
                xu: [inf] + [Double](repeating: 2, count: 200), ru: 0, integerColumns: (1...200).map { Int32($0) },
                largest: [-199.99999989911183] + ones(200)),
            CostCase(
                name: "DM-1t", coefficients: [1e15] + [Double](repeating: 0.3, count: 20),
                xl: [Double](repeating: 0, count: 21), xu: [Double](repeating: inf, count: 21), ru: 1,
                largest: [1.0000007000022214e-15] + [Double](repeating: -1e-7, count: 20)),
            CostCase(
                name: "C4R2-F1 (magnitude)", coefficients: ones(1001),
                xl: [-1e18] + [Double](repeating: 0.01, count: 1000), xu: [inf] + ones(1000), ru: 15,
                largest: [5.000100100055739] + [Double](repeating: 0.009999899999977796, count: 1000)),
            CostCase(
                name: "C4R2-F1 (τ part)", coefficients: [1e20] + [Double](repeating: 0.01, count: 1000),
                xl: [Double](repeating: 0, count: 1001), xu: [inf] + ones(1000), ru: 0,
                largest: [1.1000000000046639e-26] + [Double](repeating: -1e-7, count: 1000)),
            CostCase(
                name: "DM-2", coefficients: [Double.leastNonzeroMagnitude], xl: [1], xu: [100], ru: 0, largest: nil,
                rejected: [[0.9999998999977796], [1], [13], [14.000000000000002], [100]]),
            CostCase(
                name: "DM-2 (ru = 5e-323)", coefficients: [Double.leastNonzeroMagnitude], xl: [1], xu: [100],
                ru: 5e-323, largest: [10.5]),
        ]
        let tau = Tolerances.default.primalFeasibility
        #expect(tau == 1e-7)
        for c in cases {
            let lp = oneRowProblem(
                c.coefficients, rl: -inf, ru: c.ru, xl: c.xl, xu: c.xu, integerColumns: c.integerColumns)
            if let point = c.largest {
                #expect(IncumbentRule.admits(point, on: lp, feasibility: tau), "\(c.name)")
                var beyond = point
                beyond[0] = point[0].nextUp
                #expect(!IncumbentRule.admits(beyond, on: lp, feasibility: tau), "\(c.name)")
            }
            for point in c.rejected {
                #expect(!IncumbentRule.admits(point, on: lp, feasibility: tau), "\(c.name): \(point)")
            }

            let fresh = drainedPropagator(lp)
            let onePass = fresh.impliedBounds(row: 0, entry: 0).upper
            let stated = statedLoosening(fresh)
            var tightened = fresh
            tightened.tighten(row: 0)
            let running = tightened.upper[0]
            #expect(running >= onePass, "\(c.name): tighten \(running) tighter than one pass \(onePass)")
            #expect(
                running - onePass <= stated,
                "\(c.name): tighten \(running), one pass \(onePass): excess \(running - onePass) above \(stated)")
            if let point = c.largest {
                #expect(keeps(point, tightened), "\(c.name): x0 ≤ \(running) excludes x0 = \(point[0])")
            }
        }
    }

    /// **DEMONSTRATION** (D-M as corrected; C4R2-F2 of the edge-case verifier at τ = 1e-7). The
    /// code is right; D-M did not name the overflow of a running sum. `tighten` sums
    /// S = u_i + Σ abs(a_ij) over the continuous entries once per call; with coefficients near
    /// 1e308 it overflows, and less the entry's own abs(a) it stays +∞, so E′ is +∞ at τ > 0 and
    /// the column gets no bound where the one-pass S′ is finite and `impliedBounds` gives one.
    /// The amended PRP-01.4 counts it in the cost: a weakening, never a refusal. Before D-U the
    /// same row gave NaN at τ = 0 (the third DEFECT test); D-U changes nothing at τ = 1e-7. The
    /// reproducer that asserted the bound against the one-pass value failed on the second build:
    /// `refute-round2/edges/Refute_edges.swift` (`runningSOverflowLosesTheBound`) in
    /// `verification/implementation/handoff/evidence-prp01/`.
    ///
    /// - Instance: `1e308·x0 + 1e308·x1 ≤ 1` (rl = −∞), x0 continuous in [0, ∞), x1 continuous in
    ///   [0, 1e-300], τ = 1e-7: `impliedBounds(row: 0, entry: 0)`, then one drained
    ///   `tighten(row: 0)`.
    /// - Admitted points: x1 may lie τ below its bound 0, and with x1 = −1e-7 the largest x0 is
    ///   1.0000000000044408e-07 (its next double up rejected); (−1e-7, −1e-7), (0, 0) and
    ///   (−1e-7, 1e-7), x1 at the column test's end (1e-300 + τ + r·1e-300 = 1e-7 in doubles).
    /// - Second build and after D-U: the one-pass upper bound of x0 is 1.000000000011104e-07;
    ///   `tighten` leaves x0 at +∞ (work 2), and x1 at [0, 1e-300].
    /// - Rule (PRP-01.4 as amended): where a running sum overflows, E′ is +∞ where the one-pass
    ///   value may be finite; the bound is never tighter than the one-pass bound, and keeps every
    ///   admitted point.
    @Test("D-M: an overflowing running S loosens tighten's bound and never tightens it")
    func dmOverflowingRunningSumLoosensOnly() {
        let inf = Double.infinity
        #expect((1 + 1e308 + 1e308) == inf && (1 + 1e308).isFinite)
        let lp = oneRowProblem([1e308, 1e308], rl: -inf, ru: 1, xl: [0, 0], xu: [inf, 1e-300])
        let tau = 1e-7
        let largest = 1.0000000000044408e-07
        let points: [[Double]] = [[largest, -1e-7], [-1e-7, -1e-7], [0, 0], [-1e-7, 1e-7]]
        for point in points {
            #expect(IncumbentRule.admits(point, on: lp, feasibility: tau), "\(point)")
        }
        #expect(!IncumbentRule.admits([largest.nextUp, -1e-7], on: lp, feasibility: tau))
        #expect(!IncumbentRule.admits([-1e-7, (1e-7).nextUp], on: lp, feasibility: tau))
        #expect(!IncumbentRule.admits([0, (-1e-7).nextDown], on: lp, feasibility: tau))

        let fresh = drainedPropagator(lp, tolerances: tolerances(feasibility: tau))
        let onePass = fresh.impliedBounds(row: 0, entry: 0).upper
        #expect(onePass >= largest, "impliedBounds: x0 ≤ \(onePass) excludes x0 = \(largest)")
        var tightened = fresh
        tightened.tighten(row: 0)
        #expect(
            tightened.upper[0] >= onePass,
            "tighten: x0 ≤ \(tightened.upper[0]), tighter than the one-pass \(onePass)")
        for point in points {
            #expect(keeps(point, tightened), "\(point) outside [\(tightened.lower), \(tightened.upper)]")
        }
    }

    /// **CONTROL** (§13.17 item 10, the edge-case verifier's question; the owner may change
    /// this). At τ < 0 the sides test (D-F, PRP-01.5) reports every equality row with small
    /// sides: `rl − ru > 2·τ·u_i + 2r·(abs(rl) + abs(ru)) + 2·ulp(max(abs(rl), abs(ru)))` is
    /// 0 > −2e-7 for `x − y = 0`. The rule still admits points of that row, whose slack
    /// τ·u_i + r·Σ abs(a_ij·x_j) is above 0 once Σ abs(a_ij·x_j) is above abs(τ)/r: they lie
    /// outside the promise by the sides exception (§8.2: the test protects only the points with
    /// Σ abs(a_ij·x_j) ≤ abs(rl) + abs(ru)). The option put to the owner, 2·max(τ, 0)·u_i in the
    /// threshold, would only weaken the test; until the owner decides, the test is unchanged.
    ///
    /// - Instance: `x − y = 0` (rl = ru = 0), x and y continuous in [0, 1e6], τ = −1e-7:
    ///   `propagate`.
    /// - Admitted point: (1e5, 1e5): activity 0, slack −1e-7 + r·2e5 ≈ 3.4e-7; its
    ///   Σ abs(a_ij·x_j) = 2e5 is above abs(rl) + abs(ru) = 0.
    /// - Second build and after D-U: `.infeasible(row: 0)` at work 0.
    @Test("§13.17 item 10: at τ < 0 the sides test reports an equality row with small sides")
    func sidesTestAtANegativeToleranceReportsASmallEquality() {
        let lp = oneRowProblem([1, -1], rl: 0, ru: 0, xl: [0, 0], xu: [1e6, 1e6])
        let tau = -1e-7
        let point = [1e5, 1e5]
        #expect(IncumbentRule.admits(point, on: lp, feasibility: tau))
        let magnitude = Swift.abs(1 * point[0]) + Swift.abs(-1 * point[1])
        #expect(
            magnitude > Swift.abs(lp.rl[0]) + Swift.abs(lp.ru[0]),
            "Σ abs(a_ij·x_j) = \(magnitude): inside the promise, not under the sides exception")
        var propagator = LinearPropagator(lp, tolerances: tolerances(feasibility: tau))
        let verdict = propagator.propagate(workLimit: .max)
        #expect(verdict == .infeasible(row: 0), "\(verdict) at work \(propagator.work)")
    }
}
