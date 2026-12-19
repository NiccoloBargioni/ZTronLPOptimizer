// random lists, print inputs and outputs as bit patterns
var g = SystemRandomNumberGenerator()
func rnd() -> Double {
    let kind = Int.random(in: 0..<12, using: &g)
    switch kind {
    case 0: return 0
    case 1: return Double(bitPattern: UInt64.random(in: 0..<(1<<52), using: &g)) * (Bool.random() ? 1 : -1) // subnormal
    case 2: return Double(sign: Bool.random() ? .minus : .plus, exponent: Int.random(in: -1074 ... -900), significand: Double.random(in: 1..<2))
    case 3: return Double(sign: Bool.random() ? .minus : .plus, exponent: Int.random(in: 900...1023), significand: Double.random(in: 1..<2))
    case 4: return [1.0, -1.0, 2.0, 0.5, 3.0, 1.0/3, -1.0/3, 0x1p-968, 0x1p-969, 0x1p-54, 0x1p-53][Int.random(in: 0..<11)]
    case 5: return Double.greatestFiniteMagnitude * (Bool.random() ? 1 : -1)
    case 6: return Double(bitPattern: UInt64.random(in: 0...UInt64.max, using: &g))
    default: return Double(sign: Bool.random() ? .minus : .plus, exponent: Int.random(in: -80...80), significand: Double.random(in: 1..<2))
    }
}
for _ in 0..<200000 {
    let n = Int.random(in: 1...6)
    var r: [Double] = [], c: [Double] = []
    for _ in 0..<n { r.append(rnd()); c.append(rnd()) }
    // sometimes force cancellation
    if n >= 2 && Bool.random() { r[n-1] = -r[0]; c[n-1] = c[0] }
    let (v, l, e) = measuredDot(r, c)
    if !e.isFinite { continue }
    print(r.map { String($0.bitPattern, radix: 16) }.joined(separator: ","), c.map { String($0.bitPattern, radix: 16) }.joined(separator: ","), String(v.bitPattern, radix: 16), String(l.bitPattern, radix: 16), String(e.bitPattern, radix: 16))
}
