import Foundation
// Faithful copy of new/GomoryCuts.swift Substitution + new/Tableau.swift helpers, with a mutant switch.
var M = 0
let smallestCertifiedProduct = 0x1p-968
@inline(never) func sumRemainder(_ x: Double, _ y: Double, sum s: Double) -> Double {
    let yPart = s - x
    let xPart = s - yPart
    return (x - xPart) + (y - yPart)
}
@inline(never) func sumUpward(_ x: Double, _ y: Double) -> Double {
    let s = x + y
    return sumRemainder(x, y, sum: s) > 0 ? s.nextUp : s
}
// mutant-aware upward: place p in 1...4
func up(_ p: Int, _ x: Double, _ y: Double) -> Double { M == 10 + p ? x + y : sumUpward(x, y) }
struct GomoryRow { var terms: [(column: Int32, gamma: Double, atUpper: Bool, bound: Double)] }
struct Substitution {
    var coefficient: [Double]
    var coefficientError: [Double]
    var constant = 0.0
    var constantError = 0.0
    init(structuralColumns n: Int) {
        coefficient = [Double](repeating: 0, count: n)
        coefficientError = [Double](repeating: 0, count: n)
    }
    private mutating func add(_ value: Double, toColumn k: Int) {
        let sum = coefficient[k] + value
        let remainder = sumRemainder(coefficient[k], value, sum: sum)
        coefficient[k] = sum
        let r = M == 3 ? remainder : abs(remainder)                       // M3: abs removed (coef)
        if M == 5 { return }                                                // M5: coef addition remainder not recorded
        coefficientError[k] = up(1, coefficientError[k], r)                // M11
    }
    private mutating func addToConstant(_ gamma: Double, times bound: Double, sign: Double) {
        let product = gamma * bound
        let fm = (-product).addingProduct(gamma, bound)
        var lost = M == 7 ? 0 : (M == 4 ? fm : abs(fm))                   // M4 abs removed (product), M7 product rem dropped
        let under = M == 9 ? abs(product) <= smallestCertifiedProduct : abs(product) < smallestCertifiedProduct
        let nz = M == 8 ? true : (gamma != 0 && bound != 0)                // M8 charge also on zero factor
        if M != 6, under, nz {                                              // M6 charge removed
            lost = up(2, lost, Double.leastNonzeroMagnitude)               // M12
        }
        let sp = M == 2 ? -sign * product : sign * product                  // M2 constant sign wrong
        let sum = constant + sp
        let rem = sumRemainder(constant, sp, sum: sum)
        if M != 15 {                                                        // M15 constant addition remainder dropped
            lost = up(3, lost, M == 16 ? rem : abs(rem))                    // M13, M16 abs removed (constant sum)
        }
        constant = sum
        constantError = up(4, constantError, lost)                          // M14
    }
    mutating func substituteStructurals(of row: GomoryRow) {
        for term in row.terms where (M == 20 ? true : (M == 19 ? Int(term.column) <= coefficient.count : Int(term.column) < coefficient.count)) {
            let sign: Double = term.atUpper ? -1 : 1
            add((M == 1 ? -sign : sign) * term.gamma, toColumn: Int(term.column))   // M1 coefficient sign wrong
            addToConstant(term.gamma, times: M == 17 ? -term.bound : term.bound, sign: sign)  // M17 bound sign
        }
    }
}
func run(_ n: Int, _ t: [(column: Int32, gamma: Double, atUpper: Bool, bound: Double)]) -> Substitution {
    var s = Substitution(structuralColumns: n); s.substituteStructurals(of: GomoryRow(terms: t)); return s
}
let args = CommandLine.arguments

