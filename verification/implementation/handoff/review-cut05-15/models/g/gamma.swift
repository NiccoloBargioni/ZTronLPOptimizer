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
func gammaUpwardC(_ a: Double, _ f0: Double) -> Double? {
    guard f0 > 0, f0 < 1 else { return nil }
    let gamma = quotientUpward(abs(a), a >= 0 ? f0 : divisors(of: f0).complement)
    return gamma.isFinite ? gamma : nil
}
func gammaUpwardI(_ a: Double, _ f0: Double) -> Double? {
    guard a.isFinite, f0 > 0, f0 < 1 else { return nil }
    let fraction = sumUpward(a, -a.rounded(.down))
    if fraction <= f0 { return quotientUpward(fraction, f0) }
    let toTheNextInteger = sumUpward(a.rounded(.up), -a)
    return quotientUpward(toTheNextInteger, divisors(of: f0).complement)
}
let u = Double.ulpOfOne / 2
var (fail4I, fail8I, worstI, nI) = (0, 0, 0.0, 0)
var (fail4C, fail8C, worstC, nC) = (0, 0, 0.0, 0)
for f0 in stride(from: 0.01, through: 0.99, by: 0.07) {
    for a in stride(from: -2.95, through: 2.95, by: 0.0625 + 0.001) {
        let g = gammaUpwardI(a, f0)!
        let (f, c) = (a - a.rounded(.down), a.rounded(.up) - a)
        let smaller = min(f / f0, c / (1 - f0))
        nI += 1
        if !(g <= smaller * (1 + 4 * u)) { fail4I += 1; print("I 4u fails a=\(a) f0=\(f0) g=\(g) smaller=\(smaller)") }
        if !(g <= smaller * (1 + 8 * u)) { fail8I += 1 }
        worstI = max(worstI, (g / smaller - 1) / u)
        let gc = gammaUpwardC(a, f0)!
        let back = a >= 0 ? gc * f0 : -(gc * (1 - f0))
        nC += 1
        if !(abs(back - a) <= 4 * u * abs(a)) { fail4C += 1; print("C 4u fails a=\(a) f0=\(f0) gc=\(gc) back=\(back)") }
        if !(abs(back - a) <= 8 * u * abs(a)) { fail8C += 1 }
        worstC = max(worstC, abs(back - a) / (u * abs(a)))
    }
}
print("integer sweep: \(nI) cases, fail at 4u: \(fail4I), at 8u: \(fail8I), worst (g/smaller-1)/u ≈ \(worstI)")
print("continuous sweep: \(nC) cases, fail at 4u: \(fail4C), at 8u: \(fail8C), worst |back-a|/(u|a|) = \(worstC)")
// search for an input where 4u fails
var found = 0
var gen = SystemRandomNumberGenerator()
var seedState: UInt64 = 12345
func rnd() -> Double { seedState = seedState &* 6364136223846793005 &+ 1442695040888963407; return Double(seedState >> 11) / Double(1 << 53) }
var worstR = 0.0; var worstRc = 0.0
for _ in 0..<2_000_000 {
    let f0 = 0.01 + 0.98 * rnd()
    let a = -3 + 6 * rnd()
    if a == a.rounded() { continue }
    let g = gammaUpwardI(a, f0)!
    let (f, c) = (a - a.rounded(.down), a.rounded(.up) - a)
    let smaller = min(f / f0, c / (1 - f0))
    let r = (g / smaller - 1) / u
    if r > worstR { worstR = r }
    if !(g <= smaller * (1 + 4 * u)) && found < 3 { found += 1; print("I 4u can fail: a=\(a.debugDescription) f0=\(f0.debugDescription) g=\(g) smaller=\(smaller) ratio=\(r)") }
    let gc = gammaUpwardC(a, f0)!
    let back = a >= 0 ? gc * f0 : -(gc * (1 - f0))
    let rc = abs(back - a) / (u * abs(a))
    if rc > worstRc { worstRc = rc; }
}
print("random: worst integer ratio \(worstR) u, worst continuous back \(worstRc) u")
