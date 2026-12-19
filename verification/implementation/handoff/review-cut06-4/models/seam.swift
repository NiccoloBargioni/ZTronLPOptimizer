// Transcription of weakenedCut (new/GomoryCuts.swift 1595-1635), the four Tableau helpers,
// Cut.init and Cut.clean (new/Cut.swift), for exact checks in Python.
import Foundation

let smallestCertifiedProduct = 0x1p-968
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

struct Cut {
    var columns: [Int32]; var coefficients: [Double]; var lower: Double; var efficacy = 0.0
    init(columns: [Int32], coefficients: [Double], atLeast lower: Double) {
        var c: [Int32] = []; var a: [Double] = []
        for (k, v) in zip(columns, coefficients) where v != 0 { c.append(k); a.append(v) }
        self.columns = c; self.coefficients = a; self.lower = lower
    }
    var isFinite: Bool { lower.isFinite && coefficients.allSatisfy(\.isFinite) }
    func violation(at x: [Double]) -> Double {
        var activity = 0.0
        for t in columns.indices { activity += coefficients[t] * x[Int(columns[t])] }
        return lower - activity
    }
    var norm: Double {
        var largest = 0.0
        for a in coefficients where abs(a) > largest { largest = abs(a) }
        guard largest > 0, largest.isFinite else { return largest }
        var squares = 0.0
        for a in coefficients { let s = a / largest; squares += s * s }
        return largest * squares.squareRoot()
    }
    mutating func setEfficacy(at x: [Double]) { let l = norm; efficacy = l > 0 ? violation(at: x) / l : 0 }
    static let exactProductFloor = Double.leastNormalMagnitude / (Double.ulpOfOne * Double.ulpOfOne)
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
    func clean(n: Int, minEfficacy: Double, at x: [Double], lower xl: [Double], upper xu: [Double]) -> Cut? {
        guard isFinite else { return nil }
        var largest = 0.0
        for a in coefficients where abs(a) > largest { largest = abs(a) }
        let floor = (2 / 1e6) * largest
        var cleaned = self
        cleaned.columns.removeAll(); cleaned.coefficients.removeAll()
        for t in columns.indices {
            let a = coefficients[t]
            if a == 0 { continue }
            guard abs(a) < floor else { cleaned.columns.append(columns[t]); cleaned.coefficients.append(a); continue }
            let j = Int(columns[t])
            let (dropAt, raiseAt) = a > 0 ? (xu[j], xl[j]) : (xl[j], xu[j])
            guard dropAt.isFinite || raiseAt.isFinite else { return nil }
            let dropCost = abs(a) * (a > 0 ? dropAt - x[j] : x[j] - dropAt)
            let raiseCost = (floor - abs(a)) * (a > 0 ? x[j] - raiseAt : raiseAt - x[j])
            if dropAt.isFinite && !(raiseAt.isFinite && raiseCost < dropCost) {
                cleaned.lower = Cut.loweredBound(cleaned.lower, dropping: a, at: dropAt)
            } else {
                let raised = a > 0 ? floor : -floor
                cleaned.lower = Cut.loweredBound(Cut.loweredBound(cleaned.lower, dropping: a, at: raiseAt), dropping: -raised, at: raiseAt)
                cleaned.columns.append(columns[t]); cleaned.coefficients.append(raised)
            }
        }
        guard cleaned.lower.isFinite, !cleaned.columns.isEmpty else { return nil }
        var smallest = largest
        for a in cleaned.coefficients where abs(a) < smallest { smallest = abs(a) }
        if largest / smallest > 1e6 { return nil }
        if cleaned.columns.count > max(100, n / 2) { return nil }
        cleaned.setEfficacy(at: x)
        guard cleaned.efficacy >= minEfficacy else { return nil }
        cleaned.lower -= 1e-9 * (1 + abs(cleaned.lower))
        guard cleaned.lower.isFinite else { return nil }
        cleaned.setEfficacy(at: x)
        guard cleaned.efficacy >= minEfficacy else { return nil }
        return cleaned
    }
}

enum R { case ok(Cut), unbounded(Int), notFinite }

func weakenedCut(coef: [Double], err: [Double], constant: Double, constantError: Double, relaxation: Double,
                 lo: [Double], up: [Double]) -> R {
    var off = constantError
    guard off >= 0, off.isFinite, relaxation >= 0, relaxation.isFinite, constant.isFinite else { return .notFinite }
    off = sumUpward(off, relaxation)
    var columns: [Int32] = []; var coefficients: [Double] = []
    for k in coef.indices where coef[k] != 0 || err[k] != 0 {
        let (c, error) = (coef[k], err[k])
        guard c.isFinite, error >= 0, error.isFinite else { return .notFinite }
        var moved = c
        if error != 0 {
            let (lower, upper) = (lo[k], up[k])
            if lower.isFinite {
                moved = sumUpward(c, error)
                let step = sumUpward(sumUpward(moved, -c), error)
                off = sumUpward(off, productUpward(step, max(0, -lower)))
            } else if upper.isFinite {
                moved = -sumUpward(-c, error)
                let step = sumUpward(sumUpward(c, -moved), error)
                off = sumUpward(off, productUpward(step, max(0, upper)))
            } else { return .unbounded(k) }
            guard moved.isFinite else { return .notFinite }
        }
        columns.append(Int32(k)); coefficients.append(moved)
    }
    let sum = 1 + constant
    let base = sumRemainder(1, constant, sum: sum) < 0 ? sum.nextDown : sum
    let difference = base - off
    let lower = sumRemainder(base, -off, sum: difference) < 0 ? difference.nextDown : difference
    guard lower.isFinite else { return .notFinite }
    return .ok(Cut(columns: columns, coefficients: coefficients, atLeast: lower))
}

func d(_ s: Substring) -> Double { Double(bitPattern: UInt64(s, radix: 16)!) }
func h(_ x: Double) -> String { String(x.bitPattern, radix: 16) }

// Input line: n constant constantError relaxation minEff then n × (c E lo up x)
while let line = readLine() {
    let f = line.split(separator: " ")
    let n = Int(f[0])!
    let (C, EC, rel, minEff) = (d(f[1]), d(f[2]), d(f[3]), d(f[4]))
    var c = [Double](), e = [Double](), lo = [Double](), up = [Double](), x = [Double]()
    for k in 0..<n {
        let b = 5 + 5 * k
        c.append(d(f[b])); e.append(d(f[b+1])); lo.append(d(f[b+2])); up.append(d(f[b+3])); x.append(d(f[b+4]))
    }
    switch weakenedCut(coef: c, err: e, constant: C, constantError: EC, relaxation: rel, lo: lo, up: up) {
    case .notFinite: print("NF")
    case .unbounded(let k): print("UB \(k)")
    case .ok(let cut):
        var out = "OK \(h(cut.lower)) \(cut.columns.count)"
        for t in cut.columns.indices { out += " \(cut.columns[t]) \(h(cut.coefficients[t]))" }
        if let cl = cut.clean(n: n, minEfficacy: minEff, at: x, lower: lo, upper: up) {
            out += " | \(h(cl.lower)) \(cl.columns.count)"
            for t in cl.columns.indices { out += " \(cl.columns[t]) \(h(cl.coefficients[t]))" }
        } else { out += " | NIL" }
        print(out)
    }
}
