// Transcription of new/Cut.swift's clean + loweredBound (verbatim arithmetic) with a mutant switch.
import Foundation

var MUT = 0   // 0 = original

enum CutFamily { case gomory, knapsackCover }

struct CompiledLP { let n: Int; let xl: [Double]; let xu: [Double] }

func box(xl: [Double], xu: [Double]) -> CompiledLP { CompiledLP(n: xl.count, xl: xl, xu: xu) }
func unitBox(_ c: Int) -> CompiledLP { box(xl: [Double](repeating: 0, count: c), xu: [Double](repeating: 1, count: c)) }

let maxDynamismC = 1e6
let floorRatioC = 2 / maxDynamismC

struct Cut {
    var columns: [Int32]
    var coefficients: [Double]
    var lower: Double
    var family: CutFamily
    var efficacy: Double

    init(columns: [Int32], coefficients: [Double], atLeast lower: Double, family: CutFamily) {
        let order = columns.indices.sorted { columns[$0] != columns[$1] ? columns[$0] < columns[$1] : $0 < $1 }
        var sc: [Int32] = []; var sums: [Double] = []
        var t = 0
        while t < order.count {
            let column = columns[order[t]]; var sum = coefficients[order[t]]; t += 1
            while t < order.count, columns[order[t]] == column { sum += coefficients[order[t]]; t += 1 }
            if sum != 0 { sc.append(column); sums.append(sum) }
        }
        self.columns = sc; self.coefficients = sums; self.lower = lower; self.family = family; self.efficacy = 0
    }

    func violation(at x: [Double]) -> Double {
        var activity = 0.0
        for t in columns.indices { activity += coefficients[t] * x[Int(columns[t])] }
        return lower - activity
    }
    var isFinite: Bool { lower.isFinite && coefficients.allSatisfy(\.isFinite) }
    private var scaledLength: (largest: Double, length: Double) {
        var largest = 0.0
        for a in coefficients where abs(a) > largest { largest = abs(a) }
        guard largest > 0, largest.isFinite else { return (largest, 0) }
        var squares = 0.0
        for a in coefficients { let s = a / largest; squares += s * s }
        return (largest, squares.squareRoot())
    }
    var norm: Double { let (l, len) = scaledLength; return l > 0 && l.isFinite ? l * len : l }
    mutating func setEfficacy(at x: [Double]) { let len = norm; efficacy = len > 0 ? violation(at: x) / len : 0 }

    static var floorRatio: Double {
        return floorRatioC
    }
    static let exactProductFloor = Double.leastNormalMagnitude / (Double.ulpOfOne * Double.ulpOfOne)
    static let maxDynamism = maxDynamismC
    static let gomoryRelaxation = 1e-9
    static let supportFloor = 100