if args.count > 2 && args[1] == "extra" {
    M = Int(args[2])!
    var fails: [Int] = []
    func ex(_ b: Bool, _ i: Int) { if !b { fails.append(i) } }
    let k1 = run(1, [(0, 1, true, 1), (0, 0x1p-53, true, 1)])
    ex(k1.coefficient == [-1] && k1.coefficientError == [0x1p-53], 1)
    ex(k1.constant == -1 && k1.constantError == 0x1p-53, 2)
    let k2 = run(1, [(0, 1, false, 0), (0, 0x1p-53, false, 0), (0, 0x1p-110, false, 0)])
    ex(k2.coefficient == [1] && k2.coefficientError == [(0x1p-53 as Double).nextUp], 3)
    ex(k2.constant == 0 && k2.constantError == 0, 4)
    let k3 = run(2, [(0, 0.1, false, 3), (1, 0x1p-110, false, 1)])
    ex(k3.constantError == (0x1p-55 as Double).nextUp, 5)
    let k4 = run(2, [(0, 0x1p-110, false, 1), (1, 0.1, false, 3)])
    ex(k4.constantError == (0x1p-55 as Double).nextUp, 6)
    let k5 = run(1, [(0, 0x1p-484, false, 0x1p-484)])
    ex(k5.constant == 0x1p-968 && k5.constantError == 0, 7)
    print("M\(M) extra: " + (fails.isEmpty ? "SURVIVES" : "killed by \(fails)"))
    exit(0)
}
if args.count > 2 && args[1] == "test" {
    M = Int(args[2])!
    // transcription of structuralShiftsAreSubstituted; columns >= count would crash with M19/M20,
    // which counts as killed: we detect that before indexing.
    var fails: [Int] = []
    func ex(_ b: Bool, _ i: Int) { if !b { fails.append(i) } }
    func safe(_ n: Int, _ t: [(column: Int32, gamma: Double, atUpper: Bool, bound: Double)]) -> Substitution? {
        if M == 19 || M == 20 { for x in t where Int(x.column) >= n && (M == 20 || Int(x.column) <= n) { return nil } }
        return run(n, t)
    }
    let plain = run(4, [(1, 2, false, 1), (2, 3, true, 4)])
    ex(plain.coefficient == [0, 2, -3, 0] && plain.coefficientError == [0, 0, 0, 0], 1)
    ex(plain.constant == -10 && plain.constantError == 0 && 1 + plain.constant == -9, 2)
    ex(0.1 == 3_602_879_701_896_397 * 0x1p-55 && 0.1 * 3 == 0x1.3333333333334p-2, 3)
    let tenth = run(1, [(0, 0.1, false, 3)])
    ex(tenth.coefficient == [0.1] && tenth.coefficientError == [0], 4)
    ex(tenth.constant == 0x1.3333333333334p-2 && tenth.constantError == 0x1p-55, 5)
    let atUpper = run(1, [(0, 0.1, true, 3)])
    ex(atUpper.coefficient == [-0.1] && atUpper.coefficientError == [0], 6)
    ex(atUpper.constant == -0x1.3333333333334p-2 && atUpper.constantError == 0x1p-55, 7)
    if let wl = safe(4, [(1, 2, false, 1), (2, 3, true, 4), (4, 7, true, 0.1), (5, 0.1, false, 3)]) {
        ex(wl.coefficient == plain.coefficient && wl.coefficientError == plain.coefficientError, 8)
        ex(wl.constant == plain.constant && wl.constantError == plain.constantError, 9)
    } else { fails.append(-8) }
    let twice = run(1, [(0, 1, false, 1), (0, 0x1p-53, false, 1)])
    ex(twice.coefficient == [1] && twice.coefficientError == [0x1p-53], 10)
    ex(twice.constant == 1 && twice.constantError == 0x1p-53, 11)
    let cancelled = run(2, [(0, 0.1, false, 3), (1, 0.1, true, 3)])
    ex(cancelled.coefficient == [0.1, -0.1] && cancelled.constant == 0 && cancelled.constantError == 0x1p-54, 12)
    let tiny = Double.leastNonzeroMagnitude
    let uf = run(1, [(0, 0x1p-600, false, 0x1p-600)])
    ex(uf.coefficient == [0x1p-600] && uf.constant == 0 && uf.constantError == tiny, 13)
    let inf = Double.infinity
    let infinite = run(2, [(0, inf, false, 3), (1, 2, false, 1)])
    ex(infinite.coefficient == [inf, 2] && !infinite.coefficientError[0].isFinite && infinite.coefficientError[1] == 0, 14)
    ex(infinite.constant == inf && !infinite.constantError.isFinite, 15)
    let ub = run(1, [(0, 2, false, -inf)])
    ex(ub.coefficient == [2] && ub.coefficientError == [0], 16)
    ex(ub.constant == -inf && !ub.constantError.isFinite, 17)
    print("M\(M): " + (fails.isEmpty ? "SURVIVES" : "killed by \(fails)"))
} else {
    // batch mode: each stdin line: n then groups "col gammaHex up boundHex"; mutant from argv[1] or 0
    if args.count > 1 { M = Int(args[1])! }
    while let line = readLine() {
        let f = line.split(separator: " ")
        let n = Int(f[0])!
        var t: [(column: Int32, gamma: Double, atUpper: Bool, bound: Double)] = []
        var i = 1
        while i + 3 < f.count + 0 && i + 3 <= f.count - 1 || i + 3 == f.count - 0 - 0 && false { break }
        i = 1
        while i < f.count {
            t.append((Int32(f[i])!, Double(bitPattern: UInt64(f[i+1], radix: 16)!), f[i+2] == "1", Double(bitPattern: UInt64(f[i+3], radix: 16)!)))
            i += 4
        }
        let s = run(n, t)
        var out = s.coefficient.map { String($0.bitPattern, radix: 16) }.joined(separator: ",")
        out += " " + s.coefficientError.map { String($0.bitPattern, radix: 16) }.joined(separator: ",")
        out += " " + String(s.constant.bitPattern, radix: 16) + " " + String(s.constantError.bitPattern, radix: 16)
        print(out)
    }
}
