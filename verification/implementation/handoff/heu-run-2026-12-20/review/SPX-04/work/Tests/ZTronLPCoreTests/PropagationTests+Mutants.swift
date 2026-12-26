// Tests that kill the non-equivalent survivors of the second mutation campaign of the PRP-01 fix
// pass of `LinearPropagator` (specification v0.2 §8.2, rows PRP-01.1 to PRP-01.8, decisions D-A to
// D-T of verification/implementation/handoff/DECISIONS-PRP-01-fix-pass.md). One test per clause;
// each doc comment names the clause, the mutants it kills, the instance and where its values come
// from.
//
// What is asserted is what the amended spec promises, nothing more:
// - where the clause is an outward rounding, a property against the exact value of the amended
//   formula, never a bit pattern: "E ≥ the exact E", "a lower bound ≤ the exact lower bound", "an
//   upper bound ≥ the exact upper bound" (a double d is ≥ a real e if and only if d ≥ RU(e), so
//   the constants are the exact values rounded outward), or "the bound keeps the admitted point";
//   the exact values are computed with Python fractions by the scripts in
//   verification/implementation/handoff/evidence-prp01/exact/ (run with
//   `python3 -I -B <script>` in that directory; `exact_allowance.py`, `exact_implied.py`,
//   `exact_dc.py`, `exact_large.py`, `requeue0.py`) and in
//   verification/implementation/handoff/evidence-prp01/recheck/ (written from the spec text
//   only, run the same way there; `indep_exact.py`, `indep_m27.py`, `t4_search.py`) and pasted
//   here;
// - points the incumbent rule admits (§4.1, `IncumbentRule.admits` copied below), kept, and no
//   `.infeasible` while one is in the caller's region;
// - verdicts, bounds and queues only where the spec's clauses fix them; preconditions that
//   depend on the build's own values (an E, an outward activity, an implied bound) are read
//   through the API and checked, not pinned.
// No expectation depends on D-L's excess, on an order or association of the upward sums the spec
// leaves open, or on an outward slack of `RowActivity` beyond PRP-01.2.
//
// Notation: τ the feasibility tolerance, r = 1e4·2⁻⁵², u_i = min(1, largest abs(a_ij)) or 1,
// γ_i = RU((n_i + 3)·2⁻⁵³ / (1 − (n_i + 3)·2⁻⁵³)), n_i the row's stored entries (zeros included),
// E the allowance of a row, E′ that of one entry's implied bound, tiny = 2⁻¹⁰⁷⁴.

import Dispatch
import Testing
@testable import ZTronLPCore

/// r: the incumbent rule's allowance for rounding, 1e4 units in the last place.
fileprivate let roundoff = 1e4 * Double.ulpOfOne

/// 2⁻¹⁰⁷⁴, the least positive double: the unit of D-O's absolute term.
fileprivate let tiny = Double.leastNonzeroMagnitude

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

/// The default tolerances with the integrality tolerance t set to `integrality`.
fileprivate func tolerances(integrality: Double) -> Tolerances {
    var tolerances = Tolerances()
    tolerances.integrality = integrality
    return tolerances
}

/// The problem with the one row `rl ≤ Σ coefficients[j]·x_j ≤ ru` over the column bounds `xl`,
/// `xu`. Every coefficient is stored as it is given, zeros included (the pattern of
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
/// each bound.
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
        } else if !(v >= lower - room(lower, feasibility: feasibility)
            && v <= upper + room(upper, feasibility: feasibility))
        {
            return false
        }
    }
    return true
}

/// x + y rounded up (finite x, y, no overflow): the nearest sum, moved one double up when the
/// two-sum error says the exact sum lies above it.
fileprivate func sumRoundedUp(_ x: Double, _ y: Double) -> Double {
    let s = x + y
    let shifted = s - x
    let error = (x - (s - shifted)) + (y - shifted)
    return error > 0 ? s.nextUp : s
}

/// x − y rounded down (finite x, y, no overflow).
fileprivate func differenceRoundedDown(_ x: Double, _ y: Double) -> Double {
    let s = x - y
    let shifted = s - x
    let error = (x - (s - shifted)) + (-y - shifted)
    return error < 0 ? s.nextDown : s
}

/// E of the one row `coefficients` over [xl, xu] at feasibility tolerance `tau` (the sides play
/// no part in E): `rowAllowance(row: 0, atMinimum:, without: nil)`.
fileprivate func allowance(
    _ coefficients: [Double], xl: [Double], xu: [Double], integerColumns: [Int32] = [], tau: Double,
    atMinimum: Bool = true
) -> Double {
    let lp = oneRowProblem(coefficients, rl: -.infinity, ru: .infinity, xl: xl, xu: xu, integerColumns: integerColumns)
    return LinearPropagator(lp, tolerances: tolerances(feasibility: tau))
        .rowAllowance(row: 0, atMinimum: atMinimum, without: nil)
}

@Suite("LinearPropagator: tests that kill the mutants of the fix pass")
struct PropagationTestsMutants {
    // MARK: - The allowance E (outward roundings: properties against the exact E)

    /// **Clause:** E is summed upward, every operation rounded up (§8.2, PRP-01.4, D-A): the
    /// terms abs(a_ij·b_j) each rounded up, their sum, the continuous sum u_i + Σ abs(a_ij), the
    /// products of the factors and the sum of the parts.
    ///
    /// - Kills: M16 (the magnitude sum at the nearest), M18 (the continuous sum at the nearest),
    ///   M17 (each term rounded down), M19 (E assembled at the nearest), M212 (the magnitude
    ///   factor's product rounded down).
    /// - Instances (the minimum's E, `rowAllowance(row: 0, atMinimum: true, without: nil)`):
    ///   I1: the coefficients [1] + sixteen of 1.5·2⁻⁵⁴, column 0 integer, every column in
    ///   [1, 2], τ = 0: E ≥ RU(exact) = 6.6635585938001984e-12 (M16's E is below it).
    ///   I2: the same coefficients, every column in [0, 2], τ = 1e-7: E ≥ RU(exact) =
    ///   1.0000000000066649e-07 (M18).
    ///   I3: [1, 1, 1], continuous, every column in [tiny, 1], τ = 0: E ≥ RU(exact) = 7·tiny
    ///   (exact 6.00000000002·tiny; M17, M19 and M212 give 6·tiny).
    /// - Exact values: `exact_allowance.py`, lines I1, I2, I3.
    @Test func allowanceIsSummedUpward() {
        let small = 0x1.8p-54
        let coefficients = [1.0] + [Double](repeating: small, count: 16)
        let i1 = allowance(
            coefficients, xl: [Double](repeating: 1, count: 17), xu: [Double](repeating: 2, count: 17),
            integerColumns: [0], tau: 0)
        #expect(i1 >= 0x1.d4e800000000bp-38, "I1: E \(i1) below the exact E")
        let i2 = allowance(
            coefficients, xl: [Double](repeating: 0, count: 17), xu: [Double](repeating: 2, count: 17),
            integerColumns: [0], tau: 1e-7)
        #expect(i2 >= 0x1.ad7f29abd73ffp-24, "I2: E \(i2) below the exact E")
        let i3 = allowance([1, 1, 1], xl: [tiny, tiny, tiny], xu: [1, 1, 1], tau: 0)
        #expect(i3 >= 7 * tiny, "I3: E \(i3 / tiny)·tiny below the exact E")
    }

