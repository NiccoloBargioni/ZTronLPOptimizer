// The step's tests that reach settleSmallTerms, relaxation and the tail of gomoryRow, transcribed on
// terms as the shift gives them (no Tableau here), run against every mutant of lib.swift.
// Plus the reviewer's killing tests (K1..). Prints, for each mutant, the tests that fail.
import Foundation

func t(_ c: Int32, range: Double, distance: Double = 0) -> Term {
    Term(column: c, bound: 0, atUpper: false, range: range, distance: distance)
}
var failures: [String] = []
func expect(_ ok: Bool, _ name: String) { if !ok { failures.append(name) } }

/// cutWithATermInTheMiddle: f0 = 0.5, x1 γ = 2·large range 10 at 0, x2 γ = 2·small range upper at upper/2.
func middle(_ upper: Double, large: Double, small: Double, valueError: Double = 0)
    -> (status: Int, terms: [(column: Int32, gamma: Double, atUpper: Bool, bound: Double)], dropped: Double, relax: Double) {
    var every: [(term: Term, gamma: Double)] = []
    if large != 0 { every.append((t(1, range: 10), 2 * large)) }
    if small != 0 { every.append((t(2, range: upper, distance: upper / 2), 2 * small)) }
    return tail(every, f0: 0.5, valueError: valueError)
}

