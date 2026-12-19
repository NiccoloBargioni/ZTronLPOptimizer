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
let tiny = Double.leastNonzeroMagnitude
func show(_ s: String, _ x: Double?) { print(s, x.map { $0 == 0 ? "0" : "\($0 / tiny) tiny | \($0.debugDescription) | bits \(String($0.bitPattern, radix: 16))" } ?? "nil") }
show("C(tiny,0.5)", gammaUpwardC(tiny, 0.5))
show("C(-tiny,0.75)", gammaUpwardC(-tiny, 0.75))
show("C(tiny,0.67)", gammaUpwardC(tiny, 0.67))
show("C(tiny,0.99)", gammaUpwardC(tiny, 0.99))
show("C(-tiny,0.01)", gammaUpwardC(-tiny, 0.01))
show("I(tiny,0.5)", gammaUpwardI(tiny, 0.5))
show("I(-tiny,0.75)", gammaUpwardI(-tiny, 0.75))
show("I(tiny,0.67)", gammaUpwardI(tiny, 0.67))
show("I(tiny,0.99)", gammaUpwardI(tiny, 0.99))
show("I(-tiny,0.01)", gammaUpwardI(-tiny, 0.01))
print("C(1e-300,0.5)", gammaUpwardC(1e-300, 0.5)!.debugDescription, (2e-300).nextUp.debugDescription, (1e-300/0.5).debugDescription)
print("I(-1e-300,0.5)", gammaUpwardI(-1e-300, 0.5)!.debugDescription)
print("I(-(0.25).nextDown,0.75)", gammaUpwardI(-(0.25).nextDown, 0.75)!.debugDescription, "C:", gammaUpwardC(-(0.25).nextDown, 0.75)!.debugDescription)
print("I(-1.75,0.125)", gammaUpwardI(-1.75, 0.125)!.debugDescription, (0.75/0.875).debugDescription, (0.75/0.875).nextUp.debugDescription)
print("q*y tiny/0.5:", (tiny/0.5)*0.5, "2tiny*0.5 < smallest:", 2*tiny*0.5 < smallestCertifiedProduct)
// where does the stepping start: smallest x with quotientUpward(x, 0.5) exact
for e in [-1074.0, -1000, -969, -968, -967, -900] {
    let x = Double(sign: .plus, exponent: Int(e), significand: 1)
    print("x=2^\(Int(e)) q=\(quotientUpward(x, 0.5) == x/0.5 ? "exact" : "stepped")")
}