    /// **Clause:** for τ < 0 the τ part is (1 − 3r − γ_i)·τ·S with the factor rounded down and the
    /// product rounded up, so E stays at or above its exact value at every τ (D-N, §8.2); n_i is
    /// every stored entry (D-A).
    ///
    /// - Kills: M204 (γ_i dropped from the factor), M209 (the product rounded down for τ < 0),
    ///   M51 (`Rounded.product` upward at the nearest), M06 (n_i without the stored zeros),
    ///   M202 (the factor 1 − 3r − γ_i rounded up), M20 (γ_i rounded down).
    /// - Instances (the minimum's E; the τ part nearly cancels the magnitude part, so one ulp of
    ///   the τ part shows): I4: [1] + 358 stored zeros, column 0 integer in [2³⁷, 2³⁸], the others
    ///   continuous in [0, 1], τ = −0.909: E ≥ RU(exact) = 0.012051025396716881 (M06, M204,
    ///   M209 below). I6: [0.6] + 358 stored zeros, column 0 integer in [9575460000,
    ///   19150920000], the others in [0, 1], τ = −0.0536: E ≥ RU(exact) = 0.006342129253042008
    ///   (M06, M51, M204 below). I7: a long row, [1] + 136604 stored zeros (n_i = 3·65536 −
    ///   60003), column 0 integer in [2³⁰, 2³¹], the others in [0, 1], τ = −3·2⁻⁷: there
    ///   1 − 3r − (n_i + 3)·2⁻⁵³ = 1 − 3·2⁻³⁷ and 3r + γ_i are doubles, the real factor
    ///   1 − 3r − γ_i lies just below the first, and with the factor rounded up (M202) or γ_i
    ///   rounded down (M20) every later operation is exact and the τ part cancels the magnitude
    ///   part down to 3e-11 of it: E ≥ RU(exact) = 7.585772288152892e-13 (M20, M202, M204,
    ///   M209, M06 below).
    /// - Exact values: `exact_allowance.py`, lines I4, I6; `exact_large.py`, line m=3.
    @Test func negativeToleranceFactorKeepsTheAllowanceAboveTheExactValue() {
        let zeros = [Double](repeating: 0, count: 358)
        let ones = [Double](repeating: 1, count: 358)
        let i4 = allowance(
            [1] + zeros, xl: [0x1p37] + zeros, xu: [0x1p38] + ones, integerColumns: [0], tau: -0.909)
        #expect(i4 >= 0x1.8ae353fb28344p-7, "I4: E \(i4) below the exact E")
        let i6 = allowance(
            [0.6] + zeros, xl: [9575460000] + zeros, xu: [19150920000] + ones, integerColumns: [0], tau: -0.0536)
        #expect(i6 >= 0x1.9fa345ba93f82p-8, "I6: E \(i6) below the exact E")
        let longZeros = [Double](repeating: 0, count: 136604)
        let i7 = allowance(
            [1] + longZeros, xl: [0x1p30] + longZeros, xu: [0x1p31] + [Double](repeating: 1, count: 136604),
            integerColumns: [0], tau: -0x1.8p-6)
        #expect(i7 >= 0x1.ab0a80000d090p-41, "I7: E \(i7) below the exact E")
    }

    /// **Clause:** n_i is the number of the row's stored entries, zeros included, in γ_i and in
    /// the absolute term (n_i + 3)·2⁻¹⁰⁷⁴ (§8.2, D-A, D-O).
    ///
    /// - Kills: M06 (γ_i over the nonzero entries), M239 (the absolute term over the nonzero
    ///   entries).
    /// - Instances: Z1: [1] + 999 stored zeros, continuous, x0 in [0, 2e6], the others in [0, 1],
    ///   τ = 1e-7, the maximum's E ≥ RU(exact) = 1.3745387034243065e-05 (M06 below). Z2:
    ///   `0.5·x + 0·y`, both continuous in [0, 1], τ = 0, the minimum's E ≥ RU(exact) = 5·tiny
    ///   (M239 gives 4·tiny).
    /// - Exact values: `exact_allowance.py`, lines Z1, Z2.
    @Test func storedZerosCountInTheAllowance() {
        let z1 = allowance(
            [1] + [Double](repeating: 0, count: 999), xl: [Double](repeating: 0, count: 1000),
            xu: [2e6] + [Double](repeating: 1, count: 999), tau: 1e-7, atMinimum: false)
        #expect(z1 >= 0x1.cd37f9beaf5ecp-17, "Z1: E \(z1) below the exact E")
        let z2 = allowance([0.5, 0], xl: [0, 0], xu: [1, 1], tau: 0)
        #expect(z2 >= 5 * tiny, "Z2: E \(z2 / tiny)·tiny below the exact E")
    }

    /// **Clause:** E′, the allowance of one entry's implied bound, leaves out that entry's terms
    /// but its γ_i and its absolute term still count all n_i entries (§8.2, D-O), so the implied
    /// bound keeps the points whose products underflow.
    ///
    /// - Kills: M233 (the absolute term of E′ over n_i − 1 entries), M236 (no absolute term in
    ///   the E′ of `impliedBounds`).
    /// - Instances (τ = 0): D1: `0.2·x ≤ 0`, x continuous in [0, ∞): E′ of x ≥ RU(exact) = 4·tiny
    ///   (M233: 3·tiny); x's implied upper bound ≥ RU(exact) = 21·tiny (exact
    ///   20.0000000001·tiny; M236: 0) and keeps x = 1e-323, which the rule admits. D2:
    ///   `0.2·x + 0.3·y ≤ 0`, x in [0, ∞), y in [0, 1]: E′ of x ≥ RU(exact) = 5·tiny (M233: 4·tiny).
    /// - Exact values: `exact_allowance.py`, lines D1, D2, "D1 implied upper".
    @Test func entryAllowanceCountsEveryEntryInTheAbsoluteTerm() {
        let d1 = oneRowProblem([0.2], rl: -.infinity, ru: 0, xl: [0], xu: [.infinity])
        let p1 = LinearPropagator(d1, tolerances: tolerances(feasibility: 0))
        let x = d1.aT.range(ofColumn: 0).lowerBound
        let e1 = p1.rowAllowance(row: 0, atMinimum: true, without: x)
        #expect(e1 >= 4 * tiny, "D1: E′ \(e1 / tiny)·tiny below the exact E′")
        #expect(IncumbentRule.admits([1e-323], on: d1, feasibility: 0))
        let upper = p1.impliedBounds(row: 0, entry: x).upper
        #expect(upper >= 21 * tiny, "D1: implied upper \(upper / tiny)·tiny below the exact bound")
        #expect(upper >= 1e-323, "D1: implied upper \(upper) excludes the admitted x = 1e-323")
        let d2 = oneRowProblem([0.2, 0.3], rl: -.infinity, ru: 0, xl: [0, 0], xu: [.infinity, 1])
        let p2 = LinearPropagator(d2, tolerances: tolerances(feasibility: 0))
        let e2 = p2.rowAllowance(row: 0, atMinimum: true, without: d2.aT.range(ofColumn: 0).lowerBound)
        #expect(e2 >= 5 * tiny, "D2: E′ \(e2 / tiny)·tiny below the exact E′")
    }