func runTests() {
    let floor2 = termFloor * 2
    // aSmallTermIsDroppedOrRaisedByItsCost, CUT-05.8 model (terms as the shift gives them).
    do {
        let f0 = 0.499999
        let g1 = quotientUpward(1e-12, divisors(of: f0).complement)
        let (g2, g3) = (quotientUpward(0.25, f0), quotientUpward(0.999999, f0))
        let s = settleSmallTerms([(t(1, range: 2e6, distance: 1e6), g1), (t(2, range: 10), g2), (t(3, range: 10), g3)])
        expect(s.terms.map(\.column) == [2, 3], "T1 columns")
        expect(abs(s.dropped - 3.999992e-6) <= 1e-6 * 3.999992e-6, "T1 dropped value")
        expect(s.dropped == productUpward(g1, 2e6), "T1 dropped == productUpward")
        expect(s.terms.map(\.gamma) == [g2, g3], "T1 gammas")
    }
    // CUT-05.10 model.
    for (W, expected, tol) in [(1e9, 2.2204e-7, 1e-4), (1e15, 0.199856, 1e-5)] {
        let f0 = 0.5 + 0x1p-54 * W
        let g1 = quotientUpward(0x1p-54, f0)
        let s = settleSmallTerms([(t(1, range: 2 * W, distance: W), g1), (t(2, range: 10), quotientUpward(0.25, f0)),
                                  (t(3, range: 1e9), quotientUpward(1.0 / 3, f0)), (t(4, range: 10), quotientUpward(1, f0))])
        expect(s.terms.map(\.column) == [2, 3, 4], "T2 columns \(W)")
        expect(abs(s.dropped - expected) <= tol * expected, "T2 dropped value \(W)")
        expect(s.dropped == productUpward(g1, 2 * W), "T2 dropped == productUpward \(W)")
    }
    // The step's model at 0 and at 30, and the fifth column.
    do {
        let s = settleSmallTerms([(t(1, range: .infinity), 0x1p-53), (t(2, range: 10), 0.5), (t(3, range: 10), 2)])
        expect(abs(floor2 - 4e-6) <= 1e-18, "T3 floor 4e-6")
        expect(s.terms.map(\.gamma) == [floor2, 0.5, 2] && s.dropped == 0, "T3 raised")
        let f0 = 0.5 + 30 * 0x1p-54
        let g3 = quotientUpward(1, f0)
        let s30 = settleSmallTerms([(t(1, range: .infinity, distance: 30), quotientUpward(0x1p-54, f0)),
                                    (t(2, range: 10), quotientUpward(0.25, f0)), (t(3, range: 10), g3)])
        expect(s30.terms.count == 3 && s30.terms[0].gamma == termFloor * s30.terms[2].gamma && s30.dropped == 0, "T4 raised")
        expect(abs(s30.terms[0].gamma - 4e-6) <= 1e-12 * 4e-6, "T4 4e-6")
        expect(abs(s30.terms[0].gamma * 30 - 1.2e-4) <= 1e-3 * 1.2e-4, "T4 left side")
        let w = settleSmallTerms([(t(1, range: .infinity), 0x1p-53), (t(2, range: 10), 0.5), (t(3, range: 10), 2),
                                  (t(4, range: .infinity), 0x1p-53)])
        expect(w.terms.map(\.gamma) == [floor2, 0.5, 2, floor2] && w.dropped == 0, "T5 wider")
    }
    // Hand terms beside a term of 2.
    let large = (term: t(0, range: 10), gamma: 2.0)
    var s = settleSmallTerms([large, (t(1, range: 0), floor2)])
    expect(s.terms.map(\.column) == [0, 1] && s.terms.map(\.gamma) == [2, floor2] && s.dropped == 0, "T6 at floor")
    s = settleSmallTerms([large, (t(1, range: 0), floor2.nextDown)])
    expect(s.terms.map(\.column) == [0] && s.dropped == 0, "T6 below floor range 0")
    let inTheMiddle = t(1, range: 8, distance: 4)
    s = settleSmallTerms([large, (inTheMiddle, floor2 / 2)])
    expect(s.terms.map(\.column) == [0, 1] && s.terms.map(\.gamma) == [2, floor2] && s.dropped == 0, "T7 tie raised")
    let less = (floor2 / 2).nextDown
    s = settleSmallTerms([large, (inTheMiddle, less)])
    expect(s.terms.map(\.column) == [0] && s.dropped == productUpward(less, 8), "T7 less dropped")
    s = settleSmallTerms([large, (inTheMiddle, (floor2 / 2).nextUp)])
    expect(s.terms.map(\.gamma) == [2, floor2] && s.dropped == 0, "T7 more raised")
    // Equality logical: gamma 2^-29 range 0 d 0 beside 2 (x1 γ 2, range 10).
    s = settleSmallTerms([(t(1, range: 10), 2), (t(3, range: 0), 0x1p-29)])
    expect(s.terms.map(\.column) == [1] && s.terms.map(\.gamma) == [2] && s.dropped == 0, "T8 equality logical")
    s = settleSmallTerms([large, (inTheMiddle, less), (t(2, range: 0), 0x1p-29)])
    expect(s.terms.map(\.column) == [0] && s.dropped == productUpward(less, 8), "T9 dropped stays")

    // theCostsOfASmallTermDecideStrengthNotValidity: x1 in [0, 1e10] at 0 is raised.
    s = settleSmallTerms([(t(1, range: 1e10), 0x1p-53), (t(2, range: 10), 0.5), (t(3, range: 10), 2)])
    expect(s.terms.map(\.gamma) == [floor2, 0.5, 2] && s.dropped == 0, "T12 raised at 0")

    // theSmallTermsAreSettledAgainstTheLargestCoefficient
    for gamma in [2, 1e-300, Double.leastNonzeroMagnitude, 1e300] {
        let alone = settleSmallTerms([(t(3, range: 0), gamma)])
        expect(alone.terms.count == 1 && alone.terms.first?.gamma == gamma && alone.dropped == 0, "T10 alone \(gamma)")
    }
    expect(settleSmallTerms([]).terms.isEmpty && settleSmallTerms([]).dropped == 0, "T10 empty")
    let floor8 = termFloor * 8
    let five: [(term: Term, gamma: Double)] = [
        (Term(column: 0, bound: 1, atUpper: false, range: .infinity, distance: 0), 0x1p-40),
        (Term(column: 2, bound: -3, atUpper: true, range: 5, distance: 0), 0.5),
        (Term(column: 5, bound: 0, atUpper: false, range: 8, distance: 4), 0x1p-40),
        (Term(column: 7, bound: 2, atUpper: false, range: 1, distance: 0), 8),
        (Term(column: 9, bound: 4, atUpper: true, range: 6, distance: 0), floor8),
    ]
    s = settleSmallTerms(five)
    expect(s.terms.map(\.column) == [0, 2, 7, 9] && s.terms.map(\.gamma) == [floor8, 0.5, 8, floor8], "T10 five")
    expect(s.terms.map(\.bound) == [1, -3, 2, 4] && s.terms.map(\.atUpper) == [false, true, false, true], "T10 five sides")
    expect(s.dropped == 0x1p-37, "T10 five dropped")
    let large8 = (term: t(0, range: 10), gamma: 8.0)
    func fate(_ small: Term, _ gamma: Double) -> (Double?, Double) {
        let r = settleSmallTerms([large8, (small, gamma)])
        return (r.terms.count == 2 ? r.terms[1].gamma : nil, r.dropped)
    }
    for distance in [0, 4, 1e300, Double.infinity] {
        expect(fate(t(1, range: .infinity, distance: distance), 0x1p-40) == (floor8, 0), "T10 infinite range \(distance)")
    }
    expect(fate(t(1, range: 8, distance: 0), 0x1p-40) == (floor8, 0), "T10 at bound raised")
    expect(fate(t(1, range: 8, distance: 8), 0x1p-40) == (nil, 0x1p-37), "T10 at other bound dropped")
    for distance in [0, 0x1p-50, 5, Double.infinity] {
        expect(fate(t(1, range: 0, distance: distance), 0x1p-40) == (nil, 0), "T10 range 0 \(distance)")
    }
    expect(fate(t(1, range: 8, distance: .nan), 0x1p-40) == (floor8, 0), "T10 NaN cost")
    let (first, second) = (1.3e-6, 1.9e-6)
    let two = settleSmallTerms([large8, (t(1, range: 6, distance: 3), first), (t(1, range: 6, distance: 3), second)])
    expect(two.terms.count == 1, "T10 two count")
    expect(two.dropped == sumUpward(productUpward(first, 6), productUpward(second, 6)), "T10 two dropped upward")

    // aRowMadeTrivialByWhatItDroppedIsRefused (the tail of gomoryRow).
    var r = middle(0x1p19, large: 1, small: 0x1p-21)
    expect(r.status == 0 && r.terms.map(\.gamma) == [2] && r.dropped == 0.5 && r.relax == 0.5, "T11 half")
    expect(middle(0x1p20, large: 1, small: 0x1p-21).status == 2, "T11 2^20 trivial")
    expect(middle(0x1p30, large: 1, small: 0x1p-21).status == 2, "T11 2^30 trivial")
    r = middle((0x1p20).nextDown, large: 1, small: 0x1p-21)
    expect(r.status == 0 && r.dropped == (1.0).nextDown && r.relax == (1.0).nextDown, "T11 nearly")
    expect(middle(0x1p19, large: 1, small: 0x1p-21, valueError: 0.25).status == 2, "T11 ve 0.25 trivial")
    r = middle(.infinity, large: 1, small: 0x1p-21, valueError: 0.25)
    expect(r.status == 0 && r.terms.map(\.gamma) == [2, termFloor * 2] && r.dropped == 0 && r.relax == 0.5, "T11 raised")
    expect(middle(0x1p19, large: 1, small: 0x1p-21, valueError: (0.25).nextDown).status == 2, "T11 ve nextDown trivial")
    r = middle(0x1p19, large: 1, small: 0x1p-21, valueError: (0.25).nextDown.nextDown)
    expect(r.status == 0 && r.dropped == 0.5 && r.relax == (1.0).nextDown, "T11 two below kept")
    expect(middle(1.7e308, large: 2e7, small: 1).status == 1, "T11 notFinite")
    expect(middle(8.5e307, large: 2e7, small: 1).status == 2, "T11 8.5e307 trivial")

    // The reviewer's killing tests.
    // K1: relaxation's divisor and its quotient upward, at f0 = 0.25 and 0.75 (M = 0.25), valueError 0.1.
    for f0 in [0.25, 0.75] {
        let rel = relaxation(valueError: 0.1, fraction: f0, dropped: 0)
        expect(rel == 0.4, "K1 divisor f0=\(f0)")
    }
    // K2: the quotient upward where it rounds down to nearest: 0.01 / 0.3 at f0 = 0.3.
    expect(relaxation(valueError: 0.01, fraction: 0.3, dropped: 0) == (0.01 / 0.3).nextUp, "K2 quotient upward")
    // K3: the sum upward: valueError 2^-56 at f0 = 0.5 (quotient 2^-55) beside dropped 1 - 2^-53.
    r = middle((0x1p20).nextDown, large: 1, small: 0x1p-21, valueError: 0x1p-56)
    expect(r.status == 2, "K3 sum upward refuses")
    expect(relaxation(valueError: 0x1p-56, fraction: 0.5, dropped: 0.5) == (0.5).nextUp, "K3b sum upward")
    // K4: the sum of what is dropped, upward: two products whose nearest sum rounds down.
    let k4 = settleSmallTerms([large8, (t(1, range: 6, distance: 6), 0x1p-30), (t(2, range: 1, distance: 1), 0x1p-84)])
    expect(k4.terms.count == 1 && k4.dropped == (0x1p-30 * 6).nextUp, "K4 dropped sum upward")
}

let mutants = ["none", "tieDrops", "lessEqualFloor", "priceNearest", "priceDistance", "priceRangeMinusDistance",
               "sumNearestDropped", "noRangeZeroRule", "noInfiniteRule", "floorFromSmallest", "floorFromFirst",
               "raiseBelow", "relaxQuotientNearest", "relaxSumNearest", "relaxComplement", "relaxFraction",
               "trivialGreater", "noNotFiniteGuard", "termFloorOne", "raiseCostFloor", "dropCostRangeOnly"]
for m in mutants {
    MUTANT = m
    failures = []
    runTests()
    let step = failures.filter { !$0.hasPrefix("K") }
    let mine = failures.filter { $0.hasPrefix("K") }
    print("\(m): step's tests fail \(step.count) \(step.prefix(4)); reviewer's K fail \(mine)")
}
