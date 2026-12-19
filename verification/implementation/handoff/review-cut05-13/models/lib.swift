// Stand-alone copy of CUT-05.13's settleSmallTerms, GomoryRow.relaxation and the tail of
// gomoryRow (new/GomoryCuts.swift), with the Tableau helpers they use (new/Tableau.swift).
// Copied verbatim except for the MUTANT switch. Emits one line per case for check.py.
import Foundation

let smallestCertifiedProduct = 0x1p-968
let maxDynamism = 1e6
let termFloor = 2 / maxDynamism

func sumRemainder(_ x: Double, _ y: Double, sum s: Double) -> Double {
    let yPart = s - x
    let xPart = s - yPart
    return (x - xPart) + (y - yPart)
}
func sumUpward(_ x: Double, _ y: Double) -> Double {
    let s = x + y
    return sumRemainder(x, y, sum: s) > 0 ? s.nextUp : s
}
func productUpward(_ x: Double, _ y: Double) -> Double {
    let p = x * y
    if x == 0 || y == 0 { return p }
    return ((-p).addingProduct(x, y) > 0 || p < smallestCertifiedProduct) ? p.nextUp : p
}
func quotientUpward(_ x: Double, _ y: Double) -> Double {
    let q = x / y
    if x == 0 { return q }
    let uncertain = q * y < smallestCertifiedProduct || q.isSubnormal
    return (x.addingProduct(-q, y) > 0 || uncertain) ? q.nextUp : q
}
func divisors(of f0: Double) -> (complement: Double, room: Double) {
    let difference = 1 - f0
    let complement = sumRemainder(1, -f0, sum: difference) < 0 ? difference.nextDown : difference
    return (complement, min(f0, complement))
}

struct Term { var column: Int32; var bound: Double; var atUpper: Bool; var range: Double; var distance: Double }

var MUTANT = "none"

func settleSmallTerms(
    _ coefficients: [(term: Term, gamma: Double)]
) -> (terms: [(column: Int32, gamma: Double, atUpper: Bool, bound: Double)], dropped: Double) {
    let largest = MUTANT == "floorFromSmallest" ? coefficients.reduce(Double.infinity) { min($0, $1.gamma) }
        : MUTANT == "floorFromFirst" ? (coefficients.first?.gamma ?? 0)
        : coefficients.reduce(0) { max($0, $1.gamma) }
    let tf = MUTANT == "termFloorOne" ? 1 / maxDynamism : termFloor
    let floor = tf * largest
    var terms: [(column: Int32, gamma: Double, atUpper: Bool, bound: Double)] = []
    terms.reserveCapacity(coefficients.count)
    var dropped = 0.0
    for (term, gamma) in coefficients {
        let below = MUTANT == "lessEqualFloor" ? gamma <= floor : gamma < floor
        guard below else {
            terms.append((term.column, gamma, term.atUpper, term.bound))
            continue
        }
        let dropCost: Double
        switch MUTANT {
        case "dropCostRangeOnly": dropCost = gamma * term.range
        default: dropCost = gamma * (term.range - term.distance)
        }
        let raiseCost = MUTANT == "raiseCostFloor" ? floor * term.distance : (floor - gamma) * term.distance
        let finiteTest = MUTANT == "noInfiniteRule" ? true : term.range.isFinite
        let droppingIsCheaper = finiteTest
            && (MUTANT == "tieDrops" ? dropCost <= raiseCost : dropCost < raiseCost)
        let rangeZero = MUTANT == "noRangeZeroRule" ? false : term.range == 0
        if rangeZero || droppingIsCheaper {
            let price: Double
            switch MUTANT {
            case "priceNearest": price = gamma * term.range
            case "priceDistance": price = productUpward(gamma, term.distance)
            case "priceRangeMinusDistance": price = productUpward(gamma, term.range - term.distance)
            default: price = productUpward(gamma, term.range)
            }
            dropped = MUTANT == "sumNearestDropped" ? dropped + price : sumUpward(dropped, price)
        } else {
            terms.append((term.column, MUTANT == "raiseBelow" ? floor.nextDown : floor, term.atUpper, term.bound))
        }
    }
    return (terms, dropped)
}

func relaxation(valueError: Double, fraction: Double, dropped: Double) -> Double {
    switch MUTANT {
    case "relaxQuotientNearest": return sumUpward(valueError / divisors(of: fraction).room, dropped)
    case "relaxSumNearest": return quotientUpward(valueError, divisors(of: fraction).room) + dropped
    case "relaxComplement": return sumUpward(quotientUpward(valueError, divisors(of: fraction).complement), dropped)
    case "relaxFraction": return sumUpward(quotientUpward(valueError, fraction), dropped)
    default: return sumUpward(quotientUpward(valueError, divisors(of: fraction).room), dropped)
    }
}

/// The tail of gomoryRow after coefficients(of:): 0 ok, 1 notFinite, 2 trivial.
func tail(_ every: [(term: Term, gamma: Double)], f0: Double, valueError: Double)
    -> (status: Int, terms: [(column: Int32, gamma: Double, atUpper: Bool, bound: Double)], dropped: Double, relax: Double) {
    let (terms, dropped) = settleSmallTerms(every)
    if MUTANT != "noNotFiniteGuard" { guard dropped.isFinite else { return (1, terms, dropped, .nan) } }
    let r = relaxation(valueError: valueError, fraction: f0, dropped: dropped)
    let ok = MUTANT == "trivialGreater" ? !(r > 1) : r < 1
    guard ok else { return (2, terms, dropped, r) }
    return (0, terms, dropped, r)
}