    /// **Clause:** the absolute term (n_i + 3)·2⁻¹⁰⁷⁴ is added last, upward, so that where E is
    /// above about 2⁻¹⁰⁰⁰ E is one ulp above its value without the term (§8.2, D-O); every
    /// operation before it rounds up, so that value is at least the exact E without the term.
    ///
    /// - Kills: M213 (the sum of the τ part and the magnitude part rounded down), M232 (the term
    ///   added to the τ part first, where it is absorbed). Both give E = RU(exact E without the
    ///   term).
    /// - Instance: τ = 2⁻³², the row `x ≤ 10⁶`, x integer in [255, 1000], the minimum's E. S =
    ///   u_i = 1 and n_i = 1, so the exact E without the term is τ·(1 + 3r + γ_1) + (3r + γ_1)·255.
    ///   Whatever order and association of the upward sums, and whether 3r + γ_i is rounded to a
    ///   double first or not, E without the term is a double at least the exact value, so at
    ///   least RU(exact) = 0x1.09799c0000ea7p-29 (1.9315851140804223e-09); the term, added last
    ///   and upward to that double, moves it one double up: E > RU(exact).
    /// - Exact value: `t4_search.py` (recheck), line "tau 0x1.0000000000000p-32 l 255.0",
    ///   RU(exact_wo); the same from `indep_exact.py`'s E less 4·tiny.
    @Test func absoluteTermLiftsEAboveTheRoundedExactValue() {
        let lp = oneRowProblem([1], rl: -.infinity, ru: 1e6, xl: [255], xu: [1000], integerColumns: [0])
        let e = LinearPropagator(lp, tolerances: tolerances(feasibility: 0x1p-32))
            .rowAllowance(row: 0, atMinimum: true, without: nil)
        let roundedExact = 0x1.09799c0000ea7p-29
        #expect(e > roundedExact, "E \(e) not above \(roundedExact), the exact E without the term rounded up")
    }

    // MARK: - Implied bounds (outward roundings: properties against the exact bounds)

    /// **Clause:** every operation of an implied bound rounds outward (§8.2, PRP-01.4): the
    /// numerators ru + E′ − L′ and rl − E′ − U′, the widening by (2r + γ_i)·abs(N), and the
    /// quotient by a_ik, in the four cases.
    ///
    /// - Kills: M36, M38, M39, M41, M43, M52 (instance A+), M36, M38, M39, M41, M45, M46, M52
    ///   (instance A−), M42 (instance L0).
    /// - Instances (`impliedBounds(row: 0, entry: x0's entry)`): A+: `−1.3 ≤ 3·x0 + x1 ≤ 0`, x0
    ///   free, x1 continuous in [0.3, 0.6], τ = 1e-7: lower ≤ RD(exact) = −0.6333334000041454,
    ///   upper ≥ RU(exact) = −0.09999993333222298. A−: `0 ≤ −3·x0 − x1 ≤ 1.3`, the same columns:
    ///   the same two values. L0: `0.2·x ≥ 0`, x free, τ = 0: lower ≤ RD(exact) = −21·tiny (exact
    ///   −20.0000000001·tiny; M42 gives −16·tiny).
    /// - Exact values: `exact_implied.py`, lines A+, A−, L0.
    @Test func impliedBoundsRoundOutward() {
        let lowerBound = -0x1.44444680f6eedp-1
        let upperBound = -0x1.999987b439a9ep-4
        for (name, coefficients, rl, ru) in [("A+", [3.0, 1.0], -1.3, 0.0), ("A−", [-3.0, -1.0], 0.0, 1.3)] {
            let lp = oneRowProblem(coefficients, rl: rl, ru: ru, xl: [-.infinity, 0.3], xu: [.infinity, 0.6])
            let b = LinearPropagator(lp).impliedBounds(row: 0, entry: lp.aT.range(ofColumn: 0).lowerBound)
            #expect(b.lower <= lowerBound, "\(name): implied lower \(b.lower) above the exact bound")
            #expect(b.upper >= upperBound, "\(name): implied upper \(b.upper) below the exact bound")
        }
        let l0 = oneRowProblem([0.2], rl: 0, ru: .infinity, xl: [-.infinity], xu: [.infinity])
        let b = LinearPropagator(l0, tolerances: tolerances(feasibility: 0))
            .impliedBounds(row: 0, entry: l0.aT.range(ofColumn: 0).lowerBound)
        #expect(b.lower <= -21 * tiny, "L0: implied lower \(b.lower / tiny)·tiny above the exact bound")
    }

    /// **Clause:** E′ and L′ leave out the one entry; a second entry of the same column stays in
    /// both, at the bound the activity uses (§8.2, D-C).
    ///
    /// - Kills: M09 (E′ leaves out every entry of the column).
    /// - Instance (H-C of the decisions): `1·x + 5·x ≤ 5.9999993` stored as two entries of one
    ///   column, x continuous in [1, 10], τ = 1e-7; x = 0.9999999 is admitted. E′ without the
    ///   first entry ≥ RU(exact) = 6.000333094702934e-07, without the second ≥ RU(exact) =
    ///   2.0000666189459164e-07 (M09: 1.0000000000066621e-07 for both); the implied upper bounds
    ///   ≥ RU(exact) = 0.9999999000377507 and 0.9999999000057739, and both keep x = 0.9999999.
    /// - Exact values: `exact_dc.py`.
    @Test func entryAllowanceLeavesOutOneStoredEntry() throws {
        let lp = CompiledLP(
            a: SparseCSC(rows: 1, cols: 1, colStart: [0, 2], rowIndex: [0, 0], values: [1, 5]),
            c: [0], xl: [1], xu: [10], rl: [-.infinity], ru: [5.9999993])
        try #require(IncumbentRule.admits([0.9999999], on: lp, feasibility: 1e-7))
        let p = LinearPropagator(lp)
        let first = lp.aT.range(ofColumn: 0).lowerBound
        let e0 = p.rowAllowance(row: 0, atMinimum: true, without: first)
        let e1 = p.rowAllowance(row: 0, atMinimum: true, without: first + 1)
        #expect(e0 >= 0x1.4223f339e16eep-21, "E′ without the first entry \(e0) below the exact E′")
        #expect(e1 >= 0x1.ad82d33fd73e8p-23, "E′ without the second entry \(e1) below the exact E′")
        let u0 = p.impliedBounds(row: 0, entry: first).upper
        let u1 = p.impliedBounds(row: 0, entry: first + 1).upper
        #expect(u0 >= 0x1.fffffca554b07p-1 && u0 >= 0.9999999, "first entry: implied upper \(u0)")
        #expect(u1 >= 0x1.fffffca50e5f1p-1 && u1 >= 0.9999999, "second entry: implied upper \(u1)")
    }