    func clean(against lp: CompiledLP, minEfficacy: Double, at x: [Double], lower: [Double]? = nil, upper: [Double]? = nil) -> Cut? {
        let (xl, xu) = MUT == 10 ? (lp.xl, lp.xu) : (lower ?? lp.xl, upper ?? lp.xu)
        precondition(xl.count == lp.n && xu.count == lp.n)
        guard isFinite else { return nil }
        var largest = 0.0
        for a in coefficients where abs(a) > largest { largest = abs(a) }
        let floor = (MUT == 11 ? 0.5 : MUT == 12 ? 2.0 : 1.0) * Cut.floorRatio * largest
        var cleaned = self
        cleaned.columns.removeAll(keepingCapacity: true)
        cleaned.coefficients.removeAll(keepingCapacity: true)
        for t in columns.indices {
            let a = coefficients[t]
            if a == 0 && MUT != 34 { continue }
            let small = MUT == 2 ? abs(a) <= floor : abs(a) < floor
            guard small else {
                cleaned.columns.append(columns[t]); cleaned.coefficients.append(a); continue
            }
            let j = Int(columns[t])
            var (dropAt, raiseAt) = a > 0 ? (xu[j], xl[j]) : (xl[j], xu[j])
            if MUT == 3 && a > 0 { dropAt = xl[j] }
            if MUT == 4 && a < 0 { dropAt = xu[j] }
            if MUT == 5 && a > 0 { raiseAt = xu[j] }
            if MUT == 6 && a < 0 { raiseAt = xl[j] }
            if MUT != 14 { guard dropAt.isFinite || raiseAt.isFinite else { return nil } }
            var dropCost = abs(a) * (a > 0 ? dropAt - x[j] : x[j] - dropAt)
            var raiseCost = (floor - abs(a)) * (a > 0 ? x[j] - raiseAt : raiseAt - x[j])
            if MUT == 9 { dropCost = abs(dropCost); raiseCost = abs(raiseCost) }
            if MUT == 26 { dropCost = abs(a) * (a > 0 ? x[j] - raiseAt : raiseAt - x[j]); raiseCost = (floor - abs(a)) * (a > 0 ? dropAt - x[j] : x[j] - dropAt) }
            if MUT == 27 { raiseCost = floor * (a > 0 ? x[j] - raiseAt : raiseAt - x[j]) }
            if MUT == 28 { dropCost = floor * (a > 0 ? dropAt - x[j] : x[j] - dropAt) }
            let takeRaise = MUT == 31 ? (raiseAt.isFinite && !(dropCost <= raiseCost)) : MUT == 1 ? (raiseAt.isFinite && raiseCost <= dropCost) : (raiseAt.isFinite && raiseCost < dropCost)
            if dropAt.isFinite && !takeRaise {
                if MUT == 7 { cleaned.lower = cleaned.lower - a * dropAt }
                else if MUT == 17 { cleaned.lower = cleaned.lower.addingProduct(-a, dropAt) }
                else { cleaned.lower = Cut.loweredBound(cleaned.lower, dropping: a, at: dropAt) }
            } else {
                var raised = a > 0 ? floor : -floor
                if MUT == 13 { raised = floor }          // sign wrong for a < 0
                if MUT == 15 { raised = -floor }         // sign wrong for a > 0
                if MUT == 8 { cleaned.lower = cleaned.lower + (raised - a) * raiseAt }
                else if MUT == 18 { cleaned.lower = cleaned.lower.addingProduct(raised - a, raiseAt) }
                else if MUT == 19 { cleaned.lower = Cut.loweredBound(cleaned.lower, dropping: a - raised, at: raiseAt) }
                else if MUT == 21 { }
                else if MUT == 20 { cleaned.lower = Cut.loweredBound(cleaned.lower, dropping: a, at: raiseAt) }  // the raised term in forgotten
                else {
                    cleaned.lower = Cut.loweredBound(Cut.loweredBound(cleaned.lower, dropping: a, at: raiseAt), dropping: -raised, at: raiseAt)
                }
                cleaned.columns.append(columns[t]); cleaned.coefficients.append(raised)
            }
        }
        guard cleaned.lower.isFinite, !cleaned.columns.isEmpty else { return nil }
        var smallest = largest
        for a in cleaned.coefficients where abs(a) < smallest { smallest = abs(a) }
        if MUT != 16 { if largest / smallest > Cut.maxDynamism { return nil } }
        if cleaned.columns.count > max(Cut.supportFloor, lp.n / 2) { return nil }
        cleaned.setEfficacy(at: x)
        guard cleaned.efficacy >= minEfficacy else { return nil }
        if cleaned.family == .gomory {
            cleaned.lower -= Cut.gomoryRelaxation * (1 + abs(cleaned.lower))
            guard cleaned.lower.isFinite else { return nil }
            cleaned.setEfficacy(at: x)
            guard cleaned.efficacy >= minEfficacy else { return nil }
        }
        return cleaned
    }

    static func loweredBound(_ lower: Double, dropping a: Double, at bound: Double) -> Double {
        guard lower.isFinite else { return lower }
        let rounded = lower.addingProduct(-a, bound)
        let product = a * bound
        let productIsExact = a == 0 || bound == 0
            || (abs(product) >= exactProductFloor && (-product).addingProduct(a, bound) == 0)
        if productIsExact {
            let difference = lower - product
            let subtracted = difference - lower
            let residual = (lower - (difference - subtracted)) + (-product - subtracted)
            if residual >= 0 { return difference }
        }
        return rounded.nextDown
    }
}