    /// **Clause:** for τ < 0 the continuous columns have no part in E′: S = u_i (§8.2, D-T).
    ///
    /// - Kills: M227 (the continuous share kept at τ < 0 in the E′ of `impliedBounds`).
    /// - Instance: τ = −0.5, `x + y ≤ 2.5`, x continuous in [0, 10], y continuous in [−1, 10], the
    ///   caller sets y ≥ 0. (2.000000000004441, 0) is admitted. x's implied upper bound ≥
    ///   RU(exact) = 2.0000000000122142 and keeps x = 2.000000000004441 (M227: 1.5000000000133245).
    /// - Exact value: `exact_implied.py`, line DT.
    @Test func negativeToleranceGivesContinuousColumnsNoShareInAnEntrysAllowance() throws {
        let lp = oneRowProblem([1, 1], rl: -.infinity, ru: 2.5, xl: [0, -1], xu: [10, 10])
        let x = 2.000000000004441
        try #require(IncumbentRule.admits([x, 0], on: lp, feasibility: -0.5))
        var p = LinearPropagator(lp, tolerances: tolerances(feasibility: -0.5))
        p.setBounds(column: 1, lower: 0, upper: 10)
        let upper = p.impliedBounds(row: 0, entry: lp.aT.range(ofColumn: 0).lowerBound).upper
        #expect(upper >= 0x1.0000000006b70p+1, "implied upper \(upper) below the exact bound")
        #expect(upper >= x, "implied upper \(upper) excludes the admitted x = \(x)")
    }

    // MARK: - The tests of `propagate`

    /// **Clause:** a row's sides contradict only when rl − ru is strictly above
    /// 2·τ·u_i + 2r·(abs(rl) + abs(ru)) + 2·ulp(max(abs(rl), abs(ru))) (§8.2, D-F).
    ///
    /// - Kills: M60 (`≥` for `>`).
    /// - Instance: τ = 2⁻³⁰, the row `rl ≤ x ≤ ru` with rl = 1 + 4214305·2⁻⁵², ru =
    ///   1 − 4214305·2⁻⁵², x continuous in [−10, 10]. Every operation of the threshold is exact
    ///   in any order (2⁻²⁹ + 40000·2⁻⁵² + 2·2⁻⁵² = 8428610·2⁻⁵²) and equals rl − ru, so the sides
    ///   do not contradict; the activity test passes and the one tighten leaves x near 1, far
    ///   from crossed: `.consistent`.
    /// - Exact value: the threshold, exact by construction (checked below in doubles).
    @Test func sidesContradictOnlyAboveTheThreshold() throws {
        let tau = 0x1p-30
        let rl = 1 + 4214305 * 0x1p-52
        let ru = 1 - 4214305 * 0x1p-52
        let threshold = 2 * tau * 1 + 2 * roundoff * (Swift.abs(rl) + Swift.abs(ru)) + 2 * Swift.max(rl, ru).ulp
        try #require(rl - ru == threshold && threshold == 8428610 * 0x1p-52)
        var p = LinearPropagator(
            oneRowProblem([1], rl: rl, ru: ru, xl: [-10], xu: [10]), tolerances: tolerances(feasibility: tau))
        let verdict = p.propagate(workLimit: .max)
        #expect(verdict == .consistent, "\(verdict) at work \(p.work)")
    }

    /// **Clause:** the row test reads the maximum activity rounded outward (up) (§8.2,
    /// PRP-01.5).
    ///
    /// - Kills: M64 (the maximum at the nearest).
    /// - Instance: `−1e-12·x0 − 1e-12·x1 ≥ −8e-12`, x0 integer in [−9e26, 0], x1 integer in [8, 8],
    ///   τ = 1e-7; the caller fixes x0 = 0. (0, 8) is admitted, so no `.infeasible`, and the bounds
    ///   keep it.
    /// - Exact value: none (the admitted point).
    @Test func rowTestReadsTheMaximumRoundedOutward() throws {
        let lp = oneRowProblem([-1e-12, -1e-12], rl: -8e-12, ru: .infinity, xl: [-9e26, 8], xu: [0, 8], integerColumns: [0, 1])
        try #require(IncumbentRule.admits([0, 8], on: lp, feasibility: 1e-7))
        var p = LinearPropagator(lp)
        p.fix(column: 0, value: 0)
        let verdict = p.propagate(workLimit: .max)
        #expect(verdict == .consistent, "\(verdict) at work \(p.work)")
        #expect(keeps([0, 8], p), "bounds \(p.lower) \(p.upper)")
    }

    /// **Clause:** the minimum is tested against ru + E of the minimum (each b_j the bound the
    /// minimum uses), the maximum against rl − E of the maximum (§8.2, PRP-01.5); a row taken
    /// from the queue is tested before it is tightened.
    ///
    /// - Kills: M65 (the minimum's side with the maximum's E), M66 (the mirror).
    /// - Instances (τ = 1e-7, x continuous): `x ≤ 5e6 − 5e-5`, x in [5e6, 1e7]; and
    ///   `x ≥ −5e6 + 5e-5`, x in [−1e7, −5e6]. With E and the outward activity read from the API,
    ///   the minimum is above RU(ru + E of the minimum) (the maximum below RD(rl − E of the
    ///   maximum)), so the row test fails: `.infeasible(row: 0)` at work 0, the bounds untouched.
    ///   With the other activity's E (about 6.7e-5 instead of 3.4e-5) the test passes, and the
    ///   tighten crosses the column later, at a work above 0.
    /// - Exact value: none; the precondition reads the build's E.
    @Test func rowTestPairsEachSideWithTheAllowanceOfItsActivity() throws {
        let upperSide = oneRowProblem([1], rl: -.infinity, ru: 5e6 - 5e-5, xl: [5e6], xu: [1e7])
        var p = LinearPropagator(upperSide)
        try #require(
            p.activity.minActivityBelow(0)
                > sumRoundedUp(upperSide.ru[0], p.rowAllowance(row: 0, atMinimum: true, without: nil)))
        let verdict = p.propagate(workLimit: .max)
        #expect(verdict == .infeasible(row: 0) && p.work == 0, "\(verdict) at work \(p.work)")
        #expect(p.lower == [5e6] && p.upper == [1e7], "bounds \(p.lower) \(p.upper)")
        let lowerSide = oneRowProblem([1], rl: -5e6 + 5e-5, ru: .infinity, xl: [-1e7], xu: [-5e6])
        var q = LinearPropagator(lowerSide)
        try #require(
            q.activity.maxActivityAbove(0)
                < differenceRoundedDown(lowerSide.rl[0], q.rowAllowance(row: 0, atMinimum: false, without: nil)))
        let mirror = q.propagate(workLimit: .max)
        #expect(mirror == .infeasible(row: 0) && q.work == 0, "mirror: \(mirror) at work \(q.work)")
        #expect(q.lower == [-1e7] && q.upper == [-5e6], "mirror: bounds \(q.lower) \(q.upper)")
    }

    /// **Clause:** the row test compares the outward minimum with ru + E rounded up, strictly,
    /// and the outward maximum with rl − E rounded down, strictly (§8.2, PRP-01.5, D-R).
    ///
    /// - Kills: M67 (ru + E rounded down), M68 (rl − E rounded up), M260 (ru + E at the
    ///   nearest), M261 (rl − E at the nearest), M262 (`minimum ≥`), M263 (`maximum ≤`).
    /// - Instance: x continuous, fixed by its bounds at 7.4, τ = 1e-7, the row `x ≤ ru`; E is read
    ///   from the API and ru found among the doubles just below 7.4 − E such that ru + E is not a
    ///   double, its upward rounding is 7.4 and its nearest is below 7.4. The minimum, 7.4, is
    ///   not above RU(ru + E): the row is tightened, x's upper bound falls about 1e-7 below 7.4,
    ///   well within the crossing test's room (2e-7): `.consistent`. Mirror: x fixed at −7.4,
    ///   `x ≥ −ru`.
    /// - Exact value: none; ru is found from the build's E with an exact two-sum.
    @Test func rowTestRoundsTheSidePlusAllowanceOutward() throws {
        let m = 7.4
        let e = LinearPropagator(
            oneRowProblem([1], rl: -.infinity, ru: 0, xl: [m], xu: [m]), tolerances: tolerances(feasibility: 1e-7)
        ).rowAllowance(row: 0, atMinimum: true, without: nil)
        var ru = (m - e).nextDown.nextDown.nextDown
        var found = false
        for _ in 0..<8 {
            if sumRoundedUp(ru, e) == m && ru + e < m { found = true; break }
            ru = ru.nextUp
        }
        try #require(found, "no ru with RU(ru + E) = 7.4 above its nearest")
        let upperSide = oneRowProblem([1], rl: -.infinity, ru: ru, xl: [m], xu: [m])
        var p = LinearPropagator(upperSide, tolerances: tolerances(feasibility: 1e-7))
        let eu = p.rowAllowance(row: 0, atMinimum: true, without: nil)
        try #require(sumRoundedUp(ru, eu) == m && ru + eu < m && p.activity.minActivityBelow(0) == m)
        let verdict = p.propagate(workLimit: .max)
        #expect(verdict == .consistent, "ru \(ru): \(verdict) at work \(p.work)")
        let lowerSide = oneRowProblem([1], rl: -ru, ru: .infinity, xl: [-m], xu: [-m])
        var q = LinearPropagator(lowerSide, tolerances: tolerances(feasibility: 1e-7))
        let el = q.rowAllowance(row: 0, atMinimum: false, without: nil)
        try #require(differenceRoundedDown(-ru, el) == -m && -ru - el > -m && q.activity.maxActivityAbove(0) == -m)
        let mirror = q.propagate(workLimit: .max)
        #expect(mirror == .consistent, "rl \(-ru): \(mirror) at work \(q.work)")
    }

    /// **Clause:** the row test's E carries the absolute term (n_i + 3)·2⁻¹⁰⁷⁴, n_i every stored
    /// entry (§8.2, D-O, D-A), and a row whose test passes is tightened (work counts its length).
    ///
    /// - Kills: M237 (no absolute term in the row test's E).
    /// - Instance: τ = 0, the row `x + 0·y_1 + … + 0·y_10 ≤ 0`, every column continuous, x in
    ///   [8·tiny, 1], the y_k in [0, 1]. n_i = 11, so E ≥ 14·tiny (the term, added last and
    ///   upward to parts ≥ 0), and the outward minimum is at most the exact 8·tiny, whatever
    ///   slack `RowActivity` adds (PRP-01.2): the minimum is not above RU(0 + E), the row test
    ///   passes and the tighten runs: work ≥ 1. Without the term E is RU((3r + γ_11)·8·tiny) =
    ///   1·tiny, below the minimum (4·tiny on the build, 8·tiny with no slack): `.infeasible(row:
    ///   0)` at work 0. (The rule admits no point here, so the verdict after the tighten is not
    ///   asserted.)
    /// - Exact value: none; E ≥ (n_i + 3)·tiny = 14·tiny by D-O and the outward minimum ≤ the
    ///   exact 8·tiny by PRP-01.2.
    @Test func rowTestWithStoredZerosCarriesTheAbsoluteTerm() {
        let zeros = 10
        let lp = oneRowProblem(
            [1] + [Double](repeating: 0, count: zeros), rl: -.infinity, ru: 0,
            xl: [8 * tiny] + [Double](repeating: 0, count: zeros), xu: [Double](repeating: 1, count: zeros + 1))
        var p = LinearPropagator(lp, tolerances: tolerances(feasibility: 0))
        let verdict = p.propagate(workLimit: .max)
        #expect(p.work >= 1, "the row test failed: \(verdict) at work \(p.work)")
    }

    /// **Clause:** a continuous column is crossed when `lower − ρ(lower) > upper + ρ(upper)`,
    /// ρ(b) = τ + r·abs(b) taken as 0 when below 0, each room clamped on its own, evaluated in
    /// doubles in that order (§8.2, D-G, D-S); a point the rule admits is never excluded.
    ///
    /// - Kills: M71 ((l − τ) − r·abs(l) and (u + τ) + r·abs(u)), M274 (the two rooms summed
    ///   and clamped together).
    /// - Instances (τ = 1e-7, continuous columns given crossed by less than the rule's room):
    ///   a column without rows given [90.52910698855922 (bits 0x4056a1dce38efc9a),
    ///   90.52910678815718], where x = 90.5291068883582 is admitted; and the row
    ///   `0 ≤ x ≤ 1e12` over x given [1000.0000002044409, 1000], where x = 1000.0000001022204 is
    ///   admitted. Both `.consistent`, the point kept.
    /// - Exact value: none (the admitted points).
    @Test func continuousCrossingTestInTheRulesOrder() throws {
        let rowless = rowlessProblem(xl: [Double(bitPattern: 0x4056_a1dc_e38e_fc9a)], xu: [90.52910678815718])
        try #require(IncumbentRule.admits([90.5291068883582], on: rowless, feasibility: 1e-7))
        var p = LinearPropagator(rowless)
        let verdict = p.propagate(workLimit: .max)
        #expect(verdict == .consistent && keeps([90.5291068883582], p), "rowless: \(verdict), \(p.lower) \(p.upper)")
        let row = oneRowProblem([1], rl: 0, ru: 1e12, xl: [1000.0000002044409], xu: [1000])
        try #require(IncumbentRule.admits([1000.0000001022204], on: row, feasibility: 1e-7))
        var q = LinearPropagator(row)
        let rowVerdict = q.propagate(workLimit: .max)
        #expect(rowVerdict == .consistent && keeps([1000.0000001022204], q), "row: \(rowVerdict), \(q.lower) \(q.upper)")
    }

    /// **Clause:** an integer column is crossed when lower > upper (§8.2, PRP-01.5), not by the
    /// continuous test with its rooms.
    ///
    /// - Kills: M72 (integer columns judged by the continuous test).
    /// - Instances: an integer column without rows given [3e11, 3e11 − 1], τ = 1e-7: the
    ///   initializer reads it as [3e11, 3e11 − 1] (D-B: ceil(3e11 − 0.67), floor(3e11 − 0.33)),
    ///   no integer lies within the rule's room (0.67) of both bounds, and the continuous test
    ///   would pass it: `.infeasible(row: nil)`. And an integer column of the row `x ≤ 100` at
    ///   t = 0.5, which keeps bounds given to it as they are, set to [3.00000005, 3] by the
    ///   caller: `.infeasible(row: 0)`.
    /// - Exact value: none (D-B's reading, exact here).
    @Test func integerColumnIsCrossedWhenLowerIsAboveUpper() {
        var p = LinearPropagator(rowlessProblem(xl: [3e11], xu: [3e11 - 1], integerColumns: [0]))
        #expect(p.lower == [3e11] && p.upper == [3e11 - 1], "read as \(p.lower) \(p.upper)")
        let verdict = p.propagate(workLimit: .max)
        #expect(verdict == .infeasible(row: nil), "\(verdict)")
        let row = oneRowProblem([1], rl: -.infinity, ru: 100, xl: [0], xu: [10], integerColumns: [0])
        var q = drainedPropagator(row, tolerances: tolerances(integrality: 0.5))
        q.setBounds(column: 0, lower: 3.00000005, upper: 3)
        #expect(q.lower == [3.00000005] && q.upper == [3], "set as \(q.lower) \(q.upper)")
        let rowVerdict = q.propagate(workLimit: .max)
        #expect(rowVerdict == .infeasible(row: 0), "\(rowVerdict)")
    }

    // MARK: - Bounds read and set

    /// **Clause:** the initializer reads a finite bound of an integer column as the rule reads
    /// it: lower ceil(min(l − (τ + r·abs(l)), l − t)), upper floor(max(u + (τ + r·abs(u)),
    /// u + t)), evaluated in doubles as written (§8.2, D-B).
    ///
    /// - Kills: M74 (l − τ − r·abs(l)), M75 (u + τ + r·abs(u)).
    /// - Instances (τ = 1e-7, t = 0, columns without rows): integer x given [1000.0000001022205,
    ///   2000], where x = 1000 is admitted: the lower bound read keeps it. Integer x given
    ///   [0, 999.9999998977795], where x = 1000 is admitted: the upper bound read keeps it.
    /// - Exact value: none (the admitted points).
    @Test func initializerReadsIntegerBoundsInTheRulesOrder() throws {
        let low = rowlessProblem(xl: [1000.0000001022205], xu: [2000], integerColumns: [0])
        try #require(IncumbentRule.admits([1000], on: low, feasibility: 1e-7))
        let p = LinearPropagator(low, tolerances: tolerances(integrality: 0))
        #expect(p.lower[0] <= 1000, "lower read as \(p.lower[0]) excludes the admitted 1000")
        let high = rowlessProblem(xl: [0], xu: [999.9999998977795], integerColumns: [0])
        try #require(IncumbentRule.admits([1000], on: high, feasibility: 1e-7))
        let q = LinearPropagator(high, tolerances: tolerances(integrality: 0))
        #expect(q.upper[0] >= 1000, "upper read as \(q.upper[0]) excludes the admitted 1000")
    }

    /// **Clause:** bounds given to an integer column by `setBounds` or `fix` are kept as given when
    /// the integrality tolerance is 0.5 or more (§8.2, PRP-01.6).
    ///
    /// - Kills: M84 (`fix` rounds the value at t ≥ 0.5).
    /// - Instance: the row `x ≤ 100`, x integer in [0, 10], t = 0.5; `fix(column: 0, value: 2.4)`
    ///   gives [2.4, 2.4].
    /// - Exact value: none (the value as given).
    @Test func fixKeepsAnIntegerValueAsGivenAtHalfTolerance() {
        let lp = oneRowProblem([1], rl: -.infinity, ru: 100, xl: [0], xu: [10], integerColumns: [0])
        var p = drainedPropagator(lp, tolerances: tolerances(integrality: 0.5))
        p.fix(column: 0, value: 2.4)
        #expect(p.lower == [2.4] && p.upper == [2.4], "fixed as \(p.lower) \(p.upper)")
    }

    // MARK: - tighten

    /// **Clause:** the row is queued again only when an integer bound was taken strictly inside
    /// its unrounded implied value; a bound equal to it does not queue the row (§8.2, D-I),
    /// re-derived at τ = 0, where D-O's absolute term keeps the implied value off the side.
    ///
    /// - Kills: M92 (`≥` on the lower side), M93 (`≤` on the upper side).
    /// - Instances: τ = 0, x integer in [−9, 9], the row `x ≥ rl` with rl the least double whose
    ///   implied lower bound is at least 2, found by bisection through `impliedBounds` and
    ///   checked to give exactly 2 (it is 2.0000000000088836 on the build); the tighten takes
    ///   lower = 2 = the implied value and the queue stays empty. Mirror: `x ≤ ru`, the implied
    ///   upper bound exactly −2.
    /// - Exact value: none; the side is found through the API (`requeue0.py` gives the same side
    ///   and outcome in the prototype's arithmetic).
    @Test func requeueIsStrictAtZeroTolerance() throws {
        func problem(_ side: Double, lowerSide: Bool) -> CompiledLP {
            lowerSide
                ? oneRowProblem([1], rl: side, ru: .infinity, xl: [-9], xu: [9], integerColumns: [0])
                : oneRowProblem([1], rl: -.infinity, ru: side, xl: [-9], xu: [9], integerColumns: [0])
        }
        func implied(_ side: Double, lowerSide: Bool) -> Double {
            let b = LinearPropagator(problem(side, lowerSide: lowerSide), tolerances: tolerances(feasibility: 0))
                .impliedBounds(row: 0, entry: 0)
            return lowerSide ? b.lower : b.upper
        }
        for lowerSide in [true, false] {
            let target = lowerSide ? 2.0 : -2.0
            var low = target - 1e-5
            var high = target + 1e-5
            while low.nextUp < high {
                let mid = low + (high - low) / 2
                if mid <= low || mid >= high { break }
                let v = implied(mid, lowerSide: lowerSide)
                if lowerSide ? v >= target : v > target { high = mid } else { low = mid }
            }
            let side = lowerSide ? high : low
            try #require(implied(side, lowerSide: lowerSide) == target, "side \(side): no implied value exactly \(target)")
            var p = drainedPropagator(problem(side, lowerSide: lowerSide), tolerances: tolerances(feasibility: 0))
            p.tighten(row: 0)
            #expect((lowerSide ? p.lower[0] : p.upper[0]) == target, "side \(side): \(p.lower) \(p.upper)")
            #expect(p.queue.rows == [], "side \(side): queue \(p.queue.rows)")
        }
    }

    /// **Clause:** the row is queued again when an integer bound was taken strictly inside its
    /// unrounded implied value, whether the side was taken at its first offer or at the second,
    /// after the other side moved (§8.2, D-I).
    ///
    /// - Kills: M100 (a side taken at its second offer does not queue the row).
    /// - Instance: τ = 1e-7, x integer in [5000000, 5000010], the row `x = 5000002.999977`. The
    ///   implied upper bound lies within t = 1e-6 below 5000003 (rounded outward to it, no
    ///   queue), the implied lower bound more than t below it; the lower side's first offer (3)
    ///   is refused by the threshold 1e-6·5e6, the upper side then moves to 5000003 and the
    ///   lower side, offered again, reaches it and is taken strictly inside its implied value:
    ///   [5000003, 5000003], the row queued.
    /// - Exact value: none; the implied values are read through the API and checked.
    @Test func secondOfferTakenInsideItsImpliedValueRequeues() throws {
        let side = 5000002.999977
        let lp = oneRowProblem([1], rl: side, ru: side, xl: [5000000], xu: [5000010], integerColumns: [0])
        var p = drainedPropagator(lp)
        let implied = p.impliedBounds(row: 0, entry: 0)
        try #require(implied.upper < 5000003 && implied.upper + 1e-6 >= 5000003, "implied upper \(implied.upper)")
        try #require(implied.lower < 5000003 - 1e-6, "implied lower \(implied.lower)")
        p.tighten(row: 0)
        #expect(p.lower == [5000003] && p.upper == [5000003], "\(p.lower) \(p.upper)")
        #expect(p.queue.rows == [0], "queue \(p.queue.rows)")
    }

    /// **Clause:** in `tighten` the running sums of E stay at or above their exact values: when a
    /// bound moves, the column's old term is subtracted rounded upward and its new term added
    /// rounded upward, so that E′ taken from them "is at least the exact sum, as the one-pass
    /// value is" (§8.2, PRP-01.4, D-L, D-M).
    ///
    /// - Kills: M24 (the old term subtracted rounded down).
    /// - Instance: τ = 0, the row `rl ≤ 2⁻⁶⁰·x0 + 2⁻⁶⁰·x1 + x2 ≤ ru`, rl = 0.010000000000072338,
    ///   every column continuous, x0 in [128, 6400], x1 in [128, 12800], x2 in [−1, 0.01]. The
    ///   minimum's terms 2⁻⁵³, 2⁻⁵³, 1 sum exactly to 1 + 2⁻⁵². A first tighten (ru = 1) reads ℓ,
    ///   x1's lower bound raised by rl (191.9999999991472 on the build; x0's bounds and x1's upper
    ///   bound unmoved). Then ru = RU(2⁻⁶⁰·128 + 2⁻⁶⁰·ℓ) and one tighten: x1's old term 2⁻⁵³
    ///   leaves the running sum 1 + 2⁻⁵² (exact rest 1 + 2⁻⁵³: kept at 1 + 2⁻⁵² rounded up, cut
    ///   to 1 by M24), its new term 2⁻⁶⁰·ℓ enters, and x2's own term 1 dominates its E′. ru is at
    ///   least L′ of x2 (the outward minimum of the other terms), so x2's implied upper bound,
    ///   (ru + E′ − L′)(1 + 2r + γ_3) rounded outward, is at least E′ ≥ (3r + γ_3)·(2⁻⁶⁰·128 +
    ///   2⁻⁶⁰·ℓ) > 3r·(2⁻⁶⁰·128 + 2⁻⁶⁰·ℓ) = 1.8488927466068192e-27 at the build's ℓ; it crosses
    ///   x2's raised lower bound and is set as it is. The build gives 2.958622825044546e-27, M24
    ///   1.4793607163288494e-27.
    /// - Exact value: `indep_m27.py` (recheck), line "M24 instance": at the build's ℓ, RU(exact
    ///   upper of x2) = 1.849102287792981e-27 and 3r·Σ = 1.8488927466068192e-27; the expectation
    ///   uses 3r·Σ from the ℓ read through the API (below the exact bound for every ℓ, γ_3 > 0).
    ///   Design: `m24_design.py` (recheck).
    @Test func runningSumKeepsWhatTheOldTermLeaves() throws {
        let a = 0x1p-60
        let coefficients = [a, a, 1.0]
        let xl = [128.0, 128.0, -1.0]
        let xu = [6400.0, 12800.0, 0.01]
        let rl = 0.010000000000072338
        var probe = drainedPropagator(
            oneRowProblem(coefficients, rl: rl, ru: 1, xl: xl, xu: xu), tolerances: tolerances(feasibility: 0))
        probe.tighten(row: 0)
        let ell = probe.lower[1]
        try #require(
            probe.lower[0] == 128 && probe.upper[0] == 6400 && probe.upper[1] == 12800 && ell > 128,
            "first tighten: \(probe.lower) \(probe.upper)")
        let ru = sumRoundedUp(a * 128, a * ell)
        var p = drainedPropagator(
            oneRowProblem(coefficients, rl: rl, ru: ru, xl: xl, xu: xu), tolerances: tolerances(feasibility: 0))
        p.tighten(row: 0)
        try #require(
            p.lower[1] == ell && p.lower[0] == 128 && p.upper[0] == 6400 && p.upper[2] < p.lower[2],
            "ru \(ru): \(p.lower) \(p.upper)")
        let least = 3 * roundoff * (a * 128 + a * ell)
        #expect(p.upper[2] >= least, "x2's implied upper \(p.upper[2]) below 3r·Σ = \(least) (ℓ \(ell), ru \(ru))")
    }

    /// **Clause:** in `tighten` E′ of an entry is the running sums less the entry's own terms,
    /// each subtraction rounded upward, so that E′ "is at least the exact sum" (§8.2, PRP-01.4,
    /// D-L); for τ < 0, S = u_i (D-T).
    ///
    /// - Kills: M27 (E′'s magnitude difference rounded down).
    /// - Instance: τ = −2⁻³⁶, the row `x_a + x_b + x3 − x4 + 0·y_1 + … + 0·y_248 ≤ ru`, every
    ///   column continuous, n_i = 252 (where 3r + γ_i rounds up by under 1 % of an ulp), x_a in
    ///   [2⁻⁵⁶, 1], x_b in [3.875·2⁻⁵³, 1], x3 in [1, 2], x4 in [−2, 1], the y_k in [0, 1], ru =
    ///   3.875·2⁻⁵³ (L′ of x_a). The minimum's terms sum exactly to 2 + 2⁻⁵¹; x_a, the first
    ///   entry, sees the bounds as given, and its E′, whose τ part nearly cancels its magnitude
    ///   part, takes 2⁻⁵⁶ out of that sum (exact 2 + 3.875·2⁻⁵³: kept above it rounded up, cut to
    ///   2 by M27). x_a's implied upper bound crosses its lower bound and is set as it is; it is
    ///   at least RU(exact) = −1.172617558506498e-12 (−0x1.4a0fffff83f93p-40), the bound of
    ///   PRP-01.4 at the bounds as given. The build gives −1.1726175585064957e-12, M27
    ///   −1.172617558506499e-12.
    /// - Exact value: `indep_m27.py` (recheck), line "M27 instance". Design: `m27_design.py`
    ///   (recheck).
    @Test func entryAllowanceRoundsItsDifferenceUp() throws {
        let eps = 0x1p-53
        let zeros = 248
        let coefficients = [1.0, 1, 1, -1] + [Double](repeating: 0, count: zeros)
        let xl = [0x1p-56, 3.875 * eps, 1, -2] + [Double](repeating: 0, count: zeros)
        let xu = [1.0, 1, 2, 1] + [Double](repeating: 1, count: zeros)
        var p = drainedPropagator(
            oneRowProblem(coefficients, rl: -.infinity, ru: 3.875 * eps, xl: xl, xu: xu),
            tolerances: tolerances(feasibility: -0x1p-36))
        p.tighten(row: 0)
        try #require(p.upper[0] < p.lower[0], "x_a's implied upper bound not taken: \(p.lower[0]) \(p.upper[0])")
        #expect(p.upper[0] >= -0x1.4a0fffff83f93p-40, "x_a's implied upper \(p.upper[0]) below the exact bound")
    }

    /// **Clause:** E′ is taken in constant time per entry, so that one `tighten` stays O(row
    /// length) (§8.2, PRP-01.4, D-L).
    ///
    /// - Kills: M115 (E′ summed afresh over the row for each entry: O(length²)).
    /// - Instance: the row `x0 + 0.0625·Σ x_j ≤ 1e9`, every column continuous in [0, 2], n = 125
    ///   and N = 4000 entries after x0 (nothing moves, every entry is visited). The least of
    ///   three timings of one drained `tighten` each; the reference is the linear extrapolation
    ///   (N/n)·t(n), allowed a factor of 10: t(N) < 10·32·t(n). A quadratic tighten takes about
    ///   1024·t(n).
    /// - Exact value: none (a cost bound).
    @Test func tightenIsLinearInTheRowLength() {
        func leastSeconds(_ n: Int) -> Double {
            let lp = oneRowProblem(
                [1.0] + [Double](repeating: 0.0625, count: n), rl: -.infinity, ru: 1e9,
                xl: [Double](repeating: 0, count: n + 1), xu: [Double](repeating: 2, count: n + 1))
            var least = Double.infinity
            for _ in 0..<3 {
                var p = drainedPropagator(lp)
                let start = DispatchTime.now().uptimeNanoseconds
                p.tighten(row: 0)
                let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start) * 1e-9
                least = Swift.min(least, elapsed)
            }
            return least
        }
        _ = leastSeconds(125)
        let small = leastSeconds(125)
        let large = leastSeconds(4000)
        #expect(large < 10 * 32 * small, "125 entries: \(small) s, 4000 entries: \(large) s")
    }

    /// **Clause:** for τ < 0 the τ part of every E, the row test's included, is
    /// (1 − 3r − γ_i)·τ·S, not (1 + 3r + γ_i)·τ·S (§8.2, D-N).
    ///
    /// - Kills: M216 (the factor 1 + 3r + γ_i in the row test's E at τ < 0).
    /// - Instance: τ = −0.5, `x ≥ 0.1`, x continuous in [0, 10]; the caller sets x ≤
    ///   0.5999999999986677, the least x the rule admits (checked: its predecessor is not). The
    ///   point is in the caller's region: `.consistent`, and the bounds keep it (room 0 at τ < 0).
    /// - Exact value: none (the admitted point).
    @Test func negativeToleranceFactorInTheRowTest() throws {
        let lp = oneRowProblem([1], rl: 0.1, ru: .infinity, xl: [0], xu: [10])
        let x = 0.5999999999986677
        try #require(
            IncumbentRule.admits([x], on: lp, feasibility: -0.5) && !IncumbentRule.admits([x.nextDown], on: lp, feasibility: -0.5))
        var p = LinearPropagator(lp, tolerances: tolerances(feasibility: -0.5))
        p.setBounds(column: 0, lower: 0, upper: x)
        let verdict = p.propagate(workLimit: .max)
        #expect(verdict == .consistent, "\(verdict) at work \(p.work)")
        #expect(keeps([x], p), "bounds \(p.lower) \(p.upper)")
    }

    /// **Clause:** at τ = ±0 the τ part of E′ is 0 whatever S (§8.2, D-U), in the one-pass E′ of
    /// `impliedBounds(row:entry:)` too.
    ///
    /// - Kills: M282 (D-U dropped in the one-pass E′ only: E′ is 0·∞ = NaN and x0 gets no bound).
    /// - Instance: `1e308·(x0 + x1 + x2) ≤ 1`, x0 in [0, ∞), x1 and x2 in [0, 1e-300], at τ = 0 and at
    ///   −0: without x0, S is 1 + 1e308 + 1e308, which overflows. The rule admits
    ///   (1.00000000000222e-308, 0, 0).
    /// - Exact value: none (the bound is finite, and it keeps the admitted point).
    @Test func vanishingToleranceLeavesTheOnePassAllowanceFinite() throws {
        let lp = oneRowProblem(
            [1e308, 1e308, 1e308], rl: -.infinity, ru: 1, xl: [0, 0, 0], xu: [.infinity, 1e-300, 1e-300])
        let x = 1.00000000000222e-308
        for tau in [0.0, -0.0] {
            try #require(IncumbentRule.admits([x, 0, 0], on: lp, feasibility: tau))
            let p = drainedPropagator(lp, tolerances: tolerances(feasibility: tau))
            let upper = p.impliedBounds(row: 0, entry: 0).upper
            #expect(upper.isFinite, "τ = \(tau): \(upper)")
            #expect(x <= upper, "τ = \(tau): \(upper)")
        }
    }

    /// **Clause:** only τ = ±0 has no τ part; the smallest τ above 0 keeps its own (§8.2, D-U).
    ///
    /// - Kills: M286, M287, M288 (the τ part dropped for abs(τ) below 1e-12, for a subnormal τ, and for
    ///   τ = 2⁻¹⁰⁷⁴). They exclude an admitted point.
    /// - Instance: `x − 1e300·y ≤ 0`, x in [0, 1], y in [0, 0], τ = 2⁻¹⁰⁷⁴. The rule lets y be τ outside its
    ///   bound, which is worth 1e300·2⁻¹⁰⁷⁴ = 4.94e-24 to x: (4.940656458434406e-24, 2⁻¹⁰⁷⁴) is admitted.
    /// - Exact value: none (the admitted point, by the measure of the promise).
    @Test func theSmallestToleranceKeepsItsPart() throws {
        let lp = oneRowProblem([1, -1e300], rl: -.infinity, ru: 0, xl: [0, 0], xu: [1, 0])
        let tau = Double.leastNonzeroMagnitude
        let point = [4.940656458434406e-24, tau]
        try #require(IncumbentRule.admits(point, on: lp, feasibility: tau))
        var p = drainedPropagator(lp, tolerances: tolerances(feasibility: tau))
        let implied = p.impliedBounds(row: 0, entry: 0).upper
        #expect(point[0] <= implied, "implied \(implied)")
        p.tighten(row: 0)
        #expect(p.upper[0] < 1, "the row bounds x")
        #expect(keeps(point, p), "bounds \(p.lower) \(p.upper)")
    }
}
